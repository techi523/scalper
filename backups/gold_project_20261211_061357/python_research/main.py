"""Orchestration. Dry-run by default: decisions are logged but NO orders are sent unless
config.trading_enabled=True (demo) -- see docs/DEMO_GUIDE.md. Stop anytime: create a file named KILL.

Live/backtest parity: entry_style='limit' places a pending retest order (main handles the fill
/ stop-side-cancel / expiry lifecycle; the backtester does the same simulation on bars).
"""
from __future__ import annotations
import json, sys, time
import pandas as pd
import market_regime as mr
import strategy_engine as se
from broker_specs import SymbolSpecs, load_specs_from_mt5
from config import BotConfig
from execution_engine import ExecutionEngine
from indicators import build_features
from logger import get_logger, log_event
from mt5_connector import MT5Connector, validate_tick
from news_filter import is_blackout, load_events
from risk_manager import RiskManager
from state import StateStore
from trade_manager import TradeManager

DECISIONS = "decisions.jsonl"


def run_once(cfg: BotConfig, conn, specs: SymbolSpecs, rm: RiskManager, ex: ExecutionEngine,
             tm: TradeManager, store: StateStore, events=None, log=None, mode: str = "regime") -> dict:
    """One decision cycle. Returns a dict describing what happened (also appended to decisions.jsonl)."""
    log = log or get_logger()
    out = {"ts": time.time(), "action": "none", "reason": ""}

    def finish(reason, action="none", **kw):
        out.update(action=action, reason=reason, **kw)
        with open(DECISIONS, "a") as fh:
            fh.write(json.dumps(out, default=str) + "\n")
        log_event(log, reason, action=action)
        return out

    def clear_pend():
        for k in ("pending_ticket", "pending_side", "pending_level", "pending_sl_dist", "pending_expires"):
            if k == "pending_ticket":
                store.set(k, 0)
            else:
                store.set(k, "")

    if rm.kill_active():
        return finish("Kill switch active: halted")
    if not conn.is_connected():
        return finish("Disconnected: skipping cycle")
    try:
        acct = conn.account_info()
        tick = conn.tick(specs.symbol)
        ok, why = validate_tick(tick, max_age=cfg.risk.stale_tick_seconds)
        if not ok:
            return finish(f"Bad market data: {why}")
        bars = conn.rates(specs.symbol, cfg.timeframe_entry, 500).iloc[:-1]   # drop forming bar
    except Exception as e:
        return finish(f"Data/connection error: {e}")

    tm.manage()
    rm.update_equity(acct["equity"])
    bar_key = str(bars.index[-1])
    if store.get("last_bar") == bar_key:
        return finish("Waiting for next closed bar")
    store.set("last_bar", bar_key)

    # ---- open positions: manage only, no new signals (backtester parity: no entries mid-trade)
    pos = conn.positions(specs.symbol)
    pend_ticket = int(store.getf("pending_ticket", 0))
    if pos and pend_ticket:
        clear_pend()
        return finish(f"Limit order filled: managing position {pos[0]['ticket']}", action="manage")
    if pos:
        return finish("Position open: managing", action="manage")
    if pend_ticket:
        order = conn.order_get(pend_ticket)
        if order is None:
            clear_pend()
            return finish("Limit order gone (filled or expired server-side)", action="none")
        now_ts = bars.index[-1]
        bar = bars.iloc[-1]
        side = int(store.getf("pending_side"))
        level = store.getf("pending_level")
        sl_dist = store.getf("pending_sl_dist")
        spread_pts = (tick["ask"] - tick["bid"]) / specs.point
        adverse = bar["low"] <= level - sl_dist if side == 1 else bar["high"] + spread_pts * specs.point >= level + sl_dist
        if adverse:
            clear_pend()
            if conn.cancel_order(pend_ticket).ok:
                return finish("Limit order CANCELLED: stop side touched before the retest", action="cancel")
            return finish("Limit order cancel (stop side touched) FAILED: order may still be active", action="cancel")
        exp = store.get("pending_expires")
        if now_ts >= pd.Timestamp(exp):
            clear_pend()
            if conn.cancel_order(pend_ticket).ok:
                return finish("Limit order expired without fill: cancelled", action="cancel")
            return finish("Limit order expire-cancel FAILED", action="cancel")
        return finish("Pending limit active: waiting for retest", action="wait")

    # ---- fresh decisions on a new closed bar
    feat = build_features(bars, cfg.strategy)
    r, prev = feat.iloc[-1].to_dict(), feat.iloc[-2].to_dict()
    spread_pts = (tick["ask"] - tick["bid"]) / specs.point
    cost = (spread_pts + 2 * cfg.risk.expected_slippage_points) * specs.point \
        + specs.commission_per_lot / specs.value_per_price_unit()
    ts = bars.index[-1]
    if events and is_blackout(ts, events):
        return finish("News blackout window", regime=mr.UNKNOWN)
    d = se.decide(r, prev, cfg.strategy, mode, cost,
                  cfg.session_start_hour <= ts.hour < cfg.session_end_hour)
    atr_v = r.get("atr")
    if atr_v == atr_v and spread_pts * specs.point > cfg.max_spread_frac_atr * atr_v:
        return finish(f"Spread filter: {spread_pts:.0f} pts exceeds {cfg.max_spread_frac_atr}*ATR", regime=d.regime)
    out["regime"] = d.regime
    if d.signal is None:
        return finish(f"No trade: {d.reason}")
    sig = d.signal
    entry_price = tick["ask"] if sig.side == 1 else tick["bid"]
    dec = rm.evaluate(equity=acct["equity"], free_margin=acct["free_margin"], price=entry_price,
                      stop_distance=sig.sl_dist, spread_points=spread_pts,
                      open_positions=len(conn.positions(specs.symbol)),
                      last_tick_age_s=time.time() - tick["time"],
                      duplicate_signal=store.get("last_order_bar") == bar_key)
    if not dec.approved:
        return finish(f"REJECTED by risk gate: {dec.reason} | signal was: {d.reason}", signal=sig.strategy)

    pt = specs.point
    if cfg.entry_style == "limit":
        from backtester import _limit_level
        level = _limit_level(r, sig)
        ok_level = level == level and ((level < r["close"]) if sig.side == 1 else (level > r["close"]))
        if not ok_level:
            res = ex.place(sig.side, dec, entry_price, sig.sl_dist, sig.tp_dist, bar_key, d.reason)
            return finish(f"{d.reason} -> {res.reason}", action="order" if res.placed else "no_order", signal=sig.strategy)
        lvl = round(level / pt) * pt
        expires = pd.Timestamp(ts) + pd.Timedelta(minutes=cfg.limit_bars * 5)   # bar-clock lifetime (backtest parity)
        res = ex.place_limit(sig.side, dec, lvl, sig.sl_dist, sig.tp_dist, bar_key, d.reason, expires.timestamp())
        if not res.placed:
            return finish(f"{d.reason} -> declined: {res.reason}", action="no_order", signal=sig.strategy)
        store.set("pending_side", sig.side)
        store.set("pending_level", lvl)
        store.set("pending_sl_dist", sig.sl_dist)
        store.set("pending_expires", str(expires))
        return finish(f"{d.reason} -> {res.reason}", action="order", signal=sig.strategy, price=lvl)
    res = ex.place(sig.side, dec, entry_price, sig.sl_dist, sig.tp_dist, bar_key, d.reason)
    return finish(f"{d.reason} -> {res.reason}", action="order" if res.placed else "no_order", signal=sig.strategy)


