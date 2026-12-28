# SMC_Scalper - MT5/MQL5 Causal SMC Scalper

Last updated: 2026-12-07

## Status

- Source compiles cleanly: `0 errors, 0 warnings`.
- EA is implemented as a complete vertical slice, not a stub.
- Backtests were run on Deriv-Demo `XAUUSDmicro`, M15, 1-minute OHLC, leverage 1:100, 99% history quality.
- A strict $10 USD test produced **0 trades and $0.00 profit**. This is the expected safety outcome on this symbol/account because the minimum lot cannot satisfy both the 5% hard risk cap and the 20% maximum-margin-usage cap.
- A $1,000 USD positive-control test took 76 trades and finished at $1,092.71, proving the execution path works. This is a smoke test, not a full-year or real-tick validation.

**Do not run this EA on a real or funded account based on these results.** The strategy has not been validated across a full year, multiple brokers, real tick data, commissions, swaps or live execution.

## Critical $10 feasibility finding

On the tested broker/symbol:

```text
Symbol:            XAUUSDmicro
Minimum lot:       0.1
Contract size:     1.0
Point:             0.01
Spread at test:    12 points
Hard risk cap:     5.0% of equity
Max margin usage:  20.0% of equity
Min margin level:  500%
Equity:            $10.00
```

The EA's startup diagnostic reported:

```text
Feasibility: equity 10.00, min lot 0.10000000,
hard risk cap 0.50 (5.0%),
widest min-lot stop ~500.0 points,
current spread 12.0 points.
```

With `$10`, 20% maximum margin usage allows only `$2.00` of initial margin. The minimum lot required roughly `$4.96` to `$5.61` of margin during the test. Therefore, even when the min-lot fallback was enabled, the EA correctly rejected the entry:

```text
REJECTED (risk): margin 4.97 > 20.0% of equity (2.00)
```

This is a structural account-size problem, not a signal bug. To trade this symbol size safely, use a true cent account with a much smaller minimum lot, or increase equity to at least roughly `$25-$30` before expecting the margin and risk caps to permit the minimum lot. Confirm the exact contract specification with the broker; do not assume another broker has the same limits.

## Files

| File | Purpose |
|---|---|
| `SMC_Scalper.mq5` | Main EA initialization, bar evaluation and orchestration |
| `SMC_Types.mqh` | Enums and data structures |
| `SMC_Inputs.mqh` | All user inputs and groups |
| `SMC_State.mqh` | Persistent/global EA state |
| `SMC_Utils.mqh` | Data loading, logging, tick/spread helpers |
| `SMC_Structure.mqh` | Swing detection, BOS/CHoCH, liquidity sweeps |
| `SMC_Zones.mqh` | Order blocks, fair value gaps and retest zones |
| `SMC_News.mqh` | Fail-closed news/calendar filtering |
| `SMC_Risk.mqh` | Position sizing, margin caps, kill switches, daily limits |
| `SMC_Trade.mqh` | Order execution, partials, metadata, journal reconciliation |

Tester reports in the parent folder:

- `backtest_XAUUSDmicro_2025_10usd.htm` - strict $10 test, 0 trades
- `backtest_XAUUSDmicro_2025_10usd_fallback.htm` - $10 with min-lot fallback, 0 trades
- `backtest_XAUUSDmicro_2025_1000usd_control.htm` - $1,000 positive control, 76 trades
- `backtest_XAUUSDmicro_2025_10usd_aggr100.htm` - direct $10 max-risk test, 9 trades, `-$9.44`, 97.69% max equity DD
- `backtest_XAUUSDmicro_2025_10usd_canonical_after_aggr.htm` - canonical $10 regression, 12 trades, `-$1.27`, PF 0.27
- `backtest_XAUUSDmicro_2025_10usd_canonical_final3.htm` - final rebuilt canonical regression, identical `12 trades`, `-$1.27`, PF 0.27
- `smc_headway_xauusdc_10usd_aggr100.htm` - Headway aggressive proxy, 128 trades, `+$1.27`, PF 1.11, margin-limited
- `smc_headway_xauusdc_10usd_maxrisk.htm` - Headway max risk within existing caps, 74 trades, `-$0.22`, PF 0.95

## Strategy overview

The EA trades one instrument per chart and evaluates only on a newly closed execution bar.

1. **Higher-timeframe bias**: primary H4 bias, optional second D1 bias.
2. **Liquidity sweep**: looks for a recent sweep of a confirmed swing high or low, then a close back inside the range.
3. **Displacement/zone**: identifies order blocks and/or fair value gaps created by displacement in the bias direction.
4. **Confirmation**: requires CHoCH, a first retest, or either mode according to input.
5. **Entry**: only if the current price is close enough to a valid zone and the setup survives all filters.
6. **Risk**: calculates volume from stop distance, equity, risk percent, commission and margin constraints.
7. **Execution**: sends a market order with SL/TP, revalidates after fill and applies break-even/partial management.

