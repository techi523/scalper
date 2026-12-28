"""Candidate strategies. Deterministic and explainable: every call returns a Decision with a reason.

Signals are evaluated on a CLOSED bar; the backtester/executor fills on the NEXT bar.
Regime gating: A -> TREND; B -> RANGE/TRANSITION (breakout out of compression); C -> RANGE only.
B is checked before C so a breakout bar is never faded.
"""
from __future__ import annotations
import math
from dataclasses import dataclass
from typing import Optional
import market_regime as mr


@dataclass
class Signal:
    strategy: str
    side: int             # +1 long, -1 short
    sl_dist: float        # price distance, calculated BEFORE entry
    tp_dist: float
    reason: str


@dataclass
class Decision:
    signal: Optional[Signal]
    reason: str
    regime: str = mr.UNKNOWN


def _nan(*xs) -> bool:
    return any(x is None or (isinstance(x, float) and math.isnan(x)) for x in xs)


def baseline_ema_cross(r, prev, p) -> Optional[Signal]:
    if _nan(r["ema_f"], r["ema_s"], prev["ema_f"], prev["ema_s"], r["atr"]):
        return None
    sl = p.atr_stop_mult * r["atr"]
    if prev["ema_f"] <= prev["ema_s"] and r["ema_f"] > r["ema_s"]:
        return Signal("baseline", 1, sl, sl * p.reward_risk, "EMA fast crossed above slow")
    if prev["ema_f"] >= prev["ema_s"] and r["ema_f"] < r["ema_s"]:
        return Signal("baseline", -1, sl, sl * p.reward_risk, "EMA fast crossed below slow")
    return None


def strategy_a(r, prev, p) -> Optional[Signal]:
    """Trend pullback: HTF trend agrees, price pulled back to fast EMA, momentum resumed."""
    if _nan(r["ema_f"], r["ema_s"], r["rsi"], r["atr"]):
        return None
    sl = p.atr_stop_mult * r["atr"]
    if r["htf"] == 1 and r["ema_f"] > r["ema_s"] and prev["low"] <= prev["ema_f"] \
            and r["close"] > r["ema_f"] and r["close"] > r["open"] and r["rsi"] > 50:
        return Signal("A_pullback", 1, sl, sl * p.reward_risk, "Uptrend (M15+M5) pullback to EMA, bullish resume")
    if r["htf"] == -1 and r["ema_f"] < r["ema_s"] and prev["high"] >= prev["ema_f"] \
            and r["close"] < r["ema_f"] and r["close"] < r["open"] and r["rsi"] < 50:
        return Signal("A_pullback", -1, sl, sl * p.reward_risk, "Downtrend (M15+M5) pullback to EMA, bearish resume")
    return None


def strategy_b(r, prev, p) -> Optional[Signal]:
    """Breakout of prior N-bar range with strong body, but not an already-extended move."""
    if _nan(r["hh"], r["ll"], r["atr"]):
        return None
    body = abs(r["close"] - r["open"])
    strong = body >= 0.8 * r["atr"]
    extended = abs(r["close"] - r["ema_s"]) > 3.0 * r["atr"] if not _nan(r["ema_s"]) else True
    sl = p.atr_stop_mult * r["atr"]
    if extended or not strong:
        return None
    if r["close"] > r["hh"] and r["close"] > r["open"] and r["htf"] >= 0:
        return Signal("B_breakout", 1, sl, sl * p.reward_risk, "Close above range high with strong body")
    if r["close"] < r["ll"] and r["close"] < r["open"] and r["htf"] <= 0:
        return Signal("B_breakout", -1, sl, sl * p.reward_risk, "Close below range low with strong body")
    return None


def strategy_c(r, prev, p) -> Optional[Signal]:
    """Range mean reversion: fade band extremes with RSI confirmation; target the mean."""
    if _nan(r["bb_up"], r["bb_lo"], r["rsi"], r["atr"], r["bb_mid"]):
        return None
    sl = p.atr_stop_mult * r["atr"]
    if prev["close"] < prev["bb_lo"] and r["close"] > r["bb_lo"] and r["rsi"] < 40:
        return Signal("C_meanrev", 1, sl, max(r["bb_mid"] - r["close"], 0.0), "Re-entered lower band in range")
    if prev["close"] > prev["bb_up"] and r["close"] < r["bb_up"] and r["rsi"] > 60:
        return Signal("C_meanrev", -1, sl, max(r["close"] - r["bb_mid"], 0.0), "Re-entered upper band in range")
    return None


def net_rr(sig: Signal, cost_price: float) -> float:
    """Reward/risk after round-trip costs (spread+slippage+commission in price units)."""
    return (sig.tp_dist - cost_price) / (sig.sl_dist + cost_price)


def decide(r, prev, p, mode: str, cost_price: float, session_ok: bool = True) -> Decision:
    """mode: 'baseline' or 'regime' (A/B/C gated by market regime)."""
    if not session_ok:
        return Decision(None, "Outside allowed session")
    regime = mr.classify(r, p)
    if mode == "baseline":
        sig = baseline_ema_cross(r, prev, p)
        regime = regime if sig else regime
    else:
        if regime in (mr.UNKNOWN, mr.VOLATILE):
            return Decision(None, f"Regime {regime}: no trading", regime)
        sig = None
        if regime == mr.TREND:
            sig = strategy_a(r, prev, p)
        elif regime in (mr.RANGE, mr.TRANSITION):
            sig = strategy_b(r, prev, p)
            if sig is None and regime == mr.RANGE:
                sig = strategy_c(r, prev, p)
    if sig is None:
        return Decision(None, f"No setup in regime {regime}", regime)
    if sig.sl_dist <= 0 or sig.tp_dist <= 0:
        return Decision(None, "Invalid stop/target distance", regime)
    nrr = net_rr(sig, cost_price)
    if nrr < p.min_net_rr:
        return Decision(None, f"Net R:R {nrr:.2f} < {p.min_net_rr} after costs ({sig.strategy})", regime)
    return Decision(sig, f"{sig.strategy}: {sig.reason} (net R:R {nrr:.2f})", regime)
