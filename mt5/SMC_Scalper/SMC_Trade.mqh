//+------------------------------------------------------------------+
//|                                                  SMC_Trade.mqh  |
//|  Order execution, open-position metadata, break-even, partials   |
//|  and journal reconciliation.                                     |
//+------------------------------------------------------------------+
#ifndef SMC_TRADE_MQH
#define SMC_TRADE_MQH

#include "SMC_Inputs.mqh"
#include "SMC_State.mqh"
#include "SMC_Utils.mqh"
#include "SMC_Risk.mqh"

//+------------------------------------------------------------------+
//| Metadata lookup / lifecycle                                      |
//+------------------------------------------------------------------+
int FindMeta(const ulong positionId)
  {
   for(int i = 0; i < ArraySize(g_meta); i++)
      if(g_meta[i].positionId == positionId)
         return i;
   return -1;
  }

void RemoveMetaAt(const int index)
  {
   if(index >= 0 && index < ArraySize(g_meta))
      ArrayRemove(g_meta, index, 1);
  }

void AddMeta(const TradeMeta &meta)
  {
   int existing = FindMeta(meta.positionId);
   if(existing >= 0)
     {
      g_meta[existing] = meta;
      return;
     }
   int n = ArraySize(g_meta);
   ArrayResize(g_meta, n + 1);
   g_meta[n] = meta;
  }

//+------------------------------------------------------------------+
//| Account-currency loss for one lot at a given stop.               |
//+------------------------------------------------------------------+
double LossPerLotForStop(const int dir, const double entry, const double sl)
  {
   double stopDistance = MathAbs(entry - sl);
   if(dir == 0 || !IsFinitePositive(stopDistance))
      return 0.0;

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
      return 0.0;
   return rawLoss + InpCommissionPerLot;
  }