No forming-bar values are used for entry decisions. Arrays are series-ordered; `index 0` is the forming bar and all decision logic uses `index >= 1`. Swing points are only usable after their confirmation bar has closed.

## Safety model

- Hard per-trade cap: `InpMaxRiskPerTradePct`, enforced in addition to requested risk.
- `InpAggressiveTestMode` is tester-only; it is rejected outside the Strategy Tester and cannot run with live trading enabled.
- Daily equity loss stop and peak-to-equity kill switch.
- Minimum projected margin level, maximum initial margin usage.
- Maximum trades per day and maximum one position/pending order on the symbol.
- Spread, stale-tick, session, rollover, Friday cutoff and news filters.
- `InpAllowLiveTrading=false` blocks real-account trading unless deliberately changed.
- Post-fill stop/RR/risk revalidation; safety close if the filled position violates limits.
- Ambiguous-send protection and bounded retry behavior.
- Account/symbol/magic-scoped GlobalVariables and account-scoped journal filenames.
- Kill-switch recovery: liquidation retries, restored-position protection, one-shot manual reset.
- News handling is fail-closed if calendar/CSV data is unavailable.

## Install and compile

1. Copy the whole `SMC_Scalper` folder into:

   ```text
   <terminal data folder>\MQL5\Experts\SMC_Scalper
   ```

2. Open `SMC_Scalper.mq5` in MetaEditor and press F7, or compile from PowerShell:

   ```powershell
   & "C:\Program Files\MetaTrader 5 Terminal\MetaEditor64.exe" `
     /compile:"<terminal data folder>\MQL5\Experts\SMC_Scalper\SMC_Scalper.mq5" `
     /log:"<temp>\smc_compile.log"
   ```

3. Confirm the log ends with:

   ```text
   Result: 0 errors, 0 warnings
   ```

4. Enable automated trading in the terminal and attach the EA to an M15 chart.

5. Keep `InpAllowLiveTrading=false` until the EA has passed demo and tester validation on the exact broker/account.

## Inputs

### 01. Identity and logging

| Input | Type | Default | Description |
|---|---|---|---|
| `InpMagic` | ulong | 20261205 | Magic number (unique per instance/account) |
| `InpTradeComment` | string | "SMC" | Order comment prefix |
| `InpLogLevel` | ENUM_LOG_LEVEL | LOG_SETUPS | Journal verbosity |
| `InpLogBarDecisions` | bool | true | Log every bar skip/reject decision (verbose; disable for long tests) |

### 02. Timeframes and structure

| Input | Type | Default | Description |
|---|---|---|---|
| `InpExecTF` | ENUM_TIMEFRAMES | PERIOD_M15 | Execution timeframe (M5/M15) |
| `InpBiasTF` | ENUM_TIMEFRAMES | PERIOD_H4 | Primary bias timeframe (H4) |
| `InpUseSecondBiasTF` | bool | true | Enable a second (higher) bias filter |
| `InpSecondBiasTF` | ENUM_TIMEFRAMES | PERIOD_D1 | Second bias timeframe (D1) |
| `InpFractalBars` | int | 3 | Fractal width N for swing points (2-10) |
| `InpBiasFractalBars` | int | 3 | Fractal width N on bias timeframes (2-10) |
| `InpStructureLookbackBars` | int | 400 | Closed bars used for execution structure (>=100) |
| `InpBiasLookbackBars` | int | 300 | Closed bars used for bias structure (>=100) |
| `InpAtrPeriod` | int | 14 | ATR period for zone/stop sizing |
| `InpAllowLong` | bool | true | Allow long entries |
| `InpAllowShort` | bool | true | Allow short entries |

### 03. Liquidity sweep and entry zones

