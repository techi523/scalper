# Strategy Architecture

## Components

- `Experts\VOL75_TradingEA.mq5` — EA orchestrator. Demo-only, master switch OFF.
  Loads selection, initializes instruments/risk, evaluates one signal per bar,
  sends orders through TradeManager, and manages exits.
- `Include\VOL75\Config.mqh` — Inputs, validation, and shared selection state.
- `Include\VOL75\InstrumentManager.mqh` — Symbol/account/money-scale resolution.
- `Include\VOL75\MarketData.mqh` — Causal tick/rates access, normalization, finite checks.
- `Include\VOL75\RiskManager.mqh` — Daily loss, drawdown, capacity, aggregate risk, margin, volume sizing.
- `Include\VOL75\EntryEngine.mqh` — Strategy evaluation, signal construction, base filters.
- `Include\VOL75\ExitEngine.mqh` — Time exit, break-even, partial close using initial risk.
- `Include\VOL75\TradeManager.mqh` — Order send, retry reconciliation, post-fill verification, metadata persistence.
- `Include\VOL75\PositionScaler.mqh` — Capacity-aware volume pass-through; never multiplies risk-approved volume.
- `Include\VOL75\TradeLogger.mqh` — Trade journal output.
- `Include\VOL75\TrendEngine.mqh` — EMA alignment and strict multi-timeframe bias.
- `Include\VOL75\MarketStructure.mqh` — Confirmed swings, BOS, CHoCH, range state.
- `Include\VOL75\StrategyScoringEngine.mqh` — Weighted multi-factor scoring; cannot override risk.
- `Include\VOL75\RegimeEngine.mqh` — Regime classification and filters.

## Execution flow

1. `OnInit`: acquire single-instance lock, initialize instrument, load risk/meta state,
   load selection, log diagnostics, verify trading permission if enabled.
2. `OnTick`: refresh risk, manage exits, on new bar evaluate signal, run risk check,
   send order, log result.
3. `OnDeinit`: if initialization succeeded, save metadata/risk state and release lock;
   if initialization failed, skip state save and release only this instance's lock.

## Selection flow

Research writes `Configuration\strategy_selection.json`. The EA loads it only when
`InpAutoSelectStrategy=true`. Acceptance requires:
- `status:"VALIDATED"`
- `validated:true`
- non-null `selected_strategy`
- `data_sha256` matching source data
- non-disabled `selected_mode`

A missing or invalid selection fails closed: `g_selectionValidated=false`,
`g_selectedMode=STRATEGY_DISABLED`, and no strategies are enabled.

## Risk controls

- Per-trade risk `0.5%`, hard cap `1%`.
- Daily loss limit `2%`, peak drawdown kill switch `10%`.
- Initial positions `1`, research capacity `5`, aggregate open risk `1.5%`.
- Margin usage cap `20%`, minimum margin level `300%`, free-margin reserve `50%`.
- No martingale, grid, averaging down, recovery, duplicate entries, or live trading.
- Failed initialization skips persistence; stale/NaN/future ticks are rejected.
- Post-fill SL/TP/volume verification closes unsafe fills.