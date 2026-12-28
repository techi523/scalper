# Headway VOL_75 Research EA

## Status

**Status: NO_VALID_STRATEGY — trading is disabled.**

The current research result is `NO_VALID_STRATEGY` with reason
`MIN_LOT_INFEASIBLE_ON_100_USC; NO_ACCEPTED_STRATEGY`. No strategy passed all
acceptance gates, so the EA must remain disabled. Do not enable live trading.

Current configuration:
- `InpEnableTrading=false`
- `InpAllowDemoOnly=true`
- `InpAllowLiveTrading=false`
- `InpRequireValidatedSelection=true`
- Magic `75112601`, distinct from the preserved gold EA magic `20261205`.

## What this project is

A causal, fail-closed research framework for Headway `VOL_75` on the `Synthetics\VOL_75` path. It is not a trading signal and not a profitable strategy. All strategies are explicitly labeled unproven hypotheses.

## Directory layout

```
Headway_VOL75_EA/
  Experts/VOL75_TradingEA.mq5            # EA entry point; demo-only, master switch OFF
  Include/VOL75/*.mqh                     # market data, risk, entry, exit, trade, structure, regime
  Tests/*.mq5                             # compile-verified MQL5 test suites
  research/*.py                           # backtest, feature, strategy, validation, selection scripts
  tests/test_research.py                  # Python regression tests
  data/raw/*.csv                          # genuine Headway M1/M5/M15 bars
  Results/*.json, *.csv                   # traceable research outputs
  reports/*.md                            # generated evidence reports
  Configuration/*.json                    # canonical selection/risk/strategy config
  Documentation/                          # project documentation
  mql5/VOL75_EA/                          # archived duplicate implementation
```

## Verification

### Python research pipeline
```
python -m unittest discover -s tests -v
python -m compileall -q research tests scripts
python research/run_research.py
python -m research.strategy_selector
```
Observed result: `10 tests OK`, compileall exit `0`, research status
`NO_VALID_STRATEGY`, accepted runs `0`.

### MQL5 compilation
Compile with MetaEditor:
```
"C:\Program Files\Headway MT5 Terminal\MetaEditor64.exe" /compile:Experts\VOL75_TradingEA.mq5 /log:<temp>\VOL75_TradingEA.compile.log
```
Observed result for main EA and all five `Tests\*.mq5` suites: `0 errors, 0 warnings`.
Five MQL5 test suites are compile-verified. Main EA runtime-tested in Strategy Tester with trading disabled; no trading-execution test has been run.

## Safety rules

- No martingale, grid, averaging down, recovery, duplicate entries, or artificial orders.
- Real accounts are blocked: `ACCOUNT_TRADE_MODE_REAL` is rejected.
- Demo-only mode is enforced; live trading input must remain false.
- A valid selection must have `status:"VALIDATED"`, `validated:true`, a non-null
  `selected_strategy`, and `data_sha256` matching the source data.
- Selection JSON parsing is strict; naive substring checks are not used.
- Failed EA initialization skips metadata/risk persistence; single-instance lock is
  ownership-gated so a failed second instance cannot delete another instance's lock.

## License / use

Research only. No financial advice. Past or simulated results do not imply future performance.