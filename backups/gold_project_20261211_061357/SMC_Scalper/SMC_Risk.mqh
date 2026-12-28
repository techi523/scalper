//+------------------------------------------------------------------+
//|                                                   SMC_Risk.mqh   |
//|  Survival layer: daily loss limit, peak-to-equity kill switch,    |
//|  margin constraints, fixed-fractional sizing, duplicate guards    |
//|  and the closed-trade CSV journal.                               |
//|                                                                  |
//|  Risk limits are evaluated independently of the strategy. The     |
//|  strategy cannot bypass them.                                    |
//+------------------------------------------------------------------+
#ifndef SMC_RISK_MQH
#define SMC_RISK_MQH

#include "SMC_Inputs.mqh"
#include "SMC_State.mqh"
#include "SMC_Utils.mqh"

//+------------------------------------------------------------------+
//| Monetary-unit normalization.                                     |
//|                                                                  |
//| Some cent-account terminals report OrderCalcMargin/OrderCalcProfit |
//| in the major currency (for example USD) while ACCOUNT_EQUITY is   |
//| reported in cents (USC). Treating those values as the same unit   |
//| understates risk and margin by 100x.                              |
//|                                                                  |
//| Detection is fail-closed: a cent/unrecognized account must pass   |
//| both a margin probe and a profit probe before entries are allowed.|
//| An ambiguous result keeps the conservative 100x scale but marks    |
//| the scale as unverified, and IsTradeAllowed() blocks entries.     |
//+------------------------------------------------------------------+
double g_moneyScale = 1.0;
bool   g_moneyScaleVerified = false;
string g_moneyScaleReason = "not initialized";

string NormalizeCurrency(const string currency)
  {
   string c = currency;
   StringTrimLeft(c);
   StringTrimRight(c);
   StringToUpper(c);
   return c;
  }

bool IsCentAccountCurrency(const string currency)
  {
   string c = NormalizeCurrency(currency);
   return (c == "USC" || c == "EUC" || c == "GBC" ||
           c == "AUC" || c == "CHC" || c == "JPC");
  }

bool IsMajorAccountCurrency(const string currency)
  {
   string c = NormalizeCurrency(currency);
   return (c == "USD" || c == "EUR" || c == "GBP" || c == "JPY" ||
           c == "CHF" || c == "CAD" || c == "AUD" || c == "NZD" ||
           c == "SGD" || c == "HKD" || c == "CNH" || c == "CNY" ||
           c == "NOK" || c == "SEK" || c == "DKK" || c == "PLN" ||
           c == "CZK" || c == "HUF" || c == "MXN" || c == "ZAR" ||
           c == "TRY" || c == "RUB" || c == "INR" || c == "BRL" ||
           c == "KRW" || c == "TWD" || c == "THB" || c == "MYR" ||
           c == "IDR" || c == "PHP" || c == "VND" || c == "AED" ||
           c == "SAR" || c == "ILS" || c == "EGP" || c == "NGN" ||
           c == "KES" || c == "GHS" || c == "XAU" || c == "XAG");
  }

string MajorCurrencyForCent(const string currency)
  {
   string c = NormalizeCurrency(currency);
   if(c == "USC") return "USD";
   if(c == "EUC") return "EUR";
   if(c == "GBC") return "GBP";
   if(c == "AUC") return "AUD";
   if(c == "CHC") return "CHF";
   if(c == "JPC") return "JPY";
   return "";
  }

void SetMoneyScale(const double scale, const bool verified, const string reason)
  {
   g_moneyScale         = scale;
   g_moneyScaleVerified = verified;
   g_moneyScaleReason   = reason;
  }

