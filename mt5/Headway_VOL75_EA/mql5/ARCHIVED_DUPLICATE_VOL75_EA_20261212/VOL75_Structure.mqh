//+------------------------------------------------------------------+
//|                                            VOL75_Structure.mqh |
//|  Causal market structure: confirmed fractals, BOS/CHoCH on close, |
//|  liquidity sweeps and the active structure levels per bar.        |
//|                                                                  |
//|  No function in this file reads a forming bar (shift 0). A swing |
//|  at shift i is only usable once i-k has closed, where k is the   |
//|  fractal width. This is the core anti-repaint guarantee.          |
//+------------------------------------------------------------------+
#ifndef VOL75_STRUCTURE_MQH
#define VOL75_STRUCTURE_MQH

#include "VOL75_Inputs.mqh"
#include "VOL75_State.mqh"
#include "VOL75_Utils.mqh"

//+------------------------------------------------------------------+
//| Collect confirmed fractal swing points.                          |
//| Arrays are series-ordered: r[0] is forming, r[1] is last close.   |
//+------------------------------------------------------------------+
void BuildSwings(const MqlRates &r[], const int n, const int k,
                 SwingPoint &swings[])
  {
   ArrayResize(swings, 0);
   if(k < 1 || n < (2 * k + 3))
      return;

   int total = 0;
   for(int i = k + 1; i <= n - 1 - k; i++)
     {
      bool isHigh = true;
      bool isLow  = true;

      for(int j = 1; j <= k; j++)
        {
         if(!(r[i].high > r[i + j].high && r[i].high > r[i - j].high))
            isHigh = false;
         if(!(r[i].low < r[i + j].low && r[i].low < r[i - j].low))
            isLow = false;
         if(!isHigh && !isLow)
            break;
        }

      if(isHigh)
        {
         ArrayResize(swings, total + 1);
         swings[total].shift        = i;
         swings[total].confirmShift = i - k;
         swings[total].type         = 1;
         swings[total].price        = r[i].high;
         swings[total].time         = r[i].time;
         swings[total].confirmTime  = r[i - k].time;
         total++;
        }

      if(isLow)
        {
         ArrayResize(swings, total + 1);
         swings[total].shift        = i;
         swings[total].confirmShift = i - k;
         swings[total].type         = -1;
         swings[total].price        = r[i].low;
         swings[total].time         = r[i].time;
         swings[total].confirmTime  = r[i - k].time;
         total++;
        }
     }

   //--- chronological confirmation order (oldest confirmation first)
   for(int i = 1; i < total; i++)
     {
      SwingPoint key = swings[i];
      int j = i - 1;
      while(j >= 0 && swings[j].confirmShift < key.confirmShift)
        {
         swings[j + 1] = swings[j];
         j--;
        }
      swings[j + 1] = key;
     }
  }

//+------------------------------------------------------------------+
//| Walk closed bars and produce trend/BOS/CHoCH plus the most recent |
//| confirmed swing high/low available at each bar.                   |
//+------------------------------------------------------------------+
void AnalyzeStructure(const MqlRates &r[], const int n,
                      const SwingPoint &swings[], const int swingCount,
                      StructureState &state,
                      double &activeHighAt[], double &activeLowAt[])
  {
   ArrayResize(activeHighAt, n);
   ArrayResize(activeLowAt, n);
   ArrayInitialize(activeHighAt, 0.0);
   ArrayInitialize(activeLowAt, 0.0);

   state.trend            = 0;
   state.lastEventType    = 0;
   state.lastEventDir     = 0;
   state.lastEventShift   = 0;
   state.lastEventTime    = 0;
   state.lastChochDir     = 0;
   state.lastChochShift   = 0;
   state.lastChochTime    = 0;
   state.lastBosDir       = 0;
   state.lastBosShift     = 0;
   state.activeHigh       = 0.0;
   state.activeLow        = 0.0;
   state.activeHighShift  = 0;
   state.activeLowShift   = 0;
   state.activeHighBroken = true;
   state.activeLowBroken  = true;

   bool   highValid = false;
   bool   lowValid  = false;
   bool   highBroken = true;
   bool   lowBroken  = true;
   double highPrice = 0.0;
   double lowPrice  = 0.0;
   int    highShift = 0;
   int    lowShift  = 0;
   int    sp = 0;

   for(int b = n - 1; b >= 1; b--)
     {
      //--- add swings whose confirmation bar has just become known
      while(sp < swingCount && swings[sp].confirmShift >= b)
        {
         if(swings[sp].type > 0)
           {
            //--- confirmation order is also recency order: last added wins
            highValid  = true;
            highBroken = false;
            highPrice  = swings[sp].price;
            highShift  = swings[sp].shift;
           }
         else
           {
            lowValid   = true;
            lowBroken  = false;
            lowPrice   = swings[sp].price;
            lowShift   = swings[sp].shift;
           }
         sp++;
        }

      activeHighAt[b] = highValid ? highPrice : 0.0;
      activeLowAt[b]  = lowValid  ? lowPrice  : 0.0;

      //--- BOS/CHoCH requires a CLOSE through the level
      if(highValid && !highBroken && r[b].close > highPrice)
        {
         bool isChoch = (state.trend != 1);
         state.trend          = 1;
         state.lastEventType  = isChoch ? 2 : 1;
         state.lastEventDir   = 1;
         state.lastEventShift = b;
         state.lastEventTime  = r[b].time;
         if(isChoch)
           {
            state.lastChochDir   = 1;
            state.lastChochShift = b;
            state.lastChochTime  = r[b].time;
           }
         else
           {
            state.lastBosDir   = 1;
            state.lastBosShift = b;
           }
         highBroken = true;
        }

      if(lowValid && !lowBroken && r[b].close < lowPrice)
        {
         bool isChoch = (state.trend != -1);
         state.trend          = -1;
         state.lastEventType  = isChoch ? 2 : 1;
         state.lastEventDir   = -1;
         state.lastEventShift = b;
         state.lastEventTime  = r[b].time;
         if(isChoch)
           {
            state.lastChochDir   = -1;
            state.lastChochShift = b;
            state.lastChochTime  = r[b].time;
           }
         else
           {
            state.lastBosDir   = -1;
            state.lastBosShift = b;
           }
         lowBroken = true;
        }
     }

   state.activeHigh       = highPrice;
   state.activeLow        = lowPrice;
   state.activeHighShift  = highShift;
   state.activeLowShift   = lowShift;
   state.activeHighBroken = highBroken;
   state.activeLowBroken  = lowBroken;
  }

