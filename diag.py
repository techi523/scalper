import pandas as pd
from backtester import BTConfig, run_backtest
from broker_specs import DEFAULT_GOLD_SPECS as S
from config import RiskConfig, StrategyConfig
from data import load_csv

df = load_csv("XAUUSD_M5.csv")
split = int(len(df) * 0.6)
sp, rc = StrategyConfig(), RiskConfig()
out = []
for half, d in (("train", df.iloc[:split]), ("test", df.iloc[split - 250:])):
    r = run_backtest(d, S, sp, rc, BTConfig(mode="regime"))
    t = r.trades.copy()
    t["weekday"] = t["entry_time"].dt.dayofweek
    t["month"] = t["entry_time"].dt.month
    out.append(f"===== {half}: n={len(t)} expR={t['r'].mean():+.3f} wr={(t['pnl']>0).mean():.3f}")
    for col in ("strategy", "regime", "side", "weekday", "exit_reason"):
        g = t.groupby(col)["r"].agg(["size", "mean"]).round(3)
        out.append(f"-- by {col}:")
        out.append(g.to_string())
    # strategy x regime cross
    g = t.groupby(["strategy", "regime"])["r"].agg(["size", "mean"]).round(3)
    out.append("-- by strategy x regime:")
    out.append(g.to_string())
txt = "\n".join(out)
print(txt)
open("reports/diag.txt", "w").write(txt)
