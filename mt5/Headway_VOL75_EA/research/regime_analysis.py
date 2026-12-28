#!/usr/bin/env python3
"""Performance by market regime and volatility class."""
from __future__ import annotations

import numpy as np
import pandas as pd

from research.analysis_common import (
    PROJECT,
    RESULTS,
    load_features,
    load_results,
    load_trades,
    profit_factor_from_r,
    regime_label,
    vol_label,
    write_json,
)


def summarize(frame: pd.DataFrame, group_cols: list[str]) -> pd.DataFrame:
    rows = []
    for keys, group in frame.groupby(group_cols, dropna=False):
        if not isinstance(keys, tuple):
            keys = (keys,)
        r = group["r"].to_numpy(dtype=float)
        entry = dict(zip(group_cols, keys))
        entry.update({
            "trades": int(len(r)),
            "net_r": float(r.sum()),
            "profit_factor": profit_factor_from_r(r),
            "expectancy_r": float(r.mean()) if len(r) else 0.0,
            "win_rate": float(100.0 * np.count_nonzero(r > 0) / len(r)) if len(r) else 0.0,
        })
        rows.append(entry)
    return pd.DataFrame(rows)


def main() -> int:
    payload = load_results()
    features = load_features()
    trades = load_trades()
    cols = ["adx", "ema9", "ema20", "ema50", "atr", "atr_percentile"]
    context = features[cols].reindex(trades["signal_time"])
    context.index = trades.index
    frame = pd.concat([trades[["strategy", "mode", "signal_time", "r"]], context], axis=1)
    frame["regime"] = frame.apply(regime_label, axis=1)
    frame["vol_class"] = frame.apply(vol_label, axis=1)
    regime = summarize(frame, ["strategy", "mode", "regime"]).sort_values(["strategy", "mode", "regime"])
    vol = summarize(frame, ["strategy", "mode", "vol_class"]).sort_values(["strategy", "mode", "vol_class"])
    regime.to_csv(RESULTS / "regime_analysis.csv", index=False)
    vol.to_csv(RESULTS / "volatility_regime_analysis.csv", index=False)
    write_json(RESULTS / "regime_analysis.json", {
        "generated_at_utc": payload["generated_at_utc"],
        "definition": {
            "VOLATILE": "ATR percentile >= 95",
            "TREND_UP": "ADX >= 22 and EMA9 > EMA20 > EMA50",
            "TREND_DOWN": "ADX >= 22 and EMA9 < EMA20 < EMA50",
            "RANGE": "ADX < 18 and not extreme volatility",
            "TRANSITION": "all other cases",
            "volatility": "LOW <=25th, NORMAL <=75th, HIGH <=90th, EXTREME >90th ATR percentile",
        },
        "regime": regime.to_dict("records"),
        "volatility": vol.to_dict("records"),
    })

    lines = [
        "# Volatility and Regime Report",
        "",
        "Regime labels are calculated from the same causal feature file used by the backtest.",
        "They are descriptive buckets, not validated regime-specific permissions.",
        "",
        "## Volatility classes",
        "",
        "| Strategy | Mode | Vol class | Trades | Net R | PF | Expectancy R |",
        "|---|---:|---|---:|---:|---:|---:|",
    ]
    for row in vol.to_dict("records"):
        lines.append(
            f"| {row['strategy']} | {row['mode']} | {row['vol_class']} | {row['trades']} | "
            f"{row['net_r']:.2f} | {row['profit_factor']:.3f} | {row['expectancy_r']:.3f} |"
        )
    lines += [
        "",
        "## Trend/range regimes",
        "",
        "| Strategy | Mode | Regime | Trades | Net R | PF | Expectancy R |",
        "|---|---:|---|---:|---:|---:|---:|",
    ]
    for row in regime.to_dict("records"):
        lines.append(
            f"| {row['strategy']} | {row['mode']} | {row['regime']} | {row['trades']} | "
            f"{row['net_r']:.2f} | {row['profit_factor']:.3f} | {row['expectancy_r']:.3f} |"
        )
    lines += [
        "",
        "## Interpretation",
        "",
        "No regime bucket has enough independent validation to authorize a regime-specific strategy.",
        "The table is exploratory because the overall run already fails sample, cost and minimum-lot",
        "gates, and the regime slices are smaller than the full samples.",
        "",
    ]
    (PROJECT / "reports" / "REGIME_REPORT.md").write_text("\n".join(lines), encoding="utf-8")
    print(f"trades={len(frame)} regimes={len(regime)} vol_rows={len(vol)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
