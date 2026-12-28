# Known Limitations

## System limitations

- Direct H1/H4 history requests hang on this installation. Research uses M5 bars
  resampled to HTF context. The EA still calls H1/H4 directly; live/runtime HTF
  behavior is unverified.
- MT5 tester margin reporting for this Headway cent account is unreliable.
  Tester margin is not valid evidence of live feasibility.
- `time_utc_label` and bar epoch labels are broker/server timestamps, not
  independently verified UTC.

## Verification limitations

- Five MQL5 test suites are compile-verified (`0 errors, 0 warnings`); they are not runtime-executed.
- Main EA runtime-tested in Strategy Tester on `VOL_75` with Every Tick Based on Real Ticks and trading disabled;
  `VOL75_TradingEA` + all tests compile clean; no trading-execution test has been run.
- A bounded genuine-tick collector test succeeded; no project tick dataset is packaged.
  Every Tick Based on Real Ticks Strategy Tester testing is not completed.
- No live orders have been sent. No live trading is authorized.

## Symbol/account limitations

- Symbol: `VOL_75`, path `Synthetics\VOL_75`. Reject `VOL_75 (1s)`.
- Currency: `USC`; `1 USC = $0.01`. Do not treat `100 USC` as `$100`.
- Minimum lot `0.01` makes the `100 USC` research budget infeasible at 0.5% risk.
- Current observed balance `4856.68 USC` is feasible for some trades, but no
  strategy passed acceptance.

## Scope

- No martingale, grid, averaging down, recovery, duplicate entries, or artificial orders.
- Real accounts are blocked; live trading input remains false.
- This is research software, not a trading signal.