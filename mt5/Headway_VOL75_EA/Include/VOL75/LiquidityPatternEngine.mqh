//+------------------------------------------------------------------+
//|                                        LiquidityPatternEngine.mqh |
//|  Causal features inspired by liquidity/SMC research: sweeps,      |
//|  fair-value gaps and displacement order blocks. These are not     |
//|  treated as proven edges and never bypass validation.             |
//+------------------------------------------------------------------+
#ifndef VOL75_LIQUIDITY_PATTERN_ENGINE_MQH
#define VOL75_LIQUIDITY_PATTERN_ENGINE_MQH

#include "MarketData.mqh"

void AnalyzeLiquidityPatterns(const string symbol, const ENUM_TIMEFRAMES tf, LiquidityState &l)
  {
   l.sweptLow = false; l.sweptHigh = false;
   l.bullishFvg = false; l.bearishFvg = false;
   l.bullishOrderBlock = false; l.bearishOrderBlock = false;
   l.bullZoneTop = 0.0; l.bullZoneBottom = 0.0;
   l.bearZoneTop = 0.0; l.bearZoneBottom = 0.0;
   l.zoneCount = 0;
   int need = MathMax(80, InpRangeLookback + 20);
   MqlRates r[];
   if(!LoadRates(symbol, tf, need, r)) return;
   double recentLow = LowestLow(r, 20, 2);
   double recentHigh = HighestHigh(r, 20, 2);
   if(recentLow > 0.0 && r[1].low < recentLow && r[1].close > recentLow)
     { l.sweptLow = true; l.bullZoneBottom = r[1].low; l.bullZoneTop = recentLow; l.zoneCount++; }
   if(recentHigh > 0.0 && r[1].high > recentHigh && r[1].close < recentHigh)
     { l.sweptHigh = true; l.bearZoneBottom = recentHigh; l.bearZoneTop = r[1].high; l.zoneCount++; }
   if(r[1].low > r[3].high)
     {
      l.bullishFvg = true;
      l.bullZoneBottom = r[3].high; l.bullZoneTop = r[1].low; l.zoneCount++;
     }
   if(r[1].high < r[3].low)
     {
      l.bearishFvg = true;
      l.bearZoneBottom = r[1].high; l.bearZoneTop = r[3].low; l.zoneCount++;
     }
   if(r[2].close < r[2].open && r[1].close > r[1].open && r[1].close > r[2].high)
     {
      l.bullishOrderBlock = true;
      l.bullZoneBottom = r[2].low; l.bullZoneTop = r[2].high; l.zoneCount++;
     }
   if(r[2].close > r[2].open && r[1].close < r[1].open && r[1].close < r[2].low)
     {
      l.bearishOrderBlock = true;
      l.bearZoneBottom = r[2].low; l.bearZoneTop = r[2].high; l.zoneCount++;
     }
  }

#endif // VOL75_LIQUIDITY_PATTERN_ENGINE_MQH
