#!/usr/bin/env python3
"""Matched random-entry controls with multiple independent seeds."""
from __future__ import annotations

import zlib

import numpy as np
import pandas as pd

from research.analysis_common import PROJECT, RESULTS, load_features, load_results, write_json
from research.engine import ResearchConfig, metrics, random_directions, simulate_trades, split_periods
from research.strategies import MODES, STRATEGIES, direction_series


def main() -> int:
    payload = load_results()
    config = ResearchConfig()
    features = load_features().iloc[250:].dropna(
        subset=["atr", "ema200", "prior_high", "sma20"]
    ).copy()
    actual = {
        (run["strategy"], run["mode"]): run for run in payload["evaluations"]
    }
    rows = []
    for strategy in STRATEGIES:
        for mode in MODES:
            reference = direction_series(features, strategy, mode)
            actual_dev = actual[(strategy, mode)]["development"]["net_r"]
            for i in range(20):
                seed = config.seed + i * 1009 + (zlib.crc32(strategy.encode("utf-8")) % 1000)
                dirs = random_directions(features, reference, seed, config.hold_bars)
                trades = simulate_trades(features, dirs, strategy + "_random", mode, config)
                dev, hold, _ = split_periods(features, trades, config.dev_fraction)
                full_m = metrics(trades, config)
                dev_m = metrics(dev, config)
                hold_m = metrics(hold, config)
                rows.append({
                    "strategy": strategy,
                    "mode": mode,
                    "seed": seed,
                    "signals": int((dirs != 0).sum()),
                    "full_trades": full_m["trades"],
                    "full_net_r": full_m["net_r"],
                    "full_pf": full_m["profit_factor"],
                    "dev_trades": dev_m["trades"],
                    "dev_net_r": dev_m["net_r"],
                    "dev_pf": dev_m["profit_factor"],
                    "hold_trades": hold_m["trades"],
                    "hold_net_r": hold_m["net_r"],
                    "hold_pf": hold_m["profit_factor"],
                    "actual_dev_net_r": actual_dev,
                })
    frame = pd.DataFrame(rows)
    frame.to_csv(RESULTS / "random_baseline.csv", index=False)
    summary = []
    for (strategy, mode), group in frame.groupby(["strategy", "mode"]):
        dev = group["dev_net_r"].to_numpy()
        full = group["full_net_r"].to_numpy()
        actual_dev = float(group["actual_dev_net_r"].iloc[0])
        p_value = (float(np.count_nonzero(dev >= actual_dev)) + 1.0) / (len(dev) + 1.0)
        summary.append({
            "strategy": strategy,
            "mode": mode,
            "seeds": len(group),
            "actual_dev_net_r": actual_dev,
            "random_dev_mean": float(dev.mean()),
            "random_dev_std": float(dev.std(ddof=1)),
            "random_dev_p05": float(np.percentile(dev, 5)),
            "random_dev_p50": float(np.percentile(dev, 50)),
            "random_dev_p95": float(np.percentile(dev, 95)),
            "random_full_mean": float(full.mean()),
            "p_value_dev": p_value,
            "actual_beats_random": p_value < 0.05,
        })
    summary_df = pd.DataFrame(summary).sort_values(["strategy", "mode"])
    summary_df.to_csv(RESULTS / "random_baseline_summary.csv", index=False)
    write_json(RESULTS / "random_baseline.json", {
        "seeds_per_run": 20,
        "method": "Matched signal count, direction mix, holding duration and costs; 20 independent seeds.",
        "summary": summary,
    })

    lines = [
        "# Random-Entry Benchmark",
        "",
        "Each technical signal set is compared with 20 random-entry sets matched on signal count,",
        "direction mix, holding duration, costs and execution rules. Distributions are reported,",
        "not only the best random draw.",
        "",
        "| Strategy | Mode | Actual dev net R | Random mean | Random p05 | Random p95 | p-value |",
        "|---|---:|---:|---:|---:|---:|---:|",
    ]
    for row in summary:
        lines.append(
            f"| {row['strategy']} | {row['mode']} | {row['actual_dev_net_r']:.2f} | "
            f"{row['random_dev_mean']:.2f} | {row['random_dev_p05']:.2f} | "
            f"{row['random_dev_p95']:.2f} | {row['p_value_dev']:.3f} |"
        )
    lines += [
        "",
        "A p-value is the fraction of random controls whose development net R is at least as good",
        "as the actual signal. It is not adjusted for multiple testing here; the validation report",
        "applies Benjamini-Hochberg correction.",
        "",
    ]
    (PROJECT / "reports" / "RANDOM_BASELINE.md").write_text("\n".join(lines), encoding="utf-8")
    print(summary_df.to_string(index=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
