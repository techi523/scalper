//+------------------------------------------------------------------+
//|                                                 VOL75_Zones.mqh |
//|  Order blocks, fair value gaps, invalidation and first-retest     |
//|  checks. Zones become knowable only after their confirming bar    |
//|  has closed, so no future bars are used.                          |
//+------------------------------------------------------------------+
#ifndef VOL75_ZONES_MQH
#define VOL75_ZONES_MQH

#include "VOL75_Inputs.mqh"
#include "VOL75_State.mqh"
#include "VOL75_Utils.mqh"

//+------------------------------------------------------------------+
//| Add a zone after size/source filtering.                          |
//+------------------------------------------------------------------+
void AddZone(ZoneInfo &zones[], int &zoneCount,
             const int dir, const int source,
             const double top, const double bottom,
             const int knownShift, const int originShift,
             const double atrAtKnown, const datetime knownTime)
  {
   if(InpZoneSource != ZONE_BOTH && InpZoneSource != source)
      return;
   if(dir == 0 || top <= bottom || !IsFinitePositive(atrAtKnown))
      return;

   double height = top - bottom;
   if(height < InpMinZoneAtrMult * atrAtKnown)
      return;
   if(InpMaxZoneAtrMult > 0.0 && height > InpMaxZoneAtrMult * atrAtKnown)
      return;

   //--- avoid exact duplicate levels from overlapping scans
   for(int i = 0; i < zoneCount; i++)
     {
      if(zones[i].dir == dir && zones[i].source == source &&
         MathAbs(zones[i].top - top) < g_point * 0.5 &&
         MathAbs(zones[i].bottom - bottom) < g_point * 0.5)
         return;
     }

   ArrayResize(zones, zoneCount + 1);
   zones[zoneCount].dir         = dir;
   zones[zoneCount].source      = source;
   zones[zoneCount].top         = top;
   zones[zoneCount].bottom      = bottom;
   zones[zoneCount].knownShift  = knownShift;
   zones[zoneCount].originShift = originShift;
   zones[zoneCount].atrAtKnown  = atrAtKnown;
   zones[zoneCount].knownTime   = knownTime;
   zoneCount++;
  }

//+------------------------------------------------------------------+
//| Build all still-relevant order blocks and fair value gaps.       |
//| activeHighAt/activeLowAt are the confirmed structure levels from  |
//| AnalyzeStructure (causal, before the bar's own break check).      |
//+------------------------------------------------------------------+
void BuildZones(const MqlRates &r[], const int n, const double &atr[],
                const double &activeHighAt[], const double &activeLowAt[],
                ZoneInfo &zones[])
  {
   ArrayResize(zones, 0);
   int zoneCount = 0;
   int maxAge = MathMin(InpMaxZoneAgeBars, n - 3);

   //--- order blocks: last opposite candle before a displacement close
   for(int j = 1; j <= maxAge; j++)
     {
      double atrValue = AtrAt(atr, j);
      if(atrValue <= 0.0)
         continue;

      double body = MathAbs(r[j].close - r[j].open);
      if(body < InpDisplacementAtrMult * atrValue)
         continue;

      bool bullishDisplacement = (r[j].close > r[j].open &&
                                  activeHighAt[j] > 0.0 &&
                                  r[j].close > activeHighAt[j]);
      bool bearishDisplacement = (r[j].close < r[j].open &&
                                  activeLowAt[j] > 0.0 &&
                                  r[j].close < activeLowAt[j]);

      if(bullishDisplacement)
        {
         for(int d = 1; d <= InpMaxDisplacementBars && j - d >= 1; d++)
           {
            if(r[j - d].close < r[j - d].open)
              {
               AddZone(zones, zoneCount, 1, ZONE_OB,
                       r[j - d].high, r[j - d].low,
                       j, j - d, atrValue, r[j].time);
               break;
              }
           }
        }

      if(bearishDisplacement)
        {
         for(int d = 1; d <= InpMaxDisplacementBars && j - d >= 1; d++)
           {
            if(r[j - d].close > r[j - d].open)
              {
               AddZone(zones, zoneCount, -1, ZONE_OB,
                       r[j - d].high, r[j - d].low,
                       j, j - d, atrValue, r[j].time);
               break;
              }
           }
        }
     }

   //--- three-candle imbalances
   for(int i = 2; i <= maxAge && i + 2 < n; i++)
     {
      double atrValue = AtrAt(atr, i);
      if(atrValue <= 0.0)
         continue;

      if(r[i].low > r[i + 2].high)
         AddZone(zones, zoneCount, 1, ZONE_FVG,
                 r[i].low, r[i + 2].high,
                 i, i, atrValue, r[i].time);

      if(r[i].high < r[i + 2].low)
         AddZone(zones, zoneCount, -1, ZONE_FVG,
                 r[i + 2].low, r[i].high,
                 i, i, atrValue, r[i].time);
     }
  }

