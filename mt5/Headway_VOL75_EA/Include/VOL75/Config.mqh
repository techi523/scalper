//+------------------------------------------------------------------+
//|                                                       Config.mqh |
//|  All user inputs for the Headway VOL_75 system.                  |
//|  Trading is disabled by default. Demo-only is enforced.          |
//+------------------------------------------------------------------+
#ifndef VOL75_CONFIG_MQH
#define VOL75_CONFIG_MQH

#include "Types.mqh"

input group "01. Identity / safety"
input string            InpExactSymbol              = "VOL_75";          // Exact Headway Market Watch symbol
input bool              InpRejectOneSecondVariant   = true;              // Reject "(1s)" / one-second variants
input ulong             InpMagic                    = 75112601;          // Distinct from gold EA magic
input string            InpTradeComment             = "VOL75";           // Order comment prefix
input bool              InpEnableTrading            = false;             // MASTER SWITCH; false by default
input bool              InpAllowDemoOnly            = true;              // Reject live/real accounts
input bool              InpAllowLiveTrading         = false;             // Must remain false
input ENUM_ACCOUNT_UNIT InpAccountUnit              = ACCOUNT_UNIT_AUTO; // Money-unit declaration
input bool              InpSingleInstance           = true;              // Prevent duplicate EA instances
input ENUM_LOG_LEVEL    InpLogLevel                 = LOG_SETUPS;        // Journal verbosity

input group "02. Data and timeframes"
input ENUM_TIMEFRAMES   InpExecTF                   = PERIOD_M5;         // Execution timeframe
input ENUM_TIMEFRAMES   InpBiasTF                   = PERIOD_M15;        // Bias timeframe
input ENUM_TIMEFRAMES   InpTrendTF                  = PERIOD_H1;         // Higher-timeframe trend
input ENUM_TIMEFRAMES   InpMacroTF                  = PERIOD_H4;         // Macro context
input int               InpAtrPeriod                = 14;                // ATR period
input int               InpFastEma                  = 9;                 // EMA 9
input int               InpMediumEma                = 20;                // EMA 20
input int               InpSlowEma                  = 50;                // EMA 50
input int               InpLongEma                  = 100;               // EMA 100
input int               InpMacroEma                 = 200;               // EMA 200
input int               InpStructureLookback        = 300;               // Closed bars for structure
input int               InpFractalBars              = 3;                 // Confirmed swing width
input int               InpRangeLookback            = 40;                // Range / compression window
input int               InpVolLookback              = 200;               // Volatility percentile window

input group "03. Strategy engines (all unproven hypotheses)"
input ENUM_VOL75_STRATEGY_MODE InpStrategyMode      = STRATEGY_DISABLED; // AUTO/BUY_ONLY/SELL_ONLY/BOTH/DISABLED
input bool              InpEnableTrend              = false;             // Strategy 1: trend following
input bool              InpEnablePullback           = false;             // Strategy 2: pullback continuation
input bool              InpEnableBreakout           = false;             // Strategy 3: breakout/retest
input bool              InpEnableMeanReversion      = false;             // Strategy 4: statistical mean reversion
input bool              InpEnablePriceAction        = false;             // Strategy 5: pure price action
input bool              InpEnableLiquidity          = false;             // Strategy 6: adapted SMC/liquidity
input bool              InpEnableRandomControl      = false;             // Random entry control (not for live)
input bool              InpAllowLong                = true;              // Permit buy hypotheses
input bool              InpAllowShort               = true;              // Permit sell hypotheses
input bool              InpUseCombinedScoring       = false;             // Require multi-factor score
input double            InpMinimumScore             = 65.0;              // Minimum score if scoring enabled
input double            InpWeightTrend              = 20.0;              // Score weight: trend
input double            InpWeightStructure          = 20.0;              // Score weight: structure
input double            InpWeightMomentum           = 15.0;              // Score weight: momentum
input double            InpWeightPriceAction        = 15.0;              // Score weight: price action
input double            InpWeightVolatility         = 15.0;              // Score weight: volatility
input double            InpWeightConfirmation       = 15.0;              // Score weight: confirmation

input group "04. Strategy parameters"
input double            InpTrendAdxMin              = 22.0;              // ADX trend threshold
input double            InpRangeAdxMax              = 18.0;              // ADX range threshold
input double            InpPullbackAtrDistance      = 1.0;               // Pullback distance from EMA20 in ATR
input double            InpBreakoutBufferAtr        = 0.10;              // Breakout buffer in ATR
input double            InpMeanRevZThreshold        = 1.5;               // Mean-reversion z-score
input double            InpMeanRevRsiLow            = 30.0;              // Mean-reversion RSI low
input double            InpMeanRevRsiHigh           = 70.0;              // Mean-reversion RSI high
input double            InpVolExpansionMult         = 1.20;              // Expansion vs baseline ATR
input double            InpVolContractionMult       = 0.80;              // Contraction vs baseline ATR
input int               InpRandomEntryProbability   = 10;                // Random control probability (%)
input int               InpRandomSeed               = 75112601;          // Random control seed

