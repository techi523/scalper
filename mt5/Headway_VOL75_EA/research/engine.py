"""Causal event-driven backtest for genuine Headway VOL_75 bars."""
from __future__ import annotations

from dataclasses import asdict, dataclass, field
from typing import Iterable
import zlib

import numpy as np
import pandas as pd


@dataclass(frozen=True)
class Costs:
    point: float = 1.0e-6
    tick_size: float = 1.0e-6
    tick_value: float = 1.0
    volume_min: float = 0.01
    spread_points: float = 100.0
    slippage_points: float = 10.0
    commission_per_lot: float = 0.0

    @property
    def price_cost(self) -> float:
        return (self.spread_points + self.slippage_points) * self.point

    def currency(self, price_move: float, volume: float) -> float:
        pnl = volume * price_move / self.tick_size * self.tick_value
        return pnl - volume * self.commission_per_lot


@dataclass
class ResearchConfig:
    risk_pct: float = 0.5
    max_risk_pct: float = 1.0
    daily_loss_pct: float = 2.0
    max_drawdown_pct: float = 10.0
    starting_balance: float = 100.0
    current_balance: float = 4856.68
    hold_bars: int = 30
    seed: int = 75112601
    dev_fraction: float = 0.70
    min_dev_trades: int = 100
    min_holdout_trades: int = 50
    min_profit_factor: float = 1.20
    max_account_drawdown_pct: float = 10.0
    costs: Costs = field(default_factory=Costs)


@dataclass
class Trade:
    strategy: str
    mode: str
    direction: int
    signal_time: pd.Timestamp
    entry_time: pd.Timestamp
    exit_time: pd.Timestamp
    entry: float
    exit: float
    sl: float
    tp: float
    stop_distance: float
    r: float
    pnl_price: float
    exit_reason: str
    bars_held: int
    min_lot_loss: float


def _stop_target(df: pd.DataFrame, idx: int, entry: float, direction: int, strategy: str,
                 costs: Costs) -> tuple[float, float, float, float]:
    row = df.iloc[idx]
    atr = float(row["atr"])
    spread_buffer = costs.price_cost
    start = max(0, idx - 4)
    recent_low = float(df["low"].iloc[start:idx + 1].min())
    recent_high = float(df["high"].iloc[start:idx + 1].max())
    raw_stop = recent_low if direction > 0 else recent_high
    raw_target = entry + direction * 3.0 * atr
    if strategy == "breakout":
        raw_stop = float(row["prior_high"]) - 0.25 * atr if direction > 0 else float(row["prior_low"]) + 0.25 * atr
        width = float(row["prior_high"] - row["prior_low"])
        raw_target = float(row["prior_high"]) + width if direction > 0 else float(row["prior_low"]) - width
    elif strategy == "meanrev":
        raw_stop = recent_low - 0.15 * atr if direction > 0 else recent_high + 0.15 * atr
        raw_target = float(row["sma20"])
    elif strategy == "liquidity":
        raw_stop = min(float(row["bull_zone_bottom"]), recent_low) - 0.15 * atr if direction > 0 else max(float(row["bear_zone_top"]), recent_high) + 0.15 * atr
    min_stop = max(10.0 * costs.point, 5.0 * costs.spread_points * costs.point)
    stop_distance = max(abs(entry - raw_stop) + spread_buffer, 1.5 * atr, min_stop)
    target_distance = max(abs(raw_target - entry), stop_distance * 2.0)
    sl = entry - direction * stop_distance
    tp = entry + direction * target_distance
    return sl, tp, stop_distance, target_distance


