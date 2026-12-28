#ifndef VOL75_UTILS_MQH
#define VOL75_UTILS_MQH

#include "VOL75_Inputs.mqh"
#include "VOL75_State.mqh"

bool IsFiniteNumber(const double v) { return MathIsValidNumber(v) && MathAbs(v) <= 1.0e100; }
bool IsFinitePositive(const double v) { return IsFiniteNumber(v) && v > 0.0; }

string TrimUpper(string s) { StringTrimLeft(s); StringTrimRight(s); StringToUpper(s); return s; }

bool IsSundayMaintenance(const datetime t)
  {
   if(!InpSkipSundayMaintenance) return false;
   MqlDateTime dt; TimeToStruct(t, dt);
   if(dt.day_of_week != 0) return false;
   double h = (double)dt.hour + (double)dt.min/60.0;
   if(InpSundayMaintenanceStartHour == 0.0 && InpSundayMaintenanceEndHour == 0.0) return false; // not configured
   if(InpSundayMaintenanceStartHour <= InpSundayMaintenanceEndHour)
      return (h >= InpSundayMaintenanceStartHour && h < InpSundayMaintenanceEndHour);
   return (h >= InpSundayMaintenanceStartHour || h < InpSundayMaintenanceEndHour);
  }

bool IsSessionAllowed(const datetime t)
  {
   if(InpSkipSundayMaintenance && IsSundayMaintenance(t)) return false;
   if(!InpUseSessionFilter) return true;
   MqlDateTime dt; TimeToStruct(t, dt);
   double h = (double)dt.hour + (double)dt.min/60.0;
   if(InpSessionStartHour <= InpSessionEndHour)
      return (h >= InpSessionStartHour && h < InpSessionEndHour);
   return (h >= InpSessionStartHour || h < InpSessionEndHour);
  }

string SafeGVToken(string s)
  {
   string out="";
   for(int i=0;i<StringLen(s);i++)
     {
      ushort c=StringGetCharacter(s,i);
      bool ok=(c>='0'&&c<='9')||(c>='A'&&c<='Z')||(c>='a'&&c<='z')||c=='_';
      out += (ok ? StringSubstr(s,i,1) : "_");
     }
   return out;
  }

string LogPrefix() { return "[VOL75 " + IntegerToString((long)InpMagic) + "] "; }
void LogError(const string msg) { Print(LogPrefix(), "[ERROR] ", msg); }
void LogWarn(const string msg)  { Print(LogPrefix(), "[WARN] ", msg); }
void LogInfo(const string msg)  { if(InpLogLevel >= LOG_SETUPS) Print(LogPrefix(), msg); }
void LogDecision(const string msg) { if(InpLogBarDecisions && InpLogLevel >= LOG_ALL) Print(LogPrefix(), msg); }
void LogTradeEvent(const string msg) { if(InpLogLevel >= LOG_TRADES) Print(LogPrefix(), msg); }

bool GetTick(const string symbol, MqlTick &tick)
  {
   if(!SymbolInfoTick(symbol, tick)) return false;
   if(tick.bid <= 0.0 || tick.ask <= 0.0 || tick.ask < tick.bid) return false;
   return true;
  }

double CurrentSpreadPoints(const string symbol)
  {
   MqlTick t; if(!GetTick(symbol,t)) return 0.0;
   double p = SymbolInfoDouble(symbol, SYMBOL_POINT);
   if(!IsFinitePositive(p)) return 0.0;
   return (t.ask - t.bid) / p;
  }

double StopsLevelPrice(const string symbol)
  {
   long stops = (long)SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double p = SymbolInfoDouble(symbol, SYMBOL_POINT);
   if(stops < 0) stops = 0;
   return stops * p;
  }

double NormalizePrice(const string symbol, const double price)
  {
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   double p = price;
   if(IsFinitePositive(tickSize))
      p = MathRound(p / tickSize) * tickSize;
   return NormalizeDouble(p, digits);
  }

double NormalizeVolume(const string symbol, double vol)
  {
   double minv = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   double maxv = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   if(!IsFinitePositive(minv) || !IsFinitePositive(maxv) || !IsFinitePositive(step)) return 0.0;
   double v = MathFloor(vol / step) * step;
   v = NormalizeDouble(v, 8);
   if(v < minv) return 0.0;
   if(v > maxv) v = maxv;
   return v;
  }

