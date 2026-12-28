#ifndef VOL75_TYPES_MQH
#define VOL75_TYPES_MQH

enum ENUM_ZONE_SOURCE { ZONE_OB=0, ZONE_FVG=1, ZONE_BOTH=2 };
enum ENUM_CONFIRM_MODE { CONFIRM_CHOCH=0, CONFIRM_RETEST=1, CONFIRM_EITHER=2 };
enum ENUM_ACCOUNT_UNIT { ACCOUNT_UNIT_AUTO=0, ACCOUNT_UNIT_STANDARD=1, ACCOUNT_UNIT_CENT=2 };
enum ENUM_LOG_LEVEL { LOG_ERRORS=0, LOG_TRADES=1, LOG_SETUPS=2, LOG_ALL=3 };

enum ENUM_VOL75_ENGINE
  {
   ENGINE_NONE = 0,
   ENGINE_SMC = 1,
   ENGINE_TREND_MOMENTUM = 2,
   ENGINE_MEAN_REVERSION = 3,
   ENGINE_BREAKOUT_RECLAIM = 4,
   ENGINE_VOLATILITY_ADAPTIVE = 5,
   ENGINE_RANDOM_CONTROL = 6
  };

struct SignalResult
  {
   bool   valid;
   int    dir;            // +1 buy, -1 sell
   double entry;
   double sl;
   double tp;
   string reason;
   string engine;
  };

struct TradeMeta
  {
   ulong    positionId;
   string   symbol;
   int      dir;
   string   engine;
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
   double spreadPoints;
   long   stopsLevel;
   long   freezeLevel;
   long   tradeMode;
  };

#endif // VOL75_TYPES_MQH
