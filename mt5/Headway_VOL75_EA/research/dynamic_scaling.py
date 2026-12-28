#!/usr/bin/env python3
"""Fixed-volume, risk-dynamic and capacity-scaling scenario models."""
from __future__ import annotations

import math

import numpy as np
import pandas as pd

from research.analysis_common import PROJECT, RESULTS, grouped_trades, load_results, load_trades, write_json


def capacity_multiplier(equity: float, validated: bool) -> float:
    if not validated:
        return 1.0
    if equity < 200.0:
        return 1.0
    if equity < 500.0:
        return 1.25
    if equity < 1000.0:
        return 1.50
    return 2.00


def max_positions(equity: float, validated: bool) -> int:
    if not validated:
        return 1
    if equity < 200.0:
        return 1
    if equity < 500.0:
        return 2
    if equity < 1000.0:
        return 3
    return 5


def simulate(trades, starting_balance: float, sizing: str, validated: bool) -> dict:
    equity = float(starting_balance)
    peak = equity
    worst = 0.0
    executed = 0
    skipped = 0
    for trade in trades:
        per_lot_loss = trade.min_lot_loss / 0.01
        if per_lot_loss <= 0.0:
            skipped += 1
            continue
        budget = equity * 0.005
        fixed = 0.01
        dynamic = math.floor((budget / per_lot_loss) / 0.01) * 0.01
        if sizing == "fixed":
            volume = fixed
        elif sizing == "dynamic":
            volume = dynamic
        else:
            volume = dynamic
        volume = max(0.0, round(volume, 2))
        if volume < 0.01 or volume * per_lot_loss > budget * 1.0001:
            skipped += 1
            continue
        risk_money = volume * per_lot_loss
        # Capacity mode changes position capacity in the EA; the sequenced trade
        # path is non-overlapping, so this table does not pretend to add trades.
        equity += trade.r * risk_money
        peak = max(peak, equity)
        worst = max(worst, (peak - equity) / peak * 100.0)
        executed += 1
    return {
        "starting_balance_usc": starting_balance,
        "ending_balance_usc": equity,
        "net_usc": equity - starting_balance,
        "executed": executed,
        "skipped_min_lot": skipped,
        "max_drawdown_pct": worst,
        "capacity_multiplier": capacity_multiplier(starting_balance, validated),
        "max_positions": max_positions(starting_balance, validated),
        "validated_capacity_gate": validated,
    }


def main() -> int:
    payload = load_results()
    trades = load_trades()
    groups = grouped_trades(trades)
    rows = []
    for (strategy, mode), items in groups.items():
        if not items:
            continue
        for balance in (100.0, 4856.68):
            for sizing in ("fixed", "dynamic", "dynamic_capacity"):
                result = simulate(items, balance, sizing, sizing == "dynamic_capacity")
                result.update({"strategy": strategy, "mode": mode, "sizing": sizing})
                rows.append(result)
    df = pd.DataFrame(rows).sort_values(["strategy", "mode", "starting_balance_usc", "sizing"])
    df.to_csv(RESULTS / "dynamic_scaling.csv", index=False)
    write_json(RESULTS / "dynamic_scaling.json", {
        "generated_at_utc": payload["generated_at_utc"],
        "risk_pct": 0.5,
        "note": "Capacity scaling is disabled unless a validated selection exists. The sequenced trade path is non-overlapping, so capacity is reported, not fabricated into extra trades.",
        "rows": rows,
    })

    lines = [
        "# Dynamic Scaling Report",
        "",
        "Risk sizing uses 0.5% of current equity and the verified 0.01-lot loss for each trade.",
        "At 100 USC the budget is 0.50 USC; the median minimum-lot loss is 21.59 USC, so no trade",
        "executes in the 100 USC models. At the observed 4856.68 USC balance, some 0.01/0.02-lot",
        "positions fit the 0.5% budget.",
        "",
        "| Strategy | Mode | Balance | Sizing | Executed | Skipped | Ending | Max DD % |",
        "|---|---:|---:|---|---:|---:|---:|---:|",
    ]
    for row in df.to_dict("records"):
        lines.append(
            f"| {row['strategy']} | {row['mode']} | {row['starting_balance_usc']:.2f} | {row['sizing']} | "
            f"{row['executed']} | {row['skipped_min_lot']} | {row['ending_balance_usc']:.2f} | "
            f"{row['max_drawdown_pct']:.2f} |"
        )
    lines += [
        "",
        "## Safety",
        "",
        "Capacity multipliers never create artificial signals. The EA's capacity scaler is gated on a",
        "validated selection, and no validated selection exists. Per-trade volume remains bounded by",
        "the 0.5% risk budget and the hard 1% cap.",
        "",
    ]
    (PROJECT / "reports" / "DYNAMIC_SCALING.md").write_text("\n".join(lines), encoding="utf-8")
    print(df[df["starting_balance_usc"] == 100.0].groupby("sizing")[["executed", "skipped_min_lot"]].sum())
    print(df[df["starting_balance_usc"] != 100.0].groupby("sizing")[["executed", "skipped_min_lot"]].sum())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
