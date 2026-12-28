# Dynamic Scaling Report

Risk sizing uses 0.5% of current equity and the verified 0.01-lot loss for each trade.
At 100 USC the budget is 0.50 USC; the median minimum-lot loss is 21.59 USC, so no trade
executes in the 100 USC models. At the observed 4856.68 USC balance, some 0.01/0.02-lot
positions fit the 0.5% budget.

| Strategy | Mode | Balance | Sizing | Executed | Skipped | Ending | Max DD % |
|---|---:|---:|---|---:|---:|---:|---:|
| breakout | BOTH | 100.00 | dynamic | 0 | 120 | 100.00 | 0.00 |
| breakout | BOTH | 100.00 | dynamic_capacity | 0 | 120 | 100.00 | 0.00 |
| breakout | BOTH | 100.00 | fixed | 0 | 120 | 100.00 | 0.00 |
| breakout | BOTH | 4856.68 | dynamic | 110 | 10 | 4866.74 | 5.95 |
| breakout | BOTH | 4856.68 | dynamic_capacity | 110 | 10 | 4866.74 | 5.95 |
| breakout | BOTH | 4856.68 | fixed | 110 | 10 | 4866.74 | 5.95 |
| breakout | BUY_ONLY | 100.00 | dynamic | 0 | 58 | 100.00 | 0.00 |
| breakout | BUY_ONLY | 100.00 | dynamic_capacity | 0 | 58 | 100.00 | 0.00 |
| breakout | BUY_ONLY | 100.00 | fixed | 0 | 58 | 100.00 | 0.00 |
| breakout | BUY_ONLY | 4856.68 | dynamic | 57 | 1 | 5065.03 | 3.36 |
| breakout | BUY_ONLY | 4856.68 | dynamic_capacity | 57 | 1 | 5065.03 | 3.36 |
| breakout | BUY_ONLY | 4856.68 | fixed | 57 | 1 | 5065.03 | 3.36 |
| breakout | SELL_ONLY | 100.00 | dynamic | 0 | 62 | 100.00 | 0.00 |
| breakout | SELL_ONLY | 100.00 | dynamic_capacity | 0 | 62 | 100.00 | 0.00 |
| breakout | SELL_ONLY | 100.00 | fixed | 0 | 62 | 100.00 | 0.00 |
| breakout | SELL_ONLY | 4856.68 | dynamic | 55 | 7 | 4608.60 | 6.07 |
| breakout | SELL_ONLY | 4856.68 | dynamic_capacity | 55 | 7 | 4608.60 | 6.07 |
| breakout | SELL_ONLY | 4856.68 | fixed | 55 | 7 | 4608.60 | 6.07 |
| combined | BOTH | 100.00 | dynamic | 0 | 317 | 100.00 | 0.00 |
| combined | BOTH | 100.00 | dynamic_capacity | 0 | 317 | 100.00 | 0.00 |
| combined | BOTH | 100.00 | fixed | 0 | 317 | 100.00 | 0.00 |
| combined | BOTH | 4856.68 | dynamic | 197 | 120 | 4965.38 | 7.12 |
| combined | BOTH | 4856.68 | dynamic_capacity | 197 | 120 | 4965.38 | 7.12 |
| combined | BOTH | 4856.68 | fixed | 197 | 120 | 4965.38 | 7.12 |
| combined | BUY_ONLY | 100.00 | dynamic | 0 | 168 | 100.00 | 0.00 |
| combined | BUY_ONLY | 100.00 | dynamic_capacity | 0 | 168 | 100.00 | 0.00 |
| combined | BUY_ONLY | 100.00 | fixed | 0 | 168 | 100.00 | 0.00 |
| combined | BUY_ONLY | 4856.68 | dynamic | 111 | 57 | 5208.55 | 6.75 |
| combined | BUY_ONLY | 4856.68 | dynamic_capacity | 111 | 57 | 5208.55 | 6.75 |
| combined | BUY_ONLY | 4856.68 | fixed | 111 | 57 | 5208.55 | 6.75 |
| combined | SELL_ONLY | 100.00 | dynamic | 0 | 182 | 100.00 | 0.00 |
| combined | SELL_ONLY | 100.00 | dynamic_capacity | 0 | 182 | 100.00 | 0.00 |
| combined | SELL_ONLY | 100.00 | fixed | 0 | 182 | 100.00 | 0.00 |
| combined | SELL_ONLY | 4856.68 | dynamic | 131 | 51 | 4706.59 | 7.92 |
| combined | SELL_ONLY | 4856.68 | dynamic_capacity | 131 | 51 | 4706.59 | 7.92 |
| combined | SELL_ONLY | 4856.68 | fixed | 131 | 51 | 4706.59 | 7.92 |
| liquidity | BOTH | 100.00 | dynamic | 0 | 10 | 100.00 | 0.00 |
| liquidity | BOTH | 100.00 | dynamic_capacity | 0 | 10 | 100.00 | 0.00 |
| liquidity | BOTH | 100.00 | fixed | 0 | 10 | 100.00 | 0.00 |
| liquidity | BOTH | 4856.68 | dynamic | 9 | 1 | 4803.54 | 1.43 |
| liquidity | BOTH | 4856.68 | dynamic_capacity | 9 | 1 | 4803.54 | 1.43 |
| liquidity | BOTH | 4856.68 | fixed | 9 | 1 | 4803.54 | 1.43 |
| liquidity | BUY_ONLY | 100.00 | dynamic | 0 | 6 | 100.00 | 0.00 |
| liquidity | BUY_ONLY | 100.00 | dynamic_capacity | 0 | 6 | 100.00 | 0.00 |
| liquidity | BUY_ONLY | 100.00 | fixed | 0 | 6 | 100.00 | 0.00 |
| liquidity | BUY_ONLY | 4856.68 | dynamic | 5 | 1 | 4808.05 | 1.42 |
| liquidity | BUY_ONLY | 4856.68 | dynamic_capacity | 5 | 1 | 4808.05 | 1.42 |
| liquidity | BUY_ONLY | 4856.68 | fixed | 5 | 1 | 4808.05 | 1.42 |
| liquidity | SELL_ONLY | 100.00 | dynamic | 0 | 4 | 100.00 | 0.00 |
| liquidity | SELL_ONLY | 100.00 | dynamic_capacity | 0 | 4 | 100.00 | 0.00 |
| liquidity | SELL_ONLY | 100.00 | fixed | 0 | 4 | 100.00 | 0.00 |
| liquidity | SELL_ONLY | 4856.68 | dynamic | 4 | 0 | 4852.17 | 0.50 |
| liquidity | SELL_ONLY | 4856.68 | dynamic_capacity | 4 | 0 | 4852.17 | 0.50 |
| liquidity | SELL_ONLY | 4856.68 | fixed | 4 | 0 | 4852.17 | 0.50 |
| meanrev | BOTH | 100.00 | dynamic | 0 | 88 | 100.00 | 0.00 |
| meanrev | BOTH | 100.00 | dynamic_capacity | 0 | 88 | 100.00 | 0.00 |
| meanrev | BOTH | 100.00 | fixed | 0 | 88 | 100.00 | 0.00 |
| meanrev | BOTH | 4856.68 | dynamic | 84 | 4 | 4533.22 | 10.69 |
| meanrev | BOTH | 4856.68 | dynamic_capacity | 84 | 4 | 4533.22 | 10.69 |
| meanrev | BOTH | 4856.68 | fixed | 84 | 4 | 4533.22 | 10.69 |
| meanrev | BUY_ONLY | 100.00 | dynamic | 0 | 42 | 100.00 | 0.00 |
| meanrev | BUY_ONLY | 100.00 | dynamic_capacity | 0 | 42 | 100.00 | 0.00 |
| meanrev | BUY_ONLY | 100.00 | fixed | 0 | 42 | 100.00 | 0.00 |
| meanrev | BUY_ONLY | 4856.68 | dynamic | 40 | 2 | 4762.60 | 5.51 |
| meanrev | BUY_ONLY | 4856.68 | dynamic_capacity | 40 | 2 | 4762.60 | 5.51 |
| meanrev | BUY_ONLY | 4856.68 | fixed | 40 | 2 | 4762.60 | 5.51 |
| meanrev | SELL_ONLY | 100.00 | dynamic | 0 | 46 | 100.00 | 0.00 |
| meanrev | SELL_ONLY | 100.00 | dynamic_capacity | 0 | 46 | 100.00 | 0.00 |
| meanrev | SELL_ONLY | 100.00 | fixed | 0 | 46 | 100.00 | 0.00 |
| meanrev | SELL_ONLY | 4856.68 | dynamic | 46 | 0 | 4599.66 | 6.97 |
| meanrev | SELL_ONLY | 4856.68 | dynamic_capacity | 46 | 0 | 4599.66 | 6.97 |
| meanrev | SELL_ONLY | 4856.68 | fixed | 46 | 0 | 4599.66 | 6.97 |
| priceaction | BOTH | 100.00 | dynamic | 0 | 106 | 100.00 | 0.00 |
| priceaction | BOTH | 100.00 | dynamic_capacity | 0 | 106 | 100.00 | 0.00 |
| priceaction | BOTH | 100.00 | fixed | 0 | 106 | 100.00 | 0.00 |
| priceaction | BOTH | 4856.68 | dynamic | 103 | 3 | 4778.41 | 5.78 |
| priceaction | BOTH | 4856.68 | dynamic_capacity | 103 | 3 | 4778.41 | 5.78 |
| priceaction | BOTH | 4856.68 | fixed | 103 | 3 | 4778.41 | 5.78 |
| priceaction | BUY_ONLY | 100.00 | dynamic | 0 | 49 | 100.00 | 0.00 |
| priceaction | BUY_ONLY | 100.00 | dynamic_capacity | 0 | 49 | 100.00 | 0.00 |
| priceaction | BUY_ONLY | 100.00 | fixed | 0 | 49 | 100.00 | 0.00 |
| priceaction | BUY_ONLY | 4856.68 | dynamic | 49 | 0 | 4813.53 | 5.06 |
| priceaction | BUY_ONLY | 4856.68 | dynamic_capacity | 49 | 0 | 4813.53 | 5.06 |
| priceaction | BUY_ONLY | 4856.68 | fixed | 49 | 0 | 4813.53 | 5.06 |
| priceaction | SELL_ONLY | 100.00 | dynamic | 0 | 57 | 100.00 | 0.00 |
| priceaction | SELL_ONLY | 100.00 | dynamic_capacity | 0 | 57 | 100.00 | 0.00 |
| priceaction | SELL_ONLY | 100.00 | fixed | 0 | 57 | 100.00 | 0.00 |
| priceaction | SELL_ONLY | 4856.68 | dynamic | 57 | 0 | 4818.87 | 2.85 |
| priceaction | SELL_ONLY | 4856.68 | dynamic_capacity | 57 | 0 | 4818.87 | 2.85 |
| priceaction | SELL_ONLY | 4856.68 | fixed | 57 | 0 | 4818.87 | 2.85 |
| pullback | BOTH | 100.00 | dynamic | 0 | 158 | 100.00 | 0.00 |
| pullback | BOTH | 100.00 | dynamic_capacity | 0 | 158 | 100.00 | 0.00 |
| pullback | BOTH | 100.00 | fixed | 0 | 158 | 100.00 | 0.00 |
| pullback | BOTH | 4856.68 | dynamic | 112 | 46 | 5180.44 | 4.36 |
| pullback | BOTH | 4856.68 | dynamic_capacity | 112 | 46 | 5180.44 | 4.36 |
| pullback | BOTH | 4856.68 | fixed | 112 | 46 | 5180.44 | 4.36 |
| pullback | BUY_ONLY | 100.00 | dynamic | 0 | 75 | 100.00 | 0.00 |
| pullback | BUY_ONLY | 100.00 | dynamic_capacity | 0 | 75 | 100.00 | 0.00 |
| pullback | BUY_ONLY | 100.00 | fixed | 0 | 75 | 100.00 | 0.00 |
| pullback | BUY_ONLY | 4856.68 | dynamic | 49 | 26 | 4997.66 | 2.21 |
| pullback | BUY_ONLY | 4856.68 | dynamic_capacity | 49 | 26 | 4997.66 | 2.21 |
| pullback | BUY_ONLY | 4856.68 | fixed | 49 | 26 | 4997.66 | 2.21 |
| pullback | SELL_ONLY | 100.00 | dynamic | 0 | 83 | 100.00 | 0.00 |
| pullback | SELL_ONLY | 100.00 | dynamic_capacity | 0 | 83 | 100.00 | 0.00 |
| pullback | SELL_ONLY | 100.00 | fixed | 0 | 83 | 100.00 | 0.00 |
| pullback | SELL_ONLY | 4856.68 | dynamic | 60 | 23 | 5043.77 | 2.60 |
| pullback | SELL_ONLY | 4856.68 | dynamic_capacity | 60 | 23 | 5043.77 | 2.60 |
| pullback | SELL_ONLY | 4856.68 | fixed | 60 | 23 | 5043.77 | 2.60 |
| trend | BOTH | 100.00 | dynamic | 0 | 148 | 100.00 | 0.00 |
| trend | BOTH | 100.00 | dynamic_capacity | 0 | 148 | 100.00 | 0.00 |
| trend | BOTH | 100.00 | fixed | 0 | 148 | 100.00 | 0.00 |
| trend | BOTH | 4856.68 | dynamic | 63 | 85 | 5252.88 | 1.62 |
| trend | BOTH | 4856.68 | dynamic_capacity | 63 | 85 | 5252.88 | 1.62 |
| trend | BOTH | 4856.68 | fixed | 63 | 85 | 5252.88 | 1.62 |
| trend | BUY_ONLY | 100.00 | dynamic | 0 | 68 | 100.00 | 0.00 |
| trend | BUY_ONLY | 100.00 | dynamic_capacity | 0 | 68 | 100.00 | 0.00 |
| trend | BUY_ONLY | 100.00 | fixed | 0 | 68 | 100.00 | 0.00 |
| trend | BUY_ONLY | 4856.68 | dynamic | 23 | 45 | 4999.80 | 1.67 |
| trend | BUY_ONLY | 4856.68 | dynamic_capacity | 23 | 45 | 4999.80 | 1.67 |
| trend | BUY_ONLY | 4856.68 | fixed | 23 | 45 | 4999.80 | 1.67 |
| trend | SELL_ONLY | 100.00 | dynamic | 0 | 80 | 100.00 | 0.00 |
| trend | SELL_ONLY | 100.00 | dynamic_capacity | 0 | 80 | 100.00 | 0.00 |
| trend | SELL_ONLY | 100.00 | fixed | 0 | 80 | 100.00 | 0.00 |
| trend | SELL_ONLY | 4856.68 | dynamic | 38 | 42 | 5133.33 | 1.54 |
| trend | SELL_ONLY | 4856.68 | dynamic_capacity | 38 | 42 | 5133.33 | 1.54 |
| trend | SELL_ONLY | 4856.68 | fixed | 38 | 42 | 5133.33 | 1.54 |

## Safety

Capacity multipliers never create artificial signals. The EA's capacity scaler is gated on a
validated selection, and no validated selection exists. Per-trade volume remains bounded by
the 0.5% risk budget and the hard 1% cap.
