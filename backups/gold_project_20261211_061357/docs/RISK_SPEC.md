# Risk-management specification (risk_manager.py, independent of strategies)
Every entry passes `RiskManager.evaluate`, which returns approve/reject with a human-readable reason.
Checks, in order: kill switch / emergency stop; duplicate signal for the same bar; stale tick; invalid stop;
broker minimum stop distance; max spread; max open positions (1); consecutive-loss cooldown (3 losses -> 60 min);
daily equity loss limit (3%); max drawdown from peak equity (15%); position size from equity, stop distance and
tick value, rounded DOWN to lot step; **reject if the minimum lot would exceed the risk budget**; free-margin check.
State (day-start equity, peak equity, loss streak, cooldown, emergency flag) is persisted in SQLite, so a restart cannot
reset limits (tested). No martingale, grid, or post-loss size increase (tested). Execution additionally enforces:
trading_enabled flag, demo-only unless a separate token matches env `LIVE_AUTH_TOKEN`, duplicate-order guard set
BEFORE sending (a failed send cannot be retried into a double order), rejected-order and partial-fill handling.
Defaults live in `config.RiskConfig`; all are adjustable but were chosen conservatively, not optimised.