void DetectMoneyScale(const bool centAccount)
  {
   string currency = NormalizeCurrency(AccountInfoString(ACCOUNT_CURRENCY));
   string centMajor = MajorCurrencyForCent(currency);
   //--- A mislabeled cent account can carry a major currency label. In CENT
   //--- mode, fall back to that label so the probes still run instead of
   //--- requiring an unknown cent-major mapping.
   string expectedProfitCurrency = (centAccount ? (centMajor != "" ? centMajor : currency) : currency);
   double defaultScale = (centAccount ? 100.0 : 1.0);
   //--- Conservative default; only a successful verification clears it.
   SetMoneyScale(defaultScale, false, "money scale is not verified");

   double price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(!IsFinitePositive(price))
      price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double contract = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   double minLot    = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double leverage  = (double)AccountInfoInteger(ACCOUNT_LEVERAGE);
   if(!IsFinitePositive(price) || !IsFinitePositive(contract) ||
      !IsFinitePositive(minLot) || !IsFinitePositive(leverage))
     {
      SetMoneyScale(defaultScale, false, "invalid symbol/account specs for the money-scale probe");
      return;
     }

   double rawMargin = contract * price * minLot / leverage;
   if(!IsFinitePositive(rawMargin))
     {
      SetMoneyScale(defaultScale, false, "invalid raw margin estimate for the money-scale probe");
      return;
     }

   double probe = 0.0;
   if(!OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, minLot, price, probe) ||
      !IsFinitePositive(probe))
     {
      SetMoneyScale(defaultScale, false, "margin probe failed for the money-scale verification");
      return;
     }

   //--- A major-unit probe is near rawMargin; an account-cent probe is near
   //--- 100x rawMargin. Only unambiguous margin ratios are considered.
   double marginRatio = probe / rawMargin;
   int marginScale = 0;
   if(centAccount)
     {
      if(marginRatio <= 20.0)
         marginScale = 100;
      else if(marginRatio >= 80.0)
         marginScale = 1;
     }
   else
     {
      //--- Explicit STANDARD mode: the API must return major units. A cents
      //--- response means the operator's declaration and the broker disagree;
      //--- refuse to guess rather than silently understate risk.
      if(marginRatio >= 0.5 && marginRatio <= 20.0)
         marginScale = 1;
      else if(marginRatio >= 80.0 && marginRatio <= 200.0)
         marginScale = 0;
     }

   //--- Confirm with a profit probe when the symbol's profit currency matches
   //--- the account's expected profit currency. This disambiguates margin
   //--- multipliers that could otherwise look like a unit conversion.
   int profitScale = 0;
   bool profitConfirmed = false;
   double profitRatio = 0.0;
   string profitCurrency = NormalizeCurrency(SymbolInfoString(_Symbol, SYMBOL_CURRENCY_PROFIT));
   if(expectedProfitCurrency != "" && profitCurrency == expectedProfitCurrency)
     {
      double deltaPrice = 100.0 * _Point;
      double expectedMajor = contract * minLot * deltaPrice;
      double calcProfit = 0.0;
      if(IsFinitePositive(deltaPrice) && IsFinitePositive(expectedMajor) &&
         OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, minLot, price,
                         price - deltaPrice, calcProfit))
        {
         double loss = -calcProfit;
         if(IsFinitePositive(loss))
           {
            profitRatio = loss / expectedMajor;
            if(profitRatio >= 0.5 && profitRatio <= 2.0)
              {
               profitScale = (centAccount ? 100 : 1);
               profitConfirmed = true;
              }
            else if(profitRatio >= 50.0 && profitRatio <= 200.0)
              {
               //--- Cent mode: the API already returns cents. STANDARD mode:
               //--- a cents response contradicts the explicit declaration.
               profitScale = (centAccount ? 1 : 0);
               profitConfirmed = true;
              }
           }
        }
     }

   if(profitConfirmed)
     {
      if(profitScale == 0)
        {
         SetMoneyScale(defaultScale, false,
                       StringFormat("API returned cent units for an account declared STANDARD (margin ratio %.2f, profit ratio %.2f)",
                                    marginRatio, profitRatio));
         return;
        }
      if(marginScale != 0 && marginScale != profitScale)
        {
         SetMoneyScale(defaultScale, false,
                       StringFormat("margin/profit scale probes disagree (margin ratio %.2f, profit ratio %.2f)",
                                    marginRatio, profitRatio));
         return;
        }
      SetMoneyScale((double)profitScale, true,
                    StringFormat("profit probe confirms %dx (profit ratio %.2f, margin ratio %.2f)",
                                 profitScale, profitRatio, marginRatio));
      return;
     }

   SetMoneyScale(defaultScale, false,
                 StringFormat("profit probe unavailable; margin ratio %.2f is not sufficient to verify the scale",
                              marginRatio));
  }