input group "05. Risk and capital"
input double            InpStartingBalance          = 100.0;             // Research starting balance (USC)
input double            InpRiskPerTradePct          = 0.5;               // Default risk per trade (%)
input double            InpMaxRiskPerTradePct       = 1.0;               // Hard per-trade cap
input double            InpMaxDailyLossPct          = 2.0;               // Daily loss limit
input double            InpMaxDrawdownPct           = 10.0;              // Peak-to-equity kill switch
input int               InpMaxOpenPositions         = 1;                 // Initial capacity
input int               InpMaxResearchPositions     = 5;                 // Research capacity ceiling
input double            InpMaxAggregateRiskPct      = 1.5;               // Aggregate open-risk cap
input double            InpMaxMarginUsagePct        = 20.0;              // Max initial margin % equity
input double            InpMinMarginLevelPct        = 300.0;             // Minimum margin level
input double            InpMinFreeMarginPct         = 50.0;              // Free-margin buffer above requirement
input double            InpCommissionPerLot         = 0.0;               // Round-turn commission/account currency
input int               InpSlippagePoints           = 50;                // Maximum deviation (VOL_75 observed spread ~111pts)
input int               InpMaxOrderRetries          = 3;                 // Order retry count
input int               InpRetryDelayMs             = 250;               // Retry delay
input int               InpStaleTickSeconds         = 30;                // Reject stale market data
input double            InpMaxSpreadPoints          = 200.0;             // 0 = adaptive; 200 caps VOL_75 spread (~100pts observed)
input ENUM_SIZING_MODE  InpSizingMode               = SIZING_DYNAMIC_CAPACITY; // Sizing test mode
input bool              InpUseCapacityScaling       = true;              // Capacity only after validation
input double            InpCapacityThreshold1       = 200.0;             // First capacity threshold (USC)
input double            InpCapacityThreshold2       = 500.0;             // Second capacity threshold (USC)
input double            InpCapacityThreshold3       = 1000.0;            // Third capacity threshold (USC)

input group "06. Entry / exit"
input ENUM_ENTRY_MODEL  InpEntryModel               = ENTRY_CLOSED_CANDLE; // Entry confirmation model
input ENUM_EXIT_MODEL   InpExitModel                = EXIT_ATR_RR;        // Exit model
input double            InpMinRR                    = 1.5;               // Minimum reward/risk
input double            InpTargetRR                 = 2.0;               // Target reward/risk
input double            InpAtrStopMult              = 1.5;               // ATR stop multiplier
input double            InpAtrTargetMult            = 3.0;               // ATR target multiplier
input double            InpSLBufferSpreadMult       = 1.0;               // Stop buffer in spreads
input double            InpMinStopSpreadMult        = 4.0;               // Minimum stop = N spreads (4*~111pts = 444pts)
input int               InpMaxHoldBars              = 30;                // Time-based exit
input bool              InpUseBreakEven             = false;             // Independent test required
input double            InpBreakEvenR               = 1.0;               // Break-even trigger in R
input bool              InpUsePartial               = false;             // Independent test required
input double            InpPartialR                 = 1.0;               // Partial trigger in R
input double            InpPartialPercent           = 50.0;              // Partial percentage

input group "07. Regime adaptation"
input bool              InpUseRegimeFilter          = false;             // Only enable after validation
input bool              InpUseMtfConfirmation       = true;              // Require HTF agreement
input bool              InpRequireVolatilityFilter  = true;              // Apply regime permission
input bool              InpBreakoutRequireRetest    = false;             // Test both trigger variants
input bool              InpUseADXFilter             = true;              // Apply ADX thresholds
input bool              InpTradeLowVol              = false;             // Low-volatility trading
input bool              InpTradeNormalVol           = true;              // Normal-volatility trading
input bool              InpTradeHighVol             = false;             // High-volatility trading
input bool              InpTradeExtremeVol          = false;             // Extreme volatility must be off by default
input bool              InpTradeTrendRegime         = true;              // Trend regime permission
input bool              InpTradeRangeRegime         = true;              // Range regime permission
input bool              InpTradeTransitionRegime    = false;             // Transition regime permission

input group "08. Selection / journal"
input bool              InpAutoSelectStrategy       = false;             // Load only verified results
input string            InpSelectionFile            = "strategy_selection.json"; // Verified selection file
input bool              InpRequireValidatedSelection = true;             // No selection = trading disabled
input bool              InpEnableJournal            = true;              // Write trade journal
input string            InpJournalFile              = "VOL75_Trades.csv"; // Journal filename
input bool              InpPersistRiskState         = true;              // Restart-safe risk state
input bool              InpResetKillSwitch          = false;             // Explicit reset only
input bool              InpCloseOnKillSwitch        = true;              // Close EA positions on kill switch

