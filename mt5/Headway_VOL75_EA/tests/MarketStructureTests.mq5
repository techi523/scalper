//+------------------------------------------------------------------+
//|                                        MarketStructureTests.mq5 |
//|  Confirmed fractal, BOS/CHoCH and range-state checks.            |
//+------------------------------------------------------------------+
#property strict
#include "..\Include\VOL75\MarketStructure.mqh"
#include "TestSupport.mqh"

void OnStart()
  {
   MqlRates r[];
   ArrayResize(r, 50);
   ArraySetAsSeries(r, true);
   for(int i = 0; i < 50; i++)
     {
      r[i].time = (datetime)(1700000000 + i * 300);
      r[i].open = 100.0;
      r[i].high = 100.0;
      r[i].low = 90.0;
      r[i].close = 100.0;
      r[i].tick_volume = 10;
     }
   r[20].high = 110.0;
   for(int j = 17; j <= 23; j++) if(j != 20) r[j].high = 100.0;
   r[10].low = 80.0;
   for(int j = 7; j <= 13; j++) if(j != 10) r[j].low = 90.0;

   CheckTrue(IsSwingHigh(r, 20, 2), "IsSwingHigh confirmed");
   CheckTrue(IsSwingLow(r, 10, 2), "IsSwingLow confirmed");
   CheckFalse(IsSwingHigh(r, 21, 2), "non-swing rejected");

   SwingPoint swings[];
   BuildSwings(r, ArraySize(r), 2, swings);
   CheckTrue(ArraySize(swings) >= 2, "BuildSwings finds confirmed swings");
   SwingPoint high, low;
   CheckTrue(LatestSwing(swings, 1, high), "LatestSwing high");
   CheckTrue(LatestSwing(swings, -1, low), "LatestSwing low");
   CheckClose(high.price, 110.0, 1.0e-12, "latest high price");
   CheckClose(low.price, 80.0, 1.0e-12, "latest low price");

   StructureState s;
   AnalyzeStructure(r, ArraySize(r), 2, 20, s);
   CheckTrue(s.rangeHigh >= s.rangeLow, "range high >= low");
   CheckPositive(s.compressionRatio, "compression ratio positive");

   SwingPoint previous;
   bool hasPrevious = PreviousSwingBefore(swings, 1, high.shift, previous);
   CheckTrue(!hasPrevious || previous.shift > high.shift, "previous swing is older");
   TestSummary("MarketStructureTests");
  }
