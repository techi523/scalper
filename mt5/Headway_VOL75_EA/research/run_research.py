#!/usr/bin/env python3
"""Run the VOL_75 research suite on genuine Headway bars and emit evidence."""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import math
import sys
from pathlib import Path

import pandas as pd

PROJECT = Path(__file__).resolve().parents[1]
if str(PROJECT) not in sys.path:
    sys.path.insert(0, str(PROJECT))

from research.analysis_common import write_json  # noqa: E402
from research.engine import Costs, ResearchConfig, evaluate, trade_record  # noqa: E402
from research.market_data import build_features, load_bars  # noqa: E402
from research.strategies import MODES, STRATEGIES, direction_series  # noqa: E402


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def json_safe(value):
    if isinstance(value, dict):
        return {k: json_safe(v) for k, v in value.items()}
    if isinstance(value, list):
        return [json_safe(v) for v in value]
    if isinstance(value, float):
        if not math.isfinite(value):
            return 999.0
        return value
    return value


def passes_acceptance(run: dict, config: ResearchConfig) -> tuple[bool, list[str]]:
    reasons: list[str] = []
    dev, hold, full = run["development"], run["holdout"], run["full"]
    if dev["trades"] < config.min_dev_trades:
        reasons.append(f"development trades {dev['trades']} < {config.min_dev_trades}")
    if hold["trades"] < config.min_holdout_trades:
        reasons.append(f"holdout trades {hold['trades']} < {config.min_holdout_trades}")
    if dev["profit_factor"] <= config.min_profit_factor:
        reasons.append(f"development PF {dev['profit_factor']:.3f} <= {config.min_profit_factor}")
    if hold["profit_factor"] <= config.min_profit_factor:
        reasons.append(f"holdout PF {hold['profit_factor']:.3f} <= {config.min_profit_factor}")
    if dev["net_r"] <= 0 or dev["expectancy_r"] <= 0:
        reasons.append("development net/expectancy not positive")
    if hold["net_r"] <= 0 or hold["expectancy_r"] <= 0:
        reasons.append("holdout net/expectancy not positive")
    if full["max_drawdown_pct"] > config.max_account_drawdown_pct:
        reasons.append(f"max drawdown {full['max_drawdown_pct']:.2f}% > {config.max_account_drawdown_pct}%")
    if not run["min_lot_100"]["any_trade_feasible"]:
        reasons.append("minimum lot infeasible on 100 USC at 0.5% risk")
    if run["random_control"]["net_r"] >= dev["net_r"]:
        reasons.append("random control outperforms development signal")
    return (len(reasons) == 0), reasons


