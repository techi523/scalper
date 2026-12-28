#ifndef VOL75_RISK_MQH
#define VOL75_RISK_MQH

#include "VOL75_Inputs.mqh"
#include "VOL75_State.mqh"
#include "VOL75_Utils.mqh"
#include "VOL75_Symbol.mqh"

double g_moneyScale = 1.0;
bool   g_moneyScaleVerified = false;
string g_moneyScaleReason = "not initialized";

string NormalizeCurrency(const string currency){ string c=currency; StringTrimLeft(c); StringTrimRight(c); StringToUpper(c); return c; }
bool IsCentAccountCurrency(const string currency){ string c=NormalizeCurrency(currency); return (c=="USC"||c=="EUC"||c=="GBC"||c=="AUC"||c=="CHC"||c=="JPC"); }
bool IsMajorAccountCurrency(const string currency){ string c=NormalizeCurrency(currency); return (c=="USD"||c=="EUR"||c=="GBP"||c=="JPY"||c=="CHF"||c=="CAD"||c=="AUD"||c=="NZD"||c=="SGD"||c=="HKD"||c=="CNH"||c=="CNY"||c=="NOK"||c=="SEK"||c=="DKK"||c=="PLN"||c=="CZK"||c=="HUF"||c=="MXN"||c=="ZAR"||c=="TRY"||c=="RUB"||c=="INR"||c=="BRL"||c=="KRW"||c=="TWD"||c=="THB"||c=="MYR"||c=="IDR"||c=="PHP"||c=="VND"||c=="AED"||c=="SAR"||c=="ILS"||c=="EGP"||c=="NGN"||c=="KES"||c=="GHS"||c=="XAU"||c=="XAG"); }
string MajorCurrencyForCent(const string currency){ string c=NormalizeCurrency(currency); if(c=="USC")return "USD"; if(c=="EUC")return "EUR"; if(c=="GBC")return "GBP"; if(c=="AUC")return "AUD"; if(c=="CHC")return "CHF"; if(c=="JPC")return "JPY"; return ""; }
void SetMoneyScale(const double scale,const bool verified,const string reason){ g_moneyScale=scale; g_moneyScaleVerified=verified; g_moneyScaleReason=reason; }