| Input | Type | Default | Description |
|---|---|---|---|
| `InpRequireSweep` | bool | true | Require a liquidity sweep before entry |
| `InpSweepLookbackBars` | int | 40 | Max bars since the sweep (>=3) |
| `InpMaxSweepAtrMult` | double | 1.5 | Max penetration beyond the level, in ATR |
| `InpSweepReclaimPoints` | double | 0.0 | Close-back-inside buffer, in points |
| `InpZoneSource` | ENUM_ZONE_SOURCE | ZONE_BOTH | Order block, FVG or both |
| `InpMaxZoneAgeBars` | int | 80 | Ignore zones older than N bars |
| `InpMinZoneAtrMult` | double | 0.15 | Min zone height as a multiple of ATR |
| `InpMaxZoneAtrMult` | double | 3.0 | Max zone height as a multiple of ATR (safety) |
| `InpMaxDisplacementBars` | int | 3 | Bars searched back for the last opposite candle |
| `InpDisplacementAtrMult` | double | 1.2 | Min displacement body as a multiple of ATR |
| `InpMaxEntryDistanceAtrMult` | double | 0.75 | Max distance from current price to zone, in ATR |
| `InpConfirmationMode` | ENUM_CONFIRM_MODE | CONFIRM_EITHER | CHoCH, first retest or either |
| `InpConfirmationLookbackBars` | int | 12 | Max bars between sweep and CHoCH confirmation |
| `InpRetestRequireClose` | bool | true | Retest must close back inside the zone |

### 04. Risk and survival limits

| Input | Type | Default | Description |
|---|---|---|---|
| `InpAggressiveTestMode` | bool | false | Tester-only max-compounding mode; relaxes risk/margin caps and raises the spread-cap validation ceiling to 100000. Never enable live. |
| `InpRiskPerTradePct` | double | 2.5 | Risk per trade, % of equity (2-3) |
| `InpMaxRiskPerTradePct` | double | 5.0 | Hard per-trade risk cap, % of equity (max 5; 100 in tester-only mode) |
| `InpAllowMinLotOverBudget` | bool | false | Allow min lot if it risks more than `InpRiskPerTradePct` (never above hard cap) |
| `InpMaxDailyLossPct` | double | 5.0 | Daily equity loss limit, % (stop for the day) |
| `InpMaxTotalDrawdownPct` | double | 20.0 | Peak-to-equity kill switch, % |
| `InpMaxTradesPerDay` | int | 2 | Max EA entries per day (1-3) |
| `InpMinMarginLevelPct` | double | 500.0 | Do not trade below this projected margin level |
| `InpMaxMarginUsagePct` | double | 20.0 | Max initial margin as % of equity |
| `InpCommissionPerLot` | double | 0.0 | Round-turn commission per lot (account currency) |
| `InpMaxSpreadPoints` | double | 30.0 | Max spread in broker points; validation ceiling 1000 normally, 100000 in tester-only aggressive mode |
| `InpSlippagePoints` | int | 20 | Max adverse slippage / order deviation, points |
| `InpMaxOrderRetries` | int | 3 | Order send attempts (1-10) |
| `InpRetryDelayMs` | int | 300 | Delay between order attempts, ms |
| `InpStaleTickSeconds` | int | 20 | Reject entries on stale quotes, seconds |

### 05. Stop, target and position management

| Input | Type | Default | Description |
|---|---|---|---|
| `InpMinRR` | double | 2.0 | Minimum reward:risk (enforced >= 2.0) |
| `InpEnforceMinStopSpreadMult` | double | 8.0 | Min stop distance = N x current spread (>=8) |
| `InpSLBufferAtrMult` | double | 0.10 | Extra SL buffer beyond structure, ATR |
| `InpSLBufferSpreadMult` | double | 1.00 | Extra SL buffer, current spread multiple |
| `InpTPBufferSpreadMult` | double | 1.00 | Front-run liquidity target by N spreads |
| `InpTPBufferPoints` | double | 0.0 | Extra TP front-run buffer, points |
| `InpRequireLiquidityTP` | bool | false | Skip if no swing pool yields >= min RR |
| `InpUseBreakEven` | bool | true | Move SL to near break-even at 1R |
| `InpBreakEvenR` | double | 1.0 | R multiple for break-even |
| `InpBECoverSpread` | bool | true | Add current spread to the BE offset |
| `InpBEPlusPoints` | double | 2.0 | BE offset beyond entry, points |
| `InpUsePartial` | bool | true | Take a partial at 1.5R |
| `InpPartialR` | double | 1.5 | R multiple for partial close |
| `InpPartialPercent` | double | 50.0 | Percent of the position to close at partial (1-99) |
| `InpMinSecondsBeforePartial` | int | 30 | Do not partial-close before N seconds |

### 06. Sessions and time filters (server time)

