"""Controlled random search + walk-forward. Scores favour stable plateaus over single peaks."""
from __future__ import annotations
from dataclasses import replace
import numpy as np
import pandas as pd
from backtester import BTConfig, run_backtest
from performance import metrics

SPACE = {
    "ema_fast": [5, 8, 9, 12],
    "ema_slow": [18, 21, 30, 50],
    "rsi_period": [7, 9, 14],
    "adx_trend_min": [20.0, 25.0, 30.0],
    "atr_stop_mult": [1.0, 1.5, 2.0, 2.5],
    "reward_risk": [1.0, 1.5, 2.0],
    "max_hold_bars": [12, 24, 48],
}
MIN_TRADES = 30


def _with(sp, params: dict):
    p = replace(sp, **params)
    return p if p.ema_fast < p.ema_slow else None


def evaluate(df, specs, sp, rc, bt, params) -> tuple[float, int]:
    p = _with(sp, params)
    if p is None:
        return -9.0, 0
    res = run_backtest(df, specs, p, rc, bt)
    m = metrics(res.trades, bt.start_equity)
    n = m.get("n_trades", 0)
    if n < MIN_TRADES:
        return -9.0, n
    return m["expectancy_r"], n


def neighbours(params: dict) -> list[dict]:
    out = []
    for k, vals in SPACE.items():
        i = vals.index(params[k])
        for d in (-1, 1):
            if 0 <= i + d < len(vals):
                out.append({**params, k: vals[i + d]})
    return out


def stability_score(df, specs, sp, rc, bt, params, max_nb: int = 4, rng=None) -> tuple[float, float]:
    """mean(expectancy of params + sampled neighbours) - std penalty. Returns (score, base_exp)."""
    base, _ = evaluate(df, specs, sp, rc, bt, params)
    nb = neighbours(params)
    if rng is not None and len(nb) > max_nb:
        nb = [nb[k] for k in rng.choice(len(nb), max_nb, replace=False)]
    vals = [base] + [evaluate(df, specs, sp, rc, bt, q)[0] for q in nb[:max_nb]]
    vals = np.array([v for v in vals])
    return float(vals.mean() - vals.std()), base


def random_search(df, specs, sp, rc, bt, n_iter: int = 12, seed: int = 0) -> list[dict]:
    rng = np.random.default_rng(seed)
    results = []
    for _ in range(n_iter):
        params = {k: v[rng.integers(len(v))] for k, v in SPACE.items()}
        if _with(sp, params) is None:
            continue
        score, base = stability_score(df, specs, sp, rc, bt, params, rng=rng)
        results.append(dict(params=params, score=score, train_exp_r=base))
    return sorted(results, key=lambda d: d["score"], reverse=True)


def walk_forward(df, specs, sp, rc, bt, n_folds: int = 3, train_frac: float = 0.7, n_iter: int = 10, seed: int = 0):
    """Anchored-size windows: optimise on train slice, test the winner on the following unseen slice."""
    n = len(df)
    seg = n // n_folds
    folds, oos_trades = [], []
    for f in range(n_folds):
        a, b = f * seg, (f + 1) * seg if f < n_folds - 1 else n
        cut = a + int((b - a) * train_frac)
        train, test = df.iloc[a:cut], df.iloc[cut - bt.warmup:b]   # overlap = indicator warm-up only
        ranked = random_search(train, specs, sp, rc, bt, n_iter, seed + f)
        if not ranked or ranked[0]["score"] <= -9:
            folds.append(dict(fold=f, params=None, note="no robust parameters found", oos_exp_r=np.nan, oos_n=0))
            continue
        best = ranked[0]["params"]
        res = run_backtest(test, specs, _with(sp, best), rc, bt)
        m = metrics(res.trades, bt.start_equity)
        res.trades["fold"] = f
        oos_trades.append(res.trades)
        folds.append(dict(fold=f, params=best, train_score=ranked[0]["score"],
                          oos_exp_r=m.get("expectancy_r", np.nan), oos_n=m.get("n_trades", 0),
                          oos_pf=m.get("profit_factor", np.nan)))
    oos = pd.concat(oos_trades, ignore_index=True) if oos_trades else pd.DataFrame()
    return folds, oos