void DetectMoneyScale(const string symbol,const bool centAccount)
  {
   string currency = NormalizeCurrency(AccountInfoString(ACCOUNT_CURRENCY));
   string centMajor = MajorCurrencyForCent(currency);
   string expectedProfitCurrency = (centAccount ? (centMajor!=""?centMajor:currency) : currency);
   double defaultScale = (centAccount ? 100.0 : 1.0);
   SetMoneyScale(defaultScale,false,"money scale is not verified");

   MqlTick t; if(!GetTick(symbol,t)) { SetMoneyScale(defaultScale,false,"no tick for money-scale probe"); return; }
   double price = t.ask>0?t.ask:t.bid;
   double contract = SymbolInfoDouble(symbol,SYMBOL_TRADE_CONTRACT_SIZE);
   double minLot = SymbolInfoDouble(symbol,SYMBOL_VOLUME_MIN);
   double leverage = (double)AccountInfoInteger(ACCOUNT_LEVERAGE);
   if(!IsFinitePositive(price)||!IsFinitePositive(contract)||!IsFinitePositive(minLot)||!IsFinitePositive(leverage)) { SetMoneyScale(defaultScale,false,"invalid symbol/account specs for money-scale probe"); return; }

   double rawMargin = contract*price*minLot/leverage;
   if(!IsFinitePositive(rawMargin)) { SetMoneyScale(defaultScale,false,"invalid raw margin estimate"); return; }
   double probe=0.0;
   if(!OrderCalcMargin(ORDER_TYPE_BUY,symbol,minLot,price,probe) || !IsFinitePositive(probe)) { SetMoneyScale(defaultScale,false,"margin probe failed"); return; }
   double marginRatio = probe/rawMargin;
   int marginScale=0;
   if(centAccount) { if(marginRatio<=20.0) marginScale=100; else if(marginRatio>=80.0) marginScale=1; }
   else { if(marginRatio>=0.5 && marginRatio<=20.0) marginScale=1; else if(marginRatio>=80.0 && marginRatio<=200.0) marginScale=0; }

   int profitScale=0; bool profitConfirmed=false; double profitRatio=0.0;
   string profitCurrency = NormalizeCurrency(SymbolInfoString(symbol,SYMBOL_CURRENCY_PROFIT));
   if(expectedProfitCurrency!="" && profitCurrency==expectedProfitCurrency)
     {
      double deltaPrice = 100.0 * SymbolInfoDouble(symbol,SYMBOL_POINT);
      double expectedMajor = contract*minLot*deltaPrice;
      double calcProfit=0.0;
      if(IsFinitePositive(deltaPrice) && IsFinitePositive(expectedMajor) && OrderCalcProfit(ORDER_TYPE_BUY,symbol,minLot,price,price-deltaPrice,calcProfit))
        {
         double loss=-calcProfit;
         if(IsFinitePositive(loss))
           {
            profitRatio = loss/expectedMajor;
            if(profitRatio>=0.5 && profitRatio<=2.0) { profitScale=(centAccount?100:1); profitConfirmed=true; }
            else if(profitRatio>=50.0 && profitRatio<=200.0) { profitScale=(centAccount?1:0); profitConfirmed=true; }
           }
        }
     }
   if(profitConfirmed)
     {
      if(profitScale==0) { SetMoneyScale(defaultScale,false,StringFormat("API returned cent units for account declared STANDARD (margin ratio %.2f, profit ratio %.2f)",marginRatio,profitRatio)); return; }
      if(marginScale!=0 && marginScale!=profitScale) { SetMoneyScale(defaultScale,false,StringFormat("margin/profit probes disagree (margin %.2f profit %.2f)",marginRatio,profitRatio)); return; }
      SetMoneyScale((double)profitScale,true,StringFormat("profit probe confirms %dx (profit ratio %.2f, margin ratio %.2f)",profitScale,profitRatio,marginRatio));
      return;
     }
   SetMoneyScale(defaultScale,false,StringFormat("profit probe unavailable; margin ratio %.2f is not sufficient to verify scale",marginRatio));
  }

void InitMoneyScale(const string symbol)
  {
   string currency = NormalizeCurrency(AccountInfoString(ACCOUNT_CURRENCY));
   if(InpAccountUnit == ACCOUNT_UNIT_CENT) { DetectMoneyScale(symbol,true); return; }
   if(InpAccountUnit == ACCOUNT_UNIT_STANDARD)
     {
      if(!IsMajorAccountCurrency(currency)) { SetMoneyScale(1.0,false,"InpAccountUnit=STANDARD requires recognized major-currency label; use CENT for cent account"); return; }
      DetectMoneyScale(symbol,false); return;
     }
   if(InpAccountUnit != ACCOUNT_UNIT_AUTO) { SetMoneyScale(1.0,false,"invalid InpAccountUnit"); return; }
   if(IsCentAccountCurrency(currency)) { DetectMoneyScale(symbol,true); return; }
   if(IsMajorAccountCurrency(currency)) { SetMoneyScale(1.0,false,"major-currency label requires explicit InpAccountUnit=STANDARD (or CENT if mislabeled cent account)"); return; }
   SetMoneyScale(100.0,false,"unrecognized account currency; entries blocked until verified");
  }

bool TradingPermitted(string &why)
  {
   why="";
   if(!InpEnableTrading) { why="InpEnableTrading=false (master switch)"; return false; }
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) { why="terminal trading disabled"; return false; }
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) { why="EA trading disabled"; return false; }
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT)) { why="account expert trading disabled"; return false; }
   long tradeMode = AccountInfoInteger(ACCOUNT_TRADE_MODE);
   if(InpAllowDemoOnly && tradeMode != ACCOUNT_TRADE_MODE_DEMO) { why="demo-only mode: non-demo account blocked"; return false; }
   if(tradeMode == ACCOUNT_TRADE_MODE_REAL) { why="REAL account blocked by project policy"; return false; }
   if(InpAllowLiveTrading) { why="InpAllowLiveTrading must remain false"; return false; }
   if(!g_moneyScaleVerified || !IsFinitePositive(g_moneyScale)) { why="money-unit scale not verified: "+g_moneyScaleReason; return false; }
   return true;
  }