bool GetRatesClosed(const string symbol, const ENUM_TIMEFRAMES tf, const int barsNeeded, MqlRates &rates[])
  {
   int total = Bars(symbol, tf);
   if(total < barsNeeded + 5) return false;
   ArraySetAsSeries(rates, true);
   int copied = CopyRates(symbol, tf, 1, barsNeeded, rates);
   if(copied < barsNeeded) return false;
   return true;
  }

double AtrValue(const string symbol, const ENUM_TIMEFRAMES tf, const int period, const int shift)
  {
   int handle = iATR(symbol, tf, period);
   if(handle == INVALID_HANDLE) return 0.0;
   double buf[]; ArraySetAsSeries(buf,true);
   if(CopyBuffer(handle,0,shift,1,buf) < 1) { IndicatorRelease(handle); return 0.0; }
   IndicatorRelease(handle);
   return buf[0];
  }

bool ResolveVol75Symbol(string &resolved)
  {
   resolved = "";
   string pattern = InpSymbolPattern;
   string p = TrimUpper(pattern);
   int total = SymbolsTotal(true);
   // exact first
   for(int i=0;i<total;i++)
     {
      string name = SymbolName(i,true);
      if(TrimUpper(name) == p)
        {
         if(SymbolSelect(name,true)) { resolved=name; return true; }
        }
     }
   // contains
   for(int i=0;i<total;i++)
     {
      string name = SymbolName(i,true);
      string up = TrimUpper(name);
      if(StringFind(up, p) >= 0 || StringFind(up, "VOLATILITY 75") >= 0 || StringFind(up, "VOL75") >= 0 || (StringFind(up,"VOL")>=0 && StringFind(up,"75")>=0))
        {
         if(SymbolSelect(name,true)) { resolved=name; return true; }
        }
     }
   return false;
  }

string MoneyUnitName(const ENUM_ACCOUNT_UNIT u)
  {
   if(u==ACCOUNT_UNIT_STANDARD) return "STANDARD";
   if(u==ACCOUNT_UNIT_CENT) return "CENT";
   return "AUTO";
  }


//+------------------------------------------------------------------+
//| Persistence helpers (namespaced by magic + symbol).               |
//+------------------------------------------------------------------+
string GVName(const string suffix) { return g_gvPrefix + suffix; }

bool GVSetDouble(const string suffix, const double value)
  {
   string name = GVName(suffix);
   if(StringLen(name) > 63) { LogError("GlobalVariable name too long: " + name); return false; }
   if(!GlobalVariableSet(name, value)) { LogError(StringFormat("GlobalVariableSet(%s) failed (error %d)", name, GetLastError())); return false; }
   return true;
  }

double GVGetDouble(const string suffix, const double fallback)
  {
   string name = GVName(suffix);
   if(!GlobalVariableCheck(name)) return fallback;
   return GlobalVariableGet(name);
  }

bool GVSetInt(const string suffix, const long value)
  {
   string name = GVName(suffix);
   if(StringLen(name) > 63) { LogError("GlobalVariable name too long: " + name); return false; }
   if(!GlobalVariableSet(name, (double)value)) { LogError(StringFormat("GlobalVariableSet(%s) failed (error %d)", name, GetLastError())); return false; }
   return true;
  }

long GVGetInt(const string suffix, const long fallback)
  {
   string name = GVName(suffix);
   if(!GlobalVariableCheck(name)) return fallback;
   return (long)GlobalVariableGet(name);
  }

//+------------------------------------------------------------------+
//| Data loading (series order: index 0 = forming bar).               |
//+------------------------------------------------------------------+
bool LoadRates(const ENUM_TIMEFRAMES tf, const int count, MqlRates &rates[])
  {
   if(count < 2) return false;
   string symbol = (g_symbol != "" ? g_symbol : _Symbol);
   int available = Bars(symbol, tf);
   if(available < count) return false;
   ArraySetAsSeries(rates, true);
   int copied = CopyRates(symbol, tf, 0, count, rates);
   return (copied == count);
  }

double AtrAt(const double &atr[], const int shift)
  {
   if(shift < 0 || shift >= ArraySize(atr)) return 0.0;
   double value = atr[shift];
   return IsFinitePositive(value) ? value : 0.0;
  }

#endif // VOL75_UTILS_MQH