//+------------------------------------------------------------------+
//| A zone is invalid after a CLOSE through its far edge.             |
//+------------------------------------------------------------------+
bool ZoneStillValid(const ZoneInfo &zone, const MqlRates &r[],
                    const int n, const int currentShift)
  {
   if(currentShift >= zone.knownShift)
      return false;
   if(zone.knownShift >= n || currentShift < 1)
      return false;

   for(int j = zone.knownShift - 1; j >= currentShift; j--)
     {
      if(zone.dir > 0 && r[j].close < zone.bottom)
         return false;
      if(zone.dir < 0 && r[j].close > zone.top)
         return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
//| First retest: no prior overlap since the zone became known, and   |
//| the current bar touches the zone and closes back inside it.       |
//+------------------------------------------------------------------+
bool FirstRetestAt(const ZoneInfo &zone, const MqlRates &r[],
                   const int n, const int currentShift,
                   const bool requireClose)
  {
   if(currentShift >= zone.knownShift)
      return false;
   if(zone.knownShift >= n || currentShift < 1)
      return false;

   for(int j = zone.knownShift - 1; j > currentShift; j--)
     {
      bool touched = (r[j].low <= zone.top && r[j].high >= zone.bottom);
      if(touched)
         return false;
     }

   bool touchedNow = (r[currentShift].low <= zone.top &&
                      r[currentShift].high >= zone.bottom);
   if(!touchedNow)
      return false;

   if(requireClose)
     {
      if(zone.dir > 0 && r[currentShift].close < zone.bottom)
         return false;
      if(zone.dir < 0 && r[currentShift].close > zone.top)
         return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Select the most relevant valid zone in the trade direction.      |
//| Prefers a first retest, then the freshest zone, then order block. |
//+------------------------------------------------------------------+
bool SelectEntryZone(const int dir, const ZoneInfo &zones[], const int zoneCount,
                     const MqlRates &r[], const int n, const int currentShift,
                     const double atrNow, const double maxDistanceAtrMult,
                     const bool requireRetest, bool &retestNow,
                     ZoneInfo &bestZone)
  {
   retestNow = false;
   bool found = false;
   long bestScore = -1;
   double maxDistance = maxDistanceAtrMult * atrNow;

   for(int i = 0; i < zoneCount; i++)
     {
      if(zones[i].dir != dir)
         continue;
      if(!ZoneStillValid(zones[i], r, n, currentShift))
         continue;

      double distance = 0.0;
      if(dir > 0)
         distance = MathMax(0.0, r[currentShift].close - zones[i].top);
      else
         distance = MathMax(0.0, zones[i].bottom - r[currentShift].close);

      if(distance > maxDistance)
         continue;

      bool isRetest = FirstRetestAt(zones[i], r, n, currentShift,
                                    InpRetestRequireClose);
      if(requireRetest && !isRetest)
         continue;

      long score = (isRetest ? 1000000 : 0)
                   + (1000 - zones[i].knownShift)
                   + (zones[i].source == ZONE_OB ? 1 : 0);
      if(!found || score > bestScore)
        {
         found = true;
         bestScore = score;
         bestZone = zones[i];
         retestNow = isRetest;
        }
     }
   return found;
  }

#endif // VOL75_ZONES_MQH
//+------------------------------------------------------------------+