void InitMoneyScale()
  {
   string currency = NormalizeCurrency(AccountInfoString(ACCOUNT_CURRENCY));

   //--- Explicit declarations are authoritative. CENT is the only safe way to
   //--- handle a broker that labels a cent account with a major currency:
   //--- the probes then map API-major to 100x and API-cents to 1x.
   if(InpAccountUnit == ACCOUNT_UNIT_CENT)
     {
      DetectMoneyScale(true);
      return;
     }
   if(InpAccountUnit == ACCOUNT_UNIT_STANDARD)
     {
      if(!IsMajorAccountCurrency(currency))
        {
         SetMoneyScale(1.0, false,
                       "InpAccountUnit=STANDARD requires a recognized major-currency label; use CENT for a cent account");
         return;
        }
      DetectMoneyScale(false);
      return;
     }
   if(InpAccountUnit != ACCOUNT_UNIT_AUTO)
     {
      SetMoneyScale(1.0, false, "invalid InpAccountUnit; entries blocked");
      return;
     }

   //--- AUTO trusts only a cent-currency label. A major label is not enough
   //--- evidence because a mislabeled cent account would silently verify at
   //--- 1x and understate risk/margin by 100x.
   if(IsCentAccountCurrency(currency))
     {
      DetectMoneyScale(true);
      return;
     }
   if(IsMajorAccountCurrency(currency))
     {
      SetMoneyScale(1.0, false,
                    "major-currency label requires explicit InpAccountUnit=STANDARD (or CENT if the broker mislabels a cent account)");
      return;
     }

   //--- Unknown currency: use the conservative scale but block entries until
   //--- the operator explicitly adds and verifies support.
   SetMoneyScale(100.0, false, "unrecognized account currency; entries blocked until verified");
  }

//+------------------------------------------------------------------+
//| Persistence                                                      |
//+------------------------------------------------------------------+
void SaveRiskState(const bool force)
  {
   datetime now = TimeCurrent();
   if(!force && now - g_lastRiskPersist < 5)
      return;
   GVSet("PEAK",    g_peakEquity);
   GVSet("DAY",     (double)g_dayKey);
   GVSet("DSTART",  g_dayStartEquity);
   GVSet("KILL",    g_killActive ? 1.0 : 0.0);
   GVSet("DAYBLOCK", g_dayBlocked ? 1.0 : 0.0);
   GVSet("TRADES",  (double)g_tradesToday);
   g_lastRiskPersist = now;
  }

int CountTodayEntriesFromHistory()
  {
   datetime now = TimeCurrent();
   datetime dayStart = (datetime)((long)now - ((long)now % 86400));
   if(!HistorySelect(dayStart, now + 60))
      return 0;

   int count = 0;
   int deals = HistoryDealsTotal();
   for(int i = 0; i < deals; i++)
     {
      ulong deal = HistoryDealGetTicket(i);
      if(deal == 0)
         continue;
      if((ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) != InpMagic)
         continue;
      if(HistoryDealGetString(deal, DEAL_SYMBOL) != _Symbol)
         continue;
      if(HistoryDealGetInteger(deal, DEAL_ENTRY) != DEAL_ENTRY_IN)
         continue;
      count++;
     }
   return count;
  }

void LoadRiskState()
  {
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   int today = TodayKey(TimeCurrent());

   g_peakEquity     = GVGet("PEAK", equity);
   g_dayKey         = (int)GVGet("DAY", (double)today);
   g_dayStartEquity = GVGet("DSTART", equity);
   g_killActive     = (GVGet("KILL", 0.0) > 0.5);
   g_dayBlocked     = (GVGet("DAYBLOCK", 0.0) > 0.5);
   g_tradesToday    = (int)GVGet("TRADES", 0.0);

   if(g_dayKey != today)
     {
      g_dayKey         = today;
      g_dayStartEquity = equity;
      g_tradesToday    = 0;
      g_dayBlocked     = false;
     }
   if(!IsFinitePositive(g_peakEquity) || g_peakEquity < equity)
      g_peakEquity = equity;
   if(!IsFinitePositive(g_dayStartEquity))
      g_dayStartEquity = equity;

   //--- reconcile the persisted count with real broker deals on this symbol
   //--- so a lost global variable cannot under-count today's entries
   int brokerEntries = CountTodayEntriesFromHistory();
   if(brokerEntries > g_tradesToday)
      g_tradesToday = brokerEntries;

   SaveRiskState(true);
  }

