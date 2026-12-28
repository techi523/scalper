"""Genuine Headway VOL_75 data loading and causal feature engineering."""
from __future__ import annotations

from pathlib import Path

import numpy as np
import pandas as pd


def load_bars(path: Path) -> pd.DataFrame:
    df = pd.read_csv(path)
    required = {"time", "open", "high", "low", "close", "tick_volume"}
    missing = required - set(df.columns)
    if missing:
        raise ValueError(f"missing columns {sorted(missing)} in {path}")
    df = df.copy()
    df["time"] = pd.to_datetime(df["time"], unit="s")
    for col in ("open", "high", "low", "close", "tick_volume", "spread", "real_volume"):
        if col in df:
            df[col] = pd.to_numeric(df[col], errors="coerce")
    df = df.dropna(subset=["open", "high", "low", "close"]).sort_values("time")
    if df["time"].duplicated().any():
        raise ValueError(f"duplicate timestamps in {path}")
    if not df["time"].is_monotonic_increasing:
        raise ValueError(f"timestamps not increasing in {path}")
    bad = (df[["high", "low", "open", "close"]] <= 0).any(axis=1)
    if bad.any():
        raise ValueError(f"non-positive OHLC values in {path}")
    if (df["high"] < df["low"]).any():
        raise ValueError(f"high < low in {path}")
    return df.set_index("time")


def resample_htf(base: pd.DataFrame, rule: str) -> pd.DataFrame:
    bars = base.resample(rule, label="left", closed="left").agg(
        {"open": "first", "high": "max", "low": "min", "close": "last", "tick_volume": "sum"}
    )
    bars = bars.dropna()
    return bars


def add_ema(df: pd.DataFrame, spans=(9, 20, 50, 100, 200)) -> None:
    for span in spans:
        df[f"ema{span}"] = df["close"].ewm(span=span, adjust=False, min_periods=span).mean()


def add_atr(df: pd.DataFrame, period: int = 14) -> None:
    prev_close = df["close"].shift(1)
    tr = pd.concat(
        [df["high"] - df["low"], (df["high"] - prev_close).abs(), (df["low"] - prev_close).abs()],
        axis=1,
    ).max(axis=1)
    df["tr"] = tr
    df["atr"] = tr.rolling(period, min_periods=period).mean()


def add_rsi(df: pd.DataFrame, period: int = 14) -> None:
    delta = df["close"].diff()
    gain = delta.clip(lower=0.0)
    loss = (-delta).clip(lower=0.0)
    avg_gain = gain.rolling(period, min_periods=period).mean()
    avg_loss = loss.rolling(period, min_periods=period).mean()
    rs = avg_gain / avg_loss.replace(0.0, np.nan)
    df["rsi"] = 100.0 - 100.0 / (1.0 + rs)
    df["rsi"] = df["rsi"].fillna(50.0)


def add_macd(df: pd.DataFrame) -> None:
    ema12 = df["close"].ewm(span=12, adjust=False, min_periods=12).mean()
    ema26 = df["close"].ewm(span=26, adjust=False, min_periods=26).mean()
    df["macd"] = ema12 - ema26
    df["macd_signal"] = df["macd"].ewm(span=9, adjust=False, min_periods=9).mean()
    df["macd_hist"] = df["macd"] - df["macd_signal"]


def add_adx(df: pd.DataFrame, period: int = 14) -> None:
    up = df["high"].diff()
    down = -df["low"].diff()
    plus_dm = np.where((up > down) & (up > 0.0), up, 0.0)
    minus_dm = np.where((down > up) & (down > 0.0), down, 0.0)
    tr = df["tr"]
    atr = tr.rolling(period, min_periods=period).sum()
    plus_di = 100.0 * pd.Series(plus_dm, index=df.index).rolling(period, min_periods=period).sum() / atr
    minus_di = 100.0 * pd.Series(minus_dm, index=df.index).rolling(period, min_periods=period).sum() / atr
    dx = 100.0 * (plus_di - minus_di).abs() / (plus_di + minus_di).replace(0.0, np.nan)
    df["plus_di"] = plus_di
    df["minus_di"] = minus_di
    df["adx"] = dx.rolling(period, min_periods=period).mean()
    df["adx"] = df["adx"].fillna(0.0)


def add_price_action(df: pd.DataFrame) -> None:
    o, h, l, c = df["open"], df["high"], df["low"], df["close"]
    body = (c - o).abs()
    rng = (h - l).replace(0.0, np.nan)
    upper = h - np.maximum(o, c)
    lower = np.minimum(o, c) - l
    prev_body = body.shift(1)
    df["strong_bull"] = (c > o) & (body > rng * 0.65) & (body > df["atr"] * 0.6)
    df["strong_bear"] = (c < o) & (body > rng * 0.65) & (body > df["atr"] * 0.6)
    df["bull_pin"] = (lower > body * 2.0) & (upper < body * 1.2) & (c > l + rng * 0.55)
    df["bear_pin"] = (upper > body * 2.0) & (lower < body * 1.2) & (c < h - rng * 0.55)
    df["bull_engulf"] = (
        (c > o) & (c.shift(1) < o.shift(1)) & (c >= o.shift(1)) & (o <= c.shift(1)) & (body > prev_body)
    )
    df["bear_engulf"] = (
        (c < o) & (c.shift(1) > o.shift(1)) & (c <= o.shift(1)) & (o >= c.shift(1)) & (body > prev_body)
    )
    df["bull_rejection"] = df["bull_pin"] | df["bull_engulf"] | df["strong_bull"]
    df["bear_rejection"] = df["bear_pin"] | df["bear_engulf"] | df["strong_bear"]


