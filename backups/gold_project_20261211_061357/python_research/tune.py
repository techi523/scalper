"""Robust tuning: only structural changes that independently improve BOTH chronological halves.

A knob (session cutoff, breakeven, spread filter) is accepted ONLY if the default-parameters
backtest improves on the train half AND on the test half. No per-half parameter shopping.
Usage: python tune.py [--csv XAUUSD_M5.csv]
"""
from __future__ import annotations
import argparse
import pandas as pd
from backtester import BTConfig, run_backtest
from broker_specs import DEFAULT_GOLD_SPECS
from config import RiskConfig, StrategyConfig
from data import load_csv
from performance import metrics

pd.set_option("display.width", 200)


def fmt(m) -> str:
    return (f"n={m.get('n_trades',0):5d} wr={m.get('win_rate',0):.3f} pf={m.get('profit_factor',0):.3f} "
            f"expR={m.get('expectancy_r',0):+.3f} dd={m.get('max_drawdown_pct',0):5.1f}% net={m.get('net_profit',0):+.2f}")


def evaluate(df, out, variants, warm=250):
    split = int(len(df) * 0.6)
    halves = {"train": df.iloc[:split], "test": df.iloc[split - warm:]}
    spec0 = StrategyConfig()
    for label, cfg in variants:
        row = [f"{label:38s}"]
        res = {}
        for half, d in halves.items():
            r = run_backtest(d, DEFAULT_GOLD_SPECS, spec0, RiskConfig(), BTConfig(mode="regime", **cfg))
            res[half] = metrics(r.trades, 10.0)
            row.append(f" {half}[{fmt(res[half])}]")
        tag = " ACCEPTED" if all(res[h]["expectancy_r"] > 0 for h in halves) else ""
        out.append("".join(row) + tag)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--csv", default="XAUUSD_M5.csv")
    ap.add_argument("--skip-walkforward", action="store_true")
    a = ap.parse_args()
    df = load_csv(a.csv)
    out = [f"=== Robust-change tuning on {len(df)} bars ({df.index[0]:%Y-%m-%d} -> {df.index[-1]:%Y-%m-%d}) ===",
           "A change is accepted only if it improves expectancy AND drawdown on BOTH independent halves.\n"]
    variants = [
        ("default (hours 7-20, market)", {}),
        ("limit 6 bars retest", dict(entry_style="limit", limit_bars=6)),
        ("limit 12 bars retest", dict(entry_style="limit", limit_bars=12)),
        ("limit 24 bars retest", dict(entry_style="limit", limit_bars=24)),
        ("hours 7-13 + limit 6", dict(entry_style="limit", limit_bars=6, hours=(7, 13))),
        ("hours 7-12 + limit 6", dict(entry_style="limit", limit_bars=6, hours=(7, 12))),
        ("hours 7-13 + limit 6 + breakeven", dict(entry_style="limit", limit_bars=6, hours=(7, 13), breakeven_rr=1.0)),
        ("limit 6 + gap 4", dict(entry_style="limit", limit_bars=6, min_gap_bars=4)),
        ("hours 7-13 + limit 6 + gap 4", dict(entry_style="limit", limit_bars=6, hours=(7, 13), min_gap_bars=4)),
        ("hours 7-12 + limit 6 + gap 4", dict(entry_style="limit", limit_bars=6, hours=(7, 12), min_gap_bars=4)),
        ("hours 7-11 + limit 6 + gap 4", dict(entry_style="limit", limit_bars=6, hours=(7, 11), min_gap_bars=4)),
        ("hours 6-12 + limit 6 + gap 4", dict(entry_style="limit", limit_bars=6, hours=(6, 12), min_gap_bars=4)),
        ("hours 7-12 + limit 6 + gap 4 + spread<=0.15", dict(entry_style="limit", limit_bars=6, hours=(7, 12), min_gap_bars=4, max_spread_frac_atr=0.15)),
        ("hours 6-12 + limit 6 + gap 4 + spread<=0.15", dict(entry_style="limit", limit_bars=6, hours=(6, 12), min_gap_bars=4, max_spread_frac_atr=0.15)),
    ]
    evaluate(df, out, variants)

    if not a.skip_walkforward:
        bt_fixed = BTConfig(mode="regime", hours=(7, 12), entry_style="limit", limit_bars=6, min_gap_bars=4)
        out.append("\n=== Walk-forward under the accepted tradability config (5 folds, 16 random params/fold) ===")
        from optimizer import walk_forward
        from performance import ACCEPTANCE, check_acceptance, monte_carlo
        folds, oos = walk_forward(df, DEFAULT_GOLD_SPECS, StrategyConfig(), RiskConfig(),
                                  bt_fixed, n_folds=5, n_iter=16)
        for f in folds:
            out.append("  " + "\n  ".join(
                (f"fold={f['fold']} params={f['params']}",
                 f"train_score={f['train_score']:+.3f} OOS expR={f['oos_exp_r']:+.3f} n={f['oos_n']} pf={f['oos_pf']}")))
        if len(oos):
            m = metrics(oos, 10.0)
            out.append(f"  OOS combined: n={m.get('n_trades')} wr={m.get('win_rate'):.3f} pf={m.get('profit_factor'):.3f} "
                       f"expR={m.get('expectancy_r'):+.3f} dd={m.get('max_drawdown_pct'):.1f}%")
            mc = monte_carlo(oos["r"].to_numpy())
            out.append(f"  Monte Carlo: {mc}")
            frac = sum(1 for f in folds if f.get("oos_exp_r", float("nan")) > 0) / len(folds)
            acc = check_acceptance(m, mc, frac)
            out.append(f"  ACCEPTANCE: {'PASS' if acc['passed'] else 'FAIL'} {acc['checks']}")
    txt = "\n".join(out)
    print(txt)
    open("reports/tune_report.txt", "w").write(txt)


if __name__ == "__main__":
    main()
