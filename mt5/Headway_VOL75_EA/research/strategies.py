"""Causal strategy hypotheses for the VOL_75 research backtest."""
from __future__ import annotations

import numpy as np
import pandas as pd

STRATEGIES = ["trend", "pullback", "breakout", "meanrev", "priceaction", "liquidity", "combined"]
MODES = ["BUY_ONLY", "SELL_ONLY", "BOTH"]


def _s(series: pd.Series) -> pd.Series:
    return series.fillna(False).astype(bool)


def base_signals(df: pd.DataFrame) -> dict[str, tuple[pd.Series, pd.Series]]:
    c, o = df["close"], df["open"]
    atr = df["atr"]
    long_ctx = _s(df["htf_long"])
    short_ctx = _s(df["htf_short"])

    trend_long = _s(
        df["trend_up"] & (df["adx"] >= 22.0) & (df["macd_hist"] > 0.0) & (c > o) & long_ctx
    )
    trend_short = _s(
        df["trend_down"] & (df["adx"] >= 22.0) & (df["macd_hist"] < 0.0) & (c < o) & short_ctx
    )
    pull_long = _s(
        (df["ema20"] > df["ema50"])
        & (df["ema50"] > df["ema100"])
        & (df["low"] <= df["ema20"] + 0.25 * atr)
        & (c > df["ema20"])
        & df["bull_rejection"]
        & long_ctx
    )
    pull_short = _s(
        (df["ema20"] < df["ema50"])
        & (df["ema50"] < df["ema100"])
        & (df["high"] >= df["ema20"] - 0.25 * atr)
        & (c < df["ema20"])
        & df["bear_rejection"]
        & short_ctx
    )
    breakout_long = _s(
        (c > df["prior_high"] + 0.10 * atr)
        & (c > o)
        & (df["compression"] < 1.0)
        & long_ctx
    )
    breakout_short = _s(
        (c < df["prior_low"] - 0.10 * atr)
        & (c < o)
        & (df["compression"] < 1.0)
        & short_ctx
    )
    mr_long = _s((df["zscore"] <= -1.5) & (df["rsi"] <= 30.0) & df["bull_rejection"])
    mr_short = _s((df["zscore"] >= 1.5) & (df["rsi"] >= 70.0) & df["bear_rejection"])
    pa_long = _s(
        (c <= df["support"] + 1.5 * atr) & df["bull_rejection"] & (c > o) & long_ctx
    )
    pa_short = _s(
        (c >= df["resistance"] - 1.5 * atr) & df["bear_rejection"] & (c < o) & short_ctx
    )
    liq_long = _s(df["swept_low"] & (df["bull_fvg"] | df["bull_ob"]) & long_ctx)
    liq_short = _s(df["swept_high"] & (df["bear_fvg"] | df["bear_ob"]) & short_ctx)
    return {
        "trend": (trend_long, trend_short),
        "pullback": (pull_long, pull_short),
        "breakout": (breakout_long, breakout_short),
        "meanrev": (mr_long, mr_short),
        "priceaction": (pa_long, pa_short),
        "liquidity": (liq_long, liq_short),
    }


def direction_series(df: pd.DataFrame, strategy: str, mode: str) -> pd.Series:
    pairs = base_signals(df)
    if strategy == "combined":
        long_sig = pd.Series(False, index=df.index)
        short_sig = pd.Series(False, index=df.index)
        for lng, sht in pairs.values():
            long_sig |= lng
            short_sig |= sht
    else:
        long_sig, short_sig = pairs[strategy]
    if mode == "BUY_ONLY":
        short_sig = pd.Series(False, index=df.index)
    elif mode == "SELL_ONLY":
        long_sig = pd.Series(False, index=df.index)
    elif mode != "BOTH":
        raise ValueError(f"unknown mode {mode}")
    return long_sig.astype(int) - short_sig.astype(int)


def signal_indices(directions: pd.Series) -> list[int]:
    arr = directions.to_numpy()
    return [int(i) for i in np.flatnonzero(arr != 0)]
