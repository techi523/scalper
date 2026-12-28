"""Open-position management: time-based exit, breakeven and ATR trailing stop moves.

Mirrors the backtester's stop management so live behaviour == tested behaviour:
- breakeven: once the trade has moved >= breakeven_rr * initial risk, the SL is lifted to
  the entry price (NO cost padding -> same accounting as the backtest).
- ATR trailing: SL trails the best observed price by trail_atr_mult * ATR.
- A stop is only ever TIGHTENED (never widened). "Best price" uses bar extremes of closed
  bars since entry (same as the backtester); falls back to the current price.
"""
from __future__ import annotations
import time
import pandas as pd
from indicators import atr
from mt5_connector import Connector


class TradeManager:
    def __init__(self, conn: Connector, symbol: str, max_hold_seconds: float,
                 strategy=None, timeframe: str = "M5"):
        self.conn, self.symbol, self.max_hold = conn, symbol, max_hold_seconds
        self.strategy, self.timeframe = strategy, timeframe

    def manage(self, now: float | None = None) -> list[int]:
        """Time-exit stale positions and protect winners. Never widens a stop. Returns closed tickets."""
        now, closed = now or time.time(), []
        for p in self.conn.positions(self.symbol):
            if now - p["time"] >= self.max_hold:
                if self.conn.close_position(p["ticket"]).ok:
                    closed.append(p["ticket"])
            elif self.strategy:
                self.protect(p)
        return closed

    # ---- protection -----------------------------------------------------
    def protect(self, p: dict) -> bool:
        """Try to tighten SL for one open position. Returns True if a modification was sent."""
        side, entry, sl = p["side"], p["price"], p["sl"]
        if sl == 0:
            return False
        risk = abs(entry - sl)
        if risk <= 0:
            return False
        best, a = self._best_since(p, side), self._atr()
        if best is None:
            return False
        new_sl = sl
        if self.strategy.breakeven_rr > 0 and (best - entry) * side / risk >= self.strategy.breakeven_rr:
            new_sl = max(new_sl, entry) if side == 1 else min(new_sl, entry)
        if self.strategy.trail_atr_mult > 0 and a is not None:
            t = best - side * self.strategy.trail_atr_mult * a
            new_sl = max(new_sl, t) if side == 1 else min(new_sl, t)
        improved = side == 1 and new_sl > sl or side == -1 and new_sl < sl
        if not improved:
            return False
        res = self.conn.modify_sl(p["ticket"], new_sl)
        return bool(res is not None and res.ok)

    def _best_since(self, p: dict, side: int) -> float | None:
        """Favourable extreme reached since entry using CLOSED bars (backtester parity)."""
        try:
            bars = self.conn.rates(self.symbol, self.timeframe, 300).iloc[:-1]  # drop forming bar
        except Exception:
            bars = None
        best = None
        if bars is not None and len(bars):
            try:
                win = bars.loc[pd.Timestamp(p["time"], unit="s"):]
            except Exception:
                win = bars
            if len(win) and side == 1:
                best = float(win["high"].max())
            elif len(win):
                best = float(win["low"].min())
        t = self.conn.tick(self.symbol)
        if t is None:
            return best
        cur = t["bid"] if side == 1 else t["ask"]
        return cur if best is None else (max(best, cur) if side == 1 else min(best, cur))

    def _atr(self) -> float | None:
        try:
            df = self.conn.rates(self.symbol, self.timeframe, 300).iloc[:-1]
        except Exception:
            return None
        if len(df) < 50:
            return None
        n = self.strategy.atr_period if self.strategy else 14
        v = atr(df, n).iloc[-1]
        return None if v != v else float(v)
