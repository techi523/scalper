//+------------------------------------------------------------------+
//|                                                  SMC_Inputs.mqh |
//|  Every tunable value is an input. No strategy magic numbers are   |
//|  hard-coded in the logic (structural limits are validated in      |
//|  OnInit so unsafe values cannot run).                            |
//+------------------------------------------------------------------+
#ifndef SMC_INPUTS_MQH
#define SMC_INPUTS_MQH

//+------------------------------------------------------------------+
//| 01. Identity and logging                                         |
//+------------------------------------------------------------------+
input group "01. Identity and logging"
input ulong             InpMagic               = 20261205;  // Magic number (unique per instance/account)
input string            InpTradeComment        = "SMC";     // Order comment prefix
input ENUM_LOG_LEVEL    InpLogLevel            = LOG_SETUPS;// Journal verbosity
input bool              InpLogBarDecisions     = true;      // Log every bar skip/reject decision (verbose; disable for long tests)

//+------------------------------------------------------------------+
//| 02. Timeframes and structure                                     |
//+------------------------------------------------------------------+
input group "02. Timeframes and structure"
input ENUM_TIMEFRAMES   InpExecTF              = PERIOD_M15; // Execution timeframe (M5/M15)
input ENUM_TIMEFRAMES   InpBiasTF              = PERIOD_H4;  // Primary bias timeframe (H4)
input bool              InpUseSecondBiasTF     = true;       // Enable a second (higher) bias filter
input ENUM_TIMEFRAMES   InpSecondBiasTF        = PERIOD_D1;  // Second bias timeframe (D1)
input int               InpFractalBars         = 3;          // Fractal width N for swing points (2-10)
input int               InpBiasFractalBars     = 3;          // Fractal width N on bias timeframes (2-10)
input int               InpStructureLookbackBars = 400;      // Closed bars used for execution structure (>=100)
input int               InpBiasLookbackBars    = 300;        // Closed bars used for bias structure (>=100)
input int               InpAtrPeriod           = 14;         // ATR period for zone/stop sizing
input bool              InpAllowLong           = true;       // Allow long entries
input bool              InpAllowShort          = true;       // Allow short entries

//+------------------------------------------------------------------+
//| 03. Liquidity sweep and entry zone rules                         |
//+------------------------------------------------------------------+
input group "03. Liquidity sweep and entry zones"
input bool              InpRequireSweep        = true;       // Require a liquidity sweep before entry
input int               InpSweepLookbackBars   = 40;         // Max bars since the sweep (>=3)
input double            InpMaxSweepAtrMult     = 1.5;        // Max penetration beyond the level, in ATR
input double            InpSweepReclaimPoints  = 0.0;        // Close-back-inside buffer, in points
input ENUM_ZONE_SOURCE  InpZoneSource          = ZONE_BOTH;  // Order block, FVG or both
input int               InpMaxZoneAgeBars      = 80;         // Ignore zones older than N bars
input double            InpMinZoneAtrMult      = 0.15;       // Min zone height as a multiple of ATR
input double            InpMaxZoneAtrMult      = 3.0;        // Max zone height as a multiple of ATR (safety)
input int               InpMaxDisplacementBars = 3;         // Bars searched back for the last opposite candle
input double            InpDisplacementAtrMult = 1.2;        // Min displacement body as a multiple of ATR
input double            InpMaxEntryDistanceAtrMult = 0.75;   // Max distance from current price to zone, in ATR
input ENUM_CONFIRM_MODE InpConfirmationMode    = CONFIRM_EITHER; // CHoCH, first retest or either
input int               InpConfirmationLookbackBars = 12;  // Max bars between sweep and CHoCH confirmation
input bool              InpRetestRequireClose  = true;       // Retest must close back inside the zone

//+------------------------------------------------------------------+
//| 04. Risk and survival limits                                     |
//+------------------------------------------------------------------+
input group "04. Risk and survival limits"
input ENUM_ACCOUNT_UNIT InpAccountUnit         = ACCOUNT_UNIT_AUTO; // Money units: AUTO blocks major labels until confirmed; STANDARD/CENT override
input bool              InpAggressiveTestMode = false;       // TESTER ONLY: relax risk/margin caps and spread validation ceiling for research
input double            InpRiskPerTradePct     = 2.5;        // Risk per trade, % of equity (2-3)
input double            InpMaxRiskPerTradePct  = 5.0;        // Hard per-trade risk cap, % of equity (max 5; 100 in tester-only mode)
input bool              InpAllowMinLotOverBudget = false;    // Allow min lot if it risks more than InpRiskPerTradePct (never above hard cap)
input double            InpMaxDailyLossPct     = 5.0;        // Daily equity loss limit, % (stop for the day)
input double            InpMaxTotalDrawdownPct = 20.0;       // Peak-to-equity kill switch, %
input int               InpMaxTradesPerDay     = 2;          // Max EA entries per day (1-3)
input double            InpMinMarginLevelPct   = 500.0;      // Do not trade below this projected margin level
input double            InpMaxMarginUsagePct   = 20.0;       // Max initial margin as % of equity
input double            InpCommissionPerLot    = 0.0;        // Round-turn commission per lot (account currency)
input double            InpMaxSpreadPoints     = 30.0;       // Max spread in points (validation ceiling 1000; 100000 in tester-only aggressive mode)
input int               InpSlippagePoints      = 20;         // Max adverse slippage / order deviation, points
input int               InpMaxOrderRetries     = 3;          // Order send attempts (1-10)
input int               InpRetryDelayMs        = 300;        // Delay between order attempts, ms
input int               InpStaleTickSeconds    = 20;         // Reject entries on stale quotes, seconds

