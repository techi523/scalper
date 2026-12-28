# Project Status

## Current status

**NO_VALID_STRATEGY — trading disabled.**

## Evidence

- Genuine Headway data collected:
  - `VOL_75_M1.csv`: 30,000 bars, 2026-11-20 13:24:00 to 2026-12-11 12:26:00
  - `VOL_75_M5.csv`: 10,000 bars, 2026-11-06 16:20:00 to 2026-12-11 12:35:00
  - `VOL_75_M15.csv`: 5,000 bars, 2026-10-20 07:45:00 to 2026-12-11 12:30:00
- Primary backtest data: `VOL_75_M5.csv`, SHA-256
  `77769898891824ee9c3c640656822d3f763ac65880e5ba48840e6f5a64155388`.
- Full 21-run backtest completed. No run passed acceptance.
- Best observed development results:
  - `trend/BOTH`: 105 dev trades, PF 1.603
  - `trend/BUY_ONLY`: 25 dev trades, PF 2.023
  - `pullback/BOTH`: 108 dev trades, PF 1.082; 50 holdout trades, PF 1.544
  - `combined/BOTH`: 317 full trades, dev PF 0.930, max drawdown 10.57%
- Accepted runs: 0.
- Selection file: `validated:false`, `selected_strategy:null`, `selected_mode:DISABLED`.

## Reason

At `100 USC`, the 0.5% risk budget is `0.50 USC`, while the median minimum-lot
stop+spread loss is `21.5868 USC`. No trade fits the minimum lot and risk cap.
No strategy passed the acceptance gates (PF > 1.20, positive development and
holdout net/expectancy, max drawdown <= 10%, minimum 100 dev and 50 holdout
trades, random-control separation, no risk violations).

## Next steps

Do not enable trading until a validated selection passes every acceptance,
statistical, drawdown, cost, and minimum-lot gate. Current work remaining:
documentation, dependency manifest, independent review, memory update, and packaging.