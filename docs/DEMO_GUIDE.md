# Demo deployment guide
1. On Windows with MT5 installed and logged in to a Headway **demo** account, set MT5_LOGIN/MT5_PASSWORD/MT5_SERVER.
2. Confirm the symbol name in Market Watch (may be `XAUUSD`, `XAUUSDm`, ...) and set `BotConfig.symbol`.
3. Run `python -m unittest discover -s tests -t .`. All must pass.
4. Export >= 6 months of M5 data with spreads; run `python run_research.py --csv ...`. Read the acceptance verdict.
   **If it says FAIL, do not enable order placement.**
5. Dry run first (default): `python main.py` logs every decision and rejection reason to `decisions.jsonl`; run `python dashboard.py` and open `reports/dashboard.html`.
6. Only after steps 4-5 look sane, set `trading_enabled=True` (demo). Verify the filling mode (`ORDER_FILLING_*`) works for your symbol; `MT5Connector` is untested against a real terminal.
7. Collect at least 100 demo trades and compare with backtest expectancy before drawing any conclusion.
8. Live trading needs `demo_only=False`, a token in config AND matching env `LIVE_AUTH_TOKEN`. Do not do this on the evidence of a backtest.
Shutdown: Ctrl+C stops new orders; open positions retain server-side SL/TP. Emergency: create file `KILL`.
