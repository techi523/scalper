//+------------------------------------------------------------------+
//|                                                   SMC_Utils.mqh |
//|  Small, dependency-free helpers: time, price, spread, logging,    |
//|  persistence and market-data loading.                             |
//+------------------------------------------------------------------+
#ifndef SMC_UTILS_MQH
#define SMC_UTILS_MQH

#include "SMC_Inputs.mqh"
#include "SMC_State.mqh"

//+------------------------------------------------------------------+
//| Environment / identity                                           |
//+------------------------------------------------------------------+
bool IsTester()
  {
   return (MQLInfoInteger(MQL_TESTER) != 0);
  }

string MagicStr()
  {
   return IntegerToString((long)InpMagic);
  }

string DirText(int dir)
  {
   if(dir > 0) return "LONG";
   if(dir < 0) return "SHORT";
   return "NONE";
  }

string ZoneSourceText(int source)
  {
   if(source == ZONE_OB)  return "OB";
   if(source == ZONE_FVG) return "FVG";
   return "BOTH";
  }

//+------------------------------------------------------------------+
//| Global-variable persistence (survives terminal restarts)         |
//+------------------------------------------------------------------+
string SafeGVToken(const string value)
  {
   string out = "";
   int len = StringLen(value);
   for(int i = 0; i < len; i++)
     {
      ushort ch = StringGetCharacter(value, i);
      bool ok = ((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
                 (ch >= '0' && ch <= '9') || ch == '_');
      out += (ok ? ShortToString(ch) : "_");
     }
   if(out == "")
      out = "X";
   return out;
  }

string GVName(const string suffix)
  {
   return g_gvPrefix + suffix;
  }

bool GVSet(const string suffix, double value)
  {
   string name = GVName(suffix);
   if(StringLen(name) > 63)
     {
      LogError(StringFormat("GlobalVariable name '%s' exceeds 63 characters; "
                            "risk state cannot be persisted.", name));
      return false;
     }
   if(!GlobalVariableSet(name, value))
     {
      LogError(StringFormat("GlobalVariableSet('%s') failed (error %d).",
                            name, GetLastError()));
      return false;
     }
   return true;
  }

double GVGet(const string suffix, double defaultValue)
  {
   string name = GVName(suffix);
   if(!GlobalVariableCheck(name))
      return defaultValue;
   return GlobalVariableGet(name);
  }

void GVDel(const string suffix)
  {
   string name = GVName(suffix);
   if(GlobalVariableCheck(name))
      GlobalVariableDel(name);
  }

//+------------------------------------------------------------------+
//| Numeric helpers                                                  |
//+------------------------------------------------------------------+
bool IsFiniteNumber(const double value)
  {
   return (MathIsValidNumber(value) && value == value);
  }

bool IsFinitePositive(const double value)
  {
   return (IsFiniteNumber(value) && value > 0.0);
  }

double SafeDiv(const double numerator, const double denominator, const double fallback = 0.0)
  {
   if(!IsFiniteNumber(denominator) || MathAbs(denominator) < 1.0e-12)
      return fallback;
   double result = numerator / denominator;
   return IsFiniteNumber(result) ? result : fallback;
  }

double NormalizePrice(const double price)
  {
   return NormalizeDouble(price, g_digits);
  }

double AlignToTick(const double price)
  {
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(!IsFinitePositive(tickSize))
      tickSize = g_point;
   if(!IsFinitePositive(tickSize))
      return NormalizePrice(price);
   return NormalizePrice(MathRound(price / tickSize) * tickSize);
  }

double RoundDownVolume(const double volume)
  {
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(!IsFinitePositive(step) || !IsFinitePositive(volume))
      return 0.0;
   double rounded = MathFloor(volume / step + 1.0e-9) * step;
   if(IsFinitePositive(maxLot))
      rounded = MathMin(rounded, maxLot);
   return NormalizeDouble(rounded, 8);
  }

double StopsLevelPrice()
  {
   long stops = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long freeze = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   long points = MathMax(stops, freeze);
   if(points < 0)
      points = 0;
   return (double)points * g_point;
  }

//+------------------------------------------------------------------+
//| Market data helpers                                              |
//+------------------------------------------------------------------+
bool GetTick(MqlTick &tick)
  {
   if(!SymbolInfoTick(_Symbol, tick))
      return false;
   //--- a crossed or zero-spread quote is not tradable for this EA: the
   //--- spread-based minimum stop would become meaningless.
   return (IsFinitePositive(tick.bid) && IsFinitePositive(tick.ask) &&
           tick.ask > tick.bid);
  }

double CurrentSpreadPrice()
  {
   MqlTick tick;
   if(!GetTick(tick))
      return 0.0;
   return MathMax(0.0, tick.ask - tick.bid);
  }

double CurrentSpreadPoints()
  {
   if(!IsFinitePositive(g_point))
      return 0.0;
   return CurrentSpreadPrice() / g_point;
  }

int TodayKey(const datetime t)
  {
   MqlDateTime dt;
   TimeToStruct(t, dt);
   return dt.year * 10000 + dt.mon * 100 + dt.day;
  }

double HourOfDay(const datetime t)
  {
   MqlDateTime dt;
   TimeToStruct(t, dt);
   return (double)dt.hour + (double)dt.min / 60.0 + (double)dt.sec / 3600.0;
  }

//--- Window that may cross midnight (e.g. 23.5 -> 0.5).
bool InWindow(const double hour, const double start, const double end)
  {
   if(!IsFiniteNumber(start) || !IsFiniteNumber(end))
      return false;
   if(MathAbs(start - end) < 1.0e-9)
      return false;
   if(start < end)
      return (hour >= start && hour < end);
   return (hour >= start || hour < end);
  }

bool IsTradeDay(const datetime t)
  {
   MqlDateTime dt;
   TimeToStruct(t, dt);
   switch(dt.day_of_week)
     {
      case 1: return InpTradeMonday;
      case 2: return InpTradeTuesday;
      case 3: return InpTradeWednesday;
      case 4: return InpTradeThursday;
      case 5: return InpTradeFriday;
      default: return false;
     }
  }

//+------------------------------------------------------------------+
//| Session / rollover filter. Times are broker server time.          |
//+------------------------------------------------------------------+
bool IsSessionAllowed(const datetime serverTime, string &why)
  {
   why = "";
   MqlDateTime dt;
   TimeToStruct(serverTime, dt);
   double hour = HourOfDay(serverTime);

   if(!IsTradeDay(serverTime))
     {
      why = "not an enabled trading day";
      return false;
     }

   if(InpSkipRollover && InWindow(hour, InpRolloverStartHour, InpRolloverEndHour))
     {
      why = StringFormat("rollover window %.2f-%.2f server", InpRolloverStartHour, InpRolloverEndHour);
      return false;
     }

   if(dt.day_of_week == 5 && InpFridayNoNewAfter > 0.0 && hour >= InpFridayNoNewAfter)
     {
      why = StringFormat("Friday no-new-entry cutoff %.2f", InpFridayNoNewAfter);
      return false;
     }

   bool sessionFilterEnabled = (InpUseLondonSession || InpUseOverlapSession);
   if(!sessionFilterEnabled)
      return true;

   bool london = (InpUseLondonSession &&
                  InWindow(hour, InpLondonStartHour, InpLondonEndHour));
   bool overlap = (InpUseOverlapSession &&
                   InWindow(hour, InpOverlapStartHour, InpOverlapEndHour));

   if(!london && !overlap)
     {
      why = StringFormat("outside London/overlap windows (server hour %.2f)", hour);
      return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Logging                                                          |
//+------------------------------------------------------------------+
void LogMessage(const ENUM_LOG_LEVEL level, const string message)
  {
   if((int)level > (int)InpLogLevel)
      return;
   PrintFormat("[SMC %s] %s", MagicStr(), message);
  }

void LogError(const string message)
  {
   PrintFormat("[SMC %s][ERROR] %s", MagicStr(), message);
  }

void LogTradeEvent(const string message)
  {
   LogMessage(LOG_TRADES, message);
  }

void LogSetupEvent(const string message)
  {
   LogMessage(LOG_SETUPS, message);
  }

void LogVerboseEvent(const string message)
  {
   LogMessage(LOG_ALL, message);
  }

//--- Per-bar decision logging. InpLogBarDecisions defaults to true so the
//--- journal records why every bar was skipped; switch it off for long tests.
void LogDecision(const string message)
  {
   if(InpLogBarDecisions)
      LogSetupEvent(message);
   else
      LogVerboseEvent(message);
  }

//+------------------------------------------------------------------+
//| Data loading. All arrays are forced to series order: index 0 is  |
//| the forming bar; index >= 1 are closed bars.                     |
//+------------------------------------------------------------------+
bool LoadRates(const ENUM_TIMEFRAMES tf, const int count, MqlRates &rates[])
  {
   if(count < 2)
      return false;
   int available = Bars(_Symbol, tf);
   if(available < count)
     {
      static datetime lastWarn = 0;
      if(TimeCurrent() - lastWarn > 300)
        {
         lastWarn = TimeCurrent();
         LogError(StringFormat("Not enough %s bars: need %d, have %d",
                               EnumToString(tf), count, available));
        }
      return false;
     }
   ArraySetAsSeries(rates, true);
   int copied = CopyRates(_Symbol, tf, 0, count, rates);
   if(copied != count)
     {
      LogError(StringFormat("CopyRates(%s,%d) returned %d", EnumToString(tf), count, copied));
      return false;
     }
   return true;
  }

bool LoadAtr(const int count, double &atr[])
  {
   if(g_atrHandle == INVALID_HANDLE || count < 2)
      return false;
   ArraySetAsSeries(atr, true);
   int copied = CopyBuffer(g_atrHandle, 0, 0, count, atr);
   if(copied != count)
     {
      LogError(StringFormat("CopyBuffer(ATR) returned %d of %d", copied, count));
      return false;
     }
   return true;
  }

double AtrAt(const double &atr[], const int shift)
  {
   if(shift < 0 || shift >= ArraySize(atr))
      return 0.0;
   double value = atr[shift];
   return IsFinitePositive(value) ? value : 0.0;
  }

void SafeSleepMs(const int milliseconds)
  {
   if(milliseconds <= 0)
      return;
   if(!IsTester())
      Sleep(milliseconds);
  }

#endif // SMC_UTILS_MQH
//+------------------------------------------------------------------+