def simulate_trades(df: pd.DataFrame, directions: pd.Series, strategy: str, mode: str,
                    config: ResearchConfig) -> list[Trade]:
    costs = config.costs
    n = len(df)
    arr = directions.to_numpy(dtype=int)
    opens = df["open"].to_numpy(float)
    highs = df["high"].to_numpy(float)
    lows = df["low"].to_numpy(float)
    closes = df["close"].to_numpy(float)
    trades: list[Trade] = []
    next_free = 0
    for idx in np.flatnonzero(arr != 0):
        idx = int(idx)
        direction = int(arr[idx])
        if idx < next_free:
            continue
        entry_idx = idx + 1
        if entry_idx >= n - 1:
            continue
        entry = float(opens[entry_idx])
        if not np.isfinite(entry) or entry <= 0:
            continue
        sl, tp, stop_distance, _ = _stop_target(df, idx, entry, direction, strategy, costs)
        if stop_distance <= 0:
            continue
        if direction > 0 and entry <= sl:
            continue
        if direction < 0 and entry >= sl:
            continue
        max_exit = min(entry_idx + config.hold_bars, n - 1)
        exit_idx = max_exit
        exit_price = float(closes[max_exit])
        reason = "time"
        for j in range(entry_idx, max_exit + 1):
            if direction > 0:
                if lows[j] <= sl:
                    exit_idx, exit_price, reason = j, sl, "stop"
                    break
                if highs[j] >= tp:
                    exit_idx, exit_price, reason = j, tp, "target"
                    break
            else:
                if highs[j] >= sl:
                    exit_idx, exit_price, reason = j, sl, "stop"
                    break
                if lows[j] <= tp:
                    exit_idx, exit_price, reason = j, tp, "target"
                    break
        pnl_price = direction * (exit_price - entry) - costs.price_cost
        r = pnl_price / stop_distance
        min_lot_loss = costs.volume_min * (stop_distance + costs.price_cost) / costs.tick_size * costs.tick_value
        trades.append(
            Trade(
                strategy=strategy,
                mode=mode,
                direction=direction,
                signal_time=df.index[idx],
                entry_time=df.index[entry_idx],
                exit_time=df.index[exit_idx],
                entry=entry,
                exit=exit_price,
                sl=sl,
                tp=tp,
                stop_distance=stop_distance,
                r=r,
                pnl_price=pnl_price,
                exit_reason=reason,
                bars_held=exit_idx - entry_idx + 1,
                min_lot_loss=min_lot_loss,
            )
        )
        next_free = exit_idx + 1
    return trades


def max_drawdown_pct(trades: Iterable[Trade], risk_pct: float) -> float:
    equity = 1.0
    peak = 1.0
    worst = 0.0
    for t in trades:
        equity *= 1.0 + (t.r * risk_pct / 100.0)
        peak = max(peak, equity)
        worst = max(worst, (peak - equity) / peak * 100.0)
    return worst


def max_drawdown_r(trades: Iterable[Trade]) -> float:
    equity = 0.0
    peak = 0.0
    worst = 0.0
    for t in trades:
        equity += t.r
        peak = max(peak, equity)
        worst = max(worst, peak - equity)
    return worst


def metrics(trades: list[Trade], config: ResearchConfig) -> dict:
    if not trades:
        return {
            "trades": 0, "wins": 0, "losses": 0, "win_rate": 0.0, "net_r": 0.0,
            "gross_profit_r": 0.0, "gross_loss_r": 0.0, "profit_factor": 0.0,
            "expectancy_r": 0.0, "avg_win_r": 0.0, "avg_loss_r": 0.0,
            "max_drawdown_r": 0.0, "max_drawdown_pct": 0.0,
            "max_consecutive_losses": 0, "long_trades": 0, "short_trades": 0,
            "stop_exits": 0, "target_exits": 0, "time_exits": 0,
            "first_entry": None, "last_exit": None,
        }
    rs = np.array([t.r for t in trades], dtype=float)
    wins = rs[rs > 0.0]
    losses = rs[rs <= 0.0]
    gross_profit = float(wins.sum()) if wins.size else 0.0
    gross_loss = float(-losses.sum()) if losses.size else 0.0
    pf = gross_profit / gross_loss if gross_loss > 0.0 else (float("inf") if gross_profit > 0 else 0.0)
    max_consec = 0
    cur = 0
    for r in rs:
        if r <= 0.0:
            cur += 1
            max_consec = max(max_consec, cur)
        else:
            cur = 0
    return {
        "trades": int(len(trades)),
        "wins": int(wins.size),
        "losses": int(losses.size),
        "win_rate": float(100.0 * wins.size / len(trades)),
        "net_r": float(rs.sum()),
        "gross_profit_r": gross_profit,
        "gross_loss_r": gross_loss,
        "profit_factor": float(pf) if np.isfinite(pf) else 999.0,
        "expectancy_r": float(rs.mean()),
        "avg_win_r": float(wins.mean()) if wins.size else 0.0,
        "avg_loss_r": float(losses.mean()) if losses.size else 0.0,
        "max_drawdown_r": float(max_drawdown_r(trades)),
        "max_drawdown_pct": float(max_drawdown_pct(trades, config.risk_pct)),
        "max_consecutive_losses": int(max_consec),
        "long_trades": int(sum(1 for t in trades if t.direction > 0)),
        "short_trades": int(sum(1 for t in trades if t.direction < 0)),
        "stop_exits": int(sum(1 for t in trades if t.exit_reason == "stop")),
        "target_exits": int(sum(1 for t in trades if t.exit_reason == "target")),
        "time_exits": int(sum(1 for t in trades if t.exit_reason == "time")),
        "first_entry": trades[0].entry_time.isoformat(),
        "last_exit": trades[-1].exit_time.isoformat(),
    }


