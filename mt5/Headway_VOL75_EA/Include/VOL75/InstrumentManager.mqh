//+------------------------------------------------------------------+
//|                                             InstrumentManager.mqh |
//|  Broker/symbol discovery, contract specifications, account        |
//|  snapshot and monetary-unit handling.                             |
//+------------------------------------------------------------------+
#ifndef VOL75_INSTRUMENT_MANAGER_MQH
#define VOL75_INSTRUMENT_MANAGER_MQH

#include "Config.mqh"
#include <Trade\Trade.mqh>

SymbolSpec      g_spec;
AccountSnapshot g_account;
FeasibilityReport g_feasibility;
string          g_resolvedSymbol = "";
double          g_moneyScale = 1.0;
bool            g_moneyScaleVerified = false;
string          g_moneyScaleReason = "not initialized";

string NormalizeCurrency(const string c)
  {
   string s = c;
   StringTrimLeft(s); StringTrimRight(s); StringToUpper(s);
   return s;
  }

bool IsCentCurrency(const string c)
  {
   string s = NormalizeCurrency(c);
   return (s == "USC" || s == "EUC" || s == "GBC" || s == "AUC" || s == "CHC" || s == "JPC");
  }

bool IsMajorCurrency(const string c)
  {
   string s = NormalizeCurrency(c);
   return (s == "USD" || s == "EUR" || s == "GBP" || s == "JPY" || s == "CHF" ||
           s == "CAD" || s == "AUD" || s == "NZD" || s == "SGD" || s == "HKD");
  }

void SetMoneyScale(const double scale, const bool verified, const string reason)
  {
   g_moneyScale = scale;
   g_moneyScaleVerified = verified;
   g_moneyScaleReason = reason;
  }

bool ResolveExactSymbol(string &resolved, string &why)
  {
   why = "";
   resolved = "";
   string want = InpExactSymbol;
   StringTrimLeft(want); StringTrimRight(want);
   if(want == "") { why = "empty exact symbol"; return false; }
   int total = SymbolsTotal(false);
   for(int i = 0; i < total; i++)
     {
      string name = SymbolName(i, false);
      if(name == want)
        {
         if(InpRejectOneSecondVariant && StringFind(name, "(1s)") >= 0)
           { why = "one-second variant rejected"; return false; }
         if(!SymbolSelect(name, true)) { why = "SymbolSelect failed: " + name; return false; }
         resolved = name;
         return true;
        }
     }
   why = "exact symbol not found in Market Watch: " + want;
   return false;
  }

