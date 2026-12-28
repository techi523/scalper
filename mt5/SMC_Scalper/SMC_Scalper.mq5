//+------------------------------------------------------------------+
//|                                                 SMC_Scalper.mq5  |
//|  Causal Smart Money Concepts EA for MT5.                         |
//|                                                                  |
//|  Design priorities, in order:                                    |
//|    1. Do not repaint or use future bars.                          |
//|    2. Survive: hard risk caps, daily loss stop, drawdown kill.    |
//|    3. Trade only when a HTF bias, liquidity sweep, valid zone and |
//|       closed-bar confirmation all agree.                          |
//|                                                                  |
//|  Honest limitation: a $10 account can only trade this logic if   |
//|  the broker's minimum lot and contract size make a normal SMC    |
//|  stop fit inside the 5% hard risk cap. The EA skips otherwise.    |
//+------------------------------------------------------------------+
#property copyright "SMC Scalper"
#property version   "1.00"
#property description "Causal SMC EA with strict survival limits. Read the README before use."
#property strict

#include "SMC_Types.mqh"
#include "SMC_Inputs.mqh"
#include "SMC_State.mqh"
#include "SMC_Utils.mqh"
#include "SMC_News.mqh"
#include "SMC_Structure.mqh"
#include "SMC_Zones.mqh"
#include "SMC_Risk.mqh"
#include "SMC_Trade.mqh"

//+------------------------------------------------------------------+
//| Respect the broker's one-way symbol permissions.                  |
//+------------------------------------------------------------------+
bool SymbolAllowsDirection(const int dir)
  {
   long mode = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(mode == SYMBOL_TRADE_MODE_LONGONLY && dir < 0)
      return false;
   if(mode == SYMBOL_TRADE_MODE_SHORTONLY && dir > 0)
      return false;
   return true;
  }

//+------------------------------------------------------------------+
//| Reject NaN/Inf in every numeric input. Comparisons against NaN    |
//| are false, so range checks alone would let unsafe values through. |
//+------------------------------------------------------------------+
bool NumericInputsFinite()
  {
   return
      IsFiniteNumber(InpMaxSweepAtrMult) &&
      IsFiniteNumber(InpSweepReclaimPoints) &&
      IsFiniteNumber(InpMinZoneAtrMult) &&
      IsFiniteNumber(InpMaxZoneAtrMult) &&
      IsFiniteNumber(InpDisplacementAtrMult) &&
      IsFiniteNumber(InpMaxEntryDistanceAtrMult) &&
      IsFiniteNumber(InpRiskPerTradePct) &&
      IsFiniteNumber(InpMaxRiskPerTradePct) &&
      IsFiniteNumber(InpMaxDailyLossPct) &&
      IsFiniteNumber(InpMaxTotalDrawdownPct) &&
      IsFiniteNumber(InpMinMarginLevelPct) &&
      IsFiniteNumber(InpMaxMarginUsagePct) &&
      IsFiniteNumber(InpCommissionPerLot) &&
      IsFiniteNumber(InpMaxSpreadPoints) &&
      IsFiniteNumber(InpMinRR) &&
      IsFiniteNumber(InpEnforceMinStopSpreadMult) &&
      IsFiniteNumber(InpSLBufferAtrMult) &&
      IsFiniteNumber(InpSLBufferSpreadMult) &&
      IsFiniteNumber(InpTPBufferSpreadMult) &&
      IsFiniteNumber(InpTPBufferPoints) &&
      IsFiniteNumber(InpBreakEvenR) &&
      IsFiniteNumber(InpBEPlusPoints) &&
      IsFiniteNumber(InpPartialR) &&
      IsFiniteNumber(InpPartialPercent) &&
      IsFiniteNumber(InpLondonStartHour) &&
      IsFiniteNumber(InpLondonEndHour) &&
      IsFiniteNumber(InpOverlapStartHour) &&
      IsFiniteNumber(InpOverlapEndHour) &&
      IsFiniteNumber(InpRolloverStartHour) &&
      IsFiniteNumber(InpRolloverEndHour) &&
      IsFiniteNumber(InpFridayNoNewAfter);
  }