void ResetRiskStateForTest()
  {
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   g_peakEquity     = equity;
   g_dayStartEquity = equity;
   g_dayKey         = TodayKey(TimeCurrent());
   g_tradesToday    = 0;
   g_killActive     = false;
   g_dayBlocked     = false;
   g_lastKillCloseAttempt = 0;
   SaveRiskState(true);
  }

void ResetKillSwitch()
  {
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   g_killActive     = false;
   g_dayBlocked     = false;
   g_peakEquity     = equity;
   g_dayStartEquity = equity;
   g_dayKey         = TodayKey(TimeCurrent());
   g_tradesToday    = 0;
   g_lastKillCloseAttempt = 0;
   SaveRiskState(true);
   LogError("Kill switch reset by InpResetKillSwitch. Set the input back to false after restarting.");
   if(!IsTester())
      Alert("SMC EA: kill switch manually reset. Verify the account before trading.");
  }

//+------------------------------------------------------------------+
//| Close every EA position on this symbol.                          |
//+------------------------------------------------------------------+
void CloseAllOurPositions()
  {
   g_trade.SetDeviationInPoints((ulong)MathMax(0, InpSlippagePoints));
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      //--- the kill switch is account-wide, so close every EA position on
      //--- every symbol, not only this chart's symbol
      bool ok = g_trade.PositionClose(ticket);
      if(ok)
         LogTradeEvent(StringFormat("Kill switch closed position #%I64u (%s)",
                                    ticket, g_trade.ResultRetcodeDescription()));
      else
         LogError(StringFormat("Kill switch FAILED to close position #%I64u: %s (%u)",
                               ticket, g_trade.ResultRetcodeDescription(),
                               g_trade.ResultRetcode()));
     }
  }

//+------------------------------------------------------------------+
//| If a kill-switch liquidation fails (market closed, requote, no     |
//| connection), retry periodically; never leave the exit half-done.    |
//+------------------------------------------------------------------+
void RetryKillLiquidation()
  {
   if(!InpCloseOnKillSwitch)
      return;
   if(CountOurPositions() <= 0)
      return;
   if(TimeCurrent() - g_lastKillCloseAttempt < 5)
      return;

   g_lastKillCloseAttempt = TimeCurrent();
   LogError("Kill switch: positions are still open; retrying liquidation.");
   CloseAllOurPositions();
  }

//+------------------------------------------------------------------+
//| Trip the hard kill switch once.                                   |
//+------------------------------------------------------------------+
void TriggerKillSwitch(const string reason)
  {
   if(g_killActive)
      return;

   g_killActive = true;
   SaveRiskState(true);

   string message = StringFormat("KILL SWITCH TRIPPED: %s. Peak equity %.2f, current equity %.2f, "
                                 "drawdown limit %.1f%%.",
                                 reason,
                                 g_peakEquity,
                                 AccountInfoDouble(ACCOUNT_EQUITY),
                                 InpMaxTotalDrawdownPct);
   LogError(message);
   if(!IsTester())
     {
      Alert(message);
      if(InpSendPushAlerts)
         SendNotification(message);
     }

   if(InpCloseOnKillSwitch)
     {
      g_lastKillCloseAttempt = TimeCurrent();
      CloseAllOurPositions();
     }
  }

