//+------------------------------------------------------------------+
//|                                                        Types.mqh |
//|  Plain data types and enums for the Headway VOL_75 system.        |
//|  No trading logic is implemented in this file.                    |
//+------------------------------------------------------------------+
#ifndef VOL75_TYPES_MQH
#define VOL75_TYPES_MQH

enum ENUM_VOL75_STRATEGY_MODE
  {
   STRATEGY_AUTO       = 0,
   STRATEGY_BUY_ONLY   = 1,
   STRATEGY_SELL_ONLY  = 2,
   STRATEGY_BOTH       = 3,
   STRATEGY_DISABLED   = 4
  };

enum ENUM_STRATEGY_ID
  {
   STRATEGY_NONE        = 0,
   STRATEGY_TREND       = 1,
   STRATEGY_PULLBACK    = 2,
   STRATEGY_BREAKOUT    = 3,
   STRATEGY_MEANREV     = 4,
   STRATEGY_PRICEACTION = 5,
   STRATEGY_LIQUIDITY   = 6,
   STRATEGY_RANDOM      = 7
  };

enum ENUM_MARKET_REGIME
  {
   REGIME_UNKNOWN   = 0,
   REGIME_TREND_UP  = 1,
   REGIME_TREND_DOWN= 2,
   REGIME_RANGE     = 3,
   REGIME_TRANSITION= 4,
   REGIME_VOLATILE  = 5
  };

enum ENUM_VOL_CLASS
  {
   VOL_LOW      = 0,
   VOL_NORMAL   = 1,
   VOL_HIGH     = 2,
   VOL_EXTREME  = 3
  };

enum ENUM_ENTRY_MODEL
  {
   ENTRY_CLOSED_CANDLE = 0,
   ENTRY_BREAKOUT_RETEST = 1,
   ENTRY_MA_PULLBACK = 2,
   ENTRY_MOMENTUM_CONFIRM = 3,
   ENTRY_MEANREV_CONFIRM = 4,
   ENTRY_SWING_REJECTION = 5
  };

enum ENUM_EXIT_MODEL
  {
   EXIT_FIXED_RR = 0,
   EXIT_ATR_RR = 1,
   EXIT_SWING_TARGET = 2,
   EXIT_TIME = 3
  };

enum ENUM_SIZING_MODE
  {
   SIZING_FIXED = 0,
   SIZING_DYNAMIC = 1,
   SIZING_DYNAMIC_CAPACITY = 2
  };

enum ENUM_ACCOUNT_UNIT
  {
   ACCOUNT_UNIT_AUTO = 0,
   ACCOUNT_UNIT_STANDARD = 1,
   ACCOUNT_UNIT_CENT = 2
  };

enum ENUM_LOG_LEVEL
  {
   LOG_ERRORS = 0,
   LOG_TRADES = 1,
   LOG_SETUPS = 2,
   LOG_ALL = 3
  };

struct SymbolSpec
  {
   string symbol;
   int    digits;
   double point;
   double tickSize;
   double tickValue;
   double contractSize;
   double volumeMin;
   double volumeMax;
   double volumeStep;
   long   stopsLevel;
   long   freezeLevel;
   long   tradeMode;
   double marginInitial;
   double marginMaintenance;
   double spreadPoints;
   double leverage;
   string currencyBase;
   string currencyProfit;
   string currencyMargin;
   double minLotMargin;
   double minLotProfitOnePoint;
  };

struct AccountSnapshot
  {
   long   login;
   string currency;
   long   leverage;
   long   tradeMode;
   double balance;
   double equity;
   double freeMargin;
   double margin;
   double marginLevel;
  };

struct FeasibilityReport
  {
   bool   feasible;
   double riskBudget;
   double minLotRisk;
   double minLotRiskPct;
   double minLotMargin;
   double minLotMarginPct;
   double maxStopDistanceWithinBudget;
   string reason;
  };

struct SwingPoint
  {
   int      shift;
   int      confirmShift;
   int      type;       // +1 high, -1 low
   double   price;
   datetime time;
  };

struct ZoneInfo
  {
   int      dir;
   int      source;     // 1 order block, 2 FVG
   double   top;
   double   bottom;
   int      knownShift;
   int      originShift;
   double   atrAtKnown;
   datetime knownTime;
  };