//+------------------------------------------------------------------+
//| Input validation. Unsafe values must not run silently.            |
//+------------------------------------------------------------------+
bool ValidateInputs()
  {
   bool ok = true;
   bool tester = (MQLInfoInteger(MQL_TESTER) != 0);
   if(!NumericInputsFinite())
     {
      LogError("All numeric inputs must be finite numbers; NaN/Inf is not allowed.");
      ok = false;
     }
   double maxRiskCap = (InpAggressiveTestMode ? 100.0 : 5.0);
   double maxDailyCap = (InpAggressiveTestMode ? 100.0 : 10.0);
   double maxTotalDDCap = (InpAggressiveTestMode ? 100.0 : 50.0);
   double maxMarginCap = (InpAggressiveTestMode ? 100.0 : 50.0);

   if(InpAggressiveTestMode && !tester)
     {
      LogError("InpAggressiveTestMode is tester-only and cannot run in a live/terminal session.");
      ok = false;
     }
   if(InpAggressiveTestMode && InpAllowLiveTrading)
     {
      LogError("InpAggressiveTestMode cannot be combined with InpAllowLiveTrading=true.");
      ok = false;
     }
   if(InpAccountUnit != ACCOUNT_UNIT_AUTO &&
      InpAccountUnit != ACCOUNT_UNIT_STANDARD &&
      InpAccountUnit != ACCOUNT_UNIT_CENT)
     {
      LogError("InpAccountUnit must be AUTO, STANDARD or CENT.");
      ok = false;
     }


   if(InpMagic == 0 || InpMagic > 2147483647)
     {
      LogError("InpMagic must be between 1 and 2147483647.");
      ok = false;
     }

   if(PeriodSeconds(InpExecTF) <= 0)
     {
      LogError("InpExecTF is invalid. Choose a concrete timeframe such as M15.");
      ok = false;
     }
   if(PeriodSeconds(InpBiasTF) <= PeriodSeconds(InpExecTF))
     {
      LogError("InpBiasTF must be higher than InpExecTF.");
      ok = false;
     }
   if(InpUseSecondBiasTF && PeriodSeconds(InpSecondBiasTF) <= PeriodSeconds(InpBiasTF))
     {
      LogError("InpSecondBiasTF must be higher than InpBiasTF.");
      ok = false;
     }

   if(InpFractalBars < 2 || InpFractalBars > 10 ||
      InpBiasFractalBars < 2 || InpBiasFractalBars > 10)
     {
      LogError("Fractal widths must be between 2 and 10.");
      ok = false;
     }
   if(InpStructureLookbackBars < 100 || InpBiasLookbackBars < 100 ||
      InpStructureLookbackBars > 5000 || InpBiasLookbackBars > 5000)
     {
      LogError("Structure lookbacks must be between 100 and 5000 closed bars.");
      ok = false;
     }
   if(InpAtrPeriod < 2 || InpAtrPeriod > 200)
     {
      LogError("InpAtrPeriod must be between 2 and 200.");
      ok = false;
     }
   if(!InpAllowLong && !InpAllowShort)
     {
      LogError("At least one of InpAllowLong/InpAllowShort must be true.");
      ok = false;
     }

   if(InpRiskPerTradePct <= 0.0 || InpRiskPerTradePct > InpMaxRiskPerTradePct)
     {
      LogError("InpRiskPerTradePct must be > 0 and <= InpMaxRiskPerTradePct.");
      ok = false;
     }
   if(InpMaxRiskPerTradePct <= 0.0 || InpMaxRiskPerTradePct > maxRiskCap)
     {
      LogError(StringFormat("InpMaxRiskPerTradePct must be > 0 and <= %.1f.", maxRiskCap));
      ok = false;
     }
   if(InpMaxDailyLossPct <= 0.0 || InpMaxDailyLossPct > maxDailyCap)
     {
      LogError(StringFormat("InpMaxDailyLossPct must be > 0 and <= %.1f.", maxDailyCap));
      ok = false;
     }
   if(InpMaxTotalDrawdownPct <= 0.0 || InpMaxTotalDrawdownPct > maxTotalDDCap)
     {
      LogError(StringFormat("InpMaxTotalDrawdownPct must be > 0 and <= %.1f.", maxTotalDDCap));
      ok = false;
     }
   if(InpMaxTradesPerDay < 1 || InpMaxTradesPerDay > 3)
     {
      LogError("InpMaxTradesPerDay must be between 1 and 3.");
      ok = false;
     }
   if(InpMinMarginLevelPct < 100.0)
     {
      LogError("InpMinMarginLevelPct must be >= 100.");
      ok = false;
     }
   if(InpMaxMarginUsagePct <= 0.0 || InpMaxMarginUsagePct > maxMarginCap)
     {
      LogError(StringFormat("InpMaxMarginUsagePct must be > 0 and <= %.1f.", maxMarginCap));
      ok = false;
     }
   if(InpCommissionPerLot < 0.0)
     {
      LogError("InpCommissionPerLot cannot be negative.");
      ok = false;
     }

   if(InpSweepLookbackBars < 3 || InpSweepLookbackBars > 500)
     {
      LogError("InpSweepLookbackBars must be between 3 and 500.");
      ok = false;
     }
   if(InpMaxSweepAtrMult <= 0.0 || InpMaxSweepAtrMult > 10.0 ||
      InpSweepReclaimPoints < 0.0)
     {
      LogError("Sweep ATR cap must be in (0,10] and reclaim buffer >= 0.");
      ok = false;
     }
   if(InpMaxZoneAgeBars < 5 || InpMaxZoneAgeBars > 5000)
     {
      LogError("InpMaxZoneAgeBars must be between 5 and 5000.");
      ok = false;
     }
   if(InpMinZoneAtrMult <= 0.0 || InpMaxZoneAtrMult < InpMinZoneAtrMult ||
      InpMaxZoneAtrMult > 20.0)
     {
      LogError("Zone size bounds are invalid (max <= 20 ATR).");
      ok = false;
     }
   if(InpMaxDisplacementBars < 1 || InpMaxDisplacementBars > 10 ||
      InpDisplacementAtrMult <= 0.0)
     {
      LogError("Displacement settings are invalid.");
      ok = false;
     }
   if(InpMaxEntryDistanceAtrMult < 0.0 || InpMaxEntryDistanceAtrMult > 10.0)
     {
      LogError("InpMaxEntryDistanceAtrMult must be between 0 and 10.");
      ok = false;
     }
   if(InpConfirmationLookbackBars < 1 || InpConfirmationLookbackBars > 200)
     {
      LogError("InpConfirmationLookbackBars must be between 1 and 200.");
      ok = false;
     }

   if(InpMinRR < 2.0 || InpMinRR > 20.0)
     {
      LogError("InpMinRR must be between 2.0 and 20.0. The EA enforces the requested minimum reward:risk.");
      ok = false;
     }
   if(InpEnforceMinStopSpreadMult < 8.0 || InpEnforceMinStopSpreadMult > 1000.0)
     {
      LogError("InpEnforceMinStopSpreadMult must be between 8 and 1000.");
      ok = false;
     }
   if(InpSLBufferAtrMult < 0.0 || InpSLBufferSpreadMult < 0.0 ||
      InpTPBufferSpreadMult < 0.0 || InpTPBufferPoints < 0.0)
     {
      LogError("Stop/target buffers cannot be negative.");
      ok = false;
     }
   if(InpUseBreakEven && InpBreakEvenR <= 0.0)
     {
      LogError("InpBreakEvenR must be > 0 when break-even is enabled.");
      ok = false;
     }
   if(InpUsePartial)
     {
      if(InpPartialR <= InpBreakEvenR)
        {
         LogError("InpPartialR must be greater than InpBreakEvenR.");
         ok = false;
        }
      if(InpPartialPercent <= 0.0 || InpPartialPercent >= 100.0)
        {
         LogError("InpPartialPercent must be between 1 and 99.");
         ok = false;
        }
      if(InpMinSecondsBeforePartial < 0 || InpMinSecondsBeforePartial > 3600)
        {
         LogError("InpMinSecondsBeforePartial must be between 0 and 3600.");
         ok = false;
        }
     }

   double maxSpreadCap = (InpAggressiveTestMode && tester) ? 100000.0 : 1000.0;
   if(!IsFiniteNumber(InpMaxSpreadPoints) || InpMaxSpreadPoints <= 0.0 ||
      InpMaxSpreadPoints > maxSpreadCap ||
      InpSlippagePoints < 0 || InpSlippagePoints > 500)
     {
      LogError(StringFormat("Spread cap must be in (0,%.0f] points and slippage in [0,500] points.", maxSpreadCap));
      ok = false;
     }
   if(InpMaxOrderRetries < 1 || InpMaxOrderRetries > 10 || InpRetryDelayMs < 0 ||
      InpRetryDelayMs > 10000 || InpStaleTickSeconds < 0 || InpStaleTickSeconds > 3600)
     {
      LogError("Order retry/stale-tick settings are invalid (delay <= 10000 ms, stale <= 3600 s).");
      ok = false;
     }

   if(InpUseLondonSession)
     {
      if(InpLondonStartHour < 0.0 || InpLondonStartHour > 24.0 ||
         InpLondonEndHour < 0.0 || InpLondonEndHour > 24.0 ||
         MathAbs(InpLondonStartHour - InpLondonEndHour) < 1.0e-9)
        {
         LogError("London session bounds are invalid.");
         ok = false;
        }
     }
   if(InpUseOverlapSession)
     {
      if(InpOverlapStartHour < 0.0 || InpOverlapStartHour > 24.0 ||
         InpOverlapEndHour < 0.0 || InpOverlapEndHour > 24.0 ||
         MathAbs(InpOverlapStartHour - InpOverlapEndHour) < 1.0e-9)
        {
         LogError("Overlap session bounds are invalid.");
         ok = false;
        }
     }
   if(InpSkipRollover)
     {
      if(InpRolloverStartHour < 0.0 || InpRolloverStartHour > 24.0 ||
         InpRolloverEndHour < 0.0 || InpRolloverEndHour > 24.0 ||
         MathAbs(InpRolloverStartHour - InpRolloverEndHour) < 1.0e-9)
        {
         LogError("Rollover window bounds are invalid.");
         ok = false;
        }
     }
   if(InpFridayNoNewAfter < 0.0 || InpFridayNoNewAfter > 24.0)
     {
      LogError("InpFridayNoNewAfter must be between 0 and 24.");
      ok = false;
     }

   if(InpNewsWindowMinutes < 0 || InpNewsWindowMinutes > 1440 ||
      InpNewsCacheSeconds < 0 || InpNewsCacheSeconds > 86400)
     {
      LogError("News window must be [0,1440] minutes and cache [0,86400] seconds.");
      ok = false;
     }
   if(InpEnableJournal && InpJournalFile == "")
     {
      LogError("InpJournalFile cannot be empty when the journal is enabled.");
      ok = false;
     }

   if(InpMaxDailyLossPct > 5.0)
      LogError("WARNING: daily loss limit is above the recommended 5%.");
   if(InpMaxTotalDrawdownPct > 20.0)
      LogError("WARNING: drawdown kill switch is above the recommended 20%.");
   if(InpAggressiveTestMode)
      LogError("WARNING: AGGRESSIVE TEST MODE enabled. Risk/margin caps are relaxed and the spread-cap validation ceiling is raised; compounding can wipe the account. Tester only; never live.");
   if(!InpUseLondonSession && !InpUseOverlapSession)
      LogError("WARNING: all session filters are disabled. The EA will trade around the clock.");

   return ok;
  }

