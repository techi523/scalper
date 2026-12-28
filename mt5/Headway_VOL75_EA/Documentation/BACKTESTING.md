# Backtesting

## Data

- Primary: `data\raw\VOL_75_M5.csv`, 9,750 usable bars after warmup/dropna.
- SHA-256: `77769898891824ee9c3c640656822d3f763ac65880e5ba48840e6f5a64155388`.
- Bar epoch labels are broker/server time; not independently verified UTC.

## Methodology

- Signals are evaluated on completed bars; entry occurs on the next bar open.
- Features are causal: only closed bars and shifts >= 1 are used.
- Higher-timeframe context is resampled from M5 and shifted so only closed HTF bars
  are available.
- No overlapping trades; next-bar entry.
- Stop-first when SL and TP both touch in one bar.
- Costs: 100 spread points plus 10 slippage points per round turn.
- Minimum lot feasibility uses `0.01` lot stop+spread loss versus the 0.5% risk budget.

## Acceptance gates

- Profit factor > 1.20
- Positive development and holdout net/expectancy
- Maximum account drawdown <= 10%
- At least 100 development trades and 50 holdout trades
- Random control must not outperform development
- No risk violations or look-ahead
- Minimum lot must fit the 0.5% risk budget

## Observed result

- Status: `NO_VALID_STRATEGY`
- Accepted runs: 0
- Best development PF among unaccepted runs: `trend/BOTH` 1.603
- Best holdout PF among unaccepted runs: `pullback/BOTH` 1.544
- Minimum-lot infeasible on `100 USC`; median minimum-lot loss `21.5868 USC`
  versus `0.50 USC` budget.