| Input | Type | Default | Description |
|---|---|---|---|
| `InpUseLondonSession` | bool | true | Enable London window |
| `InpLondonStartHour` | double | 9.0 | London start, server hour (e.g. 9.5 = 09:30) |
| `InpLondonEndHour` | double | 17.0 | London end, server hour |
| `InpUseOverlapSession` | bool | true | Enable London/New York overlap window |
| `InpOverlapStartHour` | double | 14.0 | Overlap start, server hour |
| `InpOverlapEndHour` | double | 17.0 | Overlap end, server hour |
| `InpSkipRollover` | bool | true | Skip the daily rollover window |
| `InpRolloverStartHour` | double | 0.0 | Rollover start, server hour |
| `InpRolloverEndHour` | double | 0.25 | Rollover end, server hour |
| `InpTradeMonday` | bool | true | Allow Monday entries |
| `InpTradeTuesday` | bool | true | Allow Tuesday entries |
| `InpTradeWednesday` | bool | true | Allow Wednesday entries |
| `InpTradeThursday` | bool | true | Allow Thursday entries |
| `InpTradeFriday` | bool | true | Allow Friday entries |
| `InpFridayNoNewAfter` | double | 20.0 | No new Friday entries after this hour (0 = off) |

### 07. News filter

| Input | Type | Default | Description |
|---|---|---|---|
| `InpUseNewsFilter` | bool | true | Skip high-impact news windows |
| `InpNewsWindowMinutes` | int | 30 | Minutes before/after an event |
| `InpNewsCacheSeconds` | int | 60 | Cache calendar result, seconds |
| `InpNewsCsvFile` | string | "" | Optional `MQL5\Files` CSV: `YYYY.MM.DD HH:MM,CURRENCY` |
| `InpNewsCsvIsCommon` | bool | true | CSV is in the common files folder |

### 08. Kill switch, alerts and journal

| Input | Type | Default | Description |
|---|---|---|---|
| `InpAllowLiveTrading` | bool | false | Must be true to trade a REAL account (safety) |
| `InpCloseOnKillSwitch` | bool | true | Close EA positions when kill switch trips |
| `InpResetKillSwitch` | bool | false | One-shot manual reset of a tripped kill switch |
| `InpSendPushAlerts` | bool | false | Send push notification on kill switch (live) |
| `InpEnableJournal` | bool | true | Write closed-trade CSV journal |
| `InpJournalFile` | string | "SMC_Trades.csv" | Journal name in common files folder |

## Backtest methodology

- Terminal: MetaTrader 5 build 6258/6328, Deriv-Demo account.
- Symbol: `XAUUSDmicro`.
- Chart: M15.
- Model: 1-minute OHLC (`Model=1`), not real ticks.
- Leverage: 1:100.
- History quality: 99%.
- Bars: 12,239.
- Ticks: 732,707.
- Requested range: 2025.01.01 to 2025.12.31.
- Effective history range: **2025.06.25 to 2025.12.30**. The terminal only had history from 2025.06.22, so the tester changed the start time. Do not describe this as a full-year test.
- `InpUseNewsFilter=false` for the technical tests because the Strategy Tester had no calendar/CSV source. This is a deliberate technical-only test, not a production news-filter test.
- `InpUseSecondBiasTF=false` because available D1 history was shorter than the required 326 bars. The primary H4 bias remained enabled.

### Tester configuration used

```ini
[Tester]
Expert=SMC_Scalper\SMC_Scalper
Symbol=XAUUSDmicro
Period=M15
Model=1
FromDate=2025.01.01
ToDate=2025.12.31
Deposit=10
Currency=USD
Leverage=1:100
Optimization=0
Visual=0
ShutdownTerminal=1
Report=backtest_XAUUSDmicro_2025_10usd
ReplaceReport=1
UseLocal=1
UseRemote=0
UseCloud=0

[TesterInputs]
InpUseNewsFilter=false||false||0||true||N
InpAllowMinLotOverBudget=false||false||0||true||N
InpAllowLiveTrading=false||false||0||true||N
InpLogBarDecisions=false||true||0||true||N
InpLogLevel=2||2||1||4||N
InpUseSecondBiasTF=false||true||0||true||N
```

Notes:

