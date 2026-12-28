# Risk Management

## Policy

- Per-trade risk: 0.5% of equity
- Hard per-trade cap: 1%
- Daily loss limit: 2%
- Peak drawdown kill switch: 10%
- Initial open positions: 1
- Research capacity ceiling: 5
- Aggregate open-risk cap: 1.5%
- Maximum initial margin usage: 20% of equity
- Minimum margin level: 300%
- Minimum free-margin reserve: 50% of equity

## Controls

- `InpEnableTrading` defaults false; real accounts are blocked.
- `InpAllowDemoOnly` defaults true; live trading input must remain false.
- Selection is required to be validated before auto-selection can enable strategies.
- `CalculateVolume()` rejects invalid entry/stop/spread, stops inside spread/stops
  level, and volumes below the risk budget.
- `RiskAllowsSignal()` checks kill switch, daily block, position capacity, aggregate
  risk, spread, volume, margin usage, free margin, and projected margin level.
- `TradeManager` reconciles retries against pre-fill position count, identifies the
  actual fill ticket, verifies post-fill SL/TP/volume, and closes unsafe fills.
- `ExitEngine` uses `initialRisk` for break-even and partial-close R calculations.
- `OnDeinit` skips metadata/risk persistence after failed initialization.
- Single-instance lock is ownership-gated; a failed second instance cannot release another
  instance's lock.

## Prohibited

- Martingale, grid, averaging down, recovery, duplicate entries, artificial orders.
- Live/real account trading.
- Weakening the per-trade risk cap, margin cap, or drawdown kill switch without
  independent review.