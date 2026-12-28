# Strategy Comparison Report

Status: **NO_VALID_STRATEGY**

Reason: MIN_LOT_INFEASIBLE_ON_100_USC; NO_ACCEPTED_STRATEGY

| Strategy | Mode | Dev trades | Dev PF | Dev net R | Hold trades | Hold PF | Hold net R | Full DD % | Min-lot 100 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| trend | BUY_ONLY | 25 | 2.023 | 10.02 | 43 | 1.438 | 8.67 | 1.97 | False |
| trend | SELL_ONLY | 80 | 1.494 | 18.64 | 0 | 0.000 | 0.00 | 2.96 | False |
| trend | BOTH | 105 | 1.603 | 28.66 | 43 | 1.438 | 8.67 | 3.03 | False |
| pullback | BUY_ONLY | 25 | 1.090 | 1.45 | 50 | 1.544 | 14.31 | 3.24 | False |
| pullback | SELL_ONLY | 83 | 1.080 | 4.02 | 0 | 0.000 | 0.00 | 4.76 | False |
| pullback | BOTH | 108 | 1.082 | 5.47 | 50 | 1.544 | 14.31 | 6.86 | False |
| breakout | BUY_ONLY | 20 | 1.558 | 6.51 | 38 | 1.043 | 1.10 | 4.15 | False |
| breakout | SELL_ONLY | 62 | 0.844 | -7.31 | 0 | 0.000 | 0.00 | 8.64 | False |
| breakout | BOTH | 82 | 0.986 | -0.80 | 38 | 1.043 | 1.10 | 9.13 | False |
| meanrev | BUY_ONLY | 29 | 0.775 | -4.80 | 13 | 1.191 | 1.61 | 7.45 | False |
| meanrev | SELL_ONLY | 32 | 0.864 | -3.18 | 14 | 0.333 | -7.85 | 8.03 | False |
| meanrev | BOTH | 61 | 0.821 | -7.98 | 27 | 0.692 | -6.24 | 12.39 | False |
| priceaction | BUY_ONLY | 14 | 0.304 | -8.91 | 35 | 1.224 | 4.98 | 6.90 | False |
| priceaction | SELL_ONLY | 57 | 1.031 | 1.15 | 0 | 0.000 | 0.00 | 3.74 | False |
| priceaction | BOTH | 71 | 0.846 | -7.76 | 35 | 1.224 | 4.98 | 6.49 | False |
| liquidity | BUY_ONLY | 3 | 0.923 | -0.16 | 3 | 0.000 | -3.16 | 2.08 | False |
| liquidity | SELL_ONLY | 4 | 0.935 | -0.14 | 0 | 0.000 | 0.00 | 0.53 | False |
| liquidity | BOTH | 7 | 0.929 | -0.30 | 3 | 0.000 | -3.16 | 2.08 | False |
| combined | BUY_ONLY | 72 | 0.909 | -4.31 | 96 | 1.293 | 15.68 | 9.97 | False |
| combined | SELL_ONLY | 168 | 0.970 | -3.12 | 14 | 0.330 | -7.88 | 10.39 | False |
| combined | BOTH | 218 | 0.925 | -10.30 | 99 | 1.221 | 12.54 | 10.57 | False |

## Directional findings

The `buy_vs_sell.csv` file contains the matched BUY-only, SELL-only and combined records.
No direction is preferred without passing the full validation gates. Holdout trade counts
below 50 are explicitly insufficient and are not treated as evidence of a directional edge.

## Cost and feasibility

All R-multiple results include 100 spread points plus 10 slippage points. The minimum-lot
column is independent of signal quality: at 100 USC the 0.5% budget is 0.50 USC, while the
median 0.01-lot stop+spread loss is about 21.59 USC.
