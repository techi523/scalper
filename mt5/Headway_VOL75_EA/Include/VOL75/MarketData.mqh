//+------------------------------------------------------------------+
//|                                                    MarketData.mqh |
//|  Causal market-data access, indicator primitives and statistics.  |
//|  Every technical function uses closed bars only (shift >= 1).     |
//+------------------------------------------------------------------+
#ifndef VOL75_MARKET_DATA_MQH
#define VOL75_MARKET_DATA_MQH

#include "InstrumentManager.mqh"

bool IsFiniteNumber(const double v) { return MathIsValidNumber(v) && MathAbs(v) <= 1.0e100; }
bool IsFinitePositive(const double v) { return IsFiniteNumber(v) && v > 0.0; }
double SafeDiv(const double a, const double b, const double fallback = 0.0)
  { return (IsFiniteNumber(b) && MathAbs(b) > 1.0e-15 && IsFiniteNumber(a)) ? a / b : fallback; }

bool LoadRates(const string symbol, const ENUM_TIMEFRAMES tf, const int count, MqlRates &rates[])
  {
   if(count < 3) return false;
   if(Bars(symbol, tf) < count) return false;
   ArraySetAsSeries(rates, true);
   int copied = CopyRates(symbol, tf, 0, count, rates);
   return (copied == count);
  }

bool GetTickSafe(const string symbol, MqlTick &tick)
  {
   if(!SymbolInfoTick(symbol, tick)) return false;
   if(!IsFinitePositive(tick.bid) || !IsFinitePositive(tick.ask) || tick.ask < tick.bid) return false;
   if(tick.time <= 0) return false;
   int now = (int)TimeCurrent();
   int tickTime = (int)tick.time;
   if(now > 0 && tickTime > now + 5) return false;
   if(InpStaleTickSeconds > 0 && now > 0 && (now - tickTime) > InpStaleTickSeconds) return false;
   return true;
  }

double CurrentSpreadPoints(const string symbol)
  {
   MqlTick t;
   if(!GetTickSafe(symbol, t) || !IsFinitePositive(g_spec.point)) return 0.0;
   return (t.ask - t.bid) / g_spec.point;
  }

double NormalizePrice(const string symbol, double price)
  {
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   double tick = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   if(IsFinitePositive(tick)) price = MathRound(price / tick) * tick;
   return NormalizeDouble(price, digits);
  }

double NormalizeVolume(const string symbol, const double volume)
  {
   double minv = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   double maxv = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   if(!IsFinitePositive(minv) || !IsFinitePositive(step) || maxv < minv) return 0.0;
   double v = MathFloor(volume / step + 1.0e-9) * step;
   v = NormalizeDouble(v, 8);
   if(v < minv) return 0.0;
   if(v > maxv) v = maxv;
   return v;
  }

double SmaAt(const MqlRates &r[], const int period, const int startShift)
  {
   if(period < 1 || startShift < 1) return 0.0;
   if(ArraySize(r) < startShift + period) return 0.0;
   double sum = 0.0;
   for(int i = startShift; i < startShift + period; i++) sum += r[i].close;
   return sum / (double)period;
  }

double EmaAt(const MqlRates &r[], const int period, const int startShift)
  {
   if(period < 1 || startShift < 1) return 0.0;
   int n = ArraySize(r);
   if(n < startShift + period + 11) return 0.0;
   double alpha = 2.0 / (period + 1.0);
   double e = SmaAt(r, period, startShift + 10);
   if(!IsFinitePositive(e)) return 0.0;
   for(int i = startShift + 9; i >= startShift; i--) e = alpha * r[i].close + (1.0 - alpha) * e;
   return e;
  }

double HighestHigh(const MqlRates &r[], const int lookback, const int startShift)
  {
   if(lookback < 1 || startShift < 1 || ArraySize(r) < startShift + lookback) return 0.0;
   double h = -1.0e100;
   for(int i = startShift; i < startShift + lookback; i++) if(r[i].high > h) h = r[i].high;
   return (h > 0.0 ? h : 0.0);
  }

double LowestLow(const MqlRates &r[], const int lookback, const int startShift)
  {
   if(lookback < 1 || startShift < 1 || ArraySize(r) < startShift + lookback) return 0.0;
   double l = 1.0e100;
   for(int i = startShift; i < startShift + lookback; i++) if(r[i].low < l) l = r[i].low;
   return (l < 1.0e100 ? l : 0.0);
  }

double AverageRange(const MqlRates &r[], const int period, const int startShift)
  {
   if(period < 2 || startShift < 1 || ArraySize(r) < startShift + period) return 0.0;
   double sum = 0.0;
   for(int i = startShift; i < startShift + period; i++) sum += (r[i].high - r[i].low);
   return sum / (double)period;
  }

double StdDevAt(const MqlRates &r[], const int period, const int startShift)
  {
   if(period < 2 || startShift < 1 || ArraySize(r) < startShift + period) return 0.0;
   double mean = SmaAt(r, period, startShift);
   double sum = 0.0;
   for(int i = startShift; i < startShift + period; i++)
     { double d = r[i].close - mean; sum += d * d; }
   return MathSqrt(sum / (double)period);
  }

double AtrAt(const MqlRates &r[], const int period, const int startShift)
  {
   if(period < 2 || startShift < 1) return 0.0;
   int n = ArraySize(r);
   if(n < startShift + period + 1) return 0.0;
   double sum = 0.0;
   for(int i = startShift; i < startShift + period; i++)
     {
      double prevClose = r[i + 1].close;
      double tr = MathMax(r[i].high - r[i].low,
                   MathMax(MathAbs(r[i].high - prevClose), MathAbs(r[i].low - prevClose)));
      sum += tr;
     }
   return sum / (double)period;
  }

double Median(const double &values[])
  {
   int n = ArraySize(values);
   if(n < 1) return 0.0;
   double copy[];
   ArrayResize(copy, n);
   ArrayCopy(copy, values, 0, 0, n);
   ArraySort(copy);
   if((n % 2) == 1) return copy[n / 2];
   return 0.5 * (copy[n / 2 - 1] + copy[n / 2]);
  }

double PercentileRank(const double &values[], const double value)
  {
   int n = ArraySize(values);
   if(n < 1) return 0.0;
   int count = 0;
   for(int i = 0; i < n; i++) if(values[i] <= value) count++;
   return 100.0 * (double)count / (double)n;
  }

double RealizedVolatility(const MqlRates &r[], const int period, const int startShift)
  {
   if(period < 3 || startShift < 1 || ArraySize(r) < startShift + period + 1) return 0.0;
   double sum = 0.0;
   double sum2 = 0.0;
   int n = 0;
   for(int i = startShift; i < startShift + period; i++)
     {
      double ret = MathLog(r[i].close / r[i + 1].close);
      if(!IsFiniteNumber(ret)) continue;
      sum += ret; sum2 += ret * ret; n++;
     }
   if(n < 2) return 0.0;
   double mean = sum / n;
   double var = MathMax(0.0, sum2 / n - mean * mean);
   return MathSqrt(var);
  }

bool StaleTick(const MqlTick &t, const int maxSeconds)
  {
   return (maxSeconds > 0 && (TimeCurrent() - t.time) > maxSeconds);
  }

string TimeframeName(const ENUM_TIMEFRAMES tf)
  {
   return EnumToString(tf);
  }

#endif // VOL75_MARKET_DATA_MQH
