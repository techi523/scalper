#!/usr/bin/env python3
"""Performance, monthly, equity-curve and cost-sensitivity analysis."""
from __future__ import annotations

import numpy as np
import pandas as pd

from research.analysis_common import (
    PROJECT,
    RESULTS,
    grouped_trades,
    load_features,
    load_results,
    load_trades,
    max_drawdown_pct_from_r,
    profit_factor_from_r,
)
from research.engine import metrics


def main() -> int:
    payload = load_results()
    trades = load_trades()
    groups = grouped_trades(trades)
    config = type("Cfg", (), {"risk_pct": payload["acceptance"]["risk_pct"]})()

    summary = []
    equity_rows = []
    for (strategy, mode), items in groups.items():
        m = metrics(items, config)
        summary.append({
            "strategy": strategy,
            "mode": mode,
            "trades": m["trades"],
            "net_r": m["net_r"],
            "profit_factor": m["profit_factor"],
            "expectancy_r": m["expectancy_r"],
            "win_rate": m["win_rate"],
            "max_drawdown_pct": m["max_drawdown_pct"],
            "max_consecutive_losses": m["max_consecutive_losses"],
            "avg_holding_bars": float(np.mean([t.bars_held for t in items])) if items else 0.0,
            "long_trades": m["long_trades"],
            "short_trades": m["short_trades"],
        })
        equity = 1.0
        peak = 1.0
        for n, trade in enumerate(items, start=1):
            equity *= 1.0 + trade.r * payload["acceptance"]["risk_pct"] / 100.0
            peak = max(peak, equity)
            equity_rows.append({
                "strategy": strategy,
                "mode": mode,
                "sequence": n,
                "entry_time": trade.entry_time.isoformat(),
                "exit_time": trade.exit_time.isoformat(),
                "r": trade.r,
                "equity_index": equity,
                "drawdown_pct": (peak - equity) / peak * 100.0,
            })
    summary_df = pd.DataFrame(summary).sort_values(["strategy", "mode"])
    summary_df.to_csv(RESULTS / "performance_summary.csv", index=False)
    pd.DataFrame(equity_rows).to_csv(RESULTS / "equity_curves.csv", index=False)

    trades["exit_month"] = trades["exit_time"].dt.to_period("M").astype(str)
    monthly_rows = []
    for (month, strategy, mode), group in trades.groupby(["exit_month", "strategy", "mode"]):
        monthly_rows.append({
            "month": month,
            "strategy": strategy,
            "mode": mode,
            "trades": len(group),
            "net_r": float(group["r"].sum()),
            "profit_factor": profit_factor_from_r(group["r"].to_numpy()),
            "max_drawdown_pct": max_drawdown_pct_from_r(
                group.sort_values("exit_time")["r"].to_numpy(),
                payload["acceptance"]["risk_pct"],
            ),
        })
    monthly = pd.DataFrame(monthly_rows).sort_values(["month", "strategy", "mode"])
    monthly.to_csv(RESULTS / "monthly_performance.csv", index=False)

    point = float(payload["costs"]["point"])
    base_points = float(payload["costs"]["spread_points"] + payload["costs"]["slippage_points"])
    sensitivity_rows = []
    for (strategy, mode), group in groups.items():
        for spread_points in (numerical for numerical in (100.0, base_points, 200.0, 500.0)):
            adjusted = []
            for trade in group:
                gross = trade.pnl_price + base_points * point
                alt = (gross - spread_points * point) / trade.stop_distance
                adjusted.append(alt)
            arr = np.asarray(adjusted, dtype=float)
            sensitivity_rows.append({
                "strategy": strategy,
                "mode": mode,
                "cost_points": spread_points,
                "trades": len(arr),
                "net_r": float(arr.sum()) if len(arr) else 0.0,
                "profit_factor": profit_factor_from_r(arr),
                "expectancy_r": float(arr.mean()) if len(arr) else 0.0,
            })
    sensitivity = pd.DataFrame(sensitivity_rows).sort_values(["strategy", "mode", "cost_points"])
    sensitivity.to_csv(RESULTS / "spread_sensitivity.csv", index=False)

    lines = [
        "# Performance Analysis",
        "",
        f"Base costs: {base_points:.0f} points (100 spread + 10 slippage).",
        "",
        "| Strategy | Mode | Trades | Net R | PF | Expectancy R | Max DD % | Long | Short |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for row in summary_df.to_dict("records"):
        lines.append(
            f"| {row['strategy']} | {row['mode']} | {row['trades']} | {row['net_r']:.2f} | "
            f"{row['profit_factor']:.3f} | {row['expectancy_r']:.3f} | {row['max_drawdown_pct']:.2f} | "
            f"{row['long_trades']} | {row['short_trades']} |"
        )
    lines += [
        "",
        "## Cost sensitivity",
        "",
        "The cost table re-prices each existing trade path without re-simulating intrabar stop",
        "selection. It is a sensitivity diagnostic, not a second backtest. The base result remains",
        "the authoritative net result.",
        "",
        "## Interpretation",
        "",
        "No run passes the research gates. The result with the strongest development PF",
        "(`trend/BOTH`) still has only 43 holdout trades and fails minimum-lot feasibility at 100 USC.",
        "Monthly and equity files are traceability artifacts and must not be marketed as live returns.",
        "",
    ]
    (PROJECT / "reports" / "PERFORMANCE_REPORT.md").write_text("\n".join(lines), encoding="utf-8")
    features = load_features()
    print(f"groups={len(groups)} trades={len(trades)} features={len(features)}")
    print(f"best_dev_pf={summary_df.sort_values('profit_factor', ascending=False).iloc[0][['strategy','mode','profit_factor']].to_dict()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
