//+------------------------------------------------------------------+
//|                                              ExecutionTests.mq5 |
//|  Metadata persistence, capacity safety and execution guards.     |
//+------------------------------------------------------------------+
#property strict
#include "..\Include\VOL75\TradeManager.mqh"
#include "TestSupport.mqh"

void OnStart()
  {
   CheckTrue(StringFind(MetaFileName(), IntegerToString((long)InpMagic)) >= 0, "metadata filename has magic");
   CheckTrue(FindMeta(999999) < 0, "unknown meta absent");
   CheckClose(CapacityMultiplier(100.0), 1.0, 1.0e-12, "capacity inert without validation");

   TradeMeta m;
   ZeroMemory(m);
   m.positionId = 12345;
   m.symbol = _Symbol;
   m.dir = 1;
   m.strategy = STRATEGY_TREND;
   m.engineName = "test";
   m.entry = 1000.0;
   m.sl = 999.0;
   m.tp = 1002.0;
   m.initialRisk = 1.0;
   m.initialVolume = 0.01;
   m.riskMoney = 10.0;
   m.spreadPoints = 100.0;
   m.openTime = TimeCurrent();
   m.beMoved = false;
   m.partialDone = false;
   m.comment = "test";
   AddMeta(m);
   CheckTrue(FindMeta(12345) >= 0, "metadata added");
   SaveMetaState();
   ArrayResize(g_meta, 0);
   LoadMetaState();
   CheckTrue(FindMeta(12345) >= 0, "metadata reloaded");
   RemoveMetaAt(FindMeta(12345));
   CheckTrue(FindMeta(12345) < 0, "metadata removed");

   double requested = NormalizeVolume(_Symbol, 0.01);
   double safe = ScaleVolume(_Symbol, 0.01, 1000.0);
   CheckTrue(safe >= 0.0, "scaled volume non-negative");
   CheckTrue(safe <= requested + 1.0e-12, "capacity scaling never multiplies risk volume");
   CheckTrue(CountOurPositionsExact(_Symbol) >= 0, "exact position count non-negative");
   TestSummary("ExecutionTests");
  }