double DayStartEquity()
  {
   MqlDateTime dt; TimeCurrent(dt); dt.hour=0; dt.min=0; dt.sec=0; datetime dayStart=StructToTime(dt);
   if(!HistorySelect(dayStart, TimeCurrent())) return AccountInfoDouble(ACCOUNT_EQUITY);
   double profit=0.0; uint deals=HistoryDealsTotal();
   for(uint i=0;i<deals;i++) { ulong ticket=HistoryDealGetTicket(i); if(ticket==0) continue; long entry=HistoryDealGetInteger(ticket,DEAL_ENTRY); if(entry!=DEAL_ENTRY_OUT && entry!=DEAL_ENTRY_INOUT) continue; profit += HistoryDealGetDouble(ticket,DEAL_PROFIT)+HistoryDealGetDouble(ticket,DEAL_SWAP)+HistoryDealGetDouble(ticket,DEAL_COMMISSION)+HistoryDealGetDouble(ticket,DEAL_FEE); }
   double eq=AccountInfoDouble(ACCOUNT_EQUITY); return eq - profit; // approx start
  }

void UpdateDayState()
  {
   MqlDateTime dt; TimeCurrent(dt); int key=dt.year*10000+dt.mon*100+dt.day;
   if(key!=g_dayKey) { g_dayKey=key; g_dayStartEquity=DayStartEquity(); g_tradesToday=0; g_dayBlocked=false; }
   double eq=AccountInfoDouble(ACCOUNT_EQUITY); if(eq>g_peakEquity) g_peakEquity=eq;
   double dayLossPct = (g_dayStartEquity>0 ? (g_dayStartEquity-eq)/g_dayStartEquity*100.0 : 0.0);
   double ddPct = (g_peakEquity>0 ? (g_peakEquity-eq)/g_peakEquity*100.0 : 0.0);
   if(dayLossPct >= InpMaxDailyLossPct) g_dayBlocked=true;
   if(ddPct >= InpMaxTotalDrawdownPct) g_killActive=true;
  }