//+------------------------------------------------------------------+
//| 05. Stop, target and position management                         |
//+------------------------------------------------------------------+
input group "05. Stop, target and position management"
input double            InpMinRR               = 2.0;        // Minimum reward:risk (enforced >= 2.0)
input double            InpEnforceMinStopSpreadMult = 8.0;   // Min stop distance = N x current spread (>=8)
input double            InpSLBufferAtrMult      = 0.10;      // Extra SL buffer beyond structure, ATR
input double            InpSLBufferSpreadMult   = 1.00;      // Extra SL buffer, current spread multiple
input double            InpTPBufferSpreadMult   = 1.00;      // Front-run liquidity target by N spreads
input double            InpTPBufferPoints       = 0.0;       // Extra TP front-run buffer, points
input bool              InpRequireLiquidityTP   = false;     // Skip if no swing pool yields >= min RR
input bool              InpUseBreakEven        = true;       // Move SL to near break-even at 1R
input double            InpBreakEvenR          = 1.0;        // R multiple for break-even
input bool              InpBECoverSpread       = true;       // Add current spread to the BE offset
input double            InpBEPlusPoints         = 2.0;       // BE offset beyond entry, points
input bool              InpUsePartial          = true;       // Take a partial at 1.5R
input double            InpPartialR            = 1.5;        // R multiple for partial close
input double            InpPartialPercent      = 50.0;       // Percent of the position to close at partial (1-99)
input int               InpMinSecondsBeforePartial = 30;     // Do not partial-close before N seconds

//+------------------------------------------------------------------+
//| 06. Sessions and time filters (broker server time)               |
//+------------------------------------------------------------------+
input group "06. Sessions and time filters (server time)"
input bool              InpUseLondonSession    = true;       // Enable London window
input double            InpLondonStartHour     = 9.0;        // London start, server hour (e.g. 9.5 = 09:30)
input double            InpLondonEndHour       = 17.0;       // London end, server hour
input bool              InpUseOverlapSession    = true;       // Enable London/New York overlap window
input double            InpOverlapStartHour    = 14.0;       // Overlap start, server hour
input double            InpOverlapEndHour      = 17.0;       // Overlap end, server hour
input bool              InpSkipRollover        = true;       // Skip the daily rollover window
input double            InpRolloverStartHour   = 0.0;        // Rollover start, server hour
input double            InpRolloverEndHour     = 0.25;       // Rollover end, server hour
input bool              InpTradeMonday         = true;       // Allow Monday entries
input bool              InpTradeTuesday        = true;       // Allow Tuesday entries
input bool              InpTradeWednesday      = true;       // Allow Wednesday entries
input bool              InpTradeThursday       = true;       // Allow Thursday entries
input bool              InpTradeFriday         = true;       // Allow Friday entries
input double            InpFridayNoNewAfter    = 20.0;       // No new Friday entries after this hour (0 = off)

//+------------------------------------------------------------------+
//| 07. News filter                                                  |
//+------------------------------------------------------------------+
input group "07. News filter"
input bool              InpUseNewsFilter        = true;       // Skip high-impact news windows
input int               InpNewsWindowMinutes    = 30;         // Minutes before/after an event
input int               InpNewsCacheSeconds     = 60;         // Cache calendar result, seconds
input string            InpNewsCsvFile          = "";         // Optional MQL5\Files CSV: "YYYY.MM.DD HH:MM,CURRENCY"
input bool              InpNewsCsvIsCommon      = true;       // CSV is in the common files folder

//+------------------------------------------------------------------+
//| 08. Kill switch, alerts and journal                              |
//+------------------------------------------------------------------+
input group "08. Kill switch, alerts and journal"
input bool              InpAllowLiveTrading     = false;      // Must be true to trade a REAL account (safety)
input bool              InpCloseOnKillSwitch    = true;       // Close EA positions when kill switch trips
input bool              InpResetKillSwitch      = false;      // One-shot manual reset of a tripped kill switch
input bool              InpSendPushAlerts       = false;      // Send push notification on kill switch (live)
input bool              InpEnableJournal        = true;       // Write closed-trade CSV journal
input string            InpJournalFile          = "SMC_Trades.csv"; // Journal name in common files folder

#endif // SMC_INPUTS_MQH
//+------------------------------------------------------------------+