//+------------------------------------------------------------------+
//| Update peak equity, daily loss and the hard drawdown switch.      |
//+------------------------------------------------------------------+
void UpdateEquityState()
  {
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   if(!IsFinitePositive(equity))
      return;

   int today = TodayKey(TimeCurrent());
   if(today != g_dayKey)
     {
      g_dayKey         = today;
      g_dayStartEquity = equity;
      g_tradesToday    = 0;
      g_dayBlocked     = false;
      SaveRiskState(true);
      LogTradeEvent(StringFormat("New trading day %d: day-start equity %.2f.", today, equity));
     }

   if(!IsFinitePositive(g_peakEquity) || equity > g_peakEquity)
      g_peakEquity = equity;
   if(!IsFinitePositive(g_dayStartEquity))
      g_dayStartEquity = equity;

   if(!g_killActive && g_peakEquity > 0.0)
     {
      double drawdownPct = (g_peakEquity - equity) / g_peakEquity * 100.0;
      if(drawdownPct >= InpMaxTotalDrawdownPct)
         TriggerKillSwitch(StringFormat("peak-to-equity drawdown %.2f%% >= %.2f%%",
                                        drawdownPct, InpMaxTotalDrawdownPct));
     }

   if(!g_dayBlocked && g_dayStartEquity > 0.0)
     {
      double dailyLossPct = (g_dayStartEquity - equity) / g_dayStartEquity * 100.0;
      if(dailyLossPct >= InpMaxDailyLossPct)
        {
         g_dayBlocked = true;
         SaveRiskState(true);
         LogError(StringFormat("Daily loss limit hit: %.2f%% >= %.2f%%. No new entries today.",
                               dailyLossPct, InpMaxDailyLossPct));
         if(!IsTester())
            Alert(StringFormat("SMC EA: daily loss limit %.1f%% reached. New entries disabled for the day.",
                               InpMaxDailyLossPct));
        }
     }

   SaveRiskState(false);
  }

//+------------------------------------------------------------------+
//| Gates                                                            |
//+------------------------------------------------------------------+
bool IsTradeAllowed(string &why)
  {
   why = "";
   if(g_killActive)
     {
      why = "kill switch active";
      return false;
     }
   if(g_dayBlocked)
     {
      why = "daily loss limit already reached";
      return false;
     }

   if(!IsTester() && !InpAllowLiveTrading &&
      AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_REAL)
     {
      why = "REAL account blocked: set InpAllowLiveTrading=true only after demo/cent validation";
      return false;
     }

   //--- Fail closed on unverified monetary units. Cent and explicitly declared
   //--- major accounts are re-probed here because the terminal may have been
   //--- offline when OnInit ran.
   if(!g_moneyScaleVerified)
     {
      string accountCurrency = NormalizeCurrency(AccountInfoString(ACCOUNT_CURRENCY));
      if(IsCentAccountCurrency(accountCurrency) || IsMajorAccountCurrency(accountCurrency))
        {
         InitMoneyScale();
         if(g_moneyScaleVerified)
            LogTradeEvent(StringFormat("Money-scale verification succeeded on retry: scale %.0f (%s).",
                                       g_moneyScale, g_moneyScaleReason));
        }
      if(!g_moneyScaleVerified)
        {
         why = "money-unit scale not verified: " + g_moneyScaleReason;
         return false;
        }
     }

   double marginUsed = AccountInfoDouble(ACCOUNT_MARGIN);
   double marginLevel = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   if(!IsFiniteNumber(marginUsed) || !IsFiniteNumber(marginLevel))
     {
      why = "invalid margin state";
      return false;
     }
   if(marginUsed > 0.0 && (marginLevel <= 0.0 || marginLevel < InpMinMarginLevelPct))
     {
      why = StringFormat("margin level %.1f%% < %.1f%%", marginLevel, InpMinMarginLevelPct);
      return false;
     }
   return true;
  }

bool HasAnyPositionOnSymbol()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(PositionGetTicket(i) == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol)
         return true;
     }
   return false;
  }

bool HasPendingOrderOnSymbol()
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(OrderGetTicket(i) == 0)
         continue;
      if(OrderGetString(ORDER_SYMBOL) == _Symbol)
         return true;
     }
   return false;
  }

int CountOurPositions()
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic)
         count++;
     }
   return count;
  }

int CountOurPositionsOnSymbol()
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic)
         count++;
     }
   return count;
  }

void IncrementTradesToday()
  {
   g_tradesToday++;
   SaveRiskState(true);
   LogTradeEvent(StringFormat("EA entries today: %d / %d.", g_tradesToday, InpMaxTradesPerDay));
  }