bool RiskAllowsNewTrade(const string symbol, const int dir, const double entry, const double sl, double &lots, string &why)
  {
   lots=0.0; why="";
   if(!TradingPermitted(why)) return false;
   UpdateDayState();
   if(g_killActive) { why="kill switch active"; return false; }
   if(g_dayBlocked) { why="daily loss limit active"; return false; }
   if(g_tradesToday >= InpMaxTradesPerDay) { why="max trades/day reached"; return false; }

   int openCount=0; double openRiskMoney=0.0;
   for(int i=PositionsTotal()-1;i>=0;i--) { ulong ticket=PositionGetTicket(i); if(ticket==0) continue; if(PositionGetString(POSITION_SYMBOL)!=symbol) continue; if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue; openCount++; double psl=PositionGetDouble(POSITION_SL); double pentry=PositionGetDouble(POSITION_PRICE_OPEN); double pvol=PositionGetDouble(POSITION_VOLUME); long ptype=PositionGetInteger(POSITION_TYPE); if(psl>0 && IsFinitePositive(pvol)) { double loss=0.0; double pr=0.0; bool calcOk=false; if(ptype==POSITION_TYPE_BUY) calcOk=OrderCalcProfit(ORDER_TYPE_BUY,symbol,pvol,pentry,psl,pr); else calcOk=OrderCalcProfit(ORDER_TYPE_SELL,symbol,pvol,pentry,psl,pr); if(calcOk) { loss = -pr*g_moneyScale; if(loss>0) openRiskMoney+=loss; } } }
   if(openCount >= InpMaxOpenPositions) { why="max open positions reached"; return false; }

   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   if(!IsFinitePositive(equity)) { why="invalid equity"; return false; }
   double riskPct = MathMin(InpRiskPerTradePct, InpMaxRiskPerTradePct);
   double riskMoney = equity * riskPct / 100.0;
   if(!IsFinitePositive(riskMoney)) { why="invalid risk money"; return false; }
   if((openRiskMoney + riskMoney) > equity * InpMaxPortfolioRiskPct/100.0) { why="portfolio risk budget exceeded"; return false; }

   double stopDist = MathAbs(entry-sl);
   if(!IsFinitePositive(stopDist)) { why="invalid stop distance"; return false; }
   double spreadPts = CurrentSpreadPoints(symbol);
   double minStopPts = MathMax(InpEnforceMinStopSpreadMult*spreadPts, (double)SymbolInfoInteger(symbol,SYMBOL_TRADE_STOPS_LEVEL));
   if((stopDist/SymbolInfoDouble(symbol,SYMBOL_POINT)) < minStopPts) { why="stop too close (spread/stops level)"; return false; }

   double profitAtStop=0.0; bool ok=false;
   if(dir>0) ok = OrderCalcProfit(ORDER_TYPE_BUY,symbol,1.0,entry,sl,profitAtStop);
   else ok = OrderCalcProfit(ORDER_TYPE_SELL,symbol,1.0,entry,sl,profitAtStop);
   double lossPerLot = ok ? (-profitAtStop*g_moneyScale) : 0.0;
   if(!IsFinitePositive(lossPerLot)) { why="OrderCalcProfit loss-per-lot unavailable"; return false; }
   // add commission approximation
   lossPerLot += InpCommissionPerLot * g_moneyScale;
   if(!IsFinitePositive(lossPerLot)) { why="invalid loss per lot"; return false; }

   double rawLots = riskMoney / lossPerLot;
   double minLot = SymbolInfoDouble(symbol,SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(symbol,SYMBOL_VOLUME_MAX);
   double step = SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP);
   if(!IsFinitePositive(minLot)||!IsFinitePositive(step)) { why="invalid volume specs"; return false; }

   lots = MathFloor(rawLots/step)*step;
   if(lots < minLot)
     {
      if(!InpAllowMinLotOverBudget) { why="min lot exceeds risk budget"; return false; }
      double minLotLoss = minLot*lossPerLot;
      if(minLotLoss > equity*InpMaxRiskPerTradePct/100.0) { why="min lot exceeds hard risk cap"; return false; }
      lots = minLot;
     }
   if(lots > maxLot) lots=maxLot;
   lots = NormalizeVolume(symbol,lots);
   if(!IsFinitePositive(lots)) { why="normalized lot invalid"; return false; }

   // margin check
   double margin=0.0;
   ENUM_ORDER_TYPE ot = (dir>0?ORDER_TYPE_BUY:ORDER_TYPE_SELL);
   if(!OrderCalcMargin(ot,symbol,lots,entry,margin) || !IsFinitePositive(margin)) { why="OrderCalcMargin failed"; return false; }
   margin = margin * g_moneyScale; // normalize to account currency if needed
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(!IsFinitePositive(freeMargin)) { why="invalid free margin"; return false; }
   if(margin > equity*InpMaxMarginUsagePct/100.0) { why="margin usage exceeds cap"; return false; }
   if(margin > freeMargin) { why="insufficient free margin"; return false; }
   double marginLevel = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   if(marginLevel>0 && marginLevel < InpMinMarginLevelPct) { why="margin level below minimum"; return false; }

   // final risk sanity
   double finalLoss = lots*lossPerLot;
   if(finalLoss > equity*InpMaxRiskPerTradePct/100.0 * 1.05) { why="final risk exceeds hard cap"; return false; }

   return true;
  }

void RegisterTrade() { g_tradesToday++; }

#endif // VOL75_RISK_MQH
