# Gold (XAU/USD) scalping bot: MT5 / Python / Headway demo

**Status: improved tradability config demonstrated on 17 months of real XAUUSD M5 data (positive in all 5 quarterly segments), but NO acceptance-criteria pass and NO forward guarantee.**
Trading is disabled by default. Nothing here is evidence of future profitability.

## Setup
```
python -m venv .venv && .venv\Scripts\activate        # Windows (MT5 package is Windows-only)
pip install -r requirements.txt
python -m unittest discover -s tests -t .             # 41 tests; run before anything else
python run_research.py --csv XAUUSD_M5.csv            # REAL evaluation on your MT5 export
```
CSV columns: `time,open,high,low,close,spread` (spread in points; export from MT5 via `copy_rates_range`).
Credentials: environment variables `MT5_LOGIN`, `MT5_PASSWORD`, `MT5_SERVER`. Never put them in code.

## Production tradability config (evidence-based, see reports/tune_report.txt)
- **Session hours 07-12 broker server time** (all other sessions lose after costs).
- **Retest-limit entries** instead of market orders: signal on a closed bar, pending order at a
  structural level (EMA for pullbacks, broken range edge for breakouts, Bollinger band for mean
  reversion), 6-bar lifetime, cancelled if the stop side is touched first (backtester: `entry_style="limit"`.
  Live: `run_once` handles fill / cancel / expiry through `ExecutionEngine.place_limit`).
- **4-bar minimum gap between entries** (anti-churn) and **spread <= 0.15 * ATR** filter.
- Default strategy parameters unchanged — walk-forward OOS showed parameter search adds nothing.
- Benchmark on 100k real M5 bars (2025-05-22 → 2026-10-20, research sizing): default 38.8% WR /
  PF 0.91, expectancy −0.05R → production 42-43% WR, PF 1.06-1.09, expectancy +0.04...+0.06R,
  quarterly expectancy −0.011/+0.004/+0.083/+0.077/+0.021 R, max segment drawdown < 10%.
  Honest state: 3/5 quarters positive; still FAILS the strict acceptance criteria.

## What the sell-side costs did (and how they're handled)
- Live and backtest now use the SAME cost model: spread + 2 × `expected_slippage` + commission
  (`RiskConfig.expected_slippage_points`). Live slippage assumption was inconsistent before.
- Optional relative spread filter: skip signals when decision-bar spread > N × ATR (`max_spread_frac_atr`).
- Small accounts must trade the **cent contract** (`XAUUSDc`, 1 oz/lot - specs read live from MT5):
  the standard contract's minimum lot risks far more than any sane risk budget at $10-80 equity.

## Layout
config, logger, state (SQLite), broker_specs (incl. cent-contract specs), mt5_connector (real + mock,
pending limit orders + SL modification), indicators, market_regime, strategy_engine (baseline + A/B/C),
risk_manager, execution_engine, trade_manager (time exit + breakeven + ATR trailing, never widens a stop),
news_filter, backtester (market + pending-limit entries, anti-churn, spread filter), optimizer,
performance (metrics, Monte Carlo, acceptance criteria), run_research, tune (two-half robust tuning),
stability (quarterly check), diag (conditional loss diagnostics), main, dashboard (static HTML), tests/, docs/.

## Emergency stop
Create a file named `KILL` in the working directory (or call `RiskManager.emergency_stop()`).
All new entries halt at the next cycle; pending orders cancel; existing positions keep their server-side SL/TP.