// Selection state is shared by the EA and the analysis engines. It is only
// populated from a strictly parsed, validated selection artifact.
bool             g_selectionValidated = false;
int              g_validatedStrategyCount = 0;
ENUM_STRATEGY_ID g_selectedStrategy = STRATEGY_NONE;
bool             g_selectedCombined = false;
ENUM_VOL75_STRATEGY_MODE g_selectedMode = STRATEGY_DISABLED;

bool ValidateInputs(string &why)
  {
   why = "";
   if(InpMagic == 20261205) { why = "Magic collides with gold EA"; return false; }
   if(InpMagic == 0) { why = "Magic must be non-zero"; return false; }
   if(InpAllowLiveTrading) { why = "InpAllowLiveTrading must remain false"; return false; }
   if(!InpAllowDemoOnly) { why = "InpAllowDemoOnly must remain true"; return false; }
   if(InpRiskPerTradePct <= 0.0 || InpRiskPerTradePct > InpMaxRiskPerTradePct) { why = "Invalid per-trade risk"; return false; }
   if(InpMaxRiskPerTradePct > 1.0) { why = "Per-trade hard cap above 1% is not permitted"; return false; }
   if(InpMaxDailyLossPct <= 0.0 || InpMaxDailyLossPct > 2.0) { why = "Daily loss cap must be within 2%"; return false; }
   if(InpMaxDrawdownPct <= 0.0 || InpMaxDrawdownPct > 10.0) { why = "Peak drawdown cap must be within 10%"; return false; }
   if(InpMaxAggregateRiskPct <= 0.0 || InpMaxAggregateRiskPct > InpMaxRiskPerTradePct * InpMaxResearchPositions) { why = "Aggregate risk cap invalid"; return false; }
   if(InpMaxOpenPositions < 1 || InpMaxOpenPositions > InpMaxResearchPositions) { why = "Open-position cap invalid"; return false; }
   if(InpMaxResearchPositions < 1 || InpMaxResearchPositions > 20) { why = "Research capacity invalid"; return false; }
   if(InpStartingBalance <= 0.0) { why = "Starting balance must be positive"; return false; }
   if(InpMinRR < 1.5) { why = "Minimum RR must be at least 1.5"; return false; }
   if(InpTargetRR < InpMinRR) { why = "Target RR below minimum"; return false; }
   if(InpAtrStopMult <= 0.0 || InpAtrTargetMult <= 0.0) { why = "Invalid ATR multipliers"; return false; }
   if(InpMinStopSpreadMult < 0.0 || InpSLBufferSpreadMult < 0.0) { why = "Invalid stop buffer"; return false; }
   if(InpMaxSpreadPoints < 0.0) { why = "Spread cap cannot be negative"; return false; }
   if(InpCommissionPerLot < 0.0) { why = "Commission cannot be negative"; return false; }
   if(InpMaxOrderRetries < 1 || InpMaxOrderRetries > 10) { why = "Order retry count must be 1..10"; return false; }
   if(InpRetryDelayMs < 0 || InpRetryDelayMs > 5000) { why = "Retry delay must be 0..5000 ms"; return false; }
   if(InpStaleTickSeconds < 0 || InpStaleTickSeconds > 3600) { why = "Stale-tick limit must be 0..3600 s"; return false; }
   if(InpSlippagePoints < 0 || InpSlippagePoints > 1000) { why = "Slippage must be 0..1000 points"; return false; }
   if(InpMinFreeMarginPct < 0.0 || InpMinFreeMarginPct > 1000.0) { why = "Free-margin buffer invalid"; return false; }
   if(InpMaxMarginUsagePct <= 0.0 || InpMaxMarginUsagePct > 100.0) { why = "Margin usage cap invalid"; return false; }
   if(InpMinMarginLevelPct <= 0.0) { why = "Margin-level floor invalid"; return false; }
   if(InpMaxHoldBars < 0) { why = "Max hold bars cannot be negative"; return false; }
   if(InpCapacityThreshold1 <= 0.0 || InpCapacityThreshold2 <= InpCapacityThreshold1 ||
      InpCapacityThreshold3 <= InpCapacityThreshold2) { why = "Capacity thresholds must increase"; return false; }
   if(InpExactSymbol == "") { why = "Exact symbol is required"; return false; }
   if(InpRejectOneSecondVariant && StringFind(InpExactSymbol, "(1s)") >= 0) { why = "One-second symbol rejected"; return false; }
   return true;
  }

string StrategyModeName(const ENUM_VOL75_STRATEGY_MODE m)
  {
   if(m == STRATEGY_AUTO) return "AUTO";
   if(m == STRATEGY_BUY_ONLY) return "BUY_ONLY";
   if(m == STRATEGY_SELL_ONLY) return "SELL_ONLY";
   if(m == STRATEGY_BOTH) return "BOTH";
   return "DISABLED";
  }

#endif // VOL75_CONFIG_MQH


