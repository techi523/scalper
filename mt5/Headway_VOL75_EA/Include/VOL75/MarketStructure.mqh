//+------------------------------------------------------------------+
//|                                               MarketStructure.mqh |
//|  Confirmed fractals, trend structure, BOS/CHoCH, ranges and       |
//|  compression. No forming-bar access.                              |
//+------------------------------------------------------------------+
#ifndef VOL75_MARKET_STRUCTURE_MQH
#define VOL75_MARKET_STRUCTURE_MQH

#include "MarketData.mqh"

bool IsSwingHigh(const MqlRates &r[], const int i, const int k)
  {
   if(i - k < 0 || i + k >= ArraySize(r)) return false;
   for(int j = 1; j <= k; j++)
      if(!(r[i].high > r[i + j].high && r[i].high > r[i - j].high)) return false;
   return true;
  }

bool IsSwingLow(const MqlRates &r[], const int i, const int k)
  {
   if(i - k < 0 || i + k >= ArraySize(r)) return false;
   for(int j = 1; j <= k; j++)
      if(!(r[i].low < r[i + j].low && r[i].low < r[i - j].low)) return false;
   return true;
  }

void BuildSwings(const MqlRates &r[], const int n, const int k, SwingPoint &swings[])
  {
   ArrayResize(swings, 0);
   if(k < 1 || n < 2 * k + 3) return;
   int count = 0;
   for(int i = k + 1; i <= n - 1 - k; i++)
     {
      if(IsSwingHigh(r, i, k))
        {
         ArrayResize(swings, count + 1);
         swings[count].shift = i;
         swings[count].confirmShift = i - k;
         swings[count].type = 1;
         swings[count].price = r[i].high;
         swings[count].time = r[i].time;
         count++;
        }
      if(IsSwingLow(r, i, k))
        {
         ArrayResize(swings, count + 1);
         swings[count].shift = i;
         swings[count].confirmShift = i - k;
         swings[count].type = -1;
         swings[count].price = r[i].low;
         swings[count].time = r[i].time;
         count++;
        }
     }
  }

bool LatestSwing(const SwingPoint &swings[], const int type, SwingPoint &out)
  {
   bool found = false;
   int best = 1000000;
   for(int i = 0; i < ArraySize(swings); i++)
     {
      if(swings[i].type != type) continue;
      if(swings[i].shift < best) { best = swings[i].shift; out = swings[i]; found = true; }
     }
   return found;
  }

bool PreviousSwingBefore(const SwingPoint &swings[], const int type, const int beforeShift, SwingPoint &out)
  {
   bool found = false;
   int best = 1000000;
   for(int i = 0; i < ArraySize(swings); i++)
     {
      if(swings[i].type != type) continue;
      if(swings[i].shift <= beforeShift) continue;
      if(swings[i].shift < best) { best = swings[i].shift; out = swings[i]; found = true; }
     }
   return found;
  }

void AnalyzeStructure(const MqlRates &r[], const int n, const int fractal, const int lookback, StructureState &s)
  {
   s.trend = 0;
   s.lastEventType = 0; s.lastEventDir = 0;
   s.lastChochDir = 0; s.lastBosDir = 0; s.lastEventShift = 0;
   s.activeHigh = 0.0; s.activeLow = 0.0;
   s.activeHighBroken = true; s.activeLowBroken = true;
   s.rangeHigh = 0.0; s.rangeLow = 0.0; s.compressionRatio = 1.0;
   if(n < 2 * fractal + 5) return;

   SwingPoint swings[];
   BuildSwings(r, n, fractal, swings);
   if(ArraySize(swings) < 2) return;

   SwingPoint lastHigh, lastLow, prevHigh, prevLow;
   bool hasHigh = LatestSwing(swings, 1, lastHigh);
   bool hasLow = LatestSwing(swings, -1, lastLow);
   bool hasPrevHigh = hasHigh && PreviousSwingBefore(swings, 1, lastHigh.shift, prevHigh);
   bool hasPrevLow = hasLow && PreviousSwingBefore(swings, -1, lastLow.shift, prevLow);

   if(hasHigh) { s.activeHigh = lastHigh.price; s.activeHighBroken = false; }
   if(hasLow) { s.activeLow = lastLow.price; s.activeLowBroken = false; }

   if(hasHigh && hasLow && hasPrevHigh && hasPrevLow)
     {
      bool hh = lastHigh.price > prevHigh.price;
      bool hl = lastLow.price > prevLow.price;
      bool lh = lastHigh.price < prevHigh.price;
      bool ll = lastLow.price < prevLow.price;
      if(hh && hl) s.trend = 1;
      else if(lh && ll) s.trend = -1;
     }

   //--- Current closed bar breaks the most recent confirmed level.
   double lastClose = r[1].close;
   if(hasHigh && lastClose > s.activeHigh)
     {
      s.lastEventDir = 1;
      s.lastEventType = (s.trend == -1 ? 2 : 1);
      s.lastEventShift = 1;
      if(s.lastEventType == 2) s.lastChochDir = 1; else s.lastBosDir = 1;
      s.activeHighBroken = true;
      s.trend = 1;
     }
   if(hasLow && lastClose < s.activeLow)
     {
      s.lastEventDir = -1;
      s.lastEventType = (s.trend == 1 ? 2 : 1);
      s.lastEventShift = 1;
      if(s.lastEventType == 2) s.lastChochDir = -1; else s.lastBosDir = -1;
      s.activeLowBroken = true;
      s.trend = -1;
     }

   int lb = MathMin(lookback, n - 2);
   s.rangeHigh = HighestHigh(r, lb, 1);
   s.rangeLow = LowestLow(r, lb, 1);
   double shortRange = AverageRange(r, MathMax(5, lb / 4), 1);
   double longRange = AverageRange(r, lb, 1);
   s.compressionRatio = SafeDiv(shortRange, longRange, 1.0);
  }

bool LoadMarketStructure(const string symbol, const ENUM_TIMEFRAMES tf, const int lookback, const int fractal, StructureState &s)
  {
   int count = lookback + 2 * fractal + 20;
   MqlRates r[];
   if(!LoadRates(symbol, tf, count, r)) return false;
   AnalyzeStructure(r, count, fractal, lookback, s);
   return true;
  }

#endif // VOL75_MARKET_STRUCTURE_MQH