//+------------------------------------------------------------------+
//| Send a market order with limited retries. The caller has already  |
//| sized the position from the planned SL. Retries re-check that the |
//| frozen SL/TP still satisfy spread, broker and RR constraints.     |
//+------------------------------------------------------------------+
bool SendMarketOrder(const int dir, const double volume,
                     const double sl, const double tp,
                     const string comment, string &why)
  {
   why = "";
   if(!g_moneyScaleVerified || !IsFinitePositive(g_moneyScale))
     {
      why = "money-unit scale is not verified";
      return false;
     }
   if(dir == 0 || !IsFinitePositive(volume) ||
      !IsFinitePositive(sl) || !IsFinitePositive(tp))
     {
      why = "invalid order parameters";
      return false;
     }

   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints((ulong)MathMax(0, InpSlippagePoints));
   g_trade.SetTypeFillingBySymbol(_Symbol);
   g_trade.SetAsyncMode(false);

   int baselinePositions = CountOurPositionsOnSymbol();

   for(int attempt = 1; attempt <= InpMaxOrderRetries; attempt++)
     {
      MqlTick tick;
      if(!GetTick(tick))
        {
         why = "no valid tick before order";
         return false;
        }

      double spreadPrice = MathMax(0.0, tick.ask - tick.bid);
      double spreadPoints = (g_point > 0.0 ? spreadPrice / g_point : 0.0);
      if(spreadPoints > InpMaxSpreadPoints)
        {
         why = StringFormat("spread %.1f > max %.1f points at send", spreadPoints, InpMaxSpreadPoints);
         return false;
        }

      double currentEntry = (dir > 0 ? tick.ask : tick.bid);
      double minStop = MathMax(InpEnforceMinStopSpreadMult * spreadPrice, StopsLevelPrice());
      double stopDistance = MathAbs(currentEntry - sl);
      if(!IsFinitePositive(currentEntry) || !IsFinitePositive(stopDistance) ||
         !IsFinitePositive(minStop))
        {
         why = "non-finite entry/stop distance before send";
         return false;
        }
      if(stopDistance < minStop)
        {
         why = StringFormat("stop %.1f points < minimum %.1f before send",
                            stopDistance / g_point, minStop / g_point);
         return false;
        }
      if(dir > 0 && (tp <= currentEntry || (tp - currentEntry) < InpMinRR * stopDistance))
        {
         why = "TP no longer satisfies minimum RR at send (long)";
         return false;
        }
      if(dir < 0 && (tp >= currentEntry || (currentEntry - tp) < InpMinRR * stopDistance))
        {
         why = "TP no longer satisfies minimum RR at send (short)";
         return false;
        }

      bool ok = false;
      if(dir > 0)
         ok = g_trade.Buy(volume, _Symbol, 0.0, sl, tp, comment);
      else
         ok = g_trade.Sell(volume, _Symbol, 0.0, sl, tp, comment);

      uint retcode = g_trade.ResultRetcode();
      string description = g_trade.ResultRetcodeDescription();

      if(ok && (retcode == TRADE_RETCODE_DONE ||
                retcode == TRADE_RETCODE_DONE_PARTIAL))
        {
         LogTradeEvent(StringFormat("Order filled: %s %.8f lots, entry~%.*f, SL %.*f, TP %.*f, retcode %u.",
                                    DirText(dir), volume, g_digits, currentEntry,
                                    g_digits, sl, g_digits, tp, retcode));
         return true;
        }

      why = StringFormat("attempt %d/%d retcode %u: %s",
                         attempt, InpMaxOrderRetries, retcode, description);

      bool retryable = (retcode == TRADE_RETCODE_REQUOTE ||
                        retcode == TRADE_RETCODE_PRICE_CHANGED ||
                        retcode == TRADE_RETCODE_PRICE_OFF ||
                        retcode == TRADE_RETCODE_TIMEOUT ||
                        retcode == TRADE_RETCODE_CONNECTION ||
                        retcode == TRADE_RETCODE_TOO_MANY_REQUESTS);
      if(!retryable)
         break;

      //--- A timeout/connection loss can mean the broker actually filled the
      //--- order. If a new EA position appeared, do not resend and double up.
      if((retcode == TRADE_RETCODE_TIMEOUT ||
          retcode == TRADE_RETCODE_CONNECTION) &&
         CountOurPositionsOnSymbol() > baselinePositions)
        {
         LogTradeEvent("Order result was ambiguous, but a new EA position exists; "
                       "treating the send as filled and skipping retry.");
         return true;
        }

      SafeSleepMs(InpRetryDelayMs);
     }

   LogError("Order send failed: " + why);
   return false;
  }

//+------------------------------------------------------------------+
//| Close a non-compliant position and verify the close. If the broker |
//| rejects it, trip the kill switch so the liquidation is retried.    |
//+------------------------------------------------------------------+
bool EmergencyClose(const ulong ticket, const string reason)
  {
   LogError(reason);
   if(g_trade.PositionClose(ticket))
     {
      if(!PositionSelectByTicket(ticket) ||
         PositionGetDouble(POSITION_VOLUME) <= 0.0)
         return true;
     }
   LogError(StringFormat("Safety close failed for ticket #%I64u: %s",
                         ticket, g_trade.ResultRetcodeDescription()));
   TriggerKillSwitch("safety close failed after a non-compliant fill");
   return false;
  }

