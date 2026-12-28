//+------------------------------------------------------------------+
//|                                                  RiskManager.mqh |
//|  Account-level safety: daily loss, drawdown kill switch, position |
//|  capacity, aggregate risk, spread, stop and margin checks.        |
//+------------------------------------------------------------------+
#ifndef VOL75_RISK_MANAGER_MQH
#define VOL75_RISK_MANAGER_MQH

#include "MarketData.mqh"

datetime g_dayStamp = 0;
double   g_dayStartEquity = 0.0;
double   g_peakEquity = 0.0;
bool     g_dayBlocked = false;
bool     g_killSwitch = false;
int      g_tradesToday = 0;
string   g_riskReason = "not initialized";

string RiskVarPrefix() { return "VOL75_" + IntegerToString((long)InpMagic) + "_"; }

void SaveRiskState()
  {
   if(!InpPersistRiskState) return;
   string p = RiskVarPrefix();
   GlobalVariableSet(p + "day", (double)g_dayStamp);
   GlobalVariableSet(p + "dayeq", g_dayStartEquity);
   GlobalVariableSet(p + "peak", g_peakEquity);
   GlobalVariableSet(p + "blocked", g_dayBlocked ? 1.0 : 0.0);
   GlobalVariableSet(p + "kill", g_killSwitch ? 1.0 : 0.0);
   GlobalVariableSet(p + "trades", (double)g_tradesToday);
  }

void LoadRiskState()
  {
   if(!InpPersistRiskState) return;
   string p = RiskVarPrefix();
   if(GlobalVariableCheck(p + "day")) g_dayStamp = (datetime)GlobalVariableGet(p + "day");
   if(GlobalVariableCheck(p + "dayeq")) g_dayStartEquity = GlobalVariableGet(p + "dayeq");
   if(GlobalVariableCheck(p + "peak")) g_peakEquity = GlobalVariableGet(p + "peak");
   if(GlobalVariableCheck(p + "blocked")) g_dayBlocked = (GlobalVariableGet(p + "blocked") > 0.5);
   if(GlobalVariableCheck(p + "kill")) g_killSwitch = (GlobalVariableGet(p + "kill") > 0.5);
   if(GlobalVariableCheck(p + "trades")) g_tradesToday = (int)GlobalVariableGet(p + "trades");
  }

datetime DayStampNow()
  {
   MqlDateTime dt; TimeCurrent(dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   return StructToTime(dt);
  }

void InitRiskState(bool commit = false)
  {
   LoadRiskState();
   if(InpResetKillSwitch) { g_killSwitch = false; g_dayBlocked = false; g_riskReason = "manual reset"; }
   datetime today = DayStampNow();
   if(g_dayStamp != today || g_dayStartEquity <= 0.0)
     {
      g_dayStamp = today;
      g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      g_tradesToday = 0;
      g_dayBlocked = false;
     }
   if(g_peakEquity <= 0.0) g_peakEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   if(commit) SaveRiskState();
  }

bool TradingPermittedRisk(string &why)
  {
   why = "";
   if(!InpEnableTrading) { why = "InpEnableTrading=false"; return false; }
   ENUM_VOL75_STRATEGY_MODE strategyMode = (InpAutoSelectStrategy
                                            ? (g_selectionValidated ? g_selectedMode : STRATEGY_DISABLED)
                                            : InpStrategyMode);
   if(strategyMode == STRATEGY_DISABLED) { why = "strategy mode disabled"; return false; }
   if(InpAutoSelectStrategy && !g_selectionValidated) { why = "no validated selection"; return false; }
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) { why = "terminal trading disabled"; return false; }
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) { why = "EA trading disabled"; return false; }
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT)) { why = "account expert trading disabled"; return false; }
   long mode = AccountInfoInteger(ACCOUNT_TRADE_MODE);
   if(mode == ACCOUNT_TRADE_MODE_REAL) { why = "real account blocked"; return false; }
   if(InpAllowDemoOnly && mode != ACCOUNT_TRADE_MODE_DEMO) { why = "demo-only policy blocked"; return false; }
   if(InpAllowLiveTrading) { why = "InpAllowLiveTrading must remain false"; return false; }
   if(!g_moneyScaleVerified) { why = "money scale unverified: " + g_moneyScaleReason; return false; }
   return true;
  }

int CountOurPositions(const string symbol)
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      count++;
     }
   return count;
  }

