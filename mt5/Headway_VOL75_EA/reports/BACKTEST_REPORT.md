# VOL_75 Backtest Report

Generated: `2026-12-12T07:41:57.601460+00:00`

## Data

- Source: `C:\Users\Admin\Desktop\scalper\mt5\Headway_VOL75_EA\data\raw\VOL_75_M5.csv`
- SHA-256: `77769898891824ee9c3c640656822d3f763ac65880e5ba48840e6f5a64155388`
- Bars: `9750`
- Server-time range: `2026-11-07T13:10:00` to `2026-12-11T12:35:00`
- Timestamp label caveat: `Raw epoch labels are broker/server bar times; they are not independently verified UTC.`
- Costs: spread `100.0` points, slippage `10.0` points

## Final Status

**NO_VALID_STRATEGY**

Reason: MIN_LOT_INFEASIBLE_ON_100_USC; NO_ACCEPTED_STRATEGY

## Feasibility

- 100 USC risk budget: `0.5000`
- Median minimum-lot stop+spread loss at 100 USC: `21.5868`
- Any trade feasible at 100 USC: `False`
- Current-balance risk budget: `24.2834`
- Any trade feasible at current balance: `True`

Minimum-lot currency math is based on the verified symbol specs. R-multiple signal statistics are
reported separately and must not be mistaken for a tradable account result.

## Results

| Strategy | Mode | Dev trades | Dev PF | Dev net R | Holdout trades | Holdout PF | Holdout net R | Full max DD % | Min lot feasible 100 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| trend | BOTH | 105 | 1.603 | 28.66 | 43 | 1.438 | 8.67 | 3.03 | False |
| trend | SELL_ONLY | 80 | 1.494 | 18.64 | 0 | 0.000 | 0.00 | 2.96 | False |
| trend | BUY_ONLY | 25 | 2.023 | 10.02 | 43 | 1.438 | 8.67 | 1.97 | False |
| breakout | BUY_ONLY | 20 | 1.558 | 6.51 | 38 | 1.043 | 1.10 | 4.15 | False |
| pullback | BOTH | 108 | 1.082 | 5.47 | 50 | 1.544 | 14.31 | 6.86 | False |
| pullback | SELL_ONLY | 83 | 1.080 | 4.02 | 0 | 0.000 | 0.00 | 4.76 | False |
| pullback | BUY_ONLY | 25 | 1.090 | 1.45 | 50 | 1.544 | 14.31 | 3.24 | False |
| priceaction | SELL_ONLY | 57 | 1.031 | 1.15 | 0 | 0.000 | 0.00 | 3.74 | False |
| liquidity | SELL_ONLY | 4 | 0.935 | -0.14 | 0 | 0.000 | 0.00 | 0.53 | False |
| liquidity | BUY_ONLY | 3 | 0.923 | -0.16 | 3 | 0.000 | -3.16 | 2.08 | False |
| liquidity | BOTH | 7 | 0.929 | -0.30 | 3 | 0.000 | -3.16 | 2.08 | False |
| breakout | BOTH | 82 | 0.986 | -0.80 | 38 | 1.043 | 1.10 | 9.13 | False |
| combined | SELL_ONLY | 168 | 0.970 | -3.12 | 14 | 0.330 | -7.88 | 10.39 | False |
| meanrev | SELL_ONLY | 32 | 0.864 | -3.18 | 14 | 0.333 | -7.85 | 8.03 | False |
| combined | BUY_ONLY | 72 | 0.909 | -4.31 | 96 | 1.293 | 15.68 | 9.97 | False |
| meanrev | BUY_ONLY | 29 | 0.775 | -4.80 | 13 | 1.191 | 1.61 | 7.45 | False |
| breakout | SELL_ONLY | 62 | 0.844 | -7.31 | 0 | 0.000 | 0.00 | 8.64 | False |
| priceaction | BOTH | 71 | 0.846 | -7.76 | 35 | 1.224 | 4.98 | 6.49 | False |
| meanrev | BOTH | 61 | 0.821 | -7.98 | 27 | 0.692 | -6.24 | 12.39 | False |
| priceaction | BUY_ONLY | 14 | 0.304 | -8.91 | 35 | 1.224 | 4.98 | 6.90 | False |
| combined | BOTH | 218 | 0.925 | -10.30 | 99 | 1.221 | 12.54 | 10.57 | False |

## Acceptance Rules

- Minimum development trades: `100`
- Minimum holdout trades: `50`
- Minimum profit factor: `1.2`
- Maximum account drawdown: `10.0%`
- Positive development and holdout net/expectancy required
- Random control must not beat development
- Minimum lot must fit the stated risk budget

## Interpretation

A signal-quality result is not evidence of tradability when the broker minimum lot exceeds the risk budget.
No result in this report authorizes live trading, and the EA remains disabled unless a validated selection
passes every gate.
