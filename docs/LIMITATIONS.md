# Known limitations and unresolved risks
- **No real-data results exist.** All numbers in reports/ are synthetic pipeline checks. Real MT5 history has not been tested.
- `MT5Connector` and order filling modes are untested against a real terminal; broker specs are assumed, not verified.
- Not built: ML stage (the rule-based baseline has not earned it), full parameter-sensitivity report (only a neighbour-stability score), MACD/ROC/Keltner/VWAP/S-R evaluation, swap costs, rejected-order simulation in backtests, Streamlit (dashboard is static HTML).
- Backtest intrabar order is unknown: SL-first on ties is conservative but approximate. Slippage is a fixed assumption; real gold slippage spikes around news.
- Walk-forward folds on small samples are noisy: one fold showed +0.58R on 17 trades on pure noise. Treat any single fold with suspicion.
- Acceptance thresholds were fixed before optimisation; they are judgment calls, not guarantees.
- News filter has no bundled data source. Commission defaults to 0; set it from your account type.
- Stage 7 (demo evidence) requires you running it for weeks.