//+------------------------------------------------------------------+
//| Honest account feasibility diagnostic.                            |
//+------------------------------------------------------------------+
void LogFeasibility()
  {
   if(!g_moneyScaleVerified)
      LogError("Feasibility uses an unverified money scale; entries are blocked. " + g_moneyScaleReason);

   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(!IsFinitePositive(equity) || !IsFinitePositive(minLot) || !IsFinitePositive(g_point))
      return;

   double maxRiskMoney = equity * InpMaxRiskPerTradePct / 100.0;
   double probePoints  = 100.0;
   double probeDistance = probePoints * g_point;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(!IsFinitePositive(ask) && IsFinitePositive(bid))
      ask = bid;
   if(!IsFinitePositive(ask) || probeDistance <= 0.0)
      return;

   double margin001 = 0.0, margin01 = 0.0, margin1 = 0.0;
   bool m001ok = OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, 0.01, ask, margin001);
   bool m01ok  = OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, 0.10, ask, margin01);
   bool m1ok   = OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, 1.00, ask, margin1);
   if(m001ok) margin001 *= g_moneyScale;
   if(m01ok)  margin01  *= g_moneyScale;
   if(m1ok)   margin1   *= g_moneyScale;
   LogTradeEvent(StringFormat("Margin probe (scale %.0f): 0.01=%s%.2f 0.10=%s%.2f 1.00=%s%.2f | "
                               "margin_initial=%.4f margin_maint=%.4f | tick_value=%.4f tick_value_loss=%.4f",
                               g_moneyScale,
                               (m001ok ? "" : "FAIL "), margin001,
                               (m01ok ? "" : "FAIL "), margin01,
                               (m1ok ? "" : "FAIL "), margin1,
                               SymbolInfoDouble(_Symbol, SYMBOL_MARGIN_INITIAL) * g_moneyScale,
                               SymbolInfoDouble(_Symbol, SYMBOL_MARGIN_MAINTENANCE) * g_moneyScale,
                               SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE) * g_moneyScale,
                               SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS) * g_moneyScale));


   double calcProfit = 0.0;
   double rawLoss = 0.0;
   if(OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, minLot, ask, ask - probeDistance, calcProfit))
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
          rawLoss = minLot * probeDistance / tickSize * tickValue * g_moneyScale;
      }

   double lossProbe = rawLoss + minLot * InpCommissionPerLot;
   if(!IsFinitePositive(lossProbe))
     {
      LogError("Feasibility diagnostic could not value the minimum lot on this symbol.");
      return;
     }

   double maxStopPoints = probePoints * maxRiskMoney / lossProbe;
   double spreadPoints = CurrentSpreadPoints();
   LogTradeEvent(StringFormat("Feasibility: equity %.2f, min lot %.8f, hard risk cap %.2f (%.1f%%), "
                              "widest min-lot stop ~%.1f points, current spread %.1f points.",
                              equity, minLot, maxRiskMoney, InpMaxRiskPerTradePct,
                              maxStopPoints, spreadPoints));

   if(spreadPoints > 0.0 &&
      maxStopPoints < InpEnforceMinStopSpreadMult * spreadPoints)
     {
      LogError(StringFormat("FEASIBILITY BLOCK: a minimum-lot stop of 8x spread (%.1f points) "
                            "would exceed the %.1f%% hard risk cap. Expect zero trades on this "
                            "account/symbol. Use a cent/mini contract, a smaller lot step, or more equity.",
                            InpEnforceMinStopSpreadMult * spreadPoints, InpMaxRiskPerTradePct));
     }
   if(equity < 100.0)
     {
      LogError(StringFormat("SMALL-ACCOUNT WARNING: equity %.2f. On standard contracts the minimum "
                            "lot will usually be rejected by the %.1f%% hard cap. This EA skips "
                            "instead of over-risking. A true cent account or larger balance is required.",
                            equity, InpMaxRiskPerTradePct));
     }
  }

