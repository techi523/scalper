//+------------------------------------------------------------------+
//|                                             MarketDataTests.mq5 |
//|  Compile-and-run checks for causal market-data primitives.       |
//+------------------------------------------------------------------+
#property strict
#include "..\Include\VOL75\MarketData.mqh"
#include "TestSupport.mqh"

void OnStart()
  {
   MqlRates r[];
   ArrayResize(r, 40);
   ArraySetAsSeries(r, true);
   for(int i = 0; i < 40; i++)
     {
      r[i].time = (datetime)(1700000000 + i * 300);
      r[i].open = 100.0 + i;
      r[i].high = 101.0 + i;
      r[i].low = 99.0 + i;
      r[i].close = 100.0 + i;
      r[i].tick_volume = 100 + i;
     }
   r[1].close = 1.0; r[2].close = 2.0; r[3].close = 3.0;
   CheckClose(SmaAt(r, 3, 1), 2.0, 1.0e-12, "SmaAt three closed bars");
   CheckPositive(EmaAt(r, 5, 1), "EmaAt positive");
   CheckPositive(AtrAt(r, 14, 1), "AtrAt positive");
   CheckPositive(RealizedVolatility(r, 10, 1), "RealizedVolatility positive");

   r[1].high = 11.0; r[2].high = 12.0; r[3].high = 13.0;
   CheckClose(HighestHigh(r, 3, 1), 13.0, 1.0e-12, "HighestHigh");
   r[1].low = 7.0; r[2].low = 6.0; r[3].low = 5.0;
   CheckClose(LowestLow(r, 3, 1), 5.0, 1.0e-12, "LowestLow");

   double values[] = {3.0, 1.0, 2.0};
   CheckClose(Median(values), 2.0, 1.0e-12, "Median");
   CheckClose(PercentileRank(values, 2.0), 66.6666666667, 0.0001, "PercentileRank");
   CheckClose(SafeDiv(1.0, 0.0, 7.0), 7.0, 1.0e-12, "SafeDiv fallback");
   CheckTrue(IsFinitePositive(1.0), "IsFinitePositive true");
   CheckFalse(IsFinitePositive(0.0), "IsFinitePositive false");
   CheckTrue(TimeframeName(PERIOD_M5) == "PERIOD_M5", "TimeframeName");
   double normalized = NormalizeVolume(_Symbol, 0.001);
   CheckTrue(normalized >= 0.0, "NormalizeVolume non-negative");
   TestSummary("MarketDataTests");
  }
