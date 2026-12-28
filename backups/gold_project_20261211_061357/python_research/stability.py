from backtester import BTConfig, run_backtest
from broker_specs import DEFAULT_GOLD_SPECS as S
from config import RiskConfig, StrategyConfig
from data import load_csv
from performance import metrics

df = load_csv("XAUUSD_M5.csv")
sp, rc = StrategyConfig(), RiskConfig()
bt = BTConfig(mode="regime", hours=(7, 12), entry_style="limit", limit_bars=6, min_gap_bars=4,
              max_spread_frac_atr=0.15)
n = len(df) - 250
k = 5
print("quarterly stability, config: hours 7-12 + limit 6 retest + gap 4 + spread<=0.15ATR")
for q in range(k):
    a, b = q * n // k, (q + 1) * n // k if q < k - 1 else len(df)
    r = run_backtest(df.iloc[a:b], S, sp, rc, bt)
    m = metrics(r.trades, 10.0)
    print(f"Q{q+1} {df.index[a]:%Y-%m-%d}->{df.index[b-1]:%Y-%m-%d}:",
          f"n={m.get('n_trades',0):3d} wr={m.get('win_rate',0):.3f} pf={m.get('profit_factor',0):.3f}",
          f"expR={m.get('expectancy_r',0):+.3f} dd={m.get('max_drawdown_pct',0):.1f}%")
