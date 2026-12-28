# Volatility and Regime Report

Regime labels are calculated from the same causal feature file used by the backtest.
They are descriptive buckets, not validated regime-specific permissions.

## Volatility classes

| Strategy | Mode | Vol class | Trades | Net R | PF | Expectancy R |
|---|---:|---|---:|---:|---:|---:|
| breakout | BOTH | EXTREME | 18 | 3.61 | 1.381 | 0.201 |
| breakout | BOTH | HIGH | 17 | 5.90 | 1.506 | 0.347 |
| breakout | BOTH | LOW | 27 | -7.21 | 0.662 | -0.267 |
| breakout | BOTH | NORMAL | 58 | -2.00 | 0.952 | -0.035 |
| breakout | BUY_ONLY | EXTREME | 9 | 3.10 | 1.739 | 0.344 |
| breakout | BUY_ONLY | HIGH | 5 | 6.82 | 4.235 | 1.363 |
| breakout | BUY_ONLY | LOW | 15 | -2.49 | 0.766 | -0.166 |
| breakout | BUY_ONLY | NORMAL | 29 | 0.17 | 1.009 | 0.006 |
| breakout | SELL_ONLY | EXTREME | 9 | 0.51 | 1.096 | 0.057 |
| breakout | SELL_ONLY | HIGH | 12 | -0.91 | 0.904 | -0.076 |
| breakout | SELL_ONLY | LOW | 12 | -4.73 | 0.558 | -0.394 |
| breakout | SELL_ONLY | NORMAL | 29 | -2.18 | 0.898 | -0.075 |
| combined | BOTH | EXTREME | 36 | -11.10 | 0.527 | -0.308 |
| combined | BOTH | HIGH | 50 | -2.03 | 0.930 | -0.041 |
| combined | BOTH | LOW | 72 | 2.47 | 1.053 | 0.034 |
| combined | BOTH | NORMAL | 159 | 12.91 | 1.135 | 0.081 |
| combined | BUY_ONLY | EXTREME | 17 | 0.75 | 1.089 | 0.044 |
| combined | BUY_ONLY | HIGH | 23 | -0.85 | 0.940 | -0.037 |
| combined | BUY_ONLY | LOW | 43 | -9.72 | 0.694 | -0.226 |
| combined | BUY_ONLY | NORMAL | 85 | 21.18 | 1.455 | 0.249 |
| combined | SELL_ONLY | EXTREME | 24 | -13.36 | 0.277 | -0.557 |
| combined | SELL_ONLY | HIGH | 30 | -4.34 | 0.761 | -0.145 |
| combined | SELL_ONLY | LOW | 34 | 9.84 | 1.515 | 0.289 |
| combined | SELL_ONLY | NORMAL | 94 | -3.13 | 0.949 | -0.033 |
| liquidity | BOTH | EXTREME | 2 | -2.12 | 0.000 | -1.058 |
| liquidity | BOTH | HIGH | 2 | -1.03 | 0.020 | -0.514 |
| liquidity | BOTH | NORMAL | 6 | -0.31 | 0.925 | -0.052 |
| liquidity | BUY_ONLY | EXTREME | 1 | -1.07 | 0.000 | -1.065 |
| liquidity | BUY_ONLY | HIGH | 1 | -1.05 | 0.000 | -1.050 |
| liquidity | BUY_ONLY | NORMAL | 4 | -1.21 | 0.617 | -0.301 |
| liquidity | SELL_ONLY | EXTREME | 1 | -1.05 | 0.000 | -1.050 |
| liquidity | SELL_ONLY | HIGH | 1 | 0.02 | 999.000 | 0.022 |
| liquidity | SELL_ONLY | NORMAL | 2 | 0.89 | 1.845 | 0.446 |
| meanrev | BOTH | EXTREME | 13 | -2.40 | 0.721 | -0.185 |
| meanrev | BOTH | HIGH | 10 | -4.53 | 0.466 | -0.453 |
| meanrev | BOTH | LOW | 20 | -5.69 | 0.643 | -0.284 |
| meanrev | BOTH | NORMAL | 45 | -1.60 | 0.950 | -0.036 |
| meanrev | BUY_ONLY | EXTREME | 8 | -0.46 | 0.913 | -0.057 |
| meanrev | BUY_ONLY | HIGH | 6 | -3.30 | 0.380 | -0.551 |
| meanrev | BUY_ONLY | LOW | 12 | -6.57 | 0.380 | -0.548 |
| meanrev | BUY_ONLY | NORMAL | 16 | 7.15 | 1.840 | 0.447 |
| meanrev | SELL_ONLY | EXTREME | 5 | -1.94 | 0.416 | -0.388 |
| meanrev | SELL_ONLY | HIGH | 4 | -1.23 | 0.611 | -0.307 |
| meanrev | SELL_ONLY | LOW | 8 | 0.88 | 1.165 | 0.110 |
| meanrev | SELL_ONLY | NORMAL | 29 | -8.75 | 0.625 | -0.302 |
| priceaction | BOTH | EXTREME | 9 | -9.53 | 0.000 | -1.058 |
| priceaction | BOTH | HIGH | 22 | 5.70 | 1.481 | 0.259 |
| priceaction | BOTH | LOW | 30 | 3.87 | 1.200 | 0.129 |
| priceaction | BOTH | NORMAL | 45 | -2.82 | 0.911 | -0.063 |
| priceaction | BUY_ONLY | EXTREME | 4 | -4.23 | 0.000 | -1.058 |
| priceaction | BUY_ONLY | HIGH | 12 | 5.36 | 1.846 | 0.446 |
| priceaction | BUY_ONLY | LOW | 14 | -2.92 | 0.726 | -0.209 |
| priceaction | BUY_ONLY | NORMAL | 19 | -2.13 | 0.845 | -0.112 |
| priceaction | SELL_ONLY | EXTREME | 5 | -5.29 | 0.000 | -1.059 |
| priceaction | SELL_ONLY | HIGH | 10 | 0.35 | 1.063 | 0.035 |
| priceaction | SELL_ONLY | LOW | 16 | 6.79 | 1.787 | 0.424 |
| priceaction | SELL_ONLY | NORMAL | 26 | -0.69 | 0.962 | -0.026 |
| pullback | BOTH | EXTREME | 20 | -9.25 | 0.414 | -0.463 |
| pullback | BOTH | HIGH | 25 | -2.37 | 0.855 | -0.095 |
| pullback | BOTH | LOW | 44 | 8.93 | 1.351 | 0.203 |
| pullback | BOTH | NORMAL | 69 | 22.46 | 1.639 | 0.326 |
| pullback | BUY_ONLY | EXTREME | 6 | -0.30 | 0.929 | -0.049 |
| pullback | BUY_ONLY | HIGH | 14 | 2.53 | 1.334 | 0.181 |
| pullback | BUY_ONLY | LOW | 24 | -1.50 | 0.906 | -0.062 |
| pullback | BUY_ONLY | NORMAL | 31 | 15.01 | 2.021 | 0.484 |
| pullback | SELL_ONLY | EXTREME | 14 | -8.96 | 0.228 | -0.640 |
| pullback | SELL_ONLY | HIGH | 11 | -4.91 | 0.444 | -0.446 |
| pullback | SELL_ONLY | LOW | 20 | 10.43 | 2.087 | 0.521 |
| pullback | SELL_ONLY | NORMAL | 38 | 7.45 | 1.365 | 0.196 |
| trend | BOTH | EXTREME | 19 | 3.94 | 1.717 | 0.208 |
| trend | BOTH | HIGH | 23 | 3.20 | 1.299 | 0.139 |
| trend | BOTH | LOW | 34 | 18.20 | 2.264 | 0.535 |
| trend | BOTH | NORMAL | 72 | 11.99 | 1.327 | 0.167 |
| trend | BUY_ONLY | EXTREME | 8 | 5.62 | 999.000 | 0.702 |
| trend | BUY_ONLY | HIGH | 6 | 1.09 | 1.479 | 0.182 |
| trend | BUY_ONLY | LOW | 18 | 4.38 | 1.477 | 0.243 |
| trend | BUY_ONLY | NORMAL | 36 | 7.60 | 1.419 | 0.211 |
| trend | SELL_ONLY | EXTREME | 11 | -1.67 | 0.695 | -0.152 |
| trend | SELL_ONLY | HIGH | 17 | 2.11 | 1.251 | 0.124 |
| trend | SELL_ONLY | LOW | 16 | 13.82 | 3.649 | 0.864 |
| trend | SELL_ONLY | NORMAL | 36 | 4.39 | 1.236 | 0.122 |