//+------------------------------------------------------------------+
//| Capture the just-opened position into metadata and enforce the    |
//| hard per-trade risk cap after real fill prices are known.         |
//+------------------------------------------------------------------+
bool CaptureOpenedPosition(const int plannedDir, const ZoneInfo &zone,
                           const double spreadPoints, const string comment)
  {
   //--- select the newest EA position on this symbol; PositionSelect(_Symbol)
   //--- can return an older/manual position if one appeared during the send
   ulong positionId = 0;
   ulong positionTicket = 0;
   datetime newestTime = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      datetime openTime = (datetime)PositionGetInteger(POSITION_TIME);
      if(positionId == 0 || openTime >= newestTime)
        {
         positionId     = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
         positionTicket = ticket;
         newestTime     = openTime;
        }
     }
   if(positionId == 0 || positionTicket == 0 ||
      !PositionSelectByTicket(positionTicket))
     {
      LogError("Order reported success but no EA position is selectable.");
      return false;
     }

   TradeMeta meta;
   meta.positionId    = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
   meta.symbol        = _Symbol;
   meta.dir           = plannedDir;
   meta.zoneType      = ZoneSourceText(zone.source);
   meta.entry         = PositionGetDouble(POSITION_PRICE_OPEN);
   meta.sl            = PositionGetDouble(POSITION_SL);
   meta.tp            = PositionGetDouble(POSITION_TP);
   meta.initialVolume = PositionGetDouble(POSITION_VOLUME);
   meta.spreadPoints  = spreadPoints;
   meta.openTime      = (datetime)PositionGetInteger(POSITION_TIME);
   meta.beMoved       = false;
   meta.partialDone   = false;
   meta.comment       = comment;

   long positionType = PositionGetInteger(POSITION_TYPE);
   int actualDir = (positionType == POSITION_TYPE_BUY ? 1 : -1);
   if(actualDir != plannedDir)
     {
      EmergencyClose(positionTicket,
                     "Filled position direction does not match the plan. Closing for safety.");
      return false;
     }

   bool usableStop = (IsFinitePositive(meta.sl) && IsFinitePositive(meta.tp) &&
                      (meta.dir > 0 ? meta.sl < meta.entry : meta.sl > meta.entry));
   if(!usableStop)
     {
      EmergencyClose(positionTicket, "Filled position has no usable SL/TP. Closing for safety.");
      return false;
     }

   meta.initialRisk = MathAbs(meta.entry - meta.sl);
   if(!IsFinitePositive(meta.initialRisk))
     {
      EmergencyClose(positionTicket, "Filled position has invalid SL distance. Closing for safety.");
      return false;
     }

   double lossPerLot = LossPerLotForStop(meta.dir, meta.entry, meta.sl);
   if(!IsFinitePositive(lossPerLot))
     {
      EmergencyClose(positionTicket,
                     "Filled position risk could not be valued. Closing for safety.");
      return false;
     }
   meta.riskMoney = meta.initialVolume * lossPerLot;

   //--- revalidate every survival constraint at the real fill price
   double actualSpread = CurrentSpreadPrice();
   double minStop = MathMax(InpEnforceMinStopSpreadMult * actualSpread, StopsLevelPrice());
   if(meta.initialRisk < minStop - 1.0e-9)
     {
      string reason = StringFormat("Post-fill stop %.1f points < minimum %.1f. Closing #%I64u.",
                                   meta.initialRisk / g_point, minStop / g_point, meta.positionId);
      EmergencyClose(positionTicket, reason);
      return false;
     }

   double actualRR = (meta.dir > 0
                      ? (meta.tp - meta.entry) / meta.initialRisk
                      : (meta.entry - meta.tp) / meta.initialRisk);
   if(actualRR < InpMinRR - 1.0e-9)
     {
      string reason = StringFormat("Post-fill RR %.2f < required %.2f. Closing #%I64u.",
                                   actualRR, InpMinRR, meta.positionId);
      EmergencyClose(positionTicket, reason);
      return false;
     }

   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   if(!IsFinitePositive(equity))
     {
      EmergencyClose(positionTicket,
                     "Account equity is invalid after the fill. Closing for safety.");
      return false;
     }
   double hardCap = equity * InpMaxRiskPerTradePct / 100.0;
   if(meta.riskMoney > hardCap + 1.0e-6)
     {
      string reason = StringFormat("Post-fill risk %.2f > hard cap %.2f. Closing position #%I64u.",
                                   meta.riskMoney, hardCap, meta.positionId);
      EmergencyClose(positionTicket, reason);
      return false;
     }

   AddMeta(meta);
   LogTradeEvent(StringFormat("Position #%I64u captured: %s %s entry %.*f SL %.*f TP %.*f risk %.2f.",
                              meta.positionId, meta.zoneType, DirText(meta.dir),
                              g_digits, meta.entry, g_digits, meta.sl,
                              g_digits, meta.tp, meta.riskMoney));
   return true;
  }