int EffectiveMaxPositions(const double equity)
  {
   if(!InpUseCapacityScaling || !g_selectionValidated || g_validatedStrategyCount <= 0)
      return InpMaxOpenPositions;
   int level = 1;
   if(equity >= InpCapacityThreshold3) level = 5;
   else if(equity >= InpCapacityThreshold2) level = 3;
   else if(equity >= InpCapacityThreshold1) level = 2;
   return MathMin(InpMaxResearchPositions, MathMax(InpMaxOpenPositions, level));
  }

double OurOpenRisk(const string symbol, bool &complete)
  {
   complete = true;
   double risk = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) { complete = false; continue; }
      if(PositionGetString(POSITION_SYMBOL) != symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      double sl = PositionGetDouble(POSITION_SL);
      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      double vol = PositionGetDouble(POSITION_VOLUME);
      long type = PositionGetInteger(POSITION_TYPE);
      // A position without a broker-side stop is unmeasurable and therefore
      // treated as unsafe rather than being silently ignored.
      if(!IsFinitePositive(sl) || !IsFinitePositive(entry) || !IsFinitePositive(vol))
        { complete = false; continue; }
      double profit = 0.0;
      bool ok = (type == POSITION_TYPE_BUY)
                ? OrderCalcProfit(ORDER_TYPE_BUY, symbol, vol, entry, sl, profit)
                : OrderCalcProfit(ORDER_TYPE_SELL, symbol, vol, entry, sl, profit);
      if(ok && IsFiniteNumber(profit) && profit < 0.0) risk += -profit;
      else if(!ok) complete = false;
     }
   return risk;
  }

void RefreshRiskState()
  {
   datetime today = DayStampNow();
   if(today != g_dayStamp)
     {
      g_dayStamp = today;
      g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      g_tradesToday = 0;
      g_dayBlocked = false;
     }
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq > g_peakEquity) g_peakEquity = eq;
   double dayLoss = (g_dayStartEquity > 0.0 ? 100.0 * (g_dayStartEquity - eq) / g_dayStartEquity : 0.0);
   double dd = (g_peakEquity > 0.0 ? 100.0 * (g_peakEquity - eq) / g_peakEquity : 0.0);
   if(dayLoss >= InpMaxDailyLossPct) { g_dayBlocked = true; g_riskReason = "daily loss limit"; }
   if(dd >= InpMaxDrawdownPct) { g_killSwitch = true; g_riskReason = "peak drawdown kill switch"; }
   SaveRiskState();
  }

