# Random-Entry Benchmark

Each technical signal set is compared with 20 random-entry sets matched on signal count,
direction mix, holding duration, costs and execution rules. Distributions are reported,
not only the best random draw.

| Strategy | Mode | Actual dev net R | Random mean | Random p05 | Random p95 | p-value |
|---|---:|---:|---:|---:|---:|---:|
| breakout | BOTH | -0.80 | -16.32 | -33.52 | 2.73 | 0.238 |
| breakout | BUY_ONLY | 6.51 | -16.27 | -29.17 | -1.06 | 0.048 |
| breakout | SELL_ONLY | -7.31 | 5.46 | -12.01 | 28.83 | 0.857 |
| combined | BOTH | -10.30 | -9.86 | -42.92 | 22.37 | 0.429 |
| combined | BUY_ONLY | -4.31 | -35.03 | -55.25 | -11.90 | 0.048 |
| combined | SELL_ONLY | -3.12 | 10.49 | -12.62 | 28.72 | 0.762 |
| liquidity | BOTH | -0.30 | -0.04 | -5.35 | 4.64 | 0.619 |
| liquidity | BUY_ONLY | -0.16 | -0.15 | -2.93 | 2.79 | 0.524 |
| liquidity | SELL_ONLY | -0.14 | 0.34 | -3.17 | 2.92 | 0.571 |
| meanrev | BOTH | -7.98 | -2.59 | -16.12 | 10.55 | 0.762 |
| meanrev | BUY_ONLY | -4.80 | -5.04 | -12.85 | 3.35 | 0.524 |
| meanrev | SELL_ONLY | -3.18 | 3.14 | -5.45 | 12.80 | 0.857 |
| priceaction | BOTH | -7.76 | 1.28 | -14.51 | 16.92 | 0.905 |
| priceaction | BUY_ONLY | -8.91 | -3.89 | -14.91 | 8.55 | 0.762 |
| priceaction | SELL_ONLY | 1.15 | -0.13 | -14.54 | 11.74 | 0.476 |
| pullback | BOTH | 5.47 | -13.76 | -30.68 | 15.32 | 0.190 |
| pullback | BUY_ONLY | 1.45 | -9.59 | -23.27 | 2.66 | 0.143 |
| pullback | SELL_ONLY | 4.02 | 7.51 | -10.61 | 25.49 | 0.667 |
| trend | BOTH | 28.66 | -13.20 | -42.82 | 23.17 | 0.095 |
| trend | BUY_ONLY | 10.02 | -27.62 | -55.91 | -0.56 | 0.048 |
| trend | SELL_ONLY | 18.64 | 5.78 | -16.32 | 27.53 | 0.381 |

A p-value is the fraction of random controls whose development net R is at least as good
as the actual signal. It is not adjusted for multiple testing here; the validation report
applies Benjamini-Hochberg correction.