bool LoadSymbolSpec(const string symbol, SymbolSpec &spec, string &why)
  {
   why = "";
   spec.symbol = symbol;
   spec.digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   spec.point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   spec.tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   spec.tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
   spec.contractSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   spec.volumeMin = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   spec.volumeMax = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   spec.volumeStep = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   spec.stopsLevel = (long)SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   spec.freezeLevel = (long)SymbolInfoInteger(symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   spec.tradeMode = (long)SymbolInfoInteger(symbol, SYMBOL_TRADE_MODE);
   spec.marginInitial = SymbolInfoDouble(symbol, SYMBOL_MARGIN_INITIAL);
   spec.marginMaintenance = SymbolInfoDouble(symbol, SYMBOL_MARGIN_MAINTENANCE);
   spec.currencyBase = SymbolInfoString(symbol, SYMBOL_CURRENCY_BASE);
   spec.currencyProfit = SymbolInfoString(symbol, SYMBOL_CURRENCY_PROFIT);
   spec.currencyMargin = SymbolInfoString(symbol, SYMBOL_CURRENCY_MARGIN);
   spec.leverage = (double)AccountInfoInteger(ACCOUNT_LEVERAGE);
   spec.spreadPoints = (SymbolInfoDouble(symbol, SYMBOL_ASK) - SymbolInfoDouble(symbol, SYMBOL_BID)) / spec.point;

   if(!(spec.point > 0.0) || spec.digits < 0) { why = "invalid point/digits"; return false; }
   if(!(spec.tickSize > 0.0)) { why = "invalid tick size"; return false; }
   if(!(spec.tickValue > 0.0)) { why = "invalid tick value"; return false; }
   if(!(spec.contractSize > 0.0)) { why = "invalid contract size"; return false; }
   if(!(spec.volumeMin > 0.0) || !(spec.volumeMax >= spec.volumeMin) || !(spec.volumeStep > 0.0))
     { why = "invalid volume limits"; return false; }
   if(spec.tradeMode == SYMBOL_TRADE_MODE_DISABLED) { why = "symbol trading disabled"; return false; }
   if(spec.tradeMode == SYMBOL_TRADE_MODE_CLOSEONLY) { why = "symbol close-only"; return false; }

   double margin = 0.0;
   if(OrderCalcMargin(ORDER_TYPE_BUY, symbol, spec.volumeMin,
                      SymbolInfoDouble(symbol, SYMBOL_ASK), margin))
      spec.minLotMargin = margin;
   else
      spec.minLotMargin = 0.0;
   spec.minLotProfitOnePoint = spec.volumeMin * spec.tickValue * (spec.point / spec.tickSize);
   return true;
  }

bool ReadAccount(AccountSnapshot &a)
  {
   a.login = AccountInfoInteger(ACCOUNT_LOGIN);
   a.currency = AccountInfoString(ACCOUNT_CURRENCY);
   a.leverage = AccountInfoInteger(ACCOUNT_LEVERAGE);
   a.tradeMode = AccountInfoInteger(ACCOUNT_TRADE_MODE);
   a.balance = AccountInfoDouble(ACCOUNT_BALANCE);
   a.equity = AccountInfoDouble(ACCOUNT_EQUITY);
   a.freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   a.margin = AccountInfoDouble(ACCOUNT_MARGIN);
   a.marginLevel = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   return (a.equity > 0.0);
  }

void DetectVol75MoneyScale()
  {
   string c = NormalizeCurrency(g_account.currency);
   double defaultScale = (IsCentCurrency(c) ? 100.0 : 1.0);
   if(InpAccountUnit == ACCOUNT_UNIT_CENT) defaultScale = 100.0;
   if(InpAccountUnit == ACCOUNT_UNIT_STANDARD) defaultScale = 1.0;
   SetMoneyScale(defaultScale, false, "money-unit scale requires explicit validation");

   MqlTick t;
   if(!SymbolInfoTick(g_resolvedSymbol, t) || t.ask <= 0.0 || t.bid <= 0.0)
     { SetMoneyScale(defaultScale, false, "no valid tick for money-scale probe"); return; }

   double vol = g_spec.volumeMin;
   double price = t.ask;
   double margin = 0.0;
   double profitDown = 0.0;
   double profitUp = 0.0;
   bool marginOk = OrderCalcMargin(ORDER_TYPE_BUY, g_resolvedSymbol, vol, price, margin);
   bool downOk = OrderCalcProfit(ORDER_TYPE_BUY, g_resolvedSymbol, vol, price, price - 100.0 * g_spec.point, profitDown);
   bool upOk = OrderCalcProfit(ORDER_TYPE_BUY, g_resolvedSymbol, vol, price, price + 100.0 * g_spec.point, profitUp);
   if(!marginOk || !downOk || !upOk || !(margin > 0.0))
     { SetMoneyScale(defaultScale, false, "order_calc probes unavailable"); return; }

   //--- The API is the source of truth for brokerage math. The scale is used only
   //--- to normalize cent-account values where the terminal/API may disagree.
   if(IsCentCurrency(c))
     {
      if(InpAccountUnit == ACCOUNT_UNIT_CENT)
         SetMoneyScale(100.0, true, "explicit CENT declaration; API values scaled x100");
      else
         SetMoneyScale(100.0, false, "cent currency detected; explicit CENT declaration required");
     }
   else if(IsMajorCurrency(c))
     {
      if(InpAccountUnit == ACCOUNT_UNIT_STANDARD)
         SetMoneyScale(1.0, true, "explicit STANDARD declaration");
      else
         SetMoneyScale(1.0, false, "major currency requires explicit STANDARD declaration");
     }
   else
      SetMoneyScale(defaultScale, false, "unrecognized account currency");
  }

bool InitInstrument(string &why)
  {
   why = "";
   if(!ValidateInputs(why)) return false;
   if(!ResolveExactSymbol(g_resolvedSymbol, why)) return false;
   if(_Symbol != g_resolvedSymbol)
     { why = "attach EA to " + g_resolvedSymbol + " (current chart " + _Symbol + ")"; return false; }
   if(!LoadSymbolSpec(g_resolvedSymbol, g_spec, why)) return false;
   if(!ReadAccount(g_account)) { why = "invalid account data"; return false; }
   DetectVol75MoneyScale();
   return true;
  }

double MoneyValue(const double apiValue)
  {
   return apiValue * (g_moneyScaleVerified ? g_moneyScale : 1.0);
  }

FeasibilityReport EvaluateFeasibility(const double stopDistance, const double spreadPoints)
  {
   FeasibilityReport r;
   r.feasible = false;
   r.riskBudget = g_account.equity * InpRiskPerTradePct / 100.0;
   r.minLotMargin = g_spec.minLotMargin;
   r.minLotMarginPct = (g_account.equity > 0.0 ? 100.0 * r.minLotMargin / g_account.equity : 9999.0);
   double spreadCost = g_spec.volumeMin * spreadPoints * g_spec.point * (g_spec.tickValue / g_spec.tickSize);
   double loss = g_spec.volumeMin * stopDistance * (g_spec.tickValue / g_spec.tickSize) + spreadCost;
   r.minLotRisk = loss;
   r.minLotRiskPct = (g_account.equity > 0.0 ? 100.0 * loss / g_account.equity : 9999.0);
   r.maxStopDistanceWithinBudget = (g_spec.volumeMin > 0.0 && g_spec.tickSize > 0.0 && g_spec.tickValue > 0.0)
      ? r.riskBudget / (g_spec.volumeMin * (g_spec.tickValue / g_spec.tickSize))
      : 0.0;
   if(g_account.tradeMode == ACCOUNT_TRADE_MODE_REAL) { r.reason = "real account blocked"; return r; }
   if(!g_moneyScaleVerified) { r.reason = "money scale not verified: " + g_moneyScaleReason; return r; }
   if(loss > r.riskBudget)
     { r.reason = StringFormat("minimum lot risks %.4f (%.2f%% of equity) > budget %.4f", loss, r.minLotRiskPct, r.riskBudget); return r; }
   if(g_spec.minLotMargin > g_account.equity * InpMaxMarginUsagePct / 100.0)
     { r.reason = StringFormat("minimum-lot margin %.4f exceeds %.1f%% of equity", g_spec.minLotMargin, InpMaxMarginUsagePct); return r; }
   if(!(stopDistance > 0.0)) { r.reason = "invalid stop distance"; return r; }
   r.feasible = true;
   r.reason = "feasible under current risk and margin caps";
   return r;
  }

string InstrumentSummary()
  {
   return StringFormat("%s digits=%d point=%.10f tick=%.10f value=%.10f contract=%.10f min=%.4f step=%.4f stops=%I64d spread=%.1f margin=%.4f ccy=%s",
                       g_spec.symbol, g_spec.digits, g_spec.point, g_spec.tickSize, g_spec.tickValue,
                       g_spec.contractSize, g_spec.volumeMin, g_spec.volumeStep, g_spec.stopsLevel,
                       g_spec.spreadPoints, g_spec.minLotMargin, g_account.currency);
  }

#endif // VOL75_INSTRUMENT_MANAGER_MQH