## Trend/range regimes

| Strategy | Mode | Regime | Trades | Net R | PF | Expectancy R |
|---|---:|---|---:|---:|---:|---:|
| breakout | BOTH | RANGE | 13 | -3.50 | 0.634 | -0.269 |
| breakout | BOTH | TRANSITION | 11 | -2.99 | 0.648 | -0.272 |
| breakout | BOTH | TREND_DOWN | 45 | -2.12 | 0.938 | -0.047 |
| breakout | BOTH | TREND_UP | 38 | 6.11 | 1.240 | 0.161 |
| breakout | BOTH | VOLATILE | 13 | 2.80 | 1.442 | 0.215 |
| breakout | BUY_ONLY | RANGE | 9 | -2.77 | 0.564 | -0.307 |
| breakout | BUY_ONLY | TRANSITION | 4 | 2.75 | 2.284 | 0.687 |
| breakout | BUY_ONLY | TREND_UP | 38 | 6.11 | 1.240 | 0.161 |
| breakout | BUY_ONLY | VOLATILE | 7 | 1.52 | 1.482 | 0.217 |
| breakout | SELL_ONLY | RANGE | 4 | -0.73 | 0.771 | -0.184 |
| breakout | SELL_ONLY | TRANSITION | 7 | -5.74 | 0.097 | -0.820 |
| breakout | SELL_ONLY | TREND_DOWN | 45 | -2.12 | 0.938 | -0.047 |
| breakout | SELL_ONLY | VOLATILE | 6 | 1.28 | 1.403 | 0.214 |
| combined | BOTH | RANGE | 39 | -1.70 | 0.935 | -0.043 |
| combined | BOTH | TRANSITION | 78 | -1.88 | 0.963 | -0.024 |
| combined | BOTH | TREND_DOWN | 87 | 2.65 | 1.051 | 0.030 |
| combined | BOTH | TREND_UP | 88 | 7.04 | 1.140 | 0.080 |
| combined | BOTH | VOLATILE | 25 | -3.88 | 0.741 | -0.155 |
| combined | BUY_ONLY | RANGE | 17 | 0.17 | 1.015 | 0.010 |
| combined | BUY_ONLY | TRANSITION | 38 | 2.44 | 1.101 | 0.064 |
| combined | BUY_ONLY | TREND_DOWN | 35 | -11.70 | 0.577 | -0.334 |
| combined | BUY_ONLY | TREND_UP | 65 | 18.35 | 1.592 | 0.282 |
| combined | BUY_ONLY | VOLATILE | 13 | 2.10 | 1.333 | 0.162 |
| combined | SELL_ONLY | RANGE | 20 | 0.24 | 1.019 | 0.012 |
| combined | SELL_ONLY | TRANSITION | 42 | -6.44 | 0.776 | -0.153 |
| combined | SELL_ONLY | TREND_DOWN | 63 | 12.28 | 1.380 | 0.195 |
| combined | SELL_ONLY | TREND_UP | 42 | -10.76 | 0.664 | -0.256 |
| combined | SELL_ONLY | VOLATILE | 15 | -6.30 | 0.424 | -0.420 |
| liquidity | BOTH | RANGE | 1 | -1.05 | 0.000 | -1.050 |
| liquidity | BOTH | TRANSITION | 5 | 1.82 | 1.867 | 0.363 |
| liquidity | BOTH | TREND_DOWN | 2 | -2.11 | 0.000 | -1.054 |
| liquidity | BOTH | VOLATILE | 2 | -2.12 | 0.000 | -1.058 |
| liquidity | BUY_ONLY | RANGE | 1 | -1.05 | 0.000 | -1.050 |
| liquidity | BUY_ONLY | TRANSITION | 2 | 0.90 | 1.868 | 0.452 |
| liquidity | BUY_ONLY | TREND_DOWN | 2 | -2.11 | 0.000 | -1.054 |
| liquidity | BUY_ONLY | VOLATILE | 1 | -1.07 | 0.000 | -1.065 |
| liquidity | SELL_ONLY | TRANSITION | 3 | 0.91 | 1.865 | 0.304 |
| liquidity | SELL_ONLY | VOLATILE | 1 | -1.05 | 0.000 | -1.050 |
| meanrev | BOTH | RANGE | 1 | -1.07 | 0.000 | -1.069 |
| meanrev | BOTH | TRANSITION | 18 | -6.95 | 0.532 | -0.386 |
| meanrev | BOTH | TREND_DOWN | 28 | -3.97 | 0.803 | -0.142 |
| meanrev | BOTH | TREND_UP | 35 | -4.80 | 0.813 | -0.137 |
| meanrev | BOTH | VOLATILE | 6 | 2.57 | 1.813 | 0.428 |
| meanrev | BUY_ONLY | TRANSITION | 9 | -0.40 | 0.937 | -0.044 |
| meanrev | BUY_ONLY | TREND_DOWN | 28 | -3.97 | 0.803 | -0.142 |
| meanrev | BUY_ONLY | VOLATILE | 5 | 1.19 | 1.375 | 0.237 |
| meanrev | SELL_ONLY | RANGE | 1 | -1.07 | 0.000 | -1.069 |
| meanrev | SELL_ONLY | TRANSITION | 9 | -6.55 | 0.227 | -0.728 |
| meanrev | SELL_ONLY | TREND_UP | 35 | -4.80 | 0.813 | -0.137 |
| meanrev | SELL_ONLY | VOLATILE | 1 | 1.38 | 999.000 | 1.384 |
| priceaction | BOTH | RANGE | 18 | 1.84 | 1.157 | 0.102 |
| priceaction | BOTH | TRANSITION | 53 | 8.35 | 1.258 | 0.158 |
| priceaction | BOTH | TREND_DOWN | 13 | -1.85 | 0.806 | -0.143 |
| priceaction | BOTH | TREND_UP | 16 | -4.77 | 0.619 | -0.298 |
| priceaction | BOTH | VOLATILE | 6 | -6.34 | 0.000 | -1.057 |
| priceaction | BUY_ONLY | RANGE | 11 | -5.66 | 0.407 | -0.515 |
| priceaction | BUY_ONLY | TRANSITION | 22 | 6.71 | 1.527 | 0.305 |
| priceaction | BUY_ONLY | TREND_DOWN | 9 | -3.57 | 0.520 | -0.397 |
| priceaction | BUY_ONLY | TREND_UP | 5 | 0.71 | 1.223 | 0.142 |
| priceaction | BUY_ONLY | VOLATILE | 2 | -2.11 | 0.000 | -1.057 |
| priceaction | SELL_ONLY | RANGE | 7 | 7.50 | 4.526 | 1.071 |
| priceaction | SELL_ONLY | TRANSITION | 31 | 1.64 | 1.084 | 0.053 |
| priceaction | SELL_ONLY | TREND_DOWN | 4 | 1.72 | 1.804 | 0.429 |
| priceaction | SELL_ONLY | TREND_UP | 11 | -5.47 | 0.414 | -0.498 |
| priceaction | SELL_ONLY | VOLATILE | 4 | -4.23 | 0.000 | -1.057 |
| pullback | BOTH | RANGE | 21 | 7.66 | 1.813 | 0.365 |
| pullback | BOTH | TRANSITION | 49 | 2.87 | 1.099 | 0.059 |
| pullback | BOTH | TREND_DOWN | 37 | 4.32 | 1.189 | 0.117 |
| pullback | BOTH | TREND_UP | 38 | 9.57 | 1.452 | 0.252 |
| pullback | BOTH | VOLATILE | 13 | -4.65 | 0.558 | -0.357 |
| pullback | BUY_ONLY | RANGE | 11 | 7.17 | 2.714 | 0.652 |
| pullback | BUY_ONLY | TRANSITION | 20 | -0.68 | 0.947 | -0.034 |
| pullback | BUY_ONLY | TREND_UP | 38 | 9.57 | 1.452 | 0.252 |
| pullback | BUY_ONLY | VOLATILE | 6 | -0.30 | 0.929 | -0.049 |
| pullback | SELL_ONLY | RANGE | 10 | 0.50 | 1.094 | 0.050 |
| pullback | SELL_ONLY | TRANSITION | 29 | 3.56 | 1.221 | 0.123 |
| pullback | SELL_ONLY | TREND_DOWN | 37 | 4.32 | 1.189 | 0.117 |
| pullback | SELL_ONLY | VOLATILE | 7 | -4.35 | 0.310 | -0.621 |
| trend | BOTH | TREND_DOWN | 71 | 19.66 | 1.591 | 0.277 |
| trend | BOTH | TREND_UP | 62 | 13.90 | 1.470 | 0.224 |
| trend | BOTH | VOLATILE | 15 | 3.77 | 1.846 | 0.252 |
| trend | BUY_ONLY | TREND_UP | 62 | 13.90 | 1.470 | 0.224 |
| trend | BUY_ONLY | VOLATILE | 6 | 4.79 | 999.000 | 0.799 |
| trend | SELL_ONLY | TREND_DOWN | 71 | 19.66 | 1.591 | 0.277 |
| trend | SELL_ONLY | VOLATILE | 9 | -1.02 | 0.772 | -0.113 |

## Interpretation

No regime bucket has enough independent validation to authorize a regime-specific strategy.
The table is exploratory because the overall run already fails sample, cost and minimum-lot
gates, and the regime slices are smaller than the full samples.
