//+------------------------------------------------------------------+
//|                                                   RiskTests.mq5 |
//|  Fail-closed risk state, capacity and safety checks.              |
//+------------------------------------------------------------------+
#property strict
#include "..\Include\VOL75\RiskManager.mqh"
#include "TestSupport.mqh"

void OnStart()
  {
   string why = "";
   CheckTrue(DayStampNow() > 0, "DayStampNow valid");
   CheckTrue(RiskVarPrefix() != "", "RiskVarPrefix non-empty");
   CheckTrue(CountOurPositions(_Symbol) >= 0, "position count non-negative");
   bool riskComplete = true;
   CheckTrue(OurOpenRisk(_Symbol, riskComplete) >= 0.0, "open risk non-negative");
   CheckFalse(TradingPermittedRisk(why), "trading disabled by default");
   CheckTrue(StringFind(why, "InpEnableTrading") >= 0 || StringFind(why, "strategy") >= 0,
             "disabled reason is explicit");

   g_tradesToday = 7;
   SaveRiskState();
   g_tradesToday = 0;
   LoadRiskState();
   CheckTrue(g_tradesToday == 7, "risk state round-trip");

   string summary = RiskSummary();
   CheckTrue(StringLen(summary) > 0, "RiskSummary non-empty");
   CheckTrue(InpMaxDailyLossPct <= 2.0, "daily loss cap within policy");
   CheckTrue(InpMaxRiskPerTradePct <= 1.0, "per-trade hard cap within policy");
   CheckTrue(!InpAllowLiveTrading, "live trading input remains false");
   TestSummary("RiskTests");
  }