//+------------------------------------------------------------------+
//| Nearest confirmed liquidity pool that still yields minimum RR.    |
//+------------------------------------------------------------------+
bool BuildTakeProfit(const int dir, const double entry, const double sl,
                     const SwingPoint &swings[], const int swingCount,
                     const double spreadPrice, double &tp, string &why)
  {
   why = "";
   tp = 0.0;

   double stopDistance = MathAbs(entry - sl);
   if(dir == 0 || !IsFinitePositive(stopDistance))
     {
      why = "invalid stop distance for TP";
      return false;
     }

   double minDistance = MathMax(InpMinRR * stopDistance, StopsLevelPrice());
   double buffer = MathMax(InpTPBufferPoints * g_point,
                          InpTPBufferSpreadMult * spreadPrice);

   double best = 0.0;
   if(dir > 0)
     {
      for(int i = 0; i < swingCount; i++)
        {
         if(swings[i].type != 1 || swings[i].shift < 1)
            continue;
         double candidate = swings[i].price - buffer;
         if(candidate - entry < minDistance)
            continue;
         if(best <= 0.0 || candidate < best)
            best = candidate;
        }
      if(best > 0.0)
        {
         tp = AlignToTick(best);
         return true;
        }
      if(InpRequireLiquidityTP)
        {
         why = "no swing-high pool yields the required minimum RR";
         return false;
        }
      tp = AlignToTick(entry + minDistance);
      return true;
     }

   for(int i = 0; i < swingCount; i++)
     {
      if(swings[i].type != -1 || swings[i].shift < 1)
         continue;
      double candidate = swings[i].price + buffer;
      if(entry - candidate < minDistance)
         continue;
      if(best <= 0.0 || candidate > best)
         best = candidate;
     }
   if(best > 0.0)
     {
      tp = AlignToTick(best);
      return true;
     }
   if(InpRequireLiquidityTP)
     {
      why = "no swing-low pool yields the required minimum RR";
      return false;
     }
   tp = AlignToTick(entry - minDistance);
   return true;
  }

