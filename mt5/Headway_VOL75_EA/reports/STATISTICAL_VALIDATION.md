# Statistical Validation

Chronological split: `2026-12-01T07:57:29.999999` (70% development / 30% holdout).
Bootstrap: 4,000 resamples of trade R; profit factor: 3,000 resamples; random controls: 20 seeds.
Multiple testing: Benjamini-Hochberg, q <= 0.10.

| Strategy | Mode | Dev n | Dev mean R | 5% CI | Dev PF | Hold n | Hold mean R | Hold PF | Random p | BH q | Accepted |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| trend | BUY_ONLY | 25 | 0.401 | [-0.012, 0.821] | 2.036 | 43 | 0.202 | 1.448 | 0.048 | 0.399 | False |
| trend | SELL_ONLY | 80 | 0.233 | [-0.002, 0.470] | 1.493 | 0 | 0.000 | 0.000 | 0.381 | 0.399 | False |
| trend | BOTH | 105 | 0.273 | [0.063, 0.484] | 1.599 | 43 | 0.202 | 1.448 | 0.095 | 0.299 | False |
| pullback | BUY_ONLY | 25 | 0.058 | [-0.391, 0.536] | 1.081 | 50 | 0.286 | 1.542 | 0.143 | 0.810 | False |
| pullback | SELL_ONLY | 83 | 0.048 | [-0.199, 0.291] | 1.081 | 0 | 0.000 | 0.000 | 0.667 | 0.810 | False |
| pullback | BOTH | 108 | 0.051 | [-0.165, 0.264] | 1.085 | 50 | 0.286 | 1.542 | 0.190 | 0.810 | False |
| breakout | BUY_ONLY | 20 | 0.325 | [-0.270, 0.957] | 1.561 | 38 | 0.029 | 1.037 | 0.048 | 0.810 | False |
| breakout | SELL_ONLY | 62 | -0.118 | [-0.439, 0.240] | 0.845 | 0 | 0.000 | 0.000 | 0.857 | 0.810 | False |
| breakout | BOTH | 82 | -0.010 | [-0.295, 0.306] | 0.985 | 38 | 0.029 | 1.037 | 0.238 | 0.810 | False |
| meanrev | BUY_ONLY | 29 | -0.165 | [-0.582, 0.256] | 0.771 | 13 | 0.124 | 1.187 | 0.524 | 0.810 | False |
| meanrev | SELL_ONLY | 32 | -0.100 | [-0.501, 0.329] | 0.881 | 14 | -0.561 | 0.337 | 0.857 | 0.810 | False |
| meanrev | BOTH | 61 | -0.131 | [-0.423, 0.162] | 0.825 | 27 | -0.231 | 0.689 | 0.762 | 0.810 | False |
| priceaction | BUY_ONLY | 14 | -0.637 | [-1.067, -0.204] | 0.302 | 35 | 0.142 | 1.219 | 0.762 | 0.961 | False |
| priceaction | SELL_ONLY | 57 | 0.020 | [-0.297, 0.332] | 1.023 | 0 | 0.000 | 0.000 | 0.476 | 0.810 | False |
| priceaction | BOTH | 71 | -0.109 | [-0.377, 0.162] | 0.844 | 35 | 0.142 | 1.219 | 0.905 | 0.810 | False |
| liquidity | BUY_ONLY | 3 | -0.054 | [-1.057, 0.949] | 0.931 | 3 | -1.053 | 0.000 | 0.524 | 0.810 | False |
| liquidity | SELL_ONLY | 4 | -0.034 | [-1.051, 1.196] | 0.943 | 0 | 0.000 | 0.000 | 0.571 | 0.810 | False |
| liquidity | BOTH | 7 | -0.043 | [-0.892, 0.813] | 0.932 | 3 | -1.053 | 0.000 | 0.619 | 0.810 | False |
| combined | BUY_ONLY | 72 | -0.060 | [-0.304, 0.211] | 0.916 | 96 | 0.163 | 1.287 | 0.048 | 0.810 | False |
| combined | SELL_ONLY | 168 | -0.019 | [-0.181, 0.154] | 0.964 | 14 | -0.563 | 0.334 | 0.762 | 0.810 | False |
| combined | BOTH | 218 | -0.047 | [-0.192, 0.098] | 0.922 | 99 | 0.127 | 1.212 | 0.429 | 0.810 | False |

## Result

Accepted runs: **0 of 21**.

The strongest development result (`trend/BOTH`) has a development PF of 1.60 but only
43 holdout trades and fails minimum-lot feasibility. No run satisfies every gate.
Bootstrap and random-control results are diagnostics, not proof of future returns.
