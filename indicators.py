"""Indicators. All causal (use only data up to and including the current closed bar)."""
from __future__ import annotations
import numpy as np
import pandas as pd


def ema(s: pd.Series, n: int) -> pd.Series:
    return s.ewm(span=n, adjust=False, min_periods=n).mean()


def rsi(close: pd.Series, n: int = 14) -> pd.Series:
    d = close.diff()
    up = d.clip(lower=0).ewm(alpha=1 / n, adjust=False, min_periods=n).mean()
    dn = (-d.clip(upper=0)).ewm(alpha=1 / n, adjust=False, min_periods=n).mean()
    rs = up / dn.replace(0, np.nan)
    out = 100 - 100 / (1 + rs)
    return out.where(dn != 0, 100.0)


def true_range(df: pd.DataFrame) -> pd.Series:
    pc = df["close"].shift(1)
    return pd.concat([df["high"] - df["low"], (df["high"] - pc).abs(), (df["low"] - pc).abs()],
                     axis=1).max(axis=1)


def atr(df: pd.DataFrame, n: int = 14) -> pd.Series:
    return true_range(df).ewm(alpha=1 / n, adjust=False, min_periods=n).mean()


def adx(df: pd.DataFrame, n: int = 14) -> pd.Series:
    up = df["high"].diff()
    dn = -df["low"].diff()
    plus = np.where((up > dn) & (up > 0), up, 0.0)
    minus = np.where((dn > up) & (dn > 0), dn, 0.0)
    a = true_range(df).ewm(alpha=1 / n, adjust=False, min_periods=n).mean()
    pdi = 100 * pd.Series(plus, index=df.index).ewm(alpha=1 / n, adjust=False, min_periods=n).mean() / a
    mdi = 100 * pd.Series(minus, index=df.index).ewm(alpha=1 / n, adjust=False, min_periods=n).mean() / a
    dx = 100 * (pdi - mdi).abs() / (pdi + mdi).replace(0, np.nan)
    return dx.ewm(alpha=1 / n, adjust=False, min_periods=n).mean()


def bollinger(close: pd.Series, n: int = 20, k: float = 2.0):
    mid = close.rolling(n).mean()
    sd = close.rolling(n).std(ddof=0)
    return mid, mid + k * sd, mid - k * sd


def htf_trend(df: pd.DataFrame, rule: str = "15min", fast: int = 9, slow: int = 21) -> pd.Series:
    """+1 / -1 / 0 higher-timeframe trend, aligned to the entry index WITHOUT look-ahead.

    Resampled bars are labelled by their open time; the value is shifted by one HTF bar so a
    entry-timeframe bar only ever sees HTF bars that were fully closed before it opened.
    """
    c = df["close"].resample(rule, label="left", closed="left").last().dropna()
    f, s = ema(c, fast), ema(c, slow)
    tr = pd.Series(np.where(f > s, 1, np.where(f < s, -1, 0)), index=c.index).where(f.notna() & s.notna())
    tr = tr.shift(1)
    return tr.reindex(df.index, method="ffill").fillna(0).astype(int)


def build_features(df: pd.DataFrame, p) -> pd.DataFrame:
    """Add all indicator columns used by the strategies. `p` is a StrategyConfig."""
    o = df.copy()
    o["ema_f"], o["ema_s"] = ema(o["close"], p.ema_fast), ema(o["close"], p.ema_slow)
    o["rsi"] = rsi(o["close"], p.rsi_period)
    o["atr"] = atr(o, p.atr_period)
    o["adx"] = adx(o, p.adx_period)
    o["bb_mid"], o["bb_up"], o["bb_lo"] = bollinger(o["close"], p.bb_period, p.bb_std)
    o["hh"] = o["high"].rolling(p.breakout_lookback).max().shift(1)   # prior N bars only
    o["ll"] = o["low"].rolling(p.breakout_lookback).min().shift(1)
    o["atr_med"] = o["atr"].rolling(200, min_periods=50).median()
    o["htf"] = htf_trend(o, "15min", p.ema_fast, p.ema_slow)
    return o
