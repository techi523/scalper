//+------------------------------------------------------------------+
//|                                     SupportResistanceEngine.mqh  |
//|  Confirmed swing support/resistance, repeated rejection areas and |
//|  range boundaries. Levels are calculated features, not orders.    |
//+------------------------------------------------------------------+
#ifndef VOL75_SUPPORT_RESISTANCE_ENGINE_MQH
#define VOL75_SUPPORT_RESISTANCE_ENGINE_MQH

#include "MarketStructure.mqh"

void BuildSwingLevels(const SwingPoint &swings[], const double tolerance, SRLevel &levels[])
  {
   ArrayResize(levels, 0);
   int count = 0;
   for(int i = 0; i < ArraySize(swings); i++)
     {
      double price = swings[i].price;
      bool merged = false;
      for(int j = 0; j < count; j++)
        {
         if(MathAbs(levels[j].price - price) <= tolerance)
           {
            levels[j].touches++;
            levels[j].price = (levels[j].price * (levels[j].touches - 1) + price) / levels[j].touches;
            if(swings[i].shift < levels[j].lastShift) levels[j].lastShift = swings[i].shift;
            merged = true;
            break;
           }
        }
      if(!merged)
        {
         ArrayResize(levels, count + 1);
         levels[count].price = price;
         levels[count].touches = 1;
         levels[count].lastShift = swings[i].shift;
         levels[count].type = (swings[i].type > 0 ? 1 : -1);
         count++;
        }
     }
  }

void AnalyzeSupportResistance(const string symbol, const ENUM_TIMEFRAMES tf, SRState &sr)
  {
   sr.nearestSupport = 0.0; sr.nearestResistance = 0.0;
   sr.supportTouches = 0; sr.resistanceTouches = 0;
   int need = InpStructureLookback + 2 * InpFractalBars + 10;
   MqlRates r[];
   if(!LoadRates(symbol, tf, need, r)) return;
   double atr = AtrAt(r, InpAtrPeriod, 1);
   double tol = MathMax(atr * 0.20, 10.0 * g_spec.point);
   SwingPoint swings[];
   BuildSwings(r, need, InpFractalBars, swings);
   SRLevel levels[];
   BuildSwingLevels(swings, tol, levels);
   double close = r[1].close;
   double bestBelow = 0.0, bestAbove = 0.0;
   int belowTouches = 0, aboveTouches = 0;
   for(int i = 0; i < ArraySize(levels); i++)
     {
      double p = levels[i].price;
      if(p < close && p > bestBelow) { bestBelow = p; belowTouches = levels[i].touches; }
      if(p > close && (bestAbove == 0.0 || p < bestAbove)) { bestAbove = p; aboveTouches = levels[i].touches; }
     }
   sr.nearestSupport = bestBelow;
   sr.nearestResistance = bestAbove;
   sr.supportTouches = belowTouches;
   sr.resistanceTouches = aboveTouches;
  }

#endif // VOL75_SUPPORT_RESISTANCE_ENGINE_MQH