//+------------------------------------------------------------------+
//| Fixed-fractional position sizing.                                |
//| Returns false with a human-readable reason if the trade must be   |
//| skipped. The minimum lot is used only if its actual risk is within |
//| the hard per-trade cap; otherwise the trade is SKIPPED.           |
//+------------------------------------------------------------------+
bool CalcPositionSize(const int dir, const double entry, const double sl,
                      double &volume, double &riskMoney, double &lossPerLot,
                      string &why)
  {
   volume    = 0.0;
   riskMoney = 0.0;
   lossPerLot = 0.0;
   why = "";

   //--- Fail closed if the account's monetary units are not verified. The
   //--- entry gate checks this too, but sizing must not depend on call order.
   if(!g_moneyScaleVerified || !IsFinitePositive(g_moneyScale))
     {
      why = "money-unit scale is not verified";
      return false;
     }

   double stopDistance = MathAbs(entry - sl);
   if(dir == 0 || !IsFinitePositive(stopDistance))
     {
      why = "invalid stop distance";
      return false;
     }

   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double budget = equity * InpRiskPerTradePct / 100.0;
   if(!IsFinitePositive(equity) || !IsFinitePositive(budget))
     {
      why = "invalid equity or risk budget";
      return false;
     }

   //--- account-currency loss for one lot at this stop (works across cent
   //--- accounts, contract sizes and currency conversion)
   double rawLoss = 0.0;
   double calcProfit = 0.0;
   bool calcOk = false;
   if(dir > 0)
      calcOk = OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, 1.0, entry, sl, calcProfit);
   else
      calcOk = OrderCalcProfit(ORDER_TYPE_SELL, _Symbol, 1.0, entry, entry + stopDistance, calcProfit);
   if(calcOk)
      rawLoss = -calcProfit * g_moneyScale;

   if(!IsFinitePositive(rawLoss))
      {
       double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
       if(!IsFinitePositive(tickValue))
          tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
       double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
       if(!IsFinitePositive(tickSize))
          tickSize = g_point;
       if(IsFinitePositive(tickValue) && IsFinitePositive(tickSize))
          rawLoss = stopDistance / tickSize * tickValue * g_moneyScale;
      }

   if(!IsFinitePositive(rawLoss))
     {
      why = "cannot value the stop loss for this symbol";
      return false;
     }

   lossPerLot = rawLoss + InpCommissionPerLot;
   if(!IsFinitePositive(lossPerLot))
     {
      why = "invalid loss-per-lot (commission too large or negative)";
      return false;
     }

   double rawLot = budget / lossPerLot;
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if(!IsFinitePositive(minLot) || !IsFinitePositive(step))
     {
      why = "invalid symbol volume specification";
      return false;
     }

   double lot = RoundDownVolume(rawLot);
   if(lot < minLot)
     {
       double minRisk = minLot * lossPerLot;
       double hardCap = equity * InpMaxRiskPerTradePct / 100.0;
       if(!IsFinitePositive(minRisk) || !IsFinitePositive(hardCap))
         {
          why = "cannot compute a finite minimum-lot risk or hard cap";
          return false;
         }
       if(minRisk > hardCap + 1.0e-9)
        {
         why = StringFormat("minimum lot %.8f would risk %.2f (%.2f%% of equity) > hard cap %.2f%%; trade skipped. "
                            "Risk budget %.2f, stop %.1f points.",
                            minLot, minRisk, 100.0 * minRisk / equity,
                            InpMaxRiskPerTradePct, budget,
                            stopDistance / g_point);
         return false;
        }
      if(minRisk > budget + 1.0e-9 && !InpAllowMinLotOverBudget)
        {
         why = StringFormat("minimum lot %.8f would risk %.2f (%.2f%% of equity) > requested %.2f%% "
                            "even though it is inside the %.2f%% hard cap; trade skipped. "
                            "Set InpAllowMinLotOverBudget=true to accept the higher effective risk.",
                            minLot, minRisk, 100.0 * minRisk / equity,
                            InpRiskPerTradePct, InpMaxRiskPerTradePct);
         return false;
        }
      lot = minLot;
      if(minRisk > budget + 1.0e-9)
         LogError(StringFormat("WARNING: min-lot fallback risks %.2f (%.2f%%) vs requested %.2f%%; "
                               "hard cap %.2f%% still enforced.",
                               minRisk, 100.0 * minRisk / equity,
                               InpRiskPerTradePct, InpMaxRiskPerTradePct));
     }

   if(IsFinitePositive(maxLot) && lot > maxLot)
      lot = maxLot;
   lot = NormalizeDouble(lot, 8);
   if(lot <= 0.0)
     {
      why = "computed lot is zero";
      return false;
     }

   //--- cap the volume to the margin budget before validating risk. This
   //--- matters on cent accounts and high-leverage accounts where the
   //--- risk-sized volume can exceed the margin cap even though the minimum
   //--- lot itself is affordable. Reducing volume is safer than rejecting a
   //--- size that can be scaled down.
   ENUM_ORDER_TYPE orderType = (dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
   double marginProbeLot = minLot;
   double marginProbe = 0.0;
    if(!OrderCalcMargin(orderType, _Symbol, marginProbeLot, entry, marginProbe) ||
       !IsFinitePositive(marginProbe))
      {
       why = StringFormat("OrderCalcMargin probe failed (error %d)", GetLastError());
       return false;
      }
    marginProbe *= g_moneyScale;
    double marginPerLot = marginProbe / marginProbeLot;
   if(!IsFinitePositive(marginPerLot))
     {
      why = "invalid margin-per-lot";
      return false;
     }

   double maxMargin = equity * InpMaxMarginUsagePct / 100.0;
   double allowedLot = MathMin(lot, maxMargin / marginPerLot);

   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(!IsFiniteNumber(freeMargin))
     {
      why = "invalid free margin";
      return false;
     }
   if(freeMargin > 0.0)
      allowedLot = MathMin(allowedLot, freeMargin / marginPerLot);

   double usedMargin = AccountInfoDouble(ACCOUNT_MARGIN);
   if(!IsFiniteNumber(usedMargin))
     {
      why = "invalid used margin";
      return false;
     }
   if(InpMinMarginLevelPct > 0.0)
     {
      double maxTotalMargin = equity / (InpMinMarginLevelPct / 100.0);
      double maxAdditionalMargin = maxTotalMargin - usedMargin;
      if(maxAdditionalMargin <= 0.0)
        {
         why = StringFormat("margin level %.1f%% leaves no room for another position",
                            (usedMargin > 0.0 ? equity / usedMargin * 100.0 : 0.0));
         return false;
        }
      allowedLot = MathMin(allowedLot, maxAdditionalMargin / marginPerLot);
     }

   allowedLot = RoundDownVolume(allowedLot);
   if(allowedLot < minLot)
     {
      why = StringFormat("margin %.2f at min lot exceeds %.1f%% of equity (%.2f); "
                         "risk-sized lot %.8f was reduced to %.8f",
                         marginPerLot * minLot, InpMaxMarginUsagePct, maxMargin, lot, allowedLot);
      return false;
     }
   lot = allowedLot;

   riskMoney = lot * lossPerLot;
   if(!IsFinitePositive(riskMoney))
     {
      why = "computed risk is not finite positive";
      return false;
     }
   double hardCap = equity * InpMaxRiskPerTradePct / 100.0;
   if(!IsFinitePositive(hardCap))
     {
      why = "computed hard risk cap is not finite positive";
      return false;
     }
   if(riskMoney > hardCap + 1.0e-6)
     {
      why = StringFormat("computed risk %.2f exceeds hard cap %.2f%% (%.2f)",
                         riskMoney, InpMaxRiskPerTradePct, hardCap);
      return false;
     }

   //--- final margin validation after rounding/capping
   double requiredMargin = 0.0;
    if(!OrderCalcMargin(orderType, _Symbol, lot, entry, requiredMargin))
      {
       why = StringFormat("OrderCalcMargin failed (error %d)", GetLastError());
       return false;
      }
    requiredMargin *= g_moneyScale;
    if(!IsFiniteNumber(requiredMargin) || requiredMargin <= 0.0)
     {
      why = "invalid required margin (non-positive or non-finite)";
      return false;
     }
   if(requiredMargin > maxMargin + 1.0e-9)
     {
      //--- one-step safety reduction if the broker's margin is not perfectly linear
      double stepDown = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
      int guard = 0;
      while(requiredMargin > maxMargin + 1.0e-9 && lot - stepDown >= minLot && guard < 10000)
        {
         lot = NormalizeDouble(lot - stepDown, 8);
         if(!OrderCalcMargin(orderType, _Symbol, lot, entry, requiredMargin))
           {
            why = StringFormat("OrderCalcMargin failed while reducing volume (error %d)", GetLastError());
            return false;
           }
         requiredMargin *= g_moneyScale;
         guard++;
        }
      if(requiredMargin > maxMargin + 1.0e-9)
        {
         why = StringFormat("margin %.2f > %.1f%% of equity (%.2f) even at minimum lot",
                            requiredMargin, InpMaxMarginUsagePct, maxMargin);
         return false;
        }
     }

   if(!IsFiniteNumber(requiredMargin) || requiredMargin <= 0.0)
     {
      why = "invalid required margin after volume reduction (non-positive or non-finite)";
      return false;
     }

   if(freeMargin < requiredMargin)
     {
      why = StringFormat("free margin %.2f < required %.2f", freeMargin, requiredMargin);
      return false;
     }

   double projectedLevel = 0.0;
   if(usedMargin + requiredMargin > 0.0)
      projectedLevel = equity / (usedMargin + requiredMargin) * 100.0;
   if(projectedLevel > 0.0 && projectedLevel < InpMinMarginLevelPct)
     {
      why = StringFormat("projected margin level %.1f%% < %.1f%%",
                         projectedLevel, InpMinMarginLevelPct);
      return false;
     }

   volume = lot;
   return true;
  }

