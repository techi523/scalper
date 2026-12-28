#!/usr/bin/env python3
"""Select a validated strategy or fail closed with NO_VALID_STRATEGY."""
from __future__ import annotations

import datetime as dt
import json
import os
import shutil
from pathlib import Path

import pandas as pd

from research.analysis_common import PROJECT, RESULTS, load_json, load_results, write_json

DEFAULT_TERMINAL_FILES = Path(
    r"C:\Users\Admin\AppData\Roaming\MetaQuotes\Terminal\0A509A325471F5C180C55A7585ABD80D\MQL5\Files"
)
TERMINAL_FILES = Path(os.environ.get("VOL75_TERMINAL_FILES", str(DEFAULT_TERMINAL_FILES)))


def main() -> int:
    payload = load_results()
    validation = pd.read_csv(RESULTS / "validation_results.csv")
    accepted = validation[validation["accepted"] == True].copy()  # noqa: E712
    feasible_100 = bool(any(run["min_lot_100"]["any_trade_feasible"] for run in payload["evaluations"]))
    if len(accepted):
        accepted["score"] = accepted["dev_net_r"] / accepted["full_max_dd_pct"].clip(lower=1.0)
        best = accepted.sort_values(["score", "dev_net_r"], ascending=False).iloc[0]
        status = "VALIDATED"
        validated = True
        strategy = str(best["strategy"])
        mode = str(best["mode"])
        reason = "all validation gates passed"
        selected_metrics = best.to_dict()
    else:
        status = "NO_VALID_STRATEGY"
        validated = False
        strategy = None
        mode = "DISABLED"
        reason = "MIN_LOT_INFEASIBLE_ON_100_USC; NO_ACCEPTED_STRATEGY" if not feasible_100 else "NO_ACCEPTED_STRATEGY"
        selected_metrics = None

    selection = {
        "status": status,
        "validated": validated,
        "selected_strategy": strategy,
        "selected_mode": mode,
        "reason": reason,
        "generated_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "data_sha256": payload["data"]["sha256"],
        "source_data": payload["data"]["path"],
        "acceptance": payload["acceptance"],
        "feasibility": payload["feasibility"],
        "accepted_count": int(len(accepted)),
        "selected_metrics": selected_metrics,
    }
    write_json(RESULTS / "strategy_selection.json", selection)
    write_json(PROJECT / "Configuration" / "strategy_selection.json", selection)

    strategy_config = {
        "status": status,
        "enabled": False,
        "mode": mode,
        "selected_strategy": strategy,
        "magic": 75112601,
        "symbol": "VOL_75",
        "demo_only": True,
        "allow_live": False,
        "require_validated_selection": True,
        "warning": "Do not enable trading without a validated selection and explicit demo authorization.",
    }
    risk_config = {
        "starting_balance_usc": 100.0,
        "current_balance_usc": 4856.68,
        "risk_per_trade_pct": 0.5,
        "max_risk_per_trade_pct": 1.0,
        "max_daily_loss_pct": 2.0,
        "max_drawdown_pct": 10.0,
        "max_open_positions": 1,
        "max_research_positions": 5,
        "max_aggregate_risk_pct": 1.5,
        "max_margin_usage_pct": 20.0,
        "min_margin_level_pct": 300.0,
        "no_martingale": True,
        "no_grid": True,
        "no_averaging_down": True,
    }
    research_config = {
        "data": payload["data"],
        "costs": payload["costs"],
        "acceptance": payload["acceptance"],
        "seed": 75112601,
        "walk_forward": "three chronological folds after 70% development split",
        "random_controls": 20,
        "multiple_testing": "Benjamini-Hochberg q<=0.10",
    }
    write_json(PROJECT / "Configuration" / "strategy_config.json", strategy_config)
    write_json(PROJECT / "Configuration" / "risk_config.json", risk_config)
    write_json(PROJECT / "Configuration" / "research_config.json", research_config)

    if TERMINAL_FILES.exists():
        shutil.copy2(PROJECT / "Configuration" / "strategy_selection.json", TERMINAL_FILES / "strategy_selection.json")
        copied = str(TERMINAL_FILES / "strategy_selection.json")
        if validated and selection.get("source_data"):
            source_data = Path(str(selection["source_data"]))
            if source_data.exists():
                shutil.copy2(source_data, TERMINAL_FILES / source_data.name)
    else:
        copied = f"not copied: terminal Files path unavailable ({TERMINAL_FILES})"

    lines = [
        "# Strategy Selection",
        "",
        f"**Status: {status}**",
        "",
        f"Reason: {reason}",
        "",
        f"- Accepted runs: {len(accepted)}",
        f"- Selected strategy: {strategy}",
        f"- Selected mode: {mode}",
        f"- 100 USC feasibility: {feasible_100}",
        f"- Terminal selection copy: `{copied}`",
        "",
        "The EA remains disabled. `InpEnableTrading=false`, `InpAllowDemoOnly=true` and",
        "`InpAllowLiveTrading=false` are unchanged. A JSON selection with `validated=false`",
        "cannot be used to enable trading.",
        "",
    ]
    (PROJECT / "reports" / "SELECTION_REPORT.md").write_text("\n".join(lines), encoding="utf-8")
    print(json.dumps({"status": status, "accepted": int(len(accepted)), "reason": reason, "copied": copied}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
