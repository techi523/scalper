#!/usr/bin/env python3
"""Flatten the 21-run matrix into comparison and BUY/SELL reports."""
from __future__ import annotations

from pathlib import Path

import pandas as pd

from research.analysis_common import PROJECT, RESULTS, load_json, load_results, write_json

DISPLAY = PROJECT / "reports" / "STRATEGY_COMPARISON.md"


def main() -> int:
    payload = load_results()
    accepted = {
        (row["strategy"], row["mode"])
        for row in payload["selection"].get("accepted_runs", [])
    }
    rows = []
    for run in payload["evaluations"]:
        dev, hold, full = run["development"], run["holdout"], run["full"]
        rows.append({
            "strategy": run["strategy"],
            "mode": run["mode"],
            "signals": run["signals"],
            "dev_trades": dev["trades"],
            "dev_pf": dev["profit_factor"],
            "dev_net_r": dev["net_r"],
            "dev_expectancy_r": dev["expectancy_r"],
            "dev_win_rate": dev["win_rate"],
            "dev_max_dd_pct": dev["max_drawdown_pct"],
            "hold_trades": hold["trades"],
            "hold_pf": hold["profit_factor"],
            "hold_net_r": hold["net_r"],
            "hold_expectancy_r": hold["expectancy_r"],
            "hold_win_rate": hold["win_rate"],
            "full_trades": full["trades"],
            "full_pf": full["profit_factor"],
            "full_net_r": full["net_r"],
            "full_max_dd_pct": full["max_drawdown_pct"],
            "random_net_r": run["random_control"]["net_r"],
            "min_lot_median_loss_100": run["min_lot_100"]["median_min_lot_loss"],
            "min_lot_feasible_100": run["min_lot_100"]["any_trade_feasible"],
            "min_lot_feasible_current": run["min_lot_current"]["any_trade_feasible"],
            "accepted": (run["strategy"], run["mode"]) in accepted,
        })
    df = pd.DataFrame(rows).sort_values(["strategy", "mode"]).reset_index(drop=True)
    RESULTS.mkdir(parents=True, exist_ok=True)
    df.to_csv(RESULTS / "strategy_comparison.csv", index=False)

    buy_sell = []
    for strategy, group in df.groupby("strategy", sort=True):
        entry = {"strategy": strategy}
        for _, row in group.iterrows():
            mode = row["mode"].lower()
            for field in ("dev_trades", "dev_pf", "dev_net_r", "hold_trades", "hold_pf", "hold_net_r"):
                entry[f"{mode}_{field}"] = row[field]
        buy_sell.append(entry)
    pd.DataFrame(buy_sell).to_csv(RESULTS / "buy_vs_sell.csv", index=False)

    write_json(RESULTS / "strategy_comparison.json", {
        "generated_at_utc": payload["generated_at_utc"],
        "status": payload["selection"]["status"],
        "reason": payload["selection"]["reason"],
        "runs": rows,
    })

    lines = [
        "# Strategy Comparison Report",
        "",
        f"Status: **{payload['selection']['status']}**",
        "",
        f"Reason: {payload['selection']['reason']}",
        "",
        "| Strategy | Mode | Dev trades | Dev PF | Dev net R | Hold trades | Hold PF | Hold net R | Full DD % | Min-lot 100 |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for row in rows:
        lines.append(
            f"| {row['strategy']} | {row['mode']} | {row['dev_trades']} | {row['dev_pf']:.3f} | "
            f"{row['dev_net_r']:.2f} | {row['hold_trades']} | {row['hold_pf']:.3f} | "
            f"{row['hold_net_r']:.2f} | {row['full_max_dd_pct']:.2f} | {row['min_lot_feasible_100']} |"
        )
    lines += [
        "",
        "## Directional findings",
        "",
        "The `buy_vs_sell.csv` file contains the matched BUY-only, SELL-only and combined records.",
        "No direction is preferred without passing the full validation gates. Holdout trade counts",
        "below 50 are explicitly insufficient and are not treated as evidence of a directional edge.",
        "",
        "## Cost and feasibility",
        "",
        "All R-multiple results include 100 spread points plus 10 slippage points. The minimum-lot",
        "column is independent of signal quality: at 100 USC the 0.5% budget is 0.50 USC, while the",
        "median 0.01-lot stop+spread loss is about 21.59 USC.",
        "",
    ]
    DISPLAY.write_text("\n".join(lines), encoding="utf-8")
    print(f"rows={len(rows)} accepted={len(accepted)} status={payload['selection']['status']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