//+------------------------------------------------------------------+
//| Closed-trade CSV journal                                         |
//+------------------------------------------------------------------+
string SafeCsvText(string value)
  {
   if(StringLen(value) > 0)
     {
      ushort first = StringGetCharacter(value, 0);
      if(first == '=' || first == '+' || first == '-' || first == '@')
         value = "'" + value;
     }
   StringReplace(value, "\r", " ");
   StringReplace(value, "\n", " ");
   return value;
  }

bool WriteJournalClose(const TradeMeta &meta, const datetime closeTime,
                       const double profit)
  {
   if(!InpEnableJournal)
      return true;

   int flags = FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_COMMON;
   int handle = FileOpen(g_journalFileName, flags, ',');
   if(handle == INVALID_HANDLE)
     {
      LogError(StringFormat("Journal '%s' could not be opened (error %d).",
                            g_journalFileName, GetLastError()));
      return false;
     }

   FileSeek(handle, 0, SEEK_END);
   bool ok = true;
   if(FileTell(handle) == 0)
     {
      ok = FileWrite(handle,
                     "close_time", "open_time", "symbol", "direction", "zone_type",
                     "entry", "sl", "tp", "spread_points", "volume", "risk_money",
                     "profit", "result_R", "comment");
     }

   double resultR = (meta.riskMoney > 0.0 ? profit / meta.riskMoney : 0.0);
   if(ok)
      ok = FileWrite(handle,
                     TimeToString(closeTime, TIME_DATE | TIME_SECONDS),
                     TimeToString(meta.openTime, TIME_DATE | TIME_SECONDS),
                     SafeCsvText(meta.symbol),
                     DirText(meta.dir),
                     SafeCsvText(meta.zoneType),
                     DoubleToString(meta.entry, g_digits),
                     DoubleToString(meta.sl, g_digits),
                     DoubleToString(meta.tp, g_digits),
                     DoubleToString(meta.spreadPoints, 1),
                     DoubleToString(meta.initialVolume, 8),
                     DoubleToString(meta.riskMoney, 2),
                     DoubleToString(profit, 2),
                     DoubleToString(resultR, 3),
                     SafeCsvText(meta.comment));
   if(ok)
      FileFlush(handle);
   else
      LogError(StringFormat("Journal write failed for '%s' (error %d).",
                            g_journalFileName, GetLastError()));
   FileClose(handle);
   return ok;
  }

#endif // SMC_RISK_MQH
//+------------------------------------------------------------------+
