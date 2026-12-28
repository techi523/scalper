"""Research runner. Usage: python run_research.py [--csv path_to_mt5_export.csv]
Without --csv it runs on SYNTHETIC data to validate the pipeline (not evidence of profitability)."""
from __future__ import annotations
import argparse, json
import numpy as np
import pandas as pd
from backtester import BTConfig, prod_bt, run_backtest
from broker_specs import DEFAULT_CENT_GOLD_SPECS, DEFAULT_GOLD_SPECS, feasibility_report
from config import RiskConfig, StrategyConfig
from data import load_csv, make_synthetic
from optimizer import walk_forward
from performance import ACCEPTANCE, breakdown, check_acceptance, metrics, monte_carlo

pd.set_option("display.width", 160)


def fmt(m: dict) -> str:
    keys = ["n_trades", "win_rate", "profit_factor", "expectancy_r", "max_drawdown_pct", "net_profit"]
    return "  ".join(f"{k}={m[k]:.3f}" if isinstance(m.get(k), float) else f"{k}={m.get(k)}" for k in keys if k in m)


def study(name: str, df: pd.DataFrame, out: list) -> None:
    S, sp, rc = DEFAULT_GOLD_SPECS, StrategyConfig(), RiskConfig()
    out.append(f"\n=== DATASET: {name}  ({len(df)} bars, {df.index[0]:%Y-%m-%d} -> {df.index[-1]:%Y-%m-%d}) ===")
    split = int(len(df) * 0.6)
    train, test = df.iloc[:split], df.iloc[split - 250:]
    out.append("\n-- Default (un-optimised) parameters, chronological 60/40 split, RESEARCH sizing (R-multiples)")
    bt_prod = prod_bt()
    for mode in ("baseline", "regime"):
        for label, d in (("train", train), ("test ", test)):
            r = run_backtest(d, S, sp, rc, BTConfig(mode=mode))
            out.append(f"{mode:8s} {label}: {fmt(metrics(r.trades, 10.0))}")
    out.append(f"\n-- PRODUCTION tradability config (hours {bt_prod.hours[0]}-{bt_prod.hours[1]}, retest-limit entries, "
               f"{bt_prod.min_gap_bars}-bar entry gap, spread<={bt_prod.max_spread_frac_atr}*ATR; research sizing)")
    for label, d in (("train", train), ("test ", test)):
        r = run_backtest(d, S, sp, rc, bt_prod)
        out.append(f"prod     {label}: {fmt(metrics(r.trades, 10.0))}")
    r_prod = run_backtest(df, S, sp, rc, bt_prod)
    m_prod = metrics(r_prod.trades, 10.0)
    out.append(f"prod     full: {fmt(m_prod)}")
    r = run_backtest(test, S, sp, rc, BTConfig(mode="regime"))
    if len(r.trades):
        out.append("\nRegime strategy by strategy (test):\n" + breakdown(r.trades, "strategy").round(3).to_string())
        out.append("\nBy hour (test):\n" + breakdown(r.trades, "hour").round(3).to_string())
    out.append("\n-- Spread sensitivity (baseline, test): expectancy in R")
    for mult in (0.5, 1.0, 1.5, 2.0):
        rr = run_backtest(test, S, sp, rc, BTConfig(mode="baseline", spread_mult=mult))
        out.append(f"  spread x{mult}: {fmt(metrics(rr.trades, 10.0))}")
    out.append("\n-- Walk-forward (3 folds, random search with stability penalty, regime strategies)")
    folds, oos = walk_forward(df, S, sp, rc, BTConfig(mode="regime"), n_folds=3, n_iter=10)
    for f in folds:
        out.append("  " + json.dumps({k: (round(v, 3) if isinstance(v, float) else v) for k, v in f.items()}, default=str))
    m = metrics(oos, 10.0)
    out.append(f"  OOS combined: {fmt(m)}")
    prof = [f for f in folds if f.get("oos_exp_r") == f.get("oos_exp_r") and f["oos_exp_r"] > 0]
    frac = len(prof) / len(folds)
    mc = monte_carlo(oos["r"].to_numpy()) if len(oos) else {}
    out.append(f"  Monte Carlo (0.5% risk/trade): {json.dumps({k: round(v, 2) for k, v in mc.items() if isinstance(v, float)})}")
    acc = check_acceptance(m, mc, frac)
    out.append(f"  ACCEPTANCE {ACCEPTANCE}\n  RESULT: {'PASS' if acc['passed'] else 'FAIL'}  {acc['checks']}")
    out.append("\n-- Account-enforced run ($10 cent account, real risk gate, production config)")
    e = run_backtest(test, DEFAULT_CENT_GOLD_SPECS, sp, rc,
                     BTConfig(mode="regime", enforce_account=True, hours=bt_prod.hours,
                              entry_style=bt_prod.entry_style, limit_bars=bt_prod.limit_bars,
                              min_gap_bars=bt_prod.min_gap_bars))
    out.append(f"  signals generated={e.n_signals}  trades taken={len(e.trades)}  final equity=${e.final_equity:.2f}")
    risk_rej = [(k, v) for k, v in e.rejections.most_common() if k.startswith("RISK")]
    for k, v in (risk_rej or e.rejections.most_common(4))[:4]:
        out.append(f"    {v:5d}  {k}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--csv")
    a = ap.parse_args()
    out: list[str] = []
    last_close = [2000.0]
    if a.csv:
        df = load_csv(a.csv)
        last_close[0] = float(df["close"].iloc[-1])
        study("MT5 export: " + a.csv, df, out)
    else:
        out.append("*** SYNTHETIC DATA: validates the pipeline only. NOT evidence of profitability. ***")
        study("synthetic random walk (no edge by construction)", make_synthetic(30000, "random_walk", 11), out)
        study("synthetic momentum (positive control)", make_synthetic(30000, "trending", 12), out)
    price = last_close[0]
    fr_c = feasibility_report(DEFAULT_CENT_GOLD_SPECS, 10.0, price, 0.5, 2.0, 0.30)
    out.append("\n=== $10 CENT-ACCOUNT FEASIBILITY (specs read live from Headway demo; re-verify) ===\n"
               + json.dumps(fr_c, indent=2))
    fr = feasibility_report(DEFAULT_GOLD_SPECS, 79.8, price, 0.5, 2.0, 0.30)
    out.append("\n=== $79.80 STANDARD-ACCOUNT FEASIBILITY (ASSUMED specs, verify with your broker) ===\n" + json.dumps(fr, indent=2))
    txt = "\n".join(out)
    print(txt)
    open("reports/research_report.txt", "w").write(txt)


if __name__ == "__main__":
    main()
