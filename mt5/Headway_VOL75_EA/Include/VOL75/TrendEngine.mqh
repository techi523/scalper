//+------------------------------------------------------------------+
//|                                                   TrendEngine.mqh |
//|  EMA/SMA alignment, slopes, price distance and multi-timeframe    |
//|  trend context. All values are causal (closed bars).              |
//+------------------------------------------------------------------+
#ifndef VOL75_TREND_ENGINE_MQH
#define VOL75_TREND_ENGINE_MQH

#include "MarketData.mqh"

void AnalyzeTrend(const string symbol, const ENUM_TIMEFRAMES tf, TrendState &t)
  {
   int need = MathMax(InpMacroEma + 20, 260);
   MqlRates r[];
   if(!LoadRates(symbol, tf, need, r)) return;
   t.ema9 = EmaAt(r, InpFastEma, 1);
   t.ema20 = EmaAt(r, InpMediumEma, 1);
   t.ema50 = EmaAt(r, InpSlowEma, 1);
   t.ema100 = EmaAt(r, InpLongEma, 1);
   t.ema200 = EmaAt(r, InpMacroEma, 1);
   double prev9 = EmaAt(r, InpFastEma, 2);
   double prev20 = EmaAt(r, InpMediumEma, 2);
   t.ema9Slope = t.ema9 - prev9;
   t.ema20Slope = t.ema20 - prev20;
   double atr = AtrAt(r, InpAtrPeriod, 1);
   t.priceDistanceEma20Atr = (atr > 0.0 ? (r[1].close - t.ema20) / atr : 0.0);
   t.alignment = 0;
   if(t.ema9 > t.ema20 && t.ema20 > t.ema50 && t.ema50 > t.ema100 && t.ema100 > t.ema200) t.alignment = 1;
   if(t.ema9 < t.ema20 && t.ema20 < t.ema50 && t.ema50 < t.ema100 && t.ema100 < t.ema200) t.alignment = -1;
   t.crossUp = (prev9 <= prev20 && t.ema9 > t.ema20);
   t.crossDown = (prev9 >= prev20 && t.ema9 < t.ema20);
  }

int HigherTimeframeBias(const string symbol, const ENUM_TIMEFRAMES tf)
  {
   TrendState t;
   AnalyzeTrend(symbol, tf, t);
   if(t.ema20 <= 0.0) return 0;
   if(t.alignment > 0 || (t.ema9 > t.ema20 && t.ema20Slope > 0.0)) return 1;
   if(t.alignment < 0 || (t.ema9 < t.ema20 && t.ema20Slope < 0.0)) return -1;
   return 0;
  }

int BiasFromRates(const MqlRates &r[])
  {
   if(ArraySize(r) < MathMax(InpLongEma, InpSlowEma) + 5) return 0;
   double ema9 = EmaAt(r, InpFastEma, 1);
   double ema20 = EmaAt(r, InpMediumEma, 1);
   double ema50 = EmaAt(r, InpSlowEma, 1);
   double ema100 = EmaAt(r, InpLongEma, 1);
   double ema200 = EmaAt(r, InpMacroEma, 1);
   double prev20 = EmaAt(r, InpMediumEma, 2);
   double slope = ema20 - prev20;
   bool bull = (ema9 > ema20 && ema20 > ema50 && ema50 > ema100 && ema100 > ema200);
   bool bear = (ema9 < ema20 && ema20 < ema50 && ema50 < ema100 && ema100 < ema200);
   if(bull || (ema9 > ema20 && slope > 0.0)) return 1;
   if(bear || (ema9 < ema20 && slope < 0.0)) return -1;
   return 0;
  }

bool ResampledHtfBias(const string symbol, const ENUM_TIMEFRAMES tf, int &bias)
  {
   bias = 0;
   int tfSec = PeriodSeconds(tf);
   int execSec = PeriodSeconds(InpExecTF);
   if(tfSec <= 0 || execSec <= 0 || tfSec < execSec || (tfSec % execSec) != 0) return false;
   int barsPerTf = tfSec / execSec;
   int needExecBars = (MathMax(InpMacroEma, InpLongEma) + 10) * barsPerTf;
   MqlRates exec[];
   if(!LoadRates(symbol, InpExecTF, needExecBars + 5, exec)) return false;
   int maxClosedExec = ArraySize(exec) - 1;
   int availableTfBars = maxClosedExec / barsPerTf;
   int needTfBars = MathMax(InpMacroEma, InpLongEma) + 5;
   if(availableTfBars < needTfBars) return false;
   MqlRates htf[];
   ArrayResize(htf, availableTfBars);
   ArraySetAsSeries(htf, true);
   for(int i = 0; i < availableTfBars; i++)
     {
      int start = 1 + i * barsPerTf;
      int end = start + barsPerTf - 1;
      if(end >= ArraySize(exec)) return false;
      double high = -1.0e100;
      double low = 1.0e100;
      long vol = 0;
      for(int j = start; j <= end; j++)
        {
         if(exec[j].high > high) high = exec[j].high;
         if(exec[j].low < low) low = exec[j].low;
         vol += (long)exec[j].tick_volume;
        }
      htf[i].time = exec[start].time;
      htf[i].open = exec[end].open;
      htf[i].high = high;
      htf[i].low = low;
      htf[i].close = exec[start].close;
      htf[i].tick_volume = vol;
      htf[i].real_volume = 0;
      htf[i].spread = 0;
     }
   bias = BiasFromRates(htf);
   return true;
  }

bool MultiTimeframeAligned(const string symbol, const int dir, const bool requireMacro)
  {
   // Strict alignment is fail-closed: unavailable or neutral HTF context does not approve a trade.
   // Prefer resampled HTF bias from closed exec bars (matches research and avoids direct HTF history hangs).
   int bias = 0, trend = 0, macro = 0;
   bool biasOk = ResampledHtfBias(symbol, InpBiasTF, bias);
   bool trendOk = ResampledHtfBias(symbol, InpTrendTF, trend);
   bool macroOk = true;
   if(requireMacro) macroOk = ResampledHtfBias(symbol, InpMacroTF, macro);
   if(!biasOk) bias = HigherTimeframeBias(symbol, InpBiasTF);
   if(!trendOk) trend = HigherTimeframeBias(symbol, InpTrendTF);
   if(requireMacro && !macroOk) macro = HigherTimeframeBias(symbol, InpMacroTF);
   if(bias != dir || trend != dir) return false;
   if(requireMacro && macro != dir) return false;
   return true;
  }

#endif // VOL75_TREND_ENGINE_MQH