bool CalculateVolume(const string symbol, const int dir, const double entry, const double sl,
                     const double spreadPoints, RiskDecision &out)
  {
   out.approved = false; out.volume = 0.0; out.riskMoney = 0.0; out.margin = 0.0; out.reason = "";
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   if(!IsFinitePositive(equity)) { out.reason = "invalid equity"; return false; }
   if(!IsFinitePositive(entry) || !IsFinitePositive(sl)) { out.reason = "invalid entry/stop"; return false; }
   if(!IsFiniteNumber(spreadPoints) || spreadPoints < 0.0) { out.reason = "invalid spread"; return false; }
   double stopDist = MathAbs(entry - sl);
   if(!IsFinitePositive(stopDist)) { out.reason = "invalid stop distance"; return false; }
   double minStopPoints = MathMax((double)g_spec.stopsLevel, InpMinStopSpreadMult * spreadPoints);
   if(stopDist / g_spec.point < minStopPoints) { out.reason = "stop inside spread/stops level"; return false; }
   double spend = equity * MathMin(InpRiskPerTradePct, InpMaxRiskPerTradePct) / 100.0;
   if(spend <= 0.0) { out.reason = "invalid risk budget"; return false; }
   double p = 0.0;
   bool ok = (dir > 0)
             ? OrderCalcProfit(ORDER_TYPE_BUY, symbol, 1.0, entry, sl, p)
             : OrderCalcProfit(ORDER_TYPE_SELL, symbol, 1.0, entry, sl, p);
   if(!ok || p >= 0.0) { out.reason = "cannot calculate loss per lot"; return false; }
   double lossPerLot = -p;
   lossPerLot += MathMax(0.0, InpCommissionPerLot);
   lossPerLot += MathMax(0.0, spreadPoints * g_spec.point * (g_spec.tickValue / g_spec.tickSize));
   if(!IsFinitePositive(lossPerLot)) { out.reason = "invalid loss per lot"; return false; }
    double raw = spend / lossPerLot;
    double volume = 0.0;
    if(InpSizingMode == SIZING_FIXED)
      {
       // Fixed mode still subjects the minimum lot to the same risk budget; it
       // does not bypass the hard per-trade cap or minimum-lot infeasibility.
       volume = NormalizeVolume(symbol, g_spec.volumeMin);
       if(volume <= 0.0)
         {
          out.reason = StringFormat("fixed minimum lot unavailable: min-lot loss %.4f > budget %.4f", lossPerLot * g_spec.volumeMin, spend);
          return false;
         }
      }
    else
      {
       volume = NormalizeVolume(symbol, raw);
       if(volume <= 0.0)
         {
          out.reason = StringFormat("minimum lot would exceed risk budget: min-lot loss %.4f > budget %.4f", lossPerLot * g_spec.volumeMin, spend);
          return false;
         }
      }
    double expectedLoss = volume * lossPerLot;
    if(expectedLoss > equity * InpMaxRiskPerTradePct / 100.0 * 1.001)
      { out.reason = "final risk exceeds hard cap"; return false; }
    double margin = 0.0;
    ENUM_ORDER_TYPE ot = (dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
    if(!OrderCalcMargin(ot, symbol, volume, entry, margin) || margin <= 0.0)
      { out.reason = "OrderCalcMargin failed"; return false; }
    double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
    double usedMargin = AccountInfoDouble(ACCOUNT_MARGIN);
    if(!IsFinitePositive(usedMargin)) usedMargin = 0.0;
    if(margin > equity * InpMaxMarginUsagePct / 100.0) { out.reason = "margin usage cap"; return false; }
    double reserve = equity * InpMinFreeMarginPct / 100.0;
    if(margin + reserve > freeMargin) { out.reason = "insufficient free margin after reserve"; return false; }
    double projectedMarginLevel = (usedMargin + margin > 0.0 ? equity * 100.0 / (usedMargin + margin) : 0.0);
    if(projectedMarginLevel > 0.0 && projectedMarginLevel < InpMinMarginLevelPct) { out.reason = "projected margin level floor"; return false; }
    out.volume = volume; out.riskMoney = expectedLoss; out.margin = margin;
    out.approved = true; out.reason = "approved";
    return true;
   }

bool RiskAllowsSignal(const string symbol, const Signal &sig, RiskDecision &decision)
  {
   decision.approved = false; decision.volume = 0.0; decision.riskMoney = 0.0;
   decision.margin = 0.0; decision.reason = "";
   string why = "";
   if(!TradingPermittedRisk(why)) { decision.reason = why; return false; }
   RefreshRiskState();
   if(g_killSwitch) { decision.reason = "kill switch active"; return false; }
    if(g_dayBlocked) { decision.reason = "daily loss limit active"; return false; }
    double equity = AccountInfoDouble(ACCOUNT_EQUITY);
    if(!IsFinitePositive(equity)) { decision.reason = "invalid equity"; return false; }
    if(CountOurPositions(symbol) >= EffectiveMaxPositions(equity)) { decision.reason = "position capacity reached"; return false; }
    bool complete = true;
    double aggregate = OurOpenRisk(symbol, complete);
    if(!complete) { decision.reason = "open-position risk is not measurable"; return false; }
    double cap = equity * InpMaxAggregateRiskPct / 100.0;
    if(aggregate >= cap) { decision.reason = "aggregate risk cap reached"; return false; }
   double spread = CurrentSpreadPoints(symbol);
   double maxSpread = InpMaxSpreadPoints;
   if(maxSpread <= 0.0) maxSpread = MathMax(200.0, spread * 2.0);
   if(spread > maxSpread) { decision.reason = "spread filter"; return false; }
   if(!CalculateVolume(symbol, sig.dir, sig.entry, sig.sl, spread, decision)) return false;
   if(aggregate + decision.riskMoney > cap)
     { decision.approved = false; decision.reason = "aggregate risk would be exceeded"; return false; }
   decision.approved = true;
   return true;
  }

void RegisterTradeOpened() { g_tradesToday++; SaveRiskState(); }

string RiskSummary()
  {
   return StringFormat("dayEquity=%.2f peak=%.2f blocked=%s kill=%s trades=%d reason=%s",
                       g_dayStartEquity, g_peakEquity, (g_dayBlocked ? "true" : "false"),
                       (g_killSwitch ? "true" : "false"), g_tradesToday, g_riskReason);
  }

#endif // VOL75_RISK_MANAGER_MQH
