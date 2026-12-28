"""Bar-by-bar simulation. No look-ahead: signal on closed bar i, fill at bar i+1 open.

Pricing: OHLC are BID. Long fills at ask (= bid + spread) and exits at bid; shorts mirror.
If SL and TP are both touched inside one bar the SL is assumed to hit first (conservative).
Two sizing modes:
  enforce_account=True  : real RiskManager gate (min lot, margin, limits) -> shows what the $ account can do
  enforce_account=False : 'research' mode, fractional lots at fixed % risk -> measures strategy edge in R
Entry styles:
  market : fill at next open (crossing the spread + slippage)
  limit  : pending retest-limit at a structural level (EMA for pullback entries, signal-bar close
           for breakouts/mean-reversion). Cancelled if a stop-side level is touched before the
           retest, or after `limit_bars` bars with no fill (conservative: no in-bar TP/SL during
           the touch bar; fills are passive -> no entry slippage).
"""
from __future__ import annotations
from collections import Counter
from dataclasses import dataclass, field
import numpy as np
import pandas as pd
from broker_specs import SymbolSpecs
from config import RiskConfig, StrategyConfig
from indicators import build_features
from risk_manager import RiskManager
from state import StateStore
import strategy_engine as se


@dataclass
class BTConfig:
    mode: str = "regime"                 # 'baseline' | 'regime'
    enforce_account: bool = False
    start_equity: float = 10.0
    risk_pct: float = 0.5
    slippage_points: float = 5.0
    spread_mult: float = 1.0             # for spread sensitivity tests
    hours: tuple = (7, 20)               # allowed UTC hours [start, end)
    max_spread_frac_atr: float = 0.0     # skip signal when decision-bar spread > frac*ATR (0 = off)
    min_gap_bars: int = 0                # min closed bars between entry signals (anti-churn)
    post_loss_pause_bars: int = 0        # skip signals for N bars after a losing trade
    entry_style: str = "market"          # 'market' | 'limit' (pending retest order)
    limit_bars: int = 6                  # pending order lifetime in entry bars
    breakeven_rr: float = 0.0            # 0 = off
    trail_atr_mult: float = 0.0          # 0 = off
    warmup: int = 250


@dataclass
class BTResult:
    trades: pd.DataFrame
    rejections: Counter = field(default_factory=Counter)
    final_equity: float = 0.0
    n_signals: int = 0


def prod_bt(mode: str = "regime", **kw) -> BTConfig:
    """Accepted production tradability config (tune.py: better on BOTH data halves; 3/5 quarters
    positive, full 17-month expectancy ~+0.04R with max segment drawdown <= 10%)."""
    base = dict(hours=(7, 12), entry_style="limit", limit_bars=6, min_gap_bars=4, max_spread_frac_atr=0.15)
    return BTConfig(mode=mode, **{**base, **kw})


def _limit_level(r, sig) -> float:
    """Structural retest level for a pending limit entry (nan if unavailable)."""
    if sig.strategy in ("A_pullback", "baseline"):
        return r.get("ema_f", np.nan)
    if sig.strategy == "B_breakout":
        return r["hh"] if sig.side == 1 else r["ll"]
    if sig.strategy == "C_meanrev":
        return r["bb_lo"] if sig.side == 1 else r["bb_up"]
    return r.get("close", np.nan)


