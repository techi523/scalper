//+------------------------------------------------------------------+
//|                                            PriceActionEngine.mqh |
//|  Completed-candle pattern recognition. These are measured          |
//|  features, not assumptions about institutional behaviour.          |
//+------------------------------------------------------------------+
#ifndef VOL75_PRICE_ACTION_ENGINE_MQH
#define VOL75_PRICE_ACTION_ENGINE_MQH

#include "MarketData.mqh"

void AnalyzePriceAction(const string symbol, const ENUM_TIMEFRAMES tf, PriceActionState &p)
  {
   int need = MathMax(120, InpRangeLookback + 20);
   MqlRates r[];
   if(!LoadRates(symbol, tf, need, r)) return;
   MqlRates c = r[1], prev = r[2];
   double body = MathAbs(c.close - c.open);
   double range = c.high - c.low;
   double bodyPrev = MathAbs(prev.close - prev.open);
   if(range <= 0.0) return;
   double upperWick = c.high - MathMax(c.open, c.close);
   double lowerWick = MathMin(c.open, c.close) - c.low;
   double atr = AtrAt(r, InpAtrPeriod, 1);
   p.bullishEngulfing = (c.close > c.open && prev.close < prev.open &&
                         c.close >= prev.open && c.open <= prev.close && body > bodyPrev);
   p.bearishEngulfing = (c.close < c.open && prev.close > prev.open &&
                         c.close <= prev.open && c.open >= prev.close && body > bodyPrev);
   p.bullPin = (lowerWick > body * 2.0 && upperWick < body * 1.2 && c.close > c.low + range * 0.55);
   p.bearPin = (upperWick > body * 2.0 && lowerWick < body * 1.2 && c.close < c.high - range * 0.55);
   p.insideBar = (c.high < prev.high && c.low > prev.low);
   p.outsideBar = (c.high > prev.high && c.low < prev.low);
   p.strongBull = (c.close > c.open && body > range * 0.65 && body > atr * 0.6);
   p.strongBear = (c.close < c.open && body > range * 0.65 && body > atr * 0.6);
   double priorHigh = HighestHigh(r, InpRangeLookback, 2);
   double priorLow = LowestLow(r, InpRangeLookback, 2);
   p.breakoutCandle = ((c.close > priorHigh && c.close > c.open) || (c.close < priorLow && c.close < c.open));
   p.failedBreakout = ((c.high > priorHigh && c.close < priorHigh) || (c.low < priorLow && c.close > priorLow));
   p.retestCandle = ((c.low <= priorHigh && c.close > priorHigh) || (c.high >= priorLow && c.close < priorLow));
   p.consecutiveBull = 0; p.consecutiveBear = 0;
   for(int i = 1; i <= 8; i++)
     {
      if(r[i].close > r[i].open) { if(p.consecutiveBear == 0) p.consecutiveBull++; else break; }
      else if(r[i].close < r[i].open) { if(p.consecutiveBull == 0) p.consecutiveBear++; else break; }
      else break;
     }
  }

bool BullishRejection(const PriceActionState &p)
  { return p.bullPin || p.bullishEngulfing || p.strongBull; }
bool BearishRejection(const PriceActionState &p)
  { return p.bearPin || p.bearishEngulfing || p.strongBear; }

#endif // VOL75_PRICE_ACTION_ENGINE_MQH
