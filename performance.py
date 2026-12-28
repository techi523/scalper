"""Metrics, Monte Carlo, acceptance criteria (written BEFORE optimization)."""
from __future__ import annotations
import numpy as np
import pandas as pd

# ---- Predefined acceptance criteria (do not tune these after seeing results) -------------
ACCEPTANCE = dict(
    min_oos_trades=100,
    min_expectancy_r=0.05,       # net of all costs, per trade, in R
    min_profit_factor=1.2,
    max_drawdown_pct=20.0,
    mc_dd95_pct=30.0,            # 95th percentile Monte Carlo max drawdown
    min_profitable_folds_frac=0.6,
)


def _streaks(win: np.ndarray):
    bw = bl = cw = cl = 0
    for w in win:
        cw, cl = (cw + 1, 0) if w else (0, cl + 1)
        bw, bl = max(bw, cw), max(bl, cl)
    return bw, bl


def max_drawdown_pct(equity: np.ndarray) -> float:
    if len(equity) == 0:
        return 0.0
    peak = np.maximum.accumulate(equity)
    return float(((peak - equity) / peak).max() * 100)


def metrics(trades: pd.DataFrame, start_equity: float) -> dict:
    if trades is None or len(trades) == 0:
        return dict(n_trades=0, net_profit=0.0, note="no trades")
    pnl, r = trades["pnl"].to_numpy(), trades["r"].to_numpy()
    wins, losses = pnl[pnl > 0], pnl[pnl <= 0]
    eq = np.concatenate([[start_equity], trades["equity"].to_numpy()])
    gp, gl = wins.sum(), -losses.sum()
    dd = max_drawdown_pct(eq)
    daily = trades.set_index("exit_time")["pnl"].resample("1D").sum()
    daily = daily[daily.index.dayofweek < 5]
    sharpe = float(daily.mean() / daily.std(ddof=1) * np.sqrt(252)) if len(daily) > 2 and daily.std() > 0 else float("nan")
    bw, bl = _streaks(pnl > 0)
    return dict(
        n_trades=len(pnl), net_profit=float(pnl.sum()), win_rate=float((pnl > 0).mean()),
        profit_factor=float(gp / gl) if gl > 0 else float("inf"),
        expectancy_money=float(pnl.mean()), expectancy_r=float(np.nanmean(r)),
        avg_win=float(wins.mean()) if len(wins) else 0.0, avg_loss=float(losses.mean()) if len(losses) else 0.0,
        payoff_ratio=float(wins.mean() / -losses.mean()) if len(wins) and len(losses) and losses.mean() < 0 else float("nan"),
        max_drawdown_pct=dd, recovery_factor=float(pnl.sum() / (start_equity * dd / 100)) if dd > 0 else float("nan"),
        sharpe_daily_annualized=sharpe, max_consec_wins=bw, max_consec_losses=bl,
    )


def breakdown(trades: pd.DataFrame, col: str) -> pd.DataFrame:
    if trades is None or len(trades) == 0:
        return pd.DataFrame()
    g = trades.groupby(col)
    return pd.DataFrame({"n": g.size(), "win_rate": g["pnl"].apply(lambda s: (s > 0).mean()),
                         "exp_R": g["r"].mean(), "net_pnl": g["pnl"].sum()})


def monte_carlo(r_mult: np.ndarray, risk_frac: float = 0.005, n_sims: int = 2000, seed: int = 7) -> dict:
    """Bootstrap trade order/outcomes (in R) at fixed fractional risk."""
    r_mult = r_mult[~np.isnan(r_mult)]
    if len(r_mult) < 20:
        return dict(note="too few trades for Monte Carlo")
    rng = np.random.default_rng(seed)
    dds, finals = [], []
    for _ in range(n_sims):
        s = rng.choice(r_mult, size=len(r_mult), replace=True)
        eq = np.concatenate([[1.0], np.cumprod(1 + risk_frac * s)])
        dds.append(max_drawdown_pct(eq))
        finals.append(eq[-1] - 1)
    return dict(dd_median=float(np.median(dds)), dd_p95=float(np.percentile(dds, 95)),
                prob_profit=float(np.mean(np.array(finals) > 0)),
                final_return_p5=float(np.percentile(finals, 5) * 100),
                final_return_median=float(np.median(finals) * 100))


def check_acceptance(oos_metrics: dict, mc: dict, folds_profitable_frac: float) -> dict:
    a = ACCEPTANCE
    checks = {
        "oos_trades": oos_metrics.get("n_trades", 0) >= a["min_oos_trades"],
        "expectancy_r": oos_metrics.get("expectancy_r", -9) >= a["min_expectancy_r"],
        "profit_factor": oos_metrics.get("profit_factor", 0) >= a["min_profit_factor"],
        "max_drawdown": oos_metrics.get("max_drawdown_pct", 999) <= a["max_drawdown_pct"],
        "mc_dd95": mc.get("dd_p95", 999) <= a["mc_dd95_pct"],
        "fold_consistency": folds_profitable_frac >= a["min_profitable_folds_frac"],
    }
    return dict(checks=checks, passed=all(checks.values()))