def run_backtest(df: pd.DataFrame, specs: SymbolSpecs, sp: StrategyConfig, rc: RiskConfig,
                 bt: BTConfig) -> BTResult:
    feat = build_features(df, sp)
    rec = feat.to_dict("records")
    idx = feat.index
    hrs = np.asarray(idx.hour)           # per-bar session gate: numpy scalar, no pandas boxing
    n = len(rec)
    vpu = specs.value_per_price_unit()
    pt = specs.point
    slip = bt.slippage_points * pt
    comm_price = specs.commission_per_lot / vpu if vpu else 0.0
    equity = bt.start_equity
    rm = RiskManager(rc, specs, StateStore(":memory:")) if bt.enforce_account else None
    trades, rej, n_sig = [], Counter(), 0
    i = bt.warmup
    next_ok = rf_loss = 0
    pend = None   # dict(side, level, sl_dist, exp, sig, vol, risk, created, regime)

    def sim(j: int, side: int, entry: float, sig, anchor: int):
        """Exit simulation starting at closed bar j, managing stops end-of-bar afterwards."""
        sl, tp = entry - side * sig.sl_dist, entry + side * sig.tp_dist
        exit_px = why = None
        best = entry
        while j < n:
            b = rec[j]
            sp_j = b["spread"] * bt.spread_mult * pt
            if side == 1:
                lo, hi = b["low"], b["high"]                      # bid
                if lo <= sl:
                    exit_px, why = min(sl, b["open"]) - slip, "SL"
                elif hi >= tp:
                    exit_px, why = tp - slip, "TP"
            else:
                lo, hi = b["low"] + sp_j, b["high"] + sp_j        # ask
                if hi >= sl:
                    exit_px, why = max(sl, b["open"] + sp_j) + slip, "SL"
                elif lo <= tp:
                    exit_px, why = tp + slip, "TP"
            if exit_px is not None:
                break
            if j - anchor >= sp.max_hold_bars:
                exit_px = b["close"] - slip if side == 1 else b["close"] + sp_j + slip
                why = "TIME"
                break
            # end-of-bar stop management (applies from NEXT bar: no intrabar look-ahead)
            fav = hi if side == 1 else lo
            best = max(best, fav) if side == 1 else min(best, fav)
            if bt.breakeven_rr > 0 and abs(best - entry) >= bt.breakeven_rr * sig.sl_dist:
                sl = max(sl, entry) if side == 1 else min(sl, entry)
            if bt.trail_atr_mult > 0 and not np.isnan(b["atr"]):
                t = best - side * bt.trail_atr_mult * b["atr"]
                sl = max(sl, t) if side == 1 else min(sl, t)
            j += 1
        return j, exit_px, why

    def finish_trade(j, side, entry, exit_px, why, sig, vol, risk_amt, created, regime):
        nonlocal equity, next_ok, rf_loss
        pnl = (exit_px - entry) * side * vpu * vol - specs.commission_per_lot * vol
        equity += pnl
        if rm:
            rm.record_trade_result(pnl, idx[min(j, n - 1)].timestamp())
        next_ok = j + 1 + bt.min_gap_bars
        if pnl < 0 and bt.post_loss_pause_bars > 0:
            rf_loss = j + 1 + bt.post_loss_pause_bars
        trades.append(dict(entry_time=idx[created], exit_time=idx[j], side=side, strategy=sig.strategy,
                           regime=regime, entry=entry, exit=exit_px, exit_reason=why, volume=vol,
                           pnl=pnl, r=pnl / risk_amt if risk_amt else np.nan, bars=j - created,
                           hour=hrs[created], equity=equity))
        return j + 1

    while i < n - 2:
        r, prev = rec[i], rec[i - 1]
        # ---- pending limit order processing (order was placed after some earlier closed bar)
        if pend is not None:
            b = rec[i]
            sp_i = b["spread"] * bt.spread_mult * pt
            touched = b["low"] <= pend["level"] if pend["side"] == 1 \
                else b["high"] + sp_i >= pend["level"]
            adverse = b["low"] <= pend["level"] - pend["sl_dist"] if pend["side"] == 1 \
                else b["high"] + sp_i >= pend["level"] + pend["sl_dist"]
            if i > pend["exp"] or adverse:
                rej["LIMIT: timeout" if i > pend["exp"] else "LIMIT: stop-side touched"] += 1
                pend = None
                i += 1
                continue
            if touched:
                sid = pend["side"]
                entry = min(pend["level"], b["open"]) if sid == 1 else max(b["open"], pend["level"] - sp_i)
                j, exit_px, why = sim(i + 1, sid, entry, pend["sig"], i)
                if exit_px is None:   # data ended
                    break
                i = finish_trade(j, sid, entry, exit_px, why, pend["sig"], pend["vol"],
                                 pend["risk"], i, pend["regime"])
                pend = None
                continue
            i += 1
            continue
        if i < next_ok or i < rf_loss:
            i += 1
            continue
        nxt = rec[i + 1]
        spread = nxt["spread"] * bt.spread_mult * pt
        h = hrs[i]
        session_ok = bt.hours[0] <= h < bt.hours[1]
        if bt.max_spread_frac_atr > 0 and not np.isnan(r["atr"]) \
                and r["spread"] * bt.spread_mult * pt > bt.max_spread_frac_atr * r["atr"]:
            rej["SPREAD_FILTER"] += 1
            i += 1
            continue
        cost = spread + 2 * slip + comm_price
        d = se.decide(r, prev, sp, bt.mode, cost, session_ok)
        if d.signal is None:
            rej[d.reason.split(":")[0].split(" (")[0][:48]] += 1
            i += 1
            continue
        sig = d.signal
        n_sig += 1
        # ---- sizing / risk gate
        if bt.enforce_account:
            dec = rm.evaluate(equity=equity, free_margin=equity, price=nxt["open"], stop_distance=sig.sl_dist,
                              spread_points=nxt["spread"] * bt.spread_mult, open_positions=0,
                              last_tick_age_s=0, now=idx[i].timestamp())
            if not dec.approved:
                rej["RISK: " + dec.reason[:40]] += 1
                i += 1
                continue
            vol, risk_amt = dec.volume, dec.risk_amount
        else:
            risk_amt = equity * bt.risk_pct / 100.0
            vol = risk_amt / (sig.sl_dist * vpu)
        if equity <= 0:
            break
        # ---- entry
        if bt.entry_style == "limit":
            level = _limit_level(r, sig)
            ok_level = not np.isnan(level) and \
                ((level < r["close"]) if sig.side == 1 else (level > r["close"]))
            if ok_level:
                pend = dict(side=sig.side, level=level, sl_dist=sig.sl_dist, exp=i + bt.limit_bars,
                            sig=sig, vol=vol, risk=risk_amt, regime=d.regime)
                i += 1
                continue
            # fallback: structural level already beyond price -> market entry as usual
        # ---- fill at next open
        side = sig.side
        entry = nxt["open"] + (spread + slip if side == 1 else -slip)   # long pays ask, short sells bid
        j, exit_px, why = sim(i + 1, side, entry, sig, i)
        if exit_px is None:   # data ended
            break
        i = finish_trade(j, side, entry, exit_px, why, sig, vol, risk_amt, i + 1, d.regime)
    tdf = pd.DataFrame(trades)
    return BTResult(tdf, rej, equity, n_sig)