struct StructureState
  {
   int trend;            // -1, 0, +1
   int lastEventType;    // 1 BOS, 2 CHoCH
   int lastEventDir;
   int lastChochDir;
   int lastBosDir;
   int lastEventShift;
   double activeHigh;
   double activeLow;
   bool activeHighBroken;
   bool activeLowBroken;
   double rangeHigh;
   double rangeLow;
   double compressionRatio; // recent range / older range
  };

struct TrendState
  {
   double ema9;
   double ema20;
   double ema50;
   double ema100;
   double ema200;
   double ema9Slope;
   double ema20Slope;
   double priceDistanceEma20Atr;
   int    alignment; // +1 bullish, -1 bearish, 0 mixed
   bool   crossUp;
   bool   crossDown;
  };

struct MomentumState
  {
   double rsi;
   double macd;
   double macdSignal;
   double macdHist;
   double momentum;
   double roc;
   double stochasticK;
   double stochasticD;
   double adx;
   double plusDi;
   double minusDi;
   int    divergence; // +1 bullish, -1 bearish, 0 none
  };

struct VolatilityState
  {
   double atr;
   double atrRelative;
   double atrPercentile;
   double bbWidth;
   double bbWidthPercentile;
   double stdDev;
   double realizedVol;
   double rollingVol;
   ENUM_VOL_CLASS classification;
  };

struct PriceActionState
  {
   bool bullishEngulfing;
   bool bearishEngulfing;
   bool bullPin;
   bool bearPin;
   bool insideBar;
   bool outsideBar;
   bool strongBull;
   bool strongBear;
   bool breakoutCandle;
   bool failedBreakout;
   bool retestCandle;
   int  consecutiveBull;
   int  consecutiveBear;
  };

struct SRLevel
  {
   double price;
   int    touches;
   int    lastShift;
   int    type; // +1 resistance, -1 support
  };

struct SRState
  {
   double nearestSupport;
   double nearestResistance;
   int    supportTouches;
   int    resistanceTouches;
  };

struct RegimeState
  {
   ENUM_MARKET_REGIME regime;
   ENUM_VOL_CLASS volClass;
   int trendDirection;
   double trendStrength;
   double rangeWidthAtr;
   string reason;
  };

struct LiquidityState
  {
   bool   sweptLow;
   bool   sweptHigh;
   bool   bullishFvg;
   bool   bearishFvg;
   bool   bullishOrderBlock;
   bool   bearishOrderBlock;
   double bullZoneTop;
   double bullZoneBottom;
   double bearZoneTop;
   double bearZoneBottom;
   int    zoneCount;
  };

struct SetupResult
  {
   bool   valid;
   int    dir;
   double rawStop;
   double target;
   ENUM_STRATEGY_ID strategy;
   string reason;
  };

struct StrategyContext
  {
   TrendState      trend;
   MomentumState   momentum;
   VolatilityState volatility;
   PriceActionState priceAction;
   StructureState  structure;
   SRState         sr;
   RegimeState     regime;
   LiquidityState  liquidity;
  };

struct ScoreBreakdown
  {
   double trend;
   double structure;
   double momentum;
   double priceAction;
   double volatility;
   double confirmation;
   double total;
  };

struct Signal
  {
   bool              valid;
   ENUM_STRATEGY_ID  strategy;
   int               dir;       // +1 buy, -1 sell
   double            entry;
   double            sl;
   double            tp;
   double            rr;
   double            atr;
   double            spreadPoints;
   datetime          barTime;
   string            reason;
   ScoreBreakdown    score;
   string            engineName;
  };

struct TradeMeta
  {
   ulong    positionId;
   string   symbol;
   int      dir;
   ENUM_STRATEGY_ID strategy;
   string   engineName;
   double   entry;
   double   sl;
   double   tp;
   double   initialRisk;
   double   initialVolume;
   double   riskMoney;
   double   spreadPoints;
   datetime openTime;
   bool     beMoved;
   bool     partialDone;
   string   comment;
  };

struct RiskDecision
  {
   bool   approved;
   double volume;
   double riskMoney;
   double margin;
   string reason;
  };

struct StrategyPerformance
  {
   int    trades;
   int    wins;
   int    losses;
   double netProfit;
   double grossProfit;
   double grossLoss;
   double profitFactor;
   double expectancyR;
   double maxDrawdownPct;
   int    maxConsecutiveLosses;
   bool   validationPassed;
   string validationReason;
  };

#endif // VOL75_TYPES_MQH