//+------------------------------------------------------------------+
//| Load one timeframe and run the structure walk.                   |
//+------------------------------------------------------------------+
bool LoadStructure(const ENUM_TIMEFRAMES tf, const int lookback, const int fractal,
                   StructureState &state, SwingPoint &swings[],
                   double &activeHighAt[], double &activeLowAt[])
  {
   int count = lookback + 2 * fractal + 20;
   MqlRates rates[];
   if(!LoadRates(tf, count, rates))
      return false;

   BuildSwings(rates, count, fractal, swings);
   AnalyzeStructure(rates, count, swings, ArraySize(swings), state,
                    activeHighAt, activeLowAt);
   return true;
  }

//+------------------------------------------------------------------+
//| Find the most recent valid liquidity sweep in the given direction.|
//| +1: swept a prior swing low and closed back above it.             |
//| -1: swept a prior swing high and closed back below it.            |
//+------------------------------------------------------------------+
bool FindSweep(const int dir, const MqlRates &r[], const int n,
               const SwingPoint &swings[], const int swingCount,
               const int fractal, const double &atr[],
               const int lookback, const double maxAtrMult,
               const double reclaimBuffer, SweepInfo &sweep)
  {
   sweep.found    = false;
   sweep.dir      = dir;
   sweep.shift    = 0;
   sweep.time     = 0;
   sweep.level    = 0.0;
   sweep.extreme  = 0.0;
   sweep.atrValue = 0.0;

   if(dir == 0 || swingCount <= 0)
      return false;

   int limit = MathMin(lookback, n - 1);
   for(int b = 1; b <= limit; b++)
     {
      double atrValue = AtrAt(atr, b);
      if(atrValue <= 0.0)
         continue;

      if(dir > 0)
        {
         //--- most recent confirmed swing lows first
         for(int s = swingCount - 1; s >= 0; s--)
           {
            if(swings[s].type != -1)
               continue;
            //--- must be confirmed by bar b and older than the sweep bar
            if(swings[s].shift < b + fractal)
               continue;

            double level = swings[s].price;
            if(!(r[b].low < level && r[b].close > level + reclaimBuffer))
               continue;

            double penetration = level - r[b].low;
            if(penetration > maxAtrMult * atrValue)
               continue;

            sweep.found    = true;
            sweep.dir      = 1;
            sweep.shift    = b;
            sweep.time     = r[b].time;
            sweep.level    = level;
            sweep.extreme  = r[b].low;
            sweep.atrValue = atrValue;
            return true;
           }
        }
      else
        {
         //--- most recent confirmed swing highs first
         for(int s = swingCount - 1; s >= 0; s--)
           {
            if(swings[s].type != 1)
               continue;
            if(swings[s].shift < b + fractal)
               continue;

            double level = swings[s].price;
            if(!(r[b].high > level && r[b].close < level - reclaimBuffer))
               continue;

            double penetration = r[b].high - level;
            if(penetration > maxAtrMult * atrValue)
               continue;

            sweep.found    = true;
            sweep.dir      = -1;
            sweep.shift    = b;
            sweep.time     = r[b].time;
            sweep.level    = level;
            sweep.extreme  = r[b].high;
            sweep.atrValue = atrValue;
            return true;
           }
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
//| A CHoCH is usable only if it (a) points in the trade direction,  |
//| (b) is recent, and (c) happened after the sweep. It may have     |
//| created the zone or happened before the retest zone; both are    |
//| valid, so no zone-order constraint is imposed.                   |
//+------------------------------------------------------------------+
bool ChochConfirmed(const StructureState &state, const int dir,
                    const int currentShift, const int lookback,
                    const int sweepShift, const bool requireSweep)
  {
   if(state.lastChochDir != dir)
      return false;
   if(state.lastChochShift < 1)
      return false;

   int age = state.lastChochShift - currentShift;
   if(age < 0)
      return false;

   if(requireSweep && sweepShift > 0)
     {
      //--- smaller shift = newer. CHoCH must be at or after the sweep and
      //--- within the configured sweep-to-CHoCH window.
      if(state.lastChochShift > sweepShift)
         return false;
      if(sweepShift - state.lastChochShift > lookback)
         return false;
     }
   else if(age > lookback)
      return false;

   return true;
  }

#endif // VOL75_STRUCTURE_MQH
//+------------------------------------------------------------------+