def add_levels(df: pd.DataFrame, lookback: int = 40) -> None:
    df["prior_high"] = df["high"].rolling(lookback, min_periods=lookback).max().shift(1)
    df["prior_low"] = df["low"].rolling(lookback, min_periods=lookback).min().shift(1)
    df["support"] = df["low"].rolling(20, min_periods=20).min().shift(1)
    df["resistance"] = df["high"].rolling(20, min_periods=20).max().shift(1)
    df["sma20"] = df["close"].rolling(20, min_periods=20).mean()
    df["std20"] = df["close"].rolling(20, min_periods=20).std(ddof=0)
    df["zscore"] = (df["close"] - df["sma20"]) / df["std20"].replace(0.0, np.nan)
    df["bb_width"] = 4.0 * df["std20"] / df["sma20"].replace(0.0, np.nan)
    local_range = df["high"].rolling(10, min_periods=10).max() - df["low"].rolling(10, min_periods=10).min()
    wide_range = df["high"].rolling(lookback, min_periods=lookback).max() - df["low"].rolling(lookback, min_periods=lookback).min()
    df["compression"] = local_range / wide_range.replace(0.0, np.nan)
    df["atr_percentile"] = df["atr"].rolling(200, min_periods=50).rank(pct=True) * 100.0


def add_liquidity(df: pd.DataFrame) -> None:
    df["bull_fvg"] = df["low"] > df["high"].shift(2)
    df["bear_fvg"] = df["high"] < df["low"].shift(2)
    df["bull_ob"] = (df["close"].shift(1) < df["open"].shift(1)) & (df["close"] > df["open"]) & (df["close"] > df["high"].shift(1))
    df["bear_ob"] = (df["close"].shift(1) > df["open"].shift(1)) & (df["close"] < df["open"]) & (df["close"] < df["low"].shift(1))
    prev_low = df["low"].rolling(20, min_periods=20).min().shift(1)
    prev_high = df["high"].rolling(20, min_periods=20).max().shift(1)
    df["swept_low"] = (df["low"] < prev_low) & (df["close"] > prev_low)
    df["swept_high"] = (df["high"] > prev_high) & (df["close"] < prev_high)
    df["bull_zone_bottom"] = np.where(df["bull_fvg"], df["high"].shift(2), df["low"])
    df["bear_zone_top"] = np.where(df["bear_fvg"], df["low"].shift(2), df["high"])


def add_htf_context(base: pd.DataFrame) -> pd.DataFrame:
    out = base.copy()
    specs = [("m15", "15min"), ("h1", "1h"), ("h4", "4h")]
    for prefix, rule in specs:
        htf = resample_htf(base, rule).copy()
        for span in (9, 20, 50):
            htf[f"{prefix}_ema{span}"] = htf["close"].ewm(span=span, adjust=False, min_periods=min(span, 10)).mean()
        htf = htf[[f"{prefix}_ema9", f"{prefix}_ema20", f"{prefix}_ema50"]]
        htf.index = (htf.index + pd.Timedelta(rule)).astype("datetime64[ns]")
        htf = htf.sort_index()
        out.index = out.index.astype("datetime64[ns]")
        out = pd.merge_asof(out.sort_index(), htf, left_index=True, right_index=True, direction="backward")
    out["m15_bias"] = np.select(
        [out["m15_ema9"] > out["m15_ema20"], out["m15_ema9"] < out["m15_ema20"]], [1, -1], 0
    )
    out["h1_bias"] = np.select(
        [out["h1_ema9"] > out["h1_ema20"], out["h1_ema9"] < out["h1_ema20"]], [1, -1], 0
    )
    out["h4_bias"] = np.select(
        [out["h4_ema9"] > out["h4_ema20"], out["h4_ema9"] < out["h4_ema20"]], [1, -1], 0
    )
    out["htf_long"] = (out["m15_bias"] >= 0) & (out["h1_bias"] >= 0) & (out["h4_bias"] >= 0)
    out["htf_short"] = (out["m15_bias"] <= 0) & (out["h1_bias"] <= 0) & (out["h4_bias"] <= 0)
    return out


def build_features(base: pd.DataFrame) -> pd.DataFrame:
    df = base.copy()
    add_ema(df)
    add_atr(df)
    add_rsi(df)
    add_macd(df)
    add_adx(df)
    add_price_action(df)
    add_levels(df)
    add_liquidity(df)
    df = add_htf_context(df)
    df["trend_up"] = (df["ema9"] > df["ema20"]) & (df["ema20"] > df["ema50"]) & (
        df["ema50"] > df["ema100"]
    ) & (df["ema100"] > df["ema200"])
    df["trend_down"] = (df["ema9"] < df["ema20"]) & (df["ema20"] < df["ema50"]) & (
        df["ema50"] < df["ema100"]
    ) & (df["ema100"] < df["ema200"])
    return df
