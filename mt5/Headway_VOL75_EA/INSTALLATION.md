# Installation

## Prerequisites

- MetaTrader 5 terminal installed for Headway demo.
- MetaEditor 64-bit for MQL5 compilation.
- Python 3 with `pandas` and `numpy` for the research pipeline. `MetaTrader5` is
  only required for the optional tick collector.
- `VOL_75` must be available in Market Watch under `Synthetics\VOL_75`. Do not use
  `VOL_75 (1s)` or other one-second variants.

## Compile the EA

Open `Experts\VOL75_TradingEA.mq5` in MetaEditor and compile. Acceptable result:
`0 errors, 0 warnings`. MetaEditor may return process exit code `1` while the log
says `0 errors, 0 warnings`; trust the log and verify the `.ex5` timestamp/size.

Example command:
```
"C:\Program Files\Headway MT5 Terminal\MetaEditor64.exe" /compile:Experts\VOL75_TradingEA.mq5 /log:%TEMP%\VOL75_TradingEA.compile.log
```

## Run the research pipeline

From the project root:
```
python -m unittest discover -s tests -v
python -m compileall -q research tests scripts
python research/run_research.py
python -m research.strategy_selector
```

Outputs are written to `Results\`, `reports\`, and `Configuration\`. The canonical
selection file is `Configuration\strategy_selection.json`; it is also copied to the
terminal `MQL5\Files` folder if the terminal Files path is available or
`VOL75_TERMINAL_FILES` is set.

## Configuration

Default inputs are intentionally fail-closed:
- `InpEnableTrading=false`
- `InpAllowDemoOnly=true`
- `InpAllowLiveTrading=false`
- `InpAutoSelectStrategy=false` unless a validated selection file is present
- `InpRequireValidatedSelection=true`

Do not change these defaults without a validated selection and explicit demo authorization.