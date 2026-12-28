//+------------------------------------------------------------------+
//|                                              BreakoutEngine.mqh  |
//|  Consolidation breakout, close confirmation and retest logic.     |
//+------------------------------------------------------------------+
#ifndef VOL75_BREAKOUT_ENGINE_MQH
#define VOL75_BREAKOUT_ENGINE_MQH

#include "MarketData.mqh"

SetupResult EvaluateBreakoutSetup(const string symbol, const ENUM_TIMEFRAMES tf,
                                  const int dirFilter, const bool requireRetest)
  {
   SetupResult s;
   s.valid = false; s.dir = 0; s.rawStop = 0.0; s.target = 0.0; s.reason = "";
   int need = MathMax(InpRangeLookback + 20, 120);
   MqlRates r[];
   if(!LoadRates(symbol, tf, need, r)) { s.reason = "insufficient rates"; return s; }
   double atr = AtrAt(r, InpAtrPeriod, 1);
   if(!IsFinitePositive(atr)) { s.reason = "invalid ATR"; return s; }
   double priorHigh = HighestHigh(r, InpRangeLookback, 2);
   double priorLow = LowestLow(r, InpRangeLookback, 2);
   if(!IsFinitePositive(priorHigh) || !IsFinitePositive(priorLow)) { s.reason = "invalid range"; return s; }
   double rangeWidth = priorHigh - priorLow;
   if(rangeWidth > atr * 6.0) { s.reason = "range too wide"; return s; }
   double buffer = atr * InpBreakoutBufferAtr;
   bool longBreak = (r[1].close > priorHigh + buffer && r[1].close > r[1].open);
   bool shortBreak = (r[1].close < priorLow - buffer && r[1].close < r[1].open);
   bool longRetest = (r[2].close > priorHigh && r[1].low <= priorHigh + buffer && r[1].close > priorHigh);
   bool shortRetest = (r[2].close < priorLow && r[1].high >= priorLow - buffer && r[1].close < priorLow);
   if(requireRetest) { longBreak = longRetest; shortBreak = shortRetest; }
   if(longBreak && (dirFilter == 0 || dirFilter > 0))
     {
      s.valid = true; s.dir = 1;
      s.rawStop = MathMin(priorHigh - atr * 0.25, r[1].low - atr * 0.10);
      s.target = priorHigh + rangeWidth;
      s.reason = (requireRetest ? "breakout retest long" : "confirmed breakout long");
     }
   else if(shortBreak && (dirFilter == 0 || dirFilter < 0))
     {
      s.valid = true; s.dir = -1;
      s.rawStop = MathMax(priorLow + atr * 0.25, r[1].high + atr * 0.10);
      s.target = priorLow - rangeWidth;
      s.reason = (requireRetest ? "breakout retest short" : "confirmed breakout short");
     }
   return s;
  }

#endif // VOL75_BREAKOUT_ENGINE_MQH