def main() -> None:
    cfg = BotConfig()
    log = get_logger()
    creds = BotConfig.mt5_credentials()
    conn = MT5Connector(creds["login"], creds["password"], creds["server"])
    acct = conn.account_info()
    specs = load_specs_from_mt5(conn.mt5, cfg.symbol, acct["leverage"])   # real broker specs, never hardcoded
    store = StateStore(cfg.state_db)
    rm = RiskManager(cfg.risk, specs, store, cfg.kill_switch_file)
    ex = ExecutionEngine(cfg, conn, specs, store)
    problems = ex.startup_checks()
    for p in problems:
        log_event(log, "STARTUP WARNING/BLOCKER", detail=p)
    if any("LIVE" in p for p in problems):
        sys.exit("Blocked: live account without authorization")
    tm = TradeManager(conn, specs.symbol, cfg.strategy.max_hold_bars * 300, cfg.strategy)
    log_event(log, "Bot started", trading_enabled=cfg.trading_enabled, demo_only=cfg.demo_only)
    try:
        while True:
            run_once(cfg, conn, specs, rm, ex, tm, store, load_events(None), log)
            time.sleep(10)
    except KeyboardInterrupt:
        log_event(log, "Shutdown requested: no new orders; open positions keep their server-side SL/TP")


if __name__ == "__main__":
    main()