- In `[Tester]`, use `Expert=SMC_Scalper\SMC_Scalper`, not `Experts\SMC_Scalper\SMC_Scalper`. MT5 prepends `Experts\`.
- EA inputs belong in `[TesterInputs]`. Putting them directly under `[Tester]` does not reliably override them.
- `Report=` is relative to the terminal data directory. An absolute report path may silently fail to produce a file.
- The `||` fields are `value||start||step||stop||optimize`.

## Results

### Strict $10 test

| Metric | Result |
|---|---|
| Initial deposit | $10.00 |
| Total net profit | $0.00 |
| Total trades | 0 |
| Deals | 0 |
| Profit factor | 0.00 |
| Max balance drawdown | 0.00% |
| Max equity drawdown | 0.00% |
| Final balance | $10.00 |

Verbose diagnostics from the $10 run:

- 7,534 bars skipped outside the London/overlap windows.
- 1,504 bars skipped because there was no valid entry zone within the configured distance.
- 1,504 bars skipped because primary-bias history was not yet sufficient.
- 789 bars skipped because there was no CHoCH/retest confirmation.
- 113 bars skipped because there was no qualifying liquidity sweep in the bias direction.
- 103 bars skipped due to the Friday no-new-entry cutoff.
- 9 bars skipped due to spread.

The strict run produced no entries, so no trade was placed. The startup diagnostic also warned that the minimum lot would normally violate the 5% hard cap on a $10 balance.

### $10 test with minimum-lot fallback enabled

| Metric | Result |
|---|---|
| Initial deposit | $10.00 |
| Total net profit | $0.00 |
| Total trades | 0 |
| Final balance | $10.00 |

The fallback reached the sizing stage, but the account was still too small for the minimum lot. Representative rejection:

```text
REJECTED (risk): margin 4.97 > 20.0% of equity (2.00)
```

Other observed minimum-lot margins ranged from roughly `$4.96` to `$5.61`. The EA correctly refused to over-leverage the account.

### $1,000 positive-control test

| Metric | Result |
|---|---|
| Initial deposit | $1,000.00 |
| Total net profit | +$92.71 |
| Total trades | 76 |
| Total deals | 132 |
| Profit trades | 44 (57.89%) |
| Loss trades | 32 (42.11%) |
| Profit factor | 1.12 |
| Expected payoff | $1.22 |
| Gross profit | $879.47 |
| Gross loss | -$786.76 |
| Max balance drawdown | $259.54 (19.19%) |
| Max equity drawdown | $285.04 (20.69%) |
| Final balance | $1,092.71 |

This proves the strategy path can produce trades and manage positions on a larger account. It is not evidence of profitability. The test is short, uses 1-minute OHLC, excludes the news filter, disables the D1 second-bias filter, and has a profit factor close to 1.0. The equity drawdown exceeded the 20% kill-switch threshold on a peak-to-equity basis, which needs investigation before any live consideration.

### Synthetic indices

The same EA and $10 strict settings were also tested on Deriv synthetics, M15, 2025, 1-minute OHLC, 100% history quality. Reports are in `mt5/synthetics/`.

| Symbol | Min lot | $10 trades | $10 net | Limiting constraint |
|---|---:|---:|---:|---|
| Volatility 75 Index | 0.01 | 0 | $0.00 | Min-lot risk and margin exceed the $10 safety limits |
| Volatility 10 Index | 0.50 | 0 | $0.00 | Minimum lot far exceeds the $10 margin budget |
| Volatility 100 Index | 1.00 | 0 | $0.00 | Minimum lot far exceeds the $10 margin budget |
| Boom 1000 Index | 0.20 | 0 | $0.00 | Minimum lot/spread/margin |
| Crash 1000 Index | 0.20 | 0 | $0.00 | Minimum lot/spread/margin |
| Step Index | 0.10 | 0 | $0.00 | Contract size 10; min-lot margin is about $83 |
| Jump 100 Index | 0.10 | 0 | $0.00 | Minimum lot/margin |

All seven strict `$10` synthetic tests produced zero trades. This is the same structural result as the `$10` gold test: the broker's minimum lot cannot fit inside the account's margin and hard-risk limits with default caps and no aggressive mode. The later maximum-risk tests below raise the spread cap and enable aggressive mode, so they do trade.

A $1,000 positive control on **Step Index** did trade:

| Metric | Result |
|---|---|
| Initial deposit | $1,000.00 |
| Total net profit | +$119.23 |
| Total trades | 94 |
| Profit trades | 58 (61.70%) |
| Profit factor | 1.11 |
| Max balance drawdown | $268.45 (19.35%) |
| Max equity drawdown | $280.33 (20.03%) |
| Final balance | $1,119.23 |

At $1,000, Volatility 75, Boom 1000 and Crash 1000 still produced zero trades with the default `InpMaxSpreadPoints=30`. Their observed spreads were approximately 2,666, 2,030 and 540 points respectively, so the spread filter blocked entries. The later `$10` maximum-risk tests derived per-symbol caps and admitted trades; all were negative. The `$1,000` Step Index control is the only positive synthetic control so far, but its equity drawdown finished just above the 20% kill-switch threshold, so treat it as a warning, not a validated edge. Do not simply raise the cap without accounting for the higher trading cost.

### Headway cent-account tests

Headway-Demo is a USD-cent account (`1 USC = $0.01`). The live account balance at the time of testing was `4,856.68 USC` (`$48.57`), leverage `1:1000`. The `$10` tests used `1,000 USC` where the tester accepted it.

`XAUUSDc` specification: min lot `0.01`, step `0.01`, contract size `1.0`, point `0.01`, spread `15–25` points.

#### Default `$10` XAUUSDc run

| Metric | Result |
|---|---|
| Initial deposit | `1,000 USC` (`$10.00`) |
| Period | 2024.01.02–2024.12.31 |
| Model | 1-minute OHLC, M15 |
| History quality | 0% |
| Bars / ticks | 5,907 / 23,628 |
| Total trades | 0 |
| Net profit | `0.00 USC` |
| Final balance | `1,000.00 USC` |

The EA rejected entries because the tester reported a minimum-lot margin of about `2,039–2,063 USC` for `0.01` lot. That exceeds the `200 USC` allowed by `InpMaxMarginUsagePct=20`.

The tester margin is not reliable for this cent account. A startup probe showed:

```text
XAUUSDc margin probe: 0.01=2062.82  0.10=20628.24  1.00=206282.41
BTC      margin probe: 0.01=234.73   0.10=2347.32    1.00=23473.20
```

A live `mt5.order_check` on the same Headway account returned:

```text
BTC 0.01 lot: 1.09 USC margin
ETH 0.01 lot: 6.95–6.97 USC margin
```

`XAUUSDc` was closed at the time, so its live margin could not be checked. The tester is therefore overstating margin by roughly two orders of magnitude for these cent-account symbols. Do not use the tester margin result as evidence that Headway `XAUUSDc` cannot be traded on `$10`; verify live `XAUUSDc` margin with `order_check` when the market is open.

#### `$10`-equivalent XAUUSDc proxy run

To get a strategy result without relying on the broken tester margin, the test used a `5,000 USC` deposit with risk parameters scaled to match the same absolute `$10` budgets:

| Parameter | Value |
|---|---:|
| Risk per trade | `0.5%` of `5,000 USC` = `25 USC` = `2.5%` of `$10` |
| Hard risk cap | `1.0%` of `5,000 USC` = `50 USC` = `5%` of `$10` |
| Max daily loss | `0.2%` of `5,000 USC` = `10 USC` = `1%` of `$10` |
| Max total drawdown | `0.8%` of `5,000 USC` = `40 USC` = `4%` of `$10` |
| Max margin usage | `50%` |
| Min margin level | `150%` |
| Minimum-lot overflow | allowed only up to the hard risk cap |

Result:

| Metric | Result |
|---|---:|
| Total trades | 14 |
| Net profit | `-31.00 USC` (`-$0.31`) |
| Profit factor | 0.26 |
| Wins / losses | 4 / 10 |
| Max equity drawdown | `41.00 USC` (`$0.41`, about 4.1% of `$10`) |
| Final balance | `4,969.00 USC` (equivalent `$9.69`) |

This is a negative result. The exact `$10` risk budget hit the 4% total-drawdown kill switch after 14 trades.

#### Other Headway cent symbols at `$10`

| Symbol | Period | Trades | Net | Notes |
|---|---|---:|---:|---|
| `BTC` | 2024 | 3 | `-106 USC` (`-$1.06`) | PF 0.00; max equity DD 11.6% |
| `BTC` | 2025 | 0 | `0 USC` | 100% history; tester min-lot margin `234.73 USC` exceeded the `200 USC` cap |
| `ETH` | 2024 | 0 | `0 USC` | Minimum-lot risk exceeded the 5% hard cap |

The `BTC` 2025 zero-trade result is not a strategy conclusion because the tester margin is known to be wrong for this account. The live `BTC` `0.01` margin is only about `1.09 USC`.

#### Headway conclusion

- The `$10` goal is not met: the exact-risk `XAUUSDc` proxy lost `-$0.31` after 14 trades, and the direct `$10` Deriv 100% risk test lost `-$9.44` with a 97.69% drawdown.
- The only positive cent result was the margin-limited Headway aggressive proxy (`+$1.27`, PF `1.11`), which was effectively about 6% risk, not 100%, and is not live-equivalent.
- The tester cannot currently validate a cent-account `$10` run unless its margin calculation is corrected or bypassed with a clearly labelled proxy.
- The next required check is a live `XAUUSDc` `0.01`-lot `order_check` while the gold market is open. If live margin is around `2 USC`, rerun the exact-risk test with a test-only margin correction. If live margin is around `$20`, `$10` cannot trade `XAUUSDc` within the current safety limits.

#### Maximum-risk compounding tests (2026-12-06)

`InpAggressiveTestMode` was added for tester-only research. It is rejected outside the Strategy Tester and rejected when `InpAllowLiveTrading=true`. It relaxes the risk/margin caps to 100% and raises only the `InpMaxSpreadPoints` validation ceiling from 1000 to 100000, but does not change live behavior or the actual configured spread threshold. Do not enable it live. A non-aggressive tester run with a 3000-point cap was rejected with 0 trades, confirming the normal ceiling still applies.

Direct `$10` test on Deriv `XAUUSDmicro` with 100% risk, 100% max margin, 100% daily/total DD and 100% min margin level:

| Metric | Result |
|---|---:|
| Total trades | 9 |
| Net profit | `-$9.44` |
| Profit factor | 0.64 |
| Max equity drawdown | `97.69%` |
| Final balance | `$0.56` |

The early loss cluster nearly wiped the account. Maximum risk on a direct `$10` test is not viable.

Headway `XAUUSDc` aggressive proxy: `5,000 USC` deposit, 20% risk (`$10` absolute), 100% max margin, 20% daily/total (`$10` absolute), 2024 M15:

| Metric | Result |
|---|---:|
| Total trades | 128 |
| Net profit | `+126.63 USC` (`+$1.27`) |
| Profit factor | 1.11 |
| Max equity drawdown | `567.53 USC` (`$5.67`, about 56.8% of `$10`) |
| Final balance | `5,126.63 USC` (equivalent `$51.27` on the proxy) |

Caveat: the broken tester margin limited volume to `0.02` lots, so actual per-trade risk was about `$0.62`, not `$10`. This is effectively a roughly 6% risk test on a `$10` budget, not a true maximum-risk test. It is the only positive cent result, but the drawdown is deep and the result is not live-equivalent.

Maximum risk within the existing caps (5% hard risk, 50% max margin, 10% daily, 50% total DD) on the `$50` Headway proxy:

| Metric | Result |
|---|---:|
| Total trades | 74 |
| Net profit | `-22.29 USC` (`-$0.22`) |
| Profit factor | 0.95 |
| Max equity drawdown | `277.18 USC` (`$2.77`, about 27.7% of `$10`) |

This is negative but close to breakeven. It does not establish an edge, and it does not justify removing live risk controls.

#### Synthetic maximum-risk tests

Deriv synthetic indices were tested with the same `$10`, 2025 M15, 100% risk, 100% max margin, 100% daily/total DD and 100% min-margin configuration. High-spread symbols required the tester-only spread-cap validation relaxation above; normal mode still rejects those caps. All seven runs were negative.

| Symbol | Trades | Net | PF | Max equity DD | Final |
|---|---:|---:|---:|---:|---:|
| Volatility 75 | 25 | `-$8.76` | 0.04 | 91.91% | `$1.24` |
| Volatility 10 | 47 | `-$9.41` | 0.00 | 94.10% | `$0.59` |
| Volatility 100 | 16 | `-$8.36` | 0.00 | 83.60% | `$1.64` |
| Boom 1000 | 1 | `-$5.75` | 0.00 | 57.50% | `$4.25` |
| Crash 1000 | 4 | `-$9.77` | 0.00 | 98.14% | `$0.23` |
| Step Index | 5 | `-$8.46` | 0.70 | 96.08% | `$1.54` |
| Jump 100 | 7 | `-$9.77` | 0.01 | 98.68% | `$0.23` |

`Volatility 75`, `Boom 1000` and `Crash 1000` initially produced zero trades because their spread caps exceeded the old 1000-point validation ceiling. A non-aggressive tester run with a 3000-point cap still produced zero trades and the expected validation error, confirming the relaxation is available only to `InpAggressiveTestMode` inside the Strategy Tester.

**Synthetic conclusion:** maximum risk on every tested synthetic destroyed most of the `$10` balance. There is no evidence for deploying maximum-risk synthetic trading on this EA. Reports are in `mt5/synthetics/` (`smc_vol75_2025_10usd_aggr100.htm`, `smc_vol10_2025_10usd_aggr100.htm`, `smc_vol100_2025_10usd_aggr100.htm`, `smc_boom1000_2025_10usd_aggr100.htm`, `smc_crash1000_2025_10usd_aggr100.htm`, `smc_step_2025_10usd_aggr100.htm`, `smc_jump100_2025_10usd_aggr100.htm`).

#### Canonical regression baseline

The default-risk configuration is the canonical `$10` regression: risk `2.5%`, hard cap `5%`, min-lot overflow off, daily `5%`, total DD `20%`, max trades `2`, min margin level `500%`, max margin `20%`, news and second-bias filters off, both directions enabled. After the aggressive-mode change it reproduced:

| Metric | Result |
|---|---:|
| Total trades | 12 |
| Net profit | `-$1.27` |
| Profit factor | 0.27 |
| Max equity drawdown | `16.06%` |

This matches `backtest_XAUUSDmicro_2025_10usd_1k_final.htm`, the post-relaxation rerun `backtest_XAUUSDmicro_2025_10usd_canonical_after_spreadrelax.htm`, and the final rebuilt run `backtest_XAUUSDmicro_2025_10usd_canonical_final3.htm`. The `6 trades / -$0.95` and `31 trades / -$0.02` runs used different explicit risk settings and are not baseline regressions.

#### Live margin check status

On `2026-12-06 05:18 -04:00`, `XAUUSDc` had no live tick (`time=0`, `bid=0`, `ask=0`). Python `mt5.order_calc_margin` returned `None`/`Terminal: Call failed`, and `mt5.order_check` returned `10013 Invalid request` even with the last M15 close (`4159.53`). BTC and ETH had weekend ticks and calculated correctly (`BTC 0.01 = 1.10 USC`, `ETH 0.01 = 6.98 USC`). The terminal connection is valid; the gold-specific check is blocked until the session opens.

**Decision:** maximum-risk mode is not approved for live or funded demo trading. Keep `InpAggressiveTestMode` tester-only. If the `$10` path continues, first verify live `XAUUSDc` margin, then test a controlled high-risk configuration with full input documentation; do not remove live risk controls based on the margin-limited positive proxy.



## What was not tested

- Live Headway `XAUUSDc` margin with `order_check`/`order_calc_margin`; the gold market was closed and `XAUUSDc` returned zero ticks. BTC/ETH weekend checks worked, so the terminal connection was valid.
- A true live-margin-equivalent Headway `XAUUSDc` maximum-risk run; the tester margin still distorts lot sizing.
- Headway `XAUUSDc` 2025 M15, because the tester had no 2025 M15 history.
- Full calendar-year 2025 on Deriv (only about six months of usable history).
- Every-tick or real-tick modeling.
- News filter enabled with a real calendar/CSV.
- D1 second-bias filter enabled.
- Standard XAUUSD contract, other brokers, or symbols beyond the tables above.
- Every-tick or real-tick synthetic runs; the completed synthetic tests used M1 OHLC generation.
- Synthetic results under changing broker spread caps, swaps, commissions or execution delays.
- Commission, swap, variable spread, requotes, partial fills and broker-side execution delays in a live environment.
- Live operation on a real or funded account.
- Multi-instance behavior across different symbols/accounts.

## Anti-look-ahead checklist

- [x] Evaluation is triggered once per closed execution bar.
- [x] Series arrays use index 0 as the forming bar; all decisions use index 1 or older.
- [x] Swing points are only considered after their confirmation bar has closed.
- [x] CHoCH, sweep and retest checks operate on closed bars.
- [x] No future bar values, repainting dashboard or form-bar signal is used for entry.
- [x] Post-fill risk and stop checks revalidate the actual filled position.
- [ ] Independent walk-forward validation on out-of-sample data is still required.

## Operational checklist before any demo use

1. Confirm the broker's `SYMBOL_TRADE_CONTRACT_SIZE`, minimum lot, tick value and margin requirements.
2. Run the startup diagnostic and read the feasibility warning; do not ignore it.
3. Use a demo account with enough equity for the minimum lot, or a true cent account with a smaller minimum lot.
4. Run with `InpLogBarDecisions=true` for a short period and inspect skip reasons.
5. Test with the news filter enabled and a valid calendar/CSV.
6. Run real-tick tests on the exact broker and symbol.
7. Keep `InpAllowLiveTrading=false` until separate review and explicit authorization.
8. Re-run the compiler and all focused tests after any input or logic change.

## Limitations and warnings

- An EA cannot make a $10 standard-contract account trade safely when the minimum lot's margin exceeds the account's risk limits. The zero-trade result is correct behavior, not a bug to bypass.
- The Headway cent-account tester overstates margin by roughly 100x for the tested `BTC`/`ETH` symbols; the `XAUUSDc` tester/live margin ratio is not verified. A zero-trade tester result on that account is not proof that the live symbol is infeasible. Verify live margin with `order_check` before drawing conclusions.
- The `$10` Headway `XAUUSDc` exact-risk proxy was negative (`-$0.31`, PF `0.26`). Do not treat the cent-account path as a validated edge.
- Do not raise `InpMaxMarginUsagePct` or `InpMinMarginLevelPct` merely to force trades on an underfunded account.
- Do not disable `InpAllowLiveTrading` protection or the hard risk cap to make a backtest look active.
- The included results are historical simulations, not investment advice or a promise of future returns.

## Financial disclaimer

Trading leveraged instruments carries a high risk of loss. Past simulated performance does not guarantee future results. Use demo accounts and independent risk review before risking real capital.