//+------------------------------------------------------------------+
//| One evaluation per closed execution bar. No forming-bar reads.    |
//+------------------------------------------------------------------+
void EvaluateNewBar()
  {
   string why = "";

   if(!IsTradeAllowed(why))
     {
      LogDecision("SKIP: " + why);
      return;
     }
   if(HasAnyPositionOnSymbol())
     {
      LogDecision("SKIP: a position already exists on this symbol (EA or manual).");
      return;
     }
   if(HasPendingOrderOnSymbol())
     {
      LogDecision("SKIP: a pending order already exists on this symbol.");
      return;
     }
   if(g_tradesToday >= InpMaxTradesPerDay)
     {
      LogDecision(StringFormat("SKIP: daily entry cap reached (%d/%d).",
                               g_tradesToday, InpMaxTradesPerDay));
      return;
     }

   datetime now = TimeCurrent();
   if(!IsSessionAllowed(now, why))
     {
      LogDecision("SKIP: " + why);
      return;
     }
   if(IsNewsBlackout(now, why))
     {
      LogDecision("SKIP: " + why);
      return;
     }

   MqlTick tick;
   if(!GetTick(tick))
     {
      LogDecision("SKIP: no valid tick.");
      return;
     }
   if(InpStaleTickSeconds > 0 && tick.time > 0 && now > tick.time &&
      (long)(now - tick.time) > (long)InpStaleTickSeconds)
     {
      LogDecision(StringFormat("SKIP: stale tick (%d seconds old).",
                               (int)(now - tick.time)));
      return;
     }

   double spreadPrice = MathMax(0.0, tick.ask - tick.bid);
   double spreadPoints = (g_point > 0.0 ? spreadPrice / g_point : 0.0);
   if(spreadPoints > InpMaxSpreadPoints)
     {
      LogDecision(StringFormat("SKIP: spread %.1f > %.1f points.",
                               spreadPoints, InpMaxSpreadPoints));
      return;
     }

   int count = InpStructureLookbackBars + 2 * InpFractalBars
               + (int)MathMax(InpMaxZoneAgeBars, InpSweepLookbackBars) + 30;
   if(count > 5000)
      count = 5000;

   MqlRates rates[];
   if(!LoadRates(InpExecTF, count, rates))
     {
      LogDecision("SKIP: not enough execution-timeframe bars.");
      return;
     }
   double atr[];
   if(!LoadAtr(count, atr))
     {
      LogDecision("SKIP: ATR is not ready.");
      return;
     }
   double atrNow = AtrAt(atr, 1);
   if(!IsFinitePositive(atrNow))
     {
      LogDecision("SKIP: ATR value is invalid.");
      return;
     }

   //--- HTF directional bias, closed bars only
   StructureState biasState;
   SwingPoint biasSwings[];
   double biasHighAt[], biasLowAt[];
   if(!LoadStructure(InpBiasTF, InpBiasLookbackBars, InpBiasFractalBars,
                     biasState, biasSwings, biasHighAt, biasLowAt))
     {
      LogDecision("SKIP: not enough primary-bias bars.");
      return;
     }

   int dir = 0;
   if(biasState.trend > 0)
      dir = 1;
   else if(biasState.trend < 0)
      dir = -1;

   if(dir == 0)
     {
      LogDecision(StringFormat("SKIP: %s bias is neutral.", EnumToString(InpBiasTF)));
      return;
     }
   if((dir > 0 && !InpAllowLong) || (dir < 0 && !InpAllowShort))
     {
      LogDecision(StringFormat("SKIP: %s direction is disabled.", DirText(dir)));
      return;
     }
   if(!SymbolAllowsDirection(dir))
     {
      LogDecision(StringFormat("SKIP: broker symbol mode does not allow %s orders.",
                               DirText(dir)));
      return;
     }

   if(InpUseSecondBiasTF)
     {
      StructureState secondBias;
      SwingPoint secondSwings[];
      double secondHighAt[], secondLowAt[];
      if(!LoadStructure(InpSecondBiasTF, InpBiasLookbackBars, InpBiasFractalBars,
                        secondBias, secondSwings, secondHighAt, secondLowAt))
        {
         LogDecision("SKIP: not enough second-bias bars.");
         return;
        }
      if(secondBias.trend != 0 && secondBias.trend != dir)
        {
         LogDecision(StringFormat("SKIP: %s bias conflicts with %s bias.",
                                  EnumToString(InpSecondBiasTF), EnumToString(InpBiasTF)));
         return;
        }
     }

   //--- execution structure from closed bars
   StructureState execState;
   SwingPoint swings[];
   double activeHighAt[], activeLowAt[];
   BuildSwings(rates, count, InpFractalBars, swings);
   AnalyzeStructure(rates, count, swings, ArraySize(swings), execState,
                    activeHighAt, activeLowAt);

   //--- liquidity sweep
   SweepInfo sweep;
   sweep.found = false;
   sweep.dir   = dir;
   if(InpRequireSweep)
     {
      double reclaim = InpSweepReclaimPoints * g_point;
      if(!FindSweep(dir, rates, count, swings, ArraySize(swings), InpFractalBars,
                    atr, InpSweepLookbackBars, InpMaxSweepAtrMult, reclaim, sweep))
        {
         LogDecision("SKIP: no qualifying liquidity sweep in the bias direction.");
         return;
        }
     }

   //--- entry zone
   ZoneInfo zones[];
   BuildZones(rates, count, atr, activeHighAt, activeLowAt, zones);
   bool requireRetest = (InpConfirmationMode == CONFIRM_RETEST);
   bool retestNow = false;
   ZoneInfo zone;
   if(!SelectEntryZone(dir, zones, ArraySize(zones), rates, count, 1, atrNow,
                       InpMaxEntryDistanceAtrMult, requireRetest, retestNow, zone))
     {
      LogDecision("SKIP: no valid entry zone within the configured distance.");
      return;
     }

   //--- confirmation: causal CHoCH and/or first retest
   bool choch = ChochConfirmed(execState, dir, 1, InpConfirmationLookbackBars,
                               sweep.shift, InpRequireSweep);
   bool confirmed = false;
   if(InpConfirmationMode == CONFIRM_CHOCH)
      confirmed = choch;
   else if(InpConfirmationMode == CONFIRM_RETEST)
      confirmed = retestNow;
   else
      confirmed = (retestNow || choch);

   if(!confirmed)
     {
      LogDecision(StringFormat("SKIP: no confirmation (choch=%s retest=%s mode=%s).",
                               (choch ? "yes" : "no"),
                               (retestNow ? "yes" : "no"),
                               EnumToString(InpConfirmationMode)));
      return;
     }

   double entry = (dir > 0 ? tick.ask : tick.bid);
   double distance = (dir > 0
                      ? MathMax(0.0, entry - zone.top)
                      : MathMax(0.0, zone.bottom - entry));
   if(distance > InpMaxEntryDistanceAtrMult * atrNow)
     {
      LogDecision(StringFormat("SKIP: entry is %.1f points from the zone (> %.2f ATR).",
                               distance / g_point, InpMaxEntryDistanceAtrMult));
      return;
     }

   //--- structural stop: sweep extreme when present, otherwise zone far edge
   double structLevel = (sweep.found ? sweep.extreme : (dir > 0 ? zone.bottom : zone.top));
   if(dir > 0)
      structLevel = MathMin(structLevel, zone.bottom);
   else
      structLevel = MathMax(structLevel, zone.top);

   double buffer = InpSLBufferAtrMult * atrNow
                   + InpSLBufferSpreadMult * spreadPrice;
   double sl = (dir > 0 ? structLevel - buffer : structLevel + buffer);
   double minStop = MathMax(InpEnforceMinStopSpreadMult * spreadPrice,
                            StopsLevelPrice());
   if(dir > 0 && entry - sl < minStop)
      sl = entry - minStop;
   if(dir < 0 && sl - entry < minStop)
      sl = entry + minStop;
   sl = AlignToTick(sl);

   if(sl <= 0.0 ||
      (dir > 0 && sl >= entry) ||
      (dir < 0 && sl <= entry))
     {
      LogDecision("SKIP: invalid stop-loss after structural adjustment.");
      return;
     }

   double tp = 0.0;
   if(!BuildTakeProfit(dir, entry, sl, swings, ArraySize(swings), spreadPrice, tp, why))
     {
      LogDecision("SKIP: " + why);
      return;
     }

   double rr = SafeDiv(MathAbs(tp - entry), MathAbs(entry - sl), 0.0);
   if(rr < InpMinRR - 1.0e-9)
     {
      LogDecision(StringFormat("SKIP: final RR %.2f < required %.2f.", rr, InpMinRR));
      return;
     }

   double volume = 0.0, riskMoney = 0.0, lossPerLot = 0.0;
   if(!CalcPositionSize(dir, entry, sl, volume, riskMoney, lossPerLot, why))
     {
      LogDecision("REJECTED (risk): " + why);
      return;
     }

   LogTradeEvent(StringFormat("SETUP %s: zone=%s [%.*f..%.*f] knownShift=%d sweep=%s "
                              "retest=%s choch=%s entry=%.*f SL=%.*f TP=%.*f RR=%.2f "
                              "risk=%.2f vol=%.8f spread=%.1f",
                              DirText(dir), ZoneSourceText(zone.source),
                              g_digits, zone.bottom, g_digits, zone.top,
                              zone.knownShift, (sweep.found ? "yes" : "no"),
                              (retestNow ? "yes" : "no"), (choch ? "yes" : "no"),
                              g_digits, entry, g_digits, sl, g_digits, tp,
                              rr, riskMoney, volume, spreadPoints));

   string comment = InpTradeComment + " " + ZoneSourceText(zone.source);
   if(StringLen(comment) > 31)
      comment = StringSubstr(comment, 0, 31);

   if(!SendMarketOrder(dir, volume, sl, tp, comment, why))
     {
      LogTradeEvent("ORDER NOT SENT: " + why);
      return;
     }

   //--- the send was accepted; count it even if metadata capture later fails,
   //--- otherwise a capture error could defeat the daily trade limit
   IncrementTradesToday();
   if(!CaptureOpenedPosition(dir, zone, spreadPoints, comment))
      LogError("Order filled but metadata capture failed. Check the position manually.");
  }

