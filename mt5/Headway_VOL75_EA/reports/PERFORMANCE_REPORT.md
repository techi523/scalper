# Performance Analysis

Base costs: 110 points (100 spread + 10 slippage).

| Strategy | Mode | Trades | Net R | PF | Expectancy R | Max DD % | Long | Short |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| breakout | BOTH | 120 | 0.30 | 1.004 | 0.002 | 9.13 | 58 | 62 |
| breakout | BUY_ONLY | 58 | 7.60 | 1.205 | 0.131 | 4.15 | 58 | 0 |
| breakout | SELL_ONLY | 62 | -7.31 | 0.844 | -0.118 | 8.64 | 0 | 62 |
| combined | BOTH | 317 | 2.24 | 1.012 | 0.007 | 10.57 | 154 | 163 |
| combined | BUY_ONLY | 168 | 11.37 | 1.113 | 0.068 | 9.97 | 168 | 0 |
| combined | SELL_ONLY | 182 | -11.00 | 0.906 | -0.060 | 10.39 | 0 | 182 |
| liquidity | BOTH | 10 | -3.46 | 0.531 | -0.346 | 2.08 | 6 | 4 |
| liquidity | BUY_ONLY | 6 | -3.32 | 0.369 | -0.553 | 2.08 | 6 | 0 |
| liquidity | SELL_ONLY | 4 | -0.14 | 0.935 | -0.034 | 0.53 | 0 | 4 |
| meanrev | BOTH | 88 | -14.22 | 0.781 | -0.162 | 12.39 | 42 | 46 |
| meanrev | BUY_ONLY | 42 | -3.18 | 0.893 | -0.076 | 7.45 | 42 | 0 |
| meanrev | SELL_ONLY | 46 | -11.04 | 0.686 | -0.240 | 8.03 | 0 | 46 |
| priceaction | BOTH | 106 | -2.78 | 0.962 | -0.026 | 6.49 | 49 | 57 |
| priceaction | BUY_ONLY | 49 | -3.93 | 0.888 | -0.080 | 6.90 | 49 | 0 |
| priceaction | SELL_ONLY | 57 | 1.15 | 1.031 | 0.020 | 3.74 | 0 | 57 |
| pullback | BOTH | 158 | 19.77 | 1.213 | 0.125 | 6.86 | 75 | 83 |
| pullback | BUY_ONLY | 75 | 15.75 | 1.372 | 0.210 | 3.24 | 75 | 0 |
| pullback | SELL_ONLY | 83 | 4.02 | 1.080 | 0.048 | 4.76 | 0 | 83 |
| trend | BOTH | 148 | 37.33 | 1.555 | 0.252 | 3.03 | 68 | 80 |
| trend | BUY_ONLY | 68 | 18.69 | 1.632 | 0.275 | 1.97 | 68 | 0 |
| trend | SELL_ONLY | 80 | 18.64 | 1.494 | 0.233 | 2.96 | 0 | 80 |

## Cost sensitivity

The cost table re-prices each existing trade path without re-simulating intrabar stop
selection. It is a sensitivity diagnostic, not a second backtest. The base result remains
the authoritative net result.

## Interpretation

No run passes the research gates. The result with the strongest development PF
(`trend/BOTH`) still has only 43 holdout trades and fails minimum-lot feasibility at 100 USC.
Monthly and equity files are traceability artifacts and must not be marketed as live returns.
