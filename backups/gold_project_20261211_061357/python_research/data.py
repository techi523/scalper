"""Data utilities. Synthetic data is for PIPELINE VALIDATION ONLY, never evidence of profitability."""
from __future__ import annotations
import numpy as np
import pandas as pd


def make_synthetic(n: int = 12000, kind: str = "random_walk", seed: int = 1,
                   start_price: float = 2000.0, point: float = 0.01) -> pd.DataFrame:
    """M5 OHLC (bid) + spread (points). kind: 'random_walk' (no edge) | 'trending' (momentum, positive control)."""
    rng = np.random.default_rng(seed)
    idx = pd.date_range("2024-01-01", periods=n, freq="5min")
    idx = idx[idx.dayofweek < 5]
    n = len(idx)
    # volatility regimes (Markov switching)
    vol_state = np.zeros(n, dtype=int)
    for i in range(1, n):
        vol_state[i] = vol_state[i - 1] if rng.random() > 0.01 else rng.integers(0, 3)
    sigma = np.array([0.00030, 0.00050, 0.00100])[vol_state]
    eps = rng.normal(0, 1, n) * sigma
    r = eps.copy()
    if kind == "trending":
        phi = 0.25
        for i in range(1, n):
            r[i] = phi * r[i - 1] + eps[i]
    close = start_price * np.exp(np.cumsum(r))
    open_ = np.concatenate([[start_price], close[:-1]])
    rng_hi = np.abs(rng.normal(0, 1, n)) * sigma * close * 0.6
    rng_lo = np.abs(rng.normal(0, 1, n)) * sigma * close * 0.6
    high = np.maximum(open_, close) + rng_hi
    low = np.minimum(open_, close) - rng_lo
    hours = idx.hour
    base = np.where((hours >= 7) & (hours < 20), 25, 45)
    spread = np.maximum(10, base + rng.normal(0, 6, n)).round()
    return pd.DataFrame({"open": open_, "high": high, "low": low, "close": close, "spread": spread}, index=idx)


def load_csv(path: str) -> pd.DataFrame:
    """CSV exported from MT5: columns time,open,high,low,close,spread (spread in points)."""
    df = pd.read_csv(path, parse_dates=["time"], index_col="time").sort_index()
    need = {"open", "high", "low", "close", "spread"}
    if not need.issubset(df.columns):
        raise ValueError(f"CSV missing columns: {need - set(df.columns)}")
    if df.index.has_duplicates:
        raise ValueError("Duplicate timestamps in data")
    return df[list(need)].astype(float)
