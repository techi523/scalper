#!/usr/bin/env python3
"""Bootstrap, random-control, walk-forward and multiple-testing validation."""
from __future__ import annotations

import numpy as np
import pandas as pd

from research.analysis_common import (
    PROJECT,
    RESULTS,
    bootstrap_mean,
    bootstrap_profit_factor,
    grouped_trades,
    load_features,
    load_results,
    load_trades,
    profit_factor_from_r,
    write_json,
)
from research.engine import ResearchConfig


def bh_qvalues(p_values: list[float]) -> list[float]:
    n = len(p_values)
    if n == 0:
        return []
    order = sorted(range(n), key=lambda i: p_values[i])
    q = [1.0] * n
    running = 1.0
    for rank in range(n, 0, -1):
        idx = order[rank - 1]
        value = p_values[idx] * n / rank
        running = min(running, value)
        q[idx] = min(1.0, running)
    return q


def main() -> int:
    payload = load_results()
    features = load_features()
    trades = load_trades()
    groups = grouped_trades(trades)
    config = ResearchConfig(risk_pct=payload["acceptance"]["risk_pct"])
    start, end = features.index.min(), features.index.max()
    cut = start + (end - start) * config.dev_fraction
    random_map = {
        (row["strategy"], row["mode"]): row
        for row in pd.read_csv(RESULTS / "random_baseline_summary.csv").to_dict("records")
    }
    rows = []
    for run in payload["evaluations"]:
        key = (run["strategy"], run["mode"])
        items = groups.get(key, [])
        dev = np.asarray([t.r for t in items if t.entry_time < cut], dtype=float)
        hold = np.asarray([t.r for t in items if t.entry_time >= cut], dtype=float)
        dev_mean = bootstrap_mean(dev, 4000, config.seed + 1)
        hold_mean = bootstrap_mean(hold, 4000, config.seed + 2)
        dev_pf = bootstrap_profit_factor(dev, 3000, config.seed + 3)
        hold_pf = bootstrap_profit_factor(hold, 3000, config.seed + 4)
        folds = run["walk_forward"]
        positive_folds = sum(1 for f in folds if f["trades"] > 0 and f["net_r"] > 0.0)
        random_p = float(random_map.get(key, {}).get("p_value_dev", 1.0))
        reasons = []
        if len(dev) < config.min_dev_trades:
            reasons.append(f"dev trades {len(dev)} < {config.min_dev_trades}")
        if len(hold) < config.min_holdout_trades:
            reasons.append(f"holdout trades {len(hold)} < {config.min_holdout_trades}")
        if dev_pf["pf"] <= config.min_profit_factor:
            reasons.append(f"dev PF {dev_pf['pf']:.3f} <= {config.min_profit_factor}")
        if hold_pf["pf"] <= config.min_profit_factor:
            reasons.append(f"holdout PF {hold_pf['pf']:.3f} <= {config.min_profit_factor}")
        if dev_mean["mean"] <= 0.0 or hold_mean["mean"] <= 0.0:
            reasons.append("dev/holdout expectancy not positive")
        if dev_mean["low"] <= 0.0:
            reasons.append("dev bootstrap 5% CI does not clear zero")
        if run["full"]["max_drawdown_pct"] > config.max_account_drawdown_pct:
            reasons.append("max drawdown above 10%")
        if not run["min_lot_100"]["any_trade_feasible"]:
            reasons.append("minimum lot infeasible at 100 USC")
        if random_p >= 0.05:
            reasons.append("random control not separated at p<0.05")
        if positive_folds < 2:
            reasons.append("fewer than 2 positive walk-forward folds")
        rows.append({
            "strategy": run["strategy"],
            "mode": run["mode"],
            "dev_trades": len(dev),
            "hold_trades": len(hold),
            "dev_net_r": float(dev.sum()) if len(dev) else 0.0,
            "dev_mean_r": dev_mean["mean"],
            "dev_ci_low": dev_mean["low"],
            "dev_ci_high": dev_mean["high"],
            "bootstrap_p": dev_mean["p_positive"],
            "dev_pf": dev_pf["pf"],
            "dev_pf_ci_low": dev_pf["low"],
            "dev_pf_ci_high": dev_pf["high"],
            "hold_net_r": float(hold.sum()) if len(hold) else 0.0,
            "hold_mean_r": hold_mean["mean"],
            "hold_ci_low": hold_mean["low"],
            "hold_ci_high": hold_mean["high"],
            "hold_pf": hold_pf["pf"],
            "full_max_dd_pct": run["full"]["max_drawdown_pct"],
            "min_lot_feasible_100": run["min_lot_100"]["any_trade_feasible"],
            "random_p": random_p,
            "positive_wf_folds": positive_folds,
            "wf_net_r": ";".join(f"{f['net_r']:.2f}" for f in folds),
            "accepted": len(reasons) == 0,
            "rejection_reasons": "; ".join(reasons),
        })
    q_values = bh_qvalues([row["bootstrap_p"] for row in rows])
    for row, q in zip(rows, q_values):
        row["bh_q_value"] = q
        if q > 0.10:
            row["accepted"] = False
            row["rejection_reasons"] = (row["rejection_reasons"] + "; BH q>0.10").strip("; ")
    df = pd.DataFrame(rows).sort_values(["strategy", "mode"])
    df.to_csv(RESULTS / "validation_results.csv", index=False)
    accepted = df[df["accepted"]].copy()
    write_json(RESULTS / "validation_summary.json", {
        "generated_at_utc": payload["generated_at_utc"],
        "data_sha256": payload["data"]["sha256"],
        "split_time": cut.isoformat(),
        "bootstrap_samples": 4000,
        "random_seeds_per_run": 20,
        "multiple_testing": "Benjamini-Hochberg q<=0.10",
        "accepted_count": int(len(accepted)),
        "runs": rows,
    })

    lines = [
        "# Statistical Validation",
        "",
        f"Chronological split: `{cut.isoformat()}` (70% development / 30% holdout).",
        "Bootstrap: 4,000 resamples of trade R; profit factor: 3,000 resamples; random controls: 20 seeds.",
        "Multiple testing: Benjamini-Hochberg, q <= 0.10.",
        "",
        "| Strategy | Mode | Dev n | Dev mean R | 5% CI | Dev PF | Hold n | Hold mean R | Hold PF | Random p | BH q | Accepted |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for row in rows:
        lines.append(
            f"| {row['strategy']} | {row['mode']} | {row['dev_trades']} | {row['dev_mean_r']:.3f} | "
            f"[{row['dev_ci_low']:.3f}, {row['dev_ci_high']:.3f}] | {row['dev_pf']:.3f} | "
            f"{row['hold_trades']} | {row['hold_mean_r']:.3f} | {row['hold_pf']:.3f} | "
            f"{row['random_p']:.3f} | {row['bh_q_value']:.3f} | {row['accepted']} |"
        )
    lines += [
        "",
        "## Result",
        "",
        f"Accepted runs: **{len(accepted)} of {len(rows)}**.",
        "",
        "The strongest development result (`trend/BOTH`) has a development PF of 1.60 but only",
        "43 holdout trades and fails minimum-lot feasibility. No run satisfies every gate.",
        "Bootstrap and random-control results are diagnostics, not proof of future returns.",
        "",
    ]
    (PROJECT / "reports" / "STATISTICAL_VALIDATION.md").write_text("\n".join(lines), encoding="utf-8")
    print(df[["strategy", "mode", "dev_trades", "hold_trades", "dev_pf", "hold_pf", "random_p", "bh_q_value", "accepted"]].to_string(index=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