def min_lot_account(trades: list[Trade], starting_balance: float, config: ResearchConfig) -> dict:
    equity = float(starting_balance)
    peak = equity
    max_dd = 0.0
    executed = 0
    skipped = 0
    pnl_total = 0.0
    for t in trades:
        budget = equity * config.risk_pct / 100.0
        if t.min_lot_loss > budget:
            skipped += 1
            continue
        pnl = config.costs.currency(t.pnl_price, config.costs.volume_min)
        equity += pnl
        pnl_total += pnl
        executed += 1
        peak = max(peak, equity)
        max_dd = max(max_dd, (peak - equity) / peak * 100.0)
    risk_budget = starting_balance * config.risk_pct / 100.0
    min_losses = [t.min_lot_loss for t in trades]
    return {
        "starting_balance": starting_balance,
        "risk_budget": risk_budget,
        "trades_executed": executed,
        "trades_skipped_min_lot": skipped,
        "ending_balance": equity,
        "net_currency": pnl_total,
        "max_drawdown_pct": max_dd,
        "median_min_lot_loss": float(np.median(min_losses)) if min_losses else 0.0,
        "min_min_lot_loss": float(np.min(min_losses)) if min_losses else 0.0,
        "max_min_lot_loss": float(np.max(min_losses)) if min_losses else 0.0,
        "any_trade_feasible": bool(min_losses and min(min_losses) <= risk_budget),
    }


def random_directions(df: pd.DataFrame, reference: pd.Series, seed: int, hold_bars: int) -> pd.Series:
    arr = reference.to_numpy(dtype=int)
    n_long = int(np.count_nonzero(arr > 0))
    n_short = int(np.count_nonzero(arr < 0))
    out = np.zeros(len(df), dtype=int)
    if n_long + n_short == 0:
        return pd.Series(out, index=df.index)
    candidates = np.arange(0, max(0, len(df) - hold_bars - 2), dtype=int)
    rng = np.random.default_rng(seed)
    if len(candidates) < n_long + n_short:
        chosen = rng.choice(candidates, size=n_long + n_short, replace=True)
    else:
        chosen = rng.choice(candidates, size=n_long + n_short, replace=False)
    signs = np.array([1] * n_long + [-1] * n_short, dtype=int)
    rng.shuffle(signs)
    out[chosen] = signs
    return pd.Series(out, index=df.index)


def split_periods(df: pd.DataFrame, trades: list[Trade], dev_fraction: float) -> tuple[list[Trade], list[Trade], list[list[Trade]]]:
    start, end = df.index.min(), df.index.max()
    cut = start + (end - start) * dev_fraction
    dev = [t for t in trades if t.entry_time < cut]
    hold = [t for t in trades if t.entry_time >= cut]
    wf_cut = [cut]
    span = (end - cut) / 3.0
    for i in range(1, 3):
        wf_cut.append(cut + span * i)
    wf_cut.append(end + pd.Timedelta(seconds=1))
    folds = []
    for i in range(3):
        lo, hi = wf_cut[i], wf_cut[i + 1]
        folds.append([t for t in trades if lo <= t.entry_time < hi])
    return dev, hold, folds


def trade_record(t: Trade) -> dict:
    d = asdict(t)
    for key in ("signal_time", "entry_time", "exit_time"):
        d[key] = d[key].isoformat()
    return d


def evaluate(df: pd.DataFrame, strategy: str, mode: str, directions: pd.Series,
             config: ResearchConfig) -> dict:
    trades = simulate_trades(df, directions, strategy, mode, config)
    dev, hold, folds = split_periods(df, trades, config.dev_fraction)
    stable_seed = config.seed + (zlib.crc32(f"{strategy}|{mode}".encode("utf-8")) % 100000)
    random_dirs = random_directions(df, directions, stable_seed, config.hold_bars)
    random_trades = simulate_trades(df, random_dirs, strategy + "_random", mode, config)
    return {
        "strategy": strategy,
        "mode": mode,
        "signals": int((directions != 0).sum()),
        "full": metrics(trades, config),
        "development": metrics(dev, config),
        "holdout": metrics(hold, config),
        "walk_forward": [metrics(f, config) for f in folds],
        "random_control": metrics(random_trades, config),
        "min_lot_100": min_lot_account(trades, config.starting_balance, config),
        "min_lot_current": min_lot_account(trades, config.current_balance, config),
        "trades": [trade_record(t) for t in trades],
    }