//+------------------------------------------------------------------+
//| Startup diagnostics.                                             |
//+------------------------------------------------------------------+
void LogStartup()
  {
   long tradeMode = AccountInfoInteger(ACCOUNT_TRADE_MODE);
   string modeText = "UNKNOWN";
   if(tradeMode == ACCOUNT_TRADE_MODE_DEMO)
      modeText = "DEMO";
   else if(tradeMode == ACCOUNT_TRADE_MODE_CONTEST)
      modeText = "CONTEST";
   else if(tradeMode == ACCOUNT_TRADE_MODE_REAL)
      modeText = "REAL";

   LogTradeEvent("=== SMC Scalper 1.00 started ===");
   LogTradeEvent(StringFormat("Symbol %s | exec %s | bias %s%s | server %s | GMT offset %+d sec",
                              _Symbol, EnumToString(InpExecTF), EnumToString(InpBiasTF),
                              (InpUseSecondBiasTF ? (" + " + EnumToString(InpSecondBiasTF)) : ""),
                              TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS),
                              (int)TimeGMTOffset()));
    LogTradeEvent(StringFormat("Account: %s %s | mode %s | balance %.2f | equity %.2f | "
                               "leverage 1:%d | margin mode %s",
                               AccountInfoString(ACCOUNT_COMPANY),
                               AccountInfoString(ACCOUNT_CURRENCY), modeText,
                               AccountInfoDouble(ACCOUNT_BALANCE),
                               AccountInfoDouble(ACCOUNT_EQUITY),
                               (int)AccountInfoInteger(ACCOUNT_LEVERAGE),
                               EnumToString((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE))));
    LogTradeEvent(StringFormat("Money normalization: scale %.0f | verified %s | account currency %s | %s",
                               g_moneyScale, (g_moneyScaleVerified ? "yes" : "NO"),
                               AccountInfoString(ACCOUNT_CURRENCY), g_moneyScaleReason));
    if(!g_moneyScaleVerified)
       LogError("Money-unit scale is NOT verified. Entries are blocked until a valid margin/profit probe succeeds. " +
                g_moneyScaleReason);
    LogTradeEvent(StringFormat("Symbol specs: digits %d | point %.10f | min lot %.8f | "
                              "max lot %.8f | step %.8f | contract %.2f | stops %d points | "
                              "spread %.1f points",
                              g_digits, g_point,
                              SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN),
                              SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX),
                              SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP),
                              SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE),
                              (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL),
                              CurrentSpreadPoints()));
   LogTradeEvent(StringFormat("Risk: %.2f%% per trade | hard cap %.2f%% | daily stop %.2f%% | "
                              "drawdown kill %.2f%% | max %d trades/day | RR >= %.2f | "
                              "min stop %.1fx spread",
                              InpRiskPerTradePct, InpMaxRiskPerTradePct,
                              InpMaxDailyLossPct, InpMaxTotalDrawdownPct,
                              InpMaxTradesPerDay, InpMinRR, InpEnforceMinStopSpreadMult));
   LogTradeEvent(StringFormat("Sessions (server time): London %s %.2f-%.2f | overlap %s %.2f-%.2f | "
                              "rollover %s %.2f-%.2f | Friday cutoff %.2f",
                              (InpUseLondonSession ? "on" : "off"),
                              InpLondonStartHour, InpLondonEndHour,
                              (InpUseOverlapSession ? "on" : "off"),
                              InpOverlapStartHour, InpOverlapEndHour,
                              (InpSkipRollover ? "skip" : "allow"),
                              InpRolloverStartHour, InpRolloverEndHour,
                              InpFridayNoNewAfter));
   LogTradeEvent(StringFormat("Trade permission: terminal=%s EA=%s | machine=%s",
                              (TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ? "yes" : "no"),
                              (MQLInfoInteger(MQL_TRADE_ALLOWED) ? "yes" : "no"),
                              (MQLInfoInteger(MQL_TESTER) ? "tester" : "live chart")));

   if(tradeMode == ACCOUNT_TRADE_MODE_REAL && !InpAllowLiveTrading)
      LogError("REAL account detected and InpAllowLiveTrading=false. Entries are blocked by design. "
               "Finish demo/cent validation, then explicitly set it to true to trade.");

   LogFeasibility();
  }