//+------------------------------------------------------------------+
//| Rebuild minimal metadata for positions that already exist when    |
//| the EA starts. Zone type and historical risk detail are unknown.  |
//+------------------------------------------------------------------+
void RestoreMetaFromPositions()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      ulong positionId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      if(FindMeta(positionId) >= 0)
         continue;

      TradeMeta meta;
      meta.positionId    = positionId;
      meta.symbol        = _Symbol;
      meta.dir           = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1);
      meta.zoneType      = "RESTORED";
      meta.entry         = PositionGetDouble(POSITION_PRICE_OPEN);
      meta.sl            = PositionGetDouble(POSITION_SL);
      meta.tp            = PositionGetDouble(POSITION_TP);
      meta.initialVolume = PositionGetDouble(POSITION_VOLUME);
      meta.spreadPoints  = CurrentSpreadPoints();
      meta.openTime      = (datetime)PositionGetInteger(POSITION_TIME);
      meta.beMoved       = ((meta.dir > 0 && meta.sl > 0.0 && meta.sl >= meta.entry) ||
                            (meta.dir < 0 && meta.sl > 0.0 && meta.sl <= meta.entry));
      //--- original partial state is unknown after a restart; do not risk a
      //--- second partial. Break-even and the broker SL/TP still protect it.
      meta.partialDone   = true;
      meta.comment       = "restored";
      meta.initialRisk   = MathAbs(meta.entry - meta.sl);

      bool usableStop = (IsFinitePositive(meta.sl) && IsFinitePositive(meta.tp) &&
                         (meta.dir > 0 ? meta.sl < meta.entry : meta.sl > meta.entry));
      if(!usableStop || !IsFinitePositive(meta.initialRisk))
        {
         LogError(StringFormat("Restored position #%I64u has no usable SL/TP. Closing for safety.",
                               positionId));
         if(!g_trade.PositionClose(ticket))
           {
            LogError(StringFormat("Failed to close unprotected position #%I64u: %s. "
                                  "Tripping the kill switch and retrying.",
                                  positionId, g_trade.ResultRetcodeDescription()));
            TriggerKillSwitch("restored position without a usable stop loss");
           }
         continue;
        }

      double lossPerLot = LossPerLotForStop(meta.dir, meta.entry, meta.sl);
      if(!IsFinitePositive(lossPerLot))
        {
         LogError(StringFormat("Restored position #%I64u risk could not be valued. "
                               "Closing for safety.", positionId));
         if(!g_trade.PositionClose(ticket))
           {
            LogError("Failed to close unvalued restored position; tripping the kill switch.");
            TriggerKillSwitch("restored position risk could not be valued");
           }
         continue;
        }
      meta.riskMoney = meta.initialVolume * lossPerLot;

      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      if(!IsFinitePositive(equity))
        {
         LogError(StringFormat("Restored position #%I64u has invalid account equity. "
                               "Closing for safety.", positionId));
         if(!g_trade.PositionClose(ticket))
           {
            LogError("Failed to close restored position with invalid equity; tripping the kill switch.");
            TriggerKillSwitch("restored position has invalid account equity");
           }
         continue;
        }
      double hardCap = equity * InpMaxRiskPerTradePct / 100.0;
      if(meta.riskMoney > hardCap + 1.0e-6)
        {
         LogError(StringFormat("Restored position #%I64u risk %.2f exceeds hard cap %.2f. "
                               "Closing for safety.", positionId, meta.riskMoney, hardCap));
         if(!g_trade.PositionClose(ticket))
           {
            LogError("Failed to close over-risk restored position; tripping the kill switch.");
            TriggerKillSwitch("restored position exceeds the per-trade risk cap");
           }
         continue;
        }

      AddMeta(meta);
      LogTradeEvent(StringFormat("Restored open position #%I64u (%s) with risk metadata.",
                                 positionId, DirText(meta.dir)));
     }
  }

