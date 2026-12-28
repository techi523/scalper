#ifndef VOL75_INPUTS_MQH
#define VOL75_INPUTS_MQH

#include "VOL75_Types.mqh"

input group "01. Identity and safety"
input ulong             InpMagic                 = 75112601;    // Magic number (VOL75 only; different from gold EA)
input string            InpTradeComment          = "VOL75";     // Order comment prefix
input string            InpSymbolPattern         = "Volatility 75"; // Market Watch name/pattern (resolved dynamically; suffix-safe)
input bool              InpEnableTrading         = false;       // MASTER SWITCH: must be true before any order is sent
input bool              InpAllowDemoOnly         = true;        // Fail closed unless account is DEMO
input ENUM_ACCOUNT_UNIT InpAccountUnit           = ACCOUNT_UNIT_AUTO; // Money units
input ENUM_LOG_LEVEL    InpLogLevel              = LOG_SETUPS;  // Journal verbosity
input bool              InpLogBarDecisions       = true;        // Log bar decisions

input group "02. Data / timeframe"
input ENUM_TIMEFRAMES   InpExecTF                = PERIOD_M5;   // Execution timeframe
input ENUM_TIMEFRAMES   InpBiasTF                = PERIOD_M15;  // Bias timeframe (research only)
input bool              InpUseSecondBiasTF       = false;       // Second bias off by default
input ENUM_TIMEFRAMES   InpSecondBiasTF          = PERIOD_H1;   // Optional second bias
input int               InpAtrPeriod             = 14;          // ATR period
input int               InpStructureLookbackBars = 400;         // Closed bars for structure
input int               InpBiasLookbackBars      = 300;         // Closed bars for bias
input int               InpFractalBars           = 3;           // Fractal width
input int               InpBiasFractalBars       = 3;           // Bias fractal width

input group "03. Strategy engines (research candidates; none proven)"
input bool              InpEnableSMCStrategy     = false;       // Optional SMC/liquidity-pattern hypothesis (NOT proven)
input bool              InpEnableTrendMomentum   = false;       // Trend/momentum hypothesis
input bool              InpEnableMeanReversion   = false;       // Mean-reversion hypothesis
input bool              InpEnableBreakoutReclaim = false;       // Breakout/reclaim hypothesis
input bool              InpEnableVolatilityAdaptive = false;    // Volatility-adaptive hypothesis
input bool              InpEnableRandomControl   = false;       // Random-entry control (research only)
input bool              InpAllowLong             = true;        // Allow long hypotheses
input bool              InpAllowShort            = true;        // Allow short hypotheses
input int               InpTrendFastPeriod       = 8;           // Trend momentum fast SMA
input int               InpTrendSlowPeriod       = 21;          // Trend momentum slow SMA
input int               InpMeanRevPeriod         = 20;          // Mean-reversion SMA/StdDev period
input double            InpMeanRevZThreshold     = 1.5;         // Mean-reversion z-score threshold
input int               InpBreakoutLookback      = 20;          // Breakout prior-high/low lookback
input double            InpVolExpansionMult      = 1.20;        // Volatility expansion vs baseline
input double            InpRandomEntryProbability= 10.0;        // Random control entry probability (%)

input group "04. SMC hypothesis settings (optional)"
input bool              InpRequireSweep          = false;       // Sweep hypothesis
input int               InpSweepLookbackBars     = 40;
input double            InpMaxSweepAtrMult       = 1.5;
input double            InpSweepReclaimPoints    = 0.0;
input ENUM_ZONE_SOURCE  InpZoneSource            = ZONE_BOTH;
input int               InpMaxZoneAgeBars        = 80;
input double            InpMinZoneAtrMult        = 0.15;
input double            InpMaxZoneAtrMult        = 3.0;
input int               InpMaxDisplacementBars   = 3;
input double            InpDisplacementAtrMult   = 1.2;
input double            InpMaxEntryDistanceAtrMult = 0.75;
input ENUM_CONFIRM_MODE InpConfirmationMode      = CONFIRM_EITHER;
input int               InpConfirmationLookbackBars = 12;
input bool              InpRetestRequireClose    = true;

input group "05. Risk and portfolio limits"
input double            InpRiskPerTradePct       = 0.5;         // Default risk per trade (% equity)
input double            InpMaxRiskPerTradePct    = 1.0;         // Hard per-trade cap
input double            InpMaxDailyLossPct       = 2.0;         // Daily loss limit
input double            InpMaxTotalDrawdownPct   = 10.0;        // Peak-to-equity kill switch
input int               InpMaxTradesPerDay       = 10;          // Max EA entries/day
input int               InpMaxOpenPositions      = 1;           // Initial config: 1 position only
input double            InpMaxPortfolioRiskPct   = 2.0;         // Aggregate open risk budget
input double            InpMinMarginLevelPct     = 300.0;       // Minimum projected margin level
input double            InpMaxMarginUsagePct     = 20.0;        // Max initial margin % equity
input bool              InpAllowMinLotOverBudget = false;       // Never force min lot above budget
input double            InpCommissionPerLot      = 0.0;         // Round-turn commission/account currency per lot
input double            InpMaxSpreadPoints       = 0.0;         // 0=auto from observed spread distribution
input int               InpSlippagePoints        = 20;
input int               InpMaxOrderRetries       = 3;
input int               InpRetryDelayMs          = 300;
input int               InpStaleTickSeconds      = 30;

input group "06. Stops / targets / management"
input double            InpMinRR                 = 1.5;         // Minimum RR (research config)
input double            InpEnforceMinStopSpreadMult = 5.0;      // Min stop = N * spread
input double            InpSLBufferAtrMult       = 0.10;
input double            InpSLBufferSpreadMult    = 1.00;
input double            InpTPBufferSpreadMult    = 1.00;
input double            InpTPBufferPoints        = 0.0;
input bool              InpRequireLiquidityTP    = false;
input bool              InpUseBreakEven          = false;
input double            InpBreakEvenR            = 1.0;
input bool              InpBECoverSpread         = true;
input double            InpBEPlusPoints          = 0.0;
input bool              InpUsePartial            = false;
input double            InpPartialR              = 1.0;
input double            InpPartialPercent        = 50.0;
input int               InpMinSecondsBeforePartial = 30;

input group "07. Time / maintenance filters"
input bool              InpUseSessionFilter      = false;       // Default OFF for synthetic index
input double            InpSessionStartHour      = 0.0;         // Server hour
input double            InpSessionEndHour        = 24.0;        // Server hour
input bool              InpSkipSundayMaintenance = true;        // Headway Sunday maintenance break
input double            InpSundayMaintenanceStartHour = 0.0;   // Server hour (configure from broker)
input double            InpSundayMaintenanceEndHour   = 0.0;   // 0/0 disables until configured
input bool              InpSkipRollover          = false;
input double            InpRolloverStartHour     = 0.0;
input double            InpRolloverEndHour       = 0.0;

input group "08. Safety / journal"
input bool              InpAllowLiveTrading      = false;       // Must remain false for this project
input bool              InpCloseOnKillSwitch     = true;
input bool              InpResetKillSwitch       = false;
input bool              InpEnableJournal         = true;
input string            InpJournalFile           = "VOL75_Trades.csv";

#endif // VOL75_INPUTS_MQH
