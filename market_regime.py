"""Market regime classification. Unclear/volatile markets are REJECTED, not traded."""
from __future__ import annotations
import math

TREND, RANGE, TRANSITION, VOLATILE, UNKNOWN = "TREND", "RANGE", "TRANSITION", "VOLATILE", "UNKNOWN"


def classify(row, p, vol_spike_mult: float = 3.0) -> str:
    adx_v, a, med = row["adx"], row["atr"], row["atr_med"]
    if any(isinstance(x, float) and math.isnan(x) for x in (adx_v, a)):
        return UNKNOWN
    if not math.isnan(med) and med > 0 and a > vol_spike_mult * med:
        return VOLATILE
    if adx_v >= p.adx_trend_min:
        return TREND
    if adx_v <= p.adx_range_max:
        return RANGE
    return TRANSITION
