//+------------------------------------------------------------------+
//|                                                    SMC_Types.mqh |
//|  Shared enums and plain data structures for the SMC scalper.     |
//|  No trading logic lives here.                                    |
//+------------------------------------------------------------------+
#ifndef SMC_TYPES_MQH
#define SMC_TYPES_MQH

//--- Which kind of SMC entry zone may be used.
enum ENUM_ZONE_SOURCE
  {
   ZONE_OB   = 0,   // Order block only
   ZONE_FVG  = 1,   // Fair value gap only
   ZONE_BOTH = 2    // Both (order block wins ties)
  };

//--- What confirms an entry after a liquidity sweep.
enum ENUM_CONFIRM_MODE
  {
   CONFIRM_CHOCH  = 0, // Lower-timeframe CHoCH in bias direction
   CONFIRM_RETEST = 1, // First retest of the entry zone
   CONFIRM_EITHER = 2  // Either CHoCH or first retest
  };

//--- Explicit account money-unit declaration. AUTO trusts only cent labels;
//--- a major label must be confirmed as STANDARD (or CENT if mislabeled).
enum ENUM_ACCOUNT_UNIT
  {
   ACCOUNT_UNIT_AUTO     = 0, // Auto (cent labels only; major labels require confirmation)
   ACCOUNT_UNIT_STANDARD = 1, // Standard major units (explicit operator confirmation)
   ACCOUNT_UNIT_CENT     = 2  // Cent units (explicit; use for mislabeled cent accounts)
  };

//--- Journal verbosity. Higher levels include all lower levels.
enum ENUM_LOG_LEVEL
  {
   LOG_ERRORS = 0,  // Errors and kill-switch events only
   LOG_TRADES = 1,  // Entries, exits, risk rejections
   LOG_SETUPS = 2,  // Also log actionable setup decisions
   LOG_ALL    = 3   // Log every evaluated bar (very verbose)
  };

//--- One confirmed fractal swing point.
struct SwingPoint
  {
   int      shift;        // Bar shift of the swing (>= 1, closed bars only)
   int      confirmShift; // shift - fractalBars: bar that confirmed the swing
   int      type;         // +1 swing high, -1 swing low
   double   price;        // Swing high (high) or swing low (low)
   datetime time;         // Open time of the swing bar
   datetime confirmTime;  // Open time of the confirming bar
  };

//--- Result of the market-structure walk on one timeframe.
struct StructureState
  {
   int      trend;           // -1 bearish, 0 unknown/range, +1 bullish
   int      lastEventType;   // 0 none, 1 BOS, 2 CHoCH
   int      lastEventDir;    // +1 bullish break, -1 bearish break
   int      lastEventShift;  // bar shift of the last break
   datetime lastEventTime;
   int      lastChochDir;    // +1/-1, 0 none
   int      lastChochShift;  // bar shift of the last CHoCH
   datetime lastChochTime;
   int      lastBosDir;
   int      lastBosShift;
   double   activeHigh;      // latest unbroken confirmed swing high
   double   activeLow;       // latest unbroken confirmed swing low
   int      activeHighShift;
   int      activeLowShift;
   bool     activeHighBroken;
   bool     activeLowBroken;
  };

//--- A recent liquidity sweep (take-out and close back inside).
struct SweepInfo
  {
   bool     found;
   int      dir;          // +1 swept a low (bullish), -1 swept a high (bearish)
   int      shift;        // bar shift of the sweep candle
   datetime time;
   double   level;        // prior swing level that was taken
   double   extreme;      // low (bullish) or high (bearish) of the sweep bar
   double   atrValue;     // ATR(14) at the sweep bar
  };

//--- An order block or fair-value-gap entry zone.
struct ZoneInfo
  {
   int      dir;          // +1 bullish zone (long), -1 bearish zone (short)
   int      source;       // ENUM_ZONE_SOURCE: ZONE_OB or ZONE_FVG
   double   top;          // upper price of the zone
   double   bottom;       // lower price of the zone
   int      knownShift;   // bar shift when the zone became knowable
   int      originShift;  // bar shift of the OB candle / third FVG candle
   double   atrAtKnown;   // ATR at knownShift
   datetime knownTime;
  };

//--- Metadata for one EA position, needed for management and the CSV journal.
struct TradeMeta
  {
   ulong    positionId;
   string   symbol;
   int      dir;             // +1 long, -1 short
   string   zoneType;        // "OB", "FVG" or "RESTORED"
   double   entry;
   double   sl;
   double   tp;
   double   initialRisk;     // price distance (entry to initial SL)
   double   initialVolume;
   double   riskMoney;       // account-currency risk of the initial position
   double   spreadPoints;    // spread at entry, in broker points
   datetime openTime;
   bool     beMoved;
   bool     partialDone;
   string   comment;
  };

#endif // SMC_TYPES_MQH
//+------------------------------------------------------------------+
