# Research Methodology

## Scope

The research pipeline evaluates unproven strategy hypotheses on genuine Headway
`VOL_75` M5 bars. Results are not trading advice and no strategy is validated.

## Data

- M1, M5, and M15 bars were collected from Headway.
- M5 is the primary backtest timeframe.
- Features are causal and warmed up; the first 250 bars are dropped.
- Higher-timeframe EMA/bias context is resampled from M5 and shifted by one closed
  HTF bar.

## Strategies evaluated

- Trend, pullback, breakout, mean reversion, price action, liquidity, combined.
- Modes: buy only, sell only, both.
- Random control is included for each strategy/mode and must not beat development.

## Acceptance

- Profit factor > 1.20 on development and holdout.
- Positive development and holdout net/expectancy in R.
- Maximum full-drawdown <= 10%.
- At least 100 development and 50 holdout trades.
- Random control net R below development net R.
- Minimum lot feasible at 100 USC and 0.5% risk.

## Outputs

- `Results\backtest_results.json` — full payload with evaluations and acceptance.
- `Results\backtest_trades.csv` — all simulated trades.
- `Configuration\strategy_selection.json` — fail-closed selection result.
- `reports\BACKTEST_REPORT.md` and `reports\SELECTION_REPORT.md` — human-readable evidence.

## Current outcome

- Status: `NO_VALID_STRATEGY`
- Reason: `MIN_LOT_INFEASIBLE_ON_100_USC; NO_ACCEPTED_STRATEGY`
- Accepted runs: 0
- Trading remains disabled.