//+------------------------------------------------------------------+
//| Expert initialization.                                           |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_point  = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   g_digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   if(!IsFinitePositive(g_point) || g_digits < 0)
     {
      Print("[SMC][ERROR] Invalid symbol point/digits.");
      return INIT_FAILED;
     }

   if(!ValidateInputs())
      return INIT_PARAMETERS_INCORRECT;

   if(!SymbolSelect(_Symbol, true))
     {
      LogError("SymbolSelect failed.");
      return INIT_FAILED;
     }

   long symbolTradeMode = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(symbolTradeMode == SYMBOL_TRADE_MODE_DISABLED ||
      symbolTradeMode == SYMBOL_TRADE_MODE_CLOSEONLY)
     {
      LogError("Symbol trading mode is disabled or close-only.");
      return INIT_FAILED;
     }
   bool canLong = (symbolTradeMode != SYMBOL_TRADE_MODE_SHORTONLY && InpAllowLong);
   bool canShort = (symbolTradeMode != SYMBOL_TRADE_MODE_LONGONLY && InpAllowShort);
   if(!canLong && !canShort)
     {
      LogError("Configured directions conflict with the symbol's long-only/short-only mode.");
      return INIT_FAILED;
     }

   long accountLogin = (long)AccountInfoInteger(ACCOUNT_LOGIN);
   string loginToken = IntegerToString(accountLogin);
   string magicToken = IntegerToString((long)InpMagic);
   string symbolToken = SafeGVToken(_Symbol);
   //--- MT5 global variable names are capped at 63 chars. Reserve 9 for the
   //--- longest suffix (DAYBLOCK) and separators, then truncate the symbol.
   int symbolRoom = 63 - (4 + StringLen(loginToken) + 1 + StringLen(magicToken) + 1 + 1 + 9);
   if(symbolRoom < 1)
     {
      LogError("Account login/magic leave no room for a valid GlobalVariable name.");
      return INIT_FAILED;
     }
   if(StringLen(symbolToken) > symbolRoom)
      symbolToken = StringSubstr(symbolToken, 0, symbolRoom);
   g_gvPrefix = "SMC_" + loginToken + "_" + magicToken + "_" + symbolToken + "_";
   g_journalFileName = (IsTester() ? "TEST_" : "") + InpJournalFile;
   if(!IsTester())
     {
      //--- keep journals account-scoped so two terminals cannot interleave rows
      int dot = StringFind(g_journalFileName, ".", 0);
      string accountSuffix = "_" + IntegerToString(accountLogin);
      if(dot >= 0)
         g_journalFileName = StringSubstr(g_journalFileName, 0, dot) + accountSuffix +
                             StringSubstr(g_journalFileName, dot);
      else
         g_journalFileName += accountSuffix;
     }

   g_atrHandle = iATR(_Symbol, InpExecTF, InpAtrPeriod);
   if(g_atrHandle == INVALID_HANDLE)
     {
      LogError(StringFormat("iATR failed for %s (error %d).", _Symbol, GetLastError()));
      return INIT_FAILED;
     }

   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints((ulong)MathMax(0, InpSlippagePoints));
   g_trade.SetTypeFillingBySymbol(_Symbol);
   g_trade.SetAsyncMode(false);

   LoadRiskState();
   if(IsTester())
      ResetRiskStateForTest();
   else if(InpResetKillSwitch)
     {
      //--- one-shot consent: a stale `true` must never disarm protection on
      //--- every restart. Setting the input back to false re-arms the ack.
      if(GVGet("RESETACK", 0.0) < 0.5)
        {
         ResetKillSwitch();
         GVSet("RESETACK", 1.0);
        }
      else
         LogError("InpResetKillSwitch=true but this reset was already consumed. "
                  "Set it back to false and then true again for a new reset.");
     }
   else
      GVSet("RESETACK", 0.0);

   UpdateEquityState();
   InitMoneyScale();
   RestoreMetaFromPositions();
   NewsInit();

   g_lastBarTime = (datetime)SeriesInfoInteger(_Symbol, InpExecTF, SERIES_LASTBAR_DATE);
   LogStartup();
   g_initialized = true;
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
//| Expert deinitialization.                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   g_initialized = false;
   if(g_atrHandle != INVALID_HANDLE)
     {
      IndicatorRelease(g_atrHandle);
      g_atrHandle = INVALID_HANDLE;
     }
   if(g_gvPrefix != "")
      SaveRiskState(true);
   LogTradeEvent(StringFormat("Stopped (reason %d). Risk state saved.", reason));
  }

//+------------------------------------------------------------------+
//| Main tick loop. Management runs every tick; entries only on a new |
//| closed execution bar.                                            |
//+------------------------------------------------------------------+
void OnTick()
  {
   if(!g_initialized)
      return;

   UpdateEquityState();
   ManageOpenPositions();
   ReconcileClosedMeta();

   if(g_killActive)
     {
      //--- a failed liquidation must not leave a half-closed account behind
      RetryKillLiquidation();
      return;
     }

   datetime barTime = (datetime)SeriesInfoInteger(_Symbol, InpExecTF, SERIES_LASTBAR_DATE);
   if(barTime == 0 || barTime == g_lastBarTime)
      return;

   g_lastBarTime = barTime;
   EvaluateNewBar();
  }

//+------------------------------------------------------------------+
//| Close-deal journal hook.                                         |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(!g_initialized)
      return;
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD || trans.deal == 0)
      return;
   HandleTradeDeal(trans.deal);
  }

//+------------------------------------------------------------------+


