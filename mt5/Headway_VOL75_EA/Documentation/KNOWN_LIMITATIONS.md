# Known Limitations

- Direct H1/H4 history requests hang on this installation. Research uses M5-resampled
  HTF context; EA direct H1/H4 runtime behavior is unverified.
- Five MQL5 test suites are compile-verified; main EA runtime-tested in Strategy Tester with trading disabled.
  No trading-execution test has been run.
- A bounded genuine-tick collector test succeeded; no project tick dataset is packaged.
  Every Tick Based on Real Ticks Strategy Tester testing is not completed.
- `time_utc_label` is broker/server time, not independently verified UTC.
- MT5 tester margin reporting for this Headway cent account is unreliable.
- Minimum lot `0.01` makes the `100 USC` research budget infeasible at 0.5% risk.
- No live orders have been sent; no live trading is authorized.