def markdown_report(payload: dict, rows: list[dict]) -> str:
    lines: list[str] = []
    lines.append("# VOL_75 Backtest Report")
    lines.append("")
    lines.append(f"Generated: `{payload['generated_at_utc']}`")
    lines.append("")
    lines.append("## Data")
    lines.append("")
    lines.append(f"- Source: `{payload['data']['path']}`")
    lines.append(f"- SHA-256: `{payload['data']['sha256']}`")
    lines.append(f"- Bars: `{payload['data']['bars']}`")
    lines.append(f"- Server-time range: `{payload['data']['first_time']}` to `{payload['data']['last_time']}`")
    lines.append(f"- Timestamp label caveat: `{payload['data']['time_label_caveat']}`")
    lines.append(f"- Costs: spread `{payload['costs']['spread_points']}` points, slippage `{payload['costs']['slippage_points']}` points")
    lines.append("")
    lines.append("## Final Status")
    lines.append("")
    lines.append(f"**{payload['selection']['status']}**")
    lines.append("")
    lines.append(f"Reason: {payload['selection']['reason']}")
    lines.append("")
    lines.append("## Feasibility")
    lines.append("")
    f100 = payload["feasibility"]["100"]
    fcur = payload["feasibility"]["current"]
    lines.append(f"- 100 USC risk budget: `{f100['risk_budget']:.4f}`")
    lines.append(f"- Median minimum-lot stop+spread loss at 100 USC: `{f100['median_min_lot_loss']:.4f}`")
    lines.append(f"- Any trade feasible at 100 USC: `{f100['any_trade_feasible']}`")
    lines.append(f"- Current-balance risk budget: `{fcur['risk_budget']:.4f}`")
    lines.append(f"- Any trade feasible at current balance: `{fcur['any_trade_feasible']}`")
    lines.append("")
    lines.append("Minimum-lot currency math is based on the verified symbol specs. R-multiple signal statistics are")
    lines.append("reported separately and must not be mistaken for a tradable account result.")
    lines.append("")
    lines.append("## Results")
    lines.append("")
    lines.append("| Strategy | Mode | Dev trades | Dev PF | Dev net R | Holdout trades | Holdout PF | Holdout net R | Full max DD % | Min lot feasible 100 |")
    lines.append("|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|")
    for row in sorted(rows, key=lambda r: r["dev_net_r"], reverse=True):
        lines.append(
            f"| {row['strategy']} | {row['mode']} | {row['dev_trades']} | {row['dev_pf']:.3f} | "
            f"{row['dev_net_r']:.2f} | {row['hold_trades']} | {row['hold_pf']:.3f} | "
            f"{row['hold_net_r']:.2f} | {row['full_dd_pct']:.2f} | {row['feasible_100']} |"
        )
    lines.append("")
    lines.append("## Acceptance Rules")
    lines.append("")
    a = payload["acceptance"]
    lines.append(f"- Minimum development trades: `{a['min_dev_trades']}`")
    lines.append(f"- Minimum holdout trades: `{a['min_holdout_trades']}`")
    lines.append(f"- Minimum profit factor: `{a['min_profit_factor']}`")
    lines.append(f"- Maximum account drawdown: `{a['max_account_drawdown_pct']}%`")
    lines.append("- Positive development and holdout net/expectancy required")
    lines.append("- Random control must not beat development")
    lines.append("- Minimum lot must fit the stated risk budget")
    lines.append("")
    lines.append("## Interpretation")
    lines.append("")
    lines.append("A signal-quality result is not evidence of tradability when the broker minimum lot exceeds the risk budget.")
    lines.append("No result in this report authorizes live trading, and the EA remains disabled unless a validated selection")
    lines.append("passes every gate.")
    lines.append("")
    return "\n".join(lines)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--m5", default=str(PROJECT / "data" / "raw" / "VOL_75_M5.csv"))
    ap.add_argument("--out", default=str(PROJECT))
    ap.add_argument("--seed", type=int, default=75112601)
    args = ap.parse_args()
    project = Path(args.out)
    m5_path = Path(args.m5)
    if not m5_path.exists():
        print("missing data", m5_path, file=sys.stderr)
        return 1

    config = ResearchConfig(
        seed=args.seed,
        costs=Costs(spread_points=100.0, slippage_points=10.0, commission_per_lot=0.0),
    )
    bars = load_bars(m5_path)
    features = build_features(bars)
    # Signals are evaluated on completed bars; entry occurs on the next bar open.
    features = features.iloc[250:].copy()
    features = features.dropna(subset=["atr", "ema200", "prior_high", "sma20"]).copy()

    evaluations = []
    all_trades: list[dict] = []
    for strategy in STRATEGIES:
        for mode in MODES:
            directions = direction_series(features, strategy, mode)
            run = evaluate(features, strategy, mode, directions, config)
            evaluations.append(run)
            for t in run.pop("trades"):
                all_trades.append(t)
            print(f"{strategy:11s} {mode:9s} signals={run['signals']:4d} "
                  f"trades={run['full']['trades']:4d} dev={run['development']['trades']:4d} "
                  f"hold={run['holdout']['trades']:4d} devPF={run['development']['profit_factor']:.2f}", flush=True)

    combined = next(r for r in evaluations if r["strategy"] == "combined" and r["mode"] == "BOTH")
    f100 = combined["min_lot_100"]
    fcur = combined["min_lot_current"]

    accepted: list[tuple[dict, list[str]]] = []
    rejected: list[tuple[dict, list[str]]] = []
    for run in evaluations:
        ok, reasons = passes_acceptance(run, config)
        (accepted if ok else rejected).append((run, reasons))

    accepted_sorted = sorted(accepted, key=lambda item: item[0]["development"]["net_r"], reverse=True)
    best = accepted_sorted[0][0] if accepted_sorted else None
    if best:
        status = "VALIDATED"
        validated = True
        selected = {"strategy": best["strategy"], "mode": best["mode"]}
        reason = "all acceptance gates passed"
        selected_run = best
    else:
        validated = False
        selected = {"strategy": None, "mode": None}
        selected_run = None
        if not f100["any_trade_feasible"]:
            status = "NO_VALID_STRATEGY"
            reason = "MIN_LOT_INFEASIBLE_ON_100_USC; NO_ACCEPTED_STRATEGY"
        else:
            status = "NO_VALID_STRATEGY"
            reason = "NO_STRATEGY_PASSED_ACCEPTANCE"

    rows = []
    for run in evaluations:
        rows.append({
            "strategy": run["strategy"],
            "mode": run["mode"],
            "signals": run["signals"],
            "dev_trades": run["development"]["trades"],
            "dev_pf": run["development"]["profit_factor"],
            "dev_net_r": run["development"]["net_r"],
            "hold_trades": run["holdout"]["trades"],
            "hold_pf": run["holdout"]["profit_factor"],
            "hold_net_r": run["holdout"]["net_r"],
            "full_dd_pct": run["full"]["max_drawdown_pct"],
            "feasible_100": run["min_lot_100"]["any_trade_feasible"],
            "random_net_r": run["random_control"]["net_r"],
        })

    payload = {
        "generated_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "data": {
            "path": str(m5_path),
            "sha256": sha256(m5_path),
            "bars": int(len(features)),
            "first_time": features.index.min().isoformat(),
            "last_time": features.index.max().isoformat(),
            "time_label_caveat": "Raw epoch labels are broker/server bar times; they are not independently verified UTC.",
        },
        "costs": {
            "spread_points": config.costs.spread_points,
            "slippage_points": config.costs.slippage_points,
            "commission_per_lot": config.costs.commission_per_lot,
            "point": config.costs.point,
            "tick_size": config.costs.tick_size,
            "tick_value": config.costs.tick_value,
            "volume_min": config.costs.volume_min,
        },
        "acceptance": {
            "min_dev_trades": config.min_dev_trades,
            "min_holdout_trades": config.min_holdout_trades,
            "min_profit_factor": config.min_profit_factor,
            "max_account_drawdown_pct": config.max_account_drawdown_pct,
            "risk_pct": config.risk_pct,
            "starting_balance": config.starting_balance,
            "current_balance": config.current_balance,
        },
        "feasibility": {"100": f100, "current": fcur},
        "selection": {
            "status": status,
            "validated": validated,
            "selected_strategy": selected["strategy"],
            "selected_mode": selected["mode"],
            "reason": reason,
            "accepted_count": len(accepted_sorted),
            "accepted_runs": [
                {"strategy": r["strategy"], "mode": r["mode"]} for r, _ in accepted_sorted
            ],
            "rejected_runs": [
                {"strategy": r["strategy"], "mode": r["mode"], "reasons": why}
                for r, why in rejected
            ],
        },
        "selected_metrics": selected_run,
        "evaluations": evaluations,
    }
    payload = json_safe(payload)

    results_dir = project / "Results"
    reports_dir = project / "reports"
    config_dir = project / "Configuration"
    data_dir = project / "data" / "processed"
    for d in (results_dir, reports_dir, config_dir, data_dir):
        d.mkdir(parents=True, exist_ok=True)

    # Canonical research outputs live under Results/reports/Configuration. The
    # root research_config.json is not rewritten here to avoid schema drift with
    # strategy_selector.py; Configuration files remain the canonical copies.
    write_json(results_dir / "backtest_results.json", payload)
    selected_mode = selected["mode"] if selected and selected.get("mode") is not None else "DISABLED"
    selection_payload = {
        "status": status,
        "validated": validated,
        "selected_strategy": selected["strategy"] if selected else None,
        "selected_mode": selected_mode,
        "reason": reason,
        "generated_at_utc": payload["generated_at_utc"],
        "data_sha256": payload["data"]["sha256"],
        "source_data": payload["data"]["path"],
        "acceptance": payload["acceptance"],
        "feasibility": payload["feasibility"],
        "accepted_count": len(accepted_sorted),
        "accepted_runs": [
            {"strategy": r["strategy"], "mode": r["mode"]} for r, _ in accepted_sorted
        ],
        "rejected_runs": [
            {"strategy": r["strategy"], "mode": r["mode"], "reasons": why}
            for r, why in rejected
        ],
        "selected_metrics": selected_run,
    }
    write_json(config_dir / "strategy_selection.json", selection_payload)

    trades_df = pd.DataFrame(all_trades)
    if not trades_df.empty:
        trades_df.to_csv(results_dir / "backtest_trades.csv", index=False)
    reports_dir.joinpath("BACKTEST_REPORT.md").write_text(markdown_report(payload, rows), encoding="utf-8")
    features.to_csv(data_dir / "VOL_75_M5_features.csv")

    print(json.dumps({
        "status": status,
        "validated": validated,
        "reason": reason,
        "dev_trades_best": max((r["development"]["trades"] for r in evaluations), default=0),
        "holdout_trades_best": max((r["holdout"]["trades"] for r in evaluations), default=0),
        "min_lot_feasible_100": f100["any_trade_feasible"],
        "min_lot_median_loss_100": f100["median_min_lot_loss"],
        "risk_budget_100": f100["risk_budget"],
    }, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