//+------------------------------------------------------------------+
//| Netting accounts cannot use CTrade::PositionClosePartial (it is    |
//| hedging-only). Send an explicit opposite deal with the position    |
//| ticket so exactly the requested volume is reduced.                 |
//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING PickFillingMode()
  {
   long mode = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((mode & SYMBOL_FILLING_FOK) != 0)
      return ORDER_FILLING_FOK;
   if((mode & SYMBOL_FILLING_IOC) != 0)
      return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
  }

bool ClosePartialManual(const ulong ticket, const double volume, string &why)
  {
   why = "";
   if(!PositionSelectByTicket(ticket))
     {
      why = "position is not selectable";
      return false;
     }

   long type = PositionGetInteger(POSITION_TYPE);
   MqlTick tick;
   if(!GetTick(tick))
     {
      why = "no valid tick";
      return false;
     }

   MqlTradeRequest request;
   MqlTradeResult  result;
   ZeroMemory(request);
   ZeroMemory(result);
   request.action       = TRADE_ACTION_DEAL;
   request.symbol       = _Symbol;
   request.volume       = volume;
   request.type         = (type == POSITION_TYPE_BUY ? ORDER_TYPE_SELL : ORDER_TYPE_BUY);
   request.position     = ticket;
   request.price        = (type == POSITION_TYPE_BUY ? tick.bid : tick.ask);
   request.deviation    = (ulong)MathMax(0, InpSlippagePoints);
   request.magic        = InpMagic;
   request.type_filling = PickFillingMode();
   request.comment      = "SMC partial";

   if(!OrderSend(request, result))
     {
      why = StringFormat("OrderSend failed (error %d, retcode %u)", GetLastError(), result.retcode);
      return false;
     }
   if(result.retcode != TRADE_RETCODE_DONE &&
      result.retcode != TRADE_RETCODE_DONE_PARTIAL)
     {
      why = StringFormat("partial retcode %u", result.retcode);
      return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Break-even and partial management. Runs every tick but only for   |
//| EA positions on this chart symbol.                               |
//+------------------------------------------------------------------+
void ManageOpenPositions()
  {
   if(g_killActive)
      return;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      ulong positionId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      int idx = FindMeta(positionId);
      if(idx < 0)
         continue;

      TradeMeta meta = g_meta[idx];
      if(!IsFinitePositive(meta.initialRisk))
         continue;

      double entry  = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl     = PositionGetDouble(POSITION_SL);
      double tp     = PositionGetDouble(POSITION_TP);
      double volume = PositionGetDouble(POSITION_VOLUME);
      int    dir    = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1);

      MqlTick tick;
      if(!GetTick(tick))
         continue;
      double currentPrice = (dir > 0 ? tick.bid : tick.ask);
      double profitPrice = (dir > 0 ? currentPrice - entry : entry - currentPrice);
      double rMultiple = profitPrice / meta.initialRisk;
      double spreadPrice = MathMax(0.0, tick.ask - tick.bid);
      double minStop = MathMax(InpEnforceMinStopSpreadMult * spreadPrice, StopsLevelPrice());

      //--- move to break-even at 1R
      if(InpUseBreakEven && !meta.beMoved && rMultiple >= InpBreakEvenR)
        {
         double offset = InpBEPlusPoints * g_point;
         if(InpBECoverSpread)
            offset += spreadPrice;
         double newSL = (dir > 0 ? entry + offset : entry - offset);
         bool improves = (dir > 0
                          ? (sl <= 0.0 || newSL > sl + g_point * 0.5)
                          : (sl <= 0.0 || newSL < sl - g_point * 0.5));
         bool farEnough = (dir > 0
                           ? (tick.bid - newSL >= minStop)
                           : (newSL - tick.ask >= minStop));

         if(improves && farEnough)
           {
            g_trade.SetDeviationInPoints((ulong)MathMax(0, InpSlippagePoints));
            if(g_trade.PositionModify(ticket, AlignToTick(newSL), tp))
              {
               g_meta[idx].beMoved = true;
               LogTradeEvent(StringFormat("Position #%I64u moved to break-even at %.*f (%.2fR).",
                                          ticket, g_digits, newSL, rMultiple));
              }
            else
              {
               static datetime lastBeWarn = 0;
               if(TimeCurrent() - lastBeWarn > 60)
                 {
                  lastBeWarn = TimeCurrent();
                  LogError(StringFormat("Break-even modify failed for #%I64u: %s",
                                        ticket, g_trade.ResultRetcodeDescription()));
                 }
              }
           }
        }

      //--- take a partial at 1.5R, once
      if(InpUsePartial && !g_meta[idx].partialDone &&
         rMultiple >= InpPartialR &&
         (TimeCurrent() - meta.openTime) >= InpMinSecondsBeforePartial)
        {
         double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
         if(volume <= minLot + 1.0e-9)
           {
            g_meta[idx].partialDone = true;
           }
         else
           {
            double closeVolume = RoundDownVolume(volume * InpPartialPercent / 100.0);
            double remaining = volume - closeVolume;
            if(closeVolume < minLot || remaining < minLot - 1.0e-9)
              {
               g_meta[idx].partialDone = true;
               LogVerboseEvent(StringFormat("Partial skipped for #%I64u: volume %.8f cannot be split by %.1f%%.",
                                            ticket, volume, InpPartialPercent));
              }
             else
               {
                bool hedging = ((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE)
                                == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
                bool partialOk = false;
                string partialWhy = "";
                if(hedging)
                  {
                   g_trade.SetDeviationInPoints((ulong)MathMax(0, InpSlippagePoints));
                   partialOk = g_trade.PositionClosePartial(ticket, closeVolume);
                   partialWhy = g_trade.ResultRetcodeDescription();
                  }
                else
                   partialOk = ClosePartialManual(ticket, closeVolume, partialWhy);

                if(partialOk)
                  {
                   g_meta[idx].partialDone = true;
                   LogTradeEvent(StringFormat("Position #%I64u partial close %.8f lots at %.2fR.",
                                              ticket, closeVolume, rMultiple));
                  }
                 else
                   {
                    //--- an ambiguous send may still have reduced the position;
                    //--- never send a second partial on the next tick
                    bool reduced = true;
                    if(PositionSelectByTicket(ticket))
                      {
                       double after = PositionGetDouble(POSITION_VOLUME);
                       double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
                       double tol = (IsFinitePositive(step) ? step * 0.5 : 1.0e-8);
                       reduced = (after <= volume - tol);
                      }
                    if(reduced)
                      {
                       g_meta[idx].partialDone = true;
                       LogError(StringFormat("Partial close for #%I64u was not confirmed (%s), "
                                             "but volume did not increase. Marking partial done "
                                             "to prevent a duplicate reduction.",
                                             ticket, partialWhy));
                      }
                    else
                      {
                       static datetime lastPartialWarn = 0;
                       if(TimeCurrent() - lastPartialWarn > 60)
                         {
                          lastPartialWarn = TimeCurrent();
                          LogError(StringFormat("Partial close failed for #%I64u: %s",
                                                ticket, partialWhy));
                         }
                      }
                   }
               }
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Finalize one tracked position if it is no longer open. Returns    |
//| true only when a journal row was written and metadata removed.    |
//+------------------------------------------------------------------+
bool FinalizeMetaAt(const int idx)
  {
   if(idx < 0 || idx >= ArraySize(g_meta))
      return false;

   ulong positionId = g_meta[idx].positionId;
   if(!HistorySelectByPosition(positionId))
     {
      LogError(StringFormat("HistorySelectByPosition(%I64u) failed (error %d); "
                            "journal will retry.", positionId, GetLastError()));
      return false;
     }

   //--- require a real closing deal and zero net volume; do not trust a
   //--- transient PositionSelect() result during a partial close
   datetime closeTime = 0;
   double totalProfit = 0.0;
   double openVolume = 0.0;
   double closedVolume = 0.0;
   bool hasClosing = false;

   int deals = HistoryDealsTotal();
   for(int i = 0; i < deals; i++)
     {
      ulong historyDeal = HistoryDealGetTicket(i);
      if(historyDeal == 0)
         continue;

      double dealVolume = HistoryDealGetDouble(historyDeal, DEAL_VOLUME);
      long entry = HistoryDealGetInteger(historyDeal, DEAL_ENTRY);
      if(entry == DEAL_ENTRY_IN)
         openVolume += dealVolume;
      else
        {
         closedVolume += dealVolume;
         hasClosing = true;
        }

      totalProfit += HistoryDealGetDouble(historyDeal, DEAL_PROFIT);
      totalProfit += HistoryDealGetDouble(historyDeal, DEAL_SWAP);
      totalProfit += HistoryDealGetDouble(historyDeal, DEAL_COMMISSION);
      totalProfit += HistoryDealGetDouble(historyDeal, DEAL_FEE);

      datetime dealTime = (datetime)HistoryDealGetInteger(historyDeal, DEAL_TIME);
      if(dealTime > closeTime)
         closeTime = dealTime;
     }

   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double tolerance = (IsFinitePositive(step) ? step * 0.5 : 1.0e-8);
   if(!hasClosing || (openVolume - closedVolume) > tolerance)
      return false; // partial close or still open

   if(closeTime == 0)
      closeTime = TimeCurrent();

   double riskMoney = g_meta[idx].riskMoney;
   if(!WriteJournalClose(g_meta[idx], closeTime, totalProfit))
      return false; // keep metadata and retry; never lose the row silently

   LogTradeEvent(StringFormat("Closed position #%I64u: profit %.2f (%.2fR).",
                              positionId, totalProfit,
                              (riskMoney > 0.0 ? totalProfit / riskMoney : 0.0)));
   RemoveMetaAt(idx);
   return true;
  }

//+------------------------------------------------------------------+
//| Fallback reconciliation: if a close transaction is missed (or the |
//| terminal restarts after a close), write the journal from history.  |
//+------------------------------------------------------------------+
void ReconcileClosedMeta()
  {
   for(int i = ArraySize(g_meta) - 1; i >= 0; i--)
      FinalizeMetaAt(i);
  }

//+------------------------------------------------------------------+
//| Called from OnTradeTransaction for every new deal. Writes exactly |
//| one journal row after the final close of a tracked position.      |
//+------------------------------------------------------------------+
void HandleTradeDeal(const ulong dealTicket)
  {
   if(!HistoryDealSelect(dealTicket))
     {
      LogError(StringFormat("HistoryDealSelect(%I64u) failed (error %d).",
                            dealTicket, GetLastError()));
      return;
     }

   long dealEntry = HistoryDealGetInteger(dealTicket, DEAL_ENTRY);
   if(dealEntry != DEAL_ENTRY_OUT &&
      dealEntry != DEAL_ENTRY_OUT_BY &&
      dealEntry != DEAL_ENTRY_INOUT)
      return;

   ulong positionId = (ulong)HistoryDealGetInteger(dealTicket, DEAL_POSITION_ID);
   int idx = FindMeta(positionId);
   if(idx < 0)
      return;

   FinalizeMetaAt(idx);
  }

#endif // SMC_TRADE_MQH
//+------------------------------------------------------------------+

