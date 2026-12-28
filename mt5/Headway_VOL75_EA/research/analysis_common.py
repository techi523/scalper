"""Shared loaders and metrics for VOL_75 research artifacts."""
from __future__ import annotations

import datetime as dt
import json
import math
from pathlib import Path

import numpy as np
import pandas as pd

PROJECT = Path(__file__).resolve().parents[1]
RESULTS = PROJECT / "Results"
DATA = PROJECT / "data"


def load_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def load_results() -> dict:
    return load_json(RESULTS / "backtest_results.json")


def load_trades() -> pd.DataFrame:
    df = pd.read_csv(RESULTS / "backtest_trades.csv")
    for col in ("signal_time", "entry_time", "exit_time"):
        df[col] = pd.to_datetime(df[col])
    return df


def load_features() -> pd.DataFrame:
    path = DATA / "processed" / "VOL_75_M5_features.csv"
    df = pd.read_csv(path)
    if "time" in df.columns:
        df["time"] = pd.to_datetime(df["time"])
        df = df.set_index("time")
    return df


def trade_objects(df: pd.DataFrame) -> list:
    from research.engine import Trade

    out = []
    for row in df.itertuples(index=False):
        out.append(Trade(
            strategy=str(row.strategy),
            mode=str(row.mode),
            direction=int(row.direction),
            signal_time=pd.Timestamp(row.signal_time),
            entry_time=pd.Timestamp(row.entry_time),
            exit_time=pd.Timestamp(row.exit_time),
            entry=float(row.entry),
            exit=float(row.exit),
            sl=float(row.sl),
            tp=float(row.tp),
            stop_distance=float(row.stop_distance),
            r=float(row.r),
            pnl_price=float(row.pnl_price),
            exit_reason=str(row.exit_reason),
            bars_held=int(row.bars_held),
            min_lot_loss=float(row.min_lot_loss),
        ))
    return out


def grouped_trades(df: pd.DataFrame) -> dict[tuple[str, str], list]:
    out: dict[tuple[str, str], list] = {}
    for (strategy, mode), group in df.groupby(["strategy", "mode"], sort=True):
        out[(str(strategy), str(mode))] = trade_objects(group)
    return out


def bootstrap_mean(values: np.ndarray, samples: int = 4000, seed: int = 75112601) -> dict:
    if len(values) == 0:
        return {"mean": 0.0, "low": 0.0, "high": 0.0, "p_positive": 1.0}
    rng = np.random.default_rng(seed)
    idx = rng.integers(0, len(values), size=(samples, len(values)))
    means = values[idx].mean(axis=1)
    return {
        "mean": float(values.mean()),
        "low": float(np.percentile(means, 5)),
        "high": float(np.percentile(means, 95)),
        "p_positive": float((np.count_nonzero(means <= 0.0) + 1) / (samples + 1)),
    }


def bootstrap_profit_factor(values: np.ndarray, samples: int = 3000, seed: int = 75112602) -> dict:
    if len(values) == 0:
        return {"pf": 0.0, "low": 0.0, "high": 0.0}
    rng = np.random.default_rng(seed)
    idx = rng.integers(0, len(values), size=(samples, len(values)))
    draws = values[idx]
    wins = np.clip(draws, 0.0, None).sum(axis=1)
    losses = np.clip(-draws, 0.0, None).sum(axis=1)
    pf = np.divide(wins, losses, out=np.full_like(wins, 999.0), where=losses > 0.0)
    return {
        "pf": float(wins.sum() / losses.sum()) if losses.sum() > 0 else 999.0,
        "low": float(np.percentile(pf, 5)),
        "high": float(np.percentile(pf, 95)),
    }


def profit_factor_from_r(values: np.ndarray) -> float:
    if len(values) == 0:
        return 0.0
    wins = float(values[values > 0].sum())
    losses = float(-values[values <= 0].sum())
    if losses <= 0.0:
        return 999.0 if wins > 0 else 0.0
    return wins / losses


def max_drawdown_pct_from_r(values: np.ndarray, risk_pct: float) -> float:
    equity = 1.0
    peak = 1.0
    worst = 0.0
    for value in values:
        equity *= 1.0 + float(value) * risk_pct / 100.0
        peak = max(peak, equity)
        worst = max(worst, (peak - equity) / peak * 100.0)
    return worst


def regime_label(row: pd.Series) -> str:
    adx = float(row.get("adx", 0.0))
    ema9 = float(row.get("ema9", 0.0))
    ema20 = float(row.get("ema20", 0.0))
    ema50 = float(row.get("ema50", 0.0))
    atr_pct = float(row.get("atr_percentile", 50.0))
    if atr_pct >= 95.0:
        return "VOLATILE"
    if adx >= 22.0 and ema9 > ema20 > ema50:
        return "TREND_UP"
    if adx >= 22.0 and ema9 < ema20 < ema50:
        return "TREND_DOWN"
    if adx < 18.0:
        return "RANGE"
    return "TRANSITION"


def vol_label(row: pd.Series) -> str:
    pct = float(row.get("atr_percentile", 50.0))
    if pct <= 25.0:
        return "LOW"
    if pct <= 75.0:
        return "NORMAL"
    if pct <= 90.0:
        return "HIGH"
    return "EXTREME"


def json_safe(value):
    if isinstance(value, dict):
        return {str(k): json_safe(v) for k, v in value.items()}
    if isinstance(value, list):
        return [json_safe(v) for v in value]
    if isinstance(value, tuple):
        return [json_safe(v) for v in value]
    if isinstance(value, np.integer):
        return int(value)
    if isinstance(value, np.bool_):
        return bool(value)
    if isinstance(value, np.floating):
        v = float(value)
        return v if math.isfinite(v) else 999.0
    if isinstance(value, np.ndarray):
        return [json_safe(v) for v in value.tolist()]
    if isinstance(value, pd.Series):
        return [json_safe(v) for v in value.tolist()]
    if isinstance(value, pd.DataFrame):
        return [json_safe(row) for row in value.to_dict(orient="records")]
    if isinstance(value, pd.Timestamp):
        return value.isoformat()
    if isinstance(value, pd.Timedelta):
        return value.isoformat()
    if isinstance(value, type(pd.NaT)) or value is pd.NaT:
        return None
    if isinstance(value, (dt.datetime, dt.date)):
        return value.isoformat()
    if isinstance(value, float):
        return value if math.isfinite(value) else 999.0
    return value


def write_json(path: Path, payload: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(json_safe(payload), indent=2, allow_nan=False), encoding="utf-8")
