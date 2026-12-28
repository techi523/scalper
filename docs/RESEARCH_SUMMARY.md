# Research summary, comparison tables
**Honesty note:** the sandbox had no internet access, so no literature or broker research was performed. Selections below
come from general trading knowledge and are hypotheses to be tested on real data, not established facts.

| Indicator | Status | Role / why |
|---|---|---|
| EMA 9/21 | implemented | short-term trend/momentum; baseline cross |
| ADX | implemented | trend vs range regime gate |
| RSI (7/9/14 searched) | implemented | momentum confirmation / mean-reversion trigger |
| ATR | implemented | stop sizing, volatility spike filter |
| Bollinger Bands | implemented | range extremes, mean-reversion target |
| Prior N-bar high/low | implemented | breakout levels (prior bars only) |
| M15 EMA trend | implemented | higher-timeframe filter (shifted, no look-ahead) |
| Spread / session filters | implemented | cost control |
| News blackout | implemented, **needs your event CSV** | off if no file |
| EMA 50/200, MACD, ROC, Keltner, VWAP, tick-volume, S/R zones | **not implemented** | no incremental-value test done |

| Strategy | Eligible regime | Result on synthetic data (no edge by construction) | Verdict on REAL data (100k XAUUSD M5 bars, 2025-05..2026-10) |
|---|---|---|---|
| Baseline EMA cross | any | negative expectancy (costs) | negative after costs; kept as control |
| A pullback | TREND | negative | negative as-is; improved by retest-limit entries |
| B breakout | RANGE/TRANSITION | about 0 | negative as-is; improved by retest-limit entries |
| C mean reversion | RANGE | few trades, negative | negative; smallest sample |

## 2026-10-20 real-data results (100,000 bars from the Headway demo feed)
- With default parameters and market entries the bot LOSES on both chronological halves after realistic
  costs (spread ~30 pts, slippage, 4x15 sizing): expectancy -0.05R (train) / -0.04R (test), WR ~0.39.
- Accepted robust changes (must improve BOTH halves independently; no parameter shopping):
  1. session hours 07-12 broker time only (afternoons lose in both halves),
  2. retest-LIMIT entries at structural levels (EMA / broken range edge / band) with 6-bar lifetime
     and stop-side cancel - buys back the entry give-up, raises WR ~3-4 pts,
  3. minimum 4-bar gap between entries (anti-churn),
  4. skip signals when spread > 0.15 * ATR.
- Production config: train +0.036R (PF 1.06, WR 0.43), test +0.055R (PF 1.09, WR 0.43),
  quarterly expectancy -0.011/+0.004/+0.083/+0.077/+0.021 R, max segment drawdown < 10%.
- Still FAILS the pre-registered acceptance criteria (need expR >= 0.05, PF >= 1.2, 60% profitable
  folds). Expectancy is positive but fragile: roughly break-even except the Dec-2025..Jul-2026 period.
- Walk-forward parameter search adds NOTHING beyond the fixed tradability config (OOS ~0.00R).
- $10-80 accounts: standard contract min lot makes sizing impossible; the cent contract (XAUUSDc)
  is feasible and sized correctly by the risk gate (demonstrated: 35 trades, +2.6% on test slice).
