//+------------------------------------------------------------------+
//|                                                   ExitEngine.mqh |
//|  Time-based exit plus optional, independently-testable break-even  |
//|  and partial-close behaviours. Defaults leave both disabled.      |
//+------------------------------------------------------------------+
#ifndef VOL75_EXIT_ENGINE_MQH
#define VOL75_EXIT_ENGINE_MQH

#include "TradeManager.mqh"
#include "TradeLogger.mqh"

int BarsHeld(const string symbol, const datetime opened)
  {
   if(opened <= 0) return 0;
   int shift = iBarShift(symbol, InpExecTF, opened, false);
   return (shift < 0 ? 0 : shift);
  }

void ManageExits(const string symbol)
  {
   ReconcileMeta();
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      datetime opened = (datetime)PositionGetInteger(POSITION_TIME);
      if(InpMaxHoldBars > 0 && BarsHeld(symbol, opened) >= InpMaxHoldBars)
        {
         if(g_trade.PositionClose(ticket))
            JournalWrite("time_exit", ticket, symbol, "time", 0,
                         PositionGetDouble(POSITION_VOLUME), PositionGetDouble(POSITION_PRICE_CURRENT),
                         PositionGetDouble(POSITION_SL), PositionGetDouble(POSITION_TP),
                         0.0, 0.0, 0.0, "max hold bars");
         continue;
        }

      int mi = FindMeta(ticket);
      if(mi < 0) continue;
      MqlTick t;
      if(!GetTickSafe(symbol, t)) continue;
      long type = PositionGetInteger(POSITION_TYPE);
      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = PositionGetDouble(POSITION_SL);
      double tp = PositionGetDouble(POSITION_TP);
      double volume = PositionGetDouble(POSITION_VOLUME);
      double risk = g_meta[mi].initialRisk;
      if(!IsFinitePositive(risk)) risk = MathAbs(entry - g_meta[mi].sl);
      if(!IsFinitePositive(risk)) continue;
      double current = (type == POSITION_TYPE_BUY ? t.bid : t.ask);
      double profitDist = (type == POSITION_TYPE_BUY ? current - entry : entry - current);

      if(InpUseBreakEven && !g_meta[mi].beMoved && profitDist >= InpBreakEvenR * risk)
        {
         double buffer = (t.ask - t.bid) + 2.0 * g_spec.point;
         double be = NormalizePrice(symbol, entry + (type == POSITION_TYPE_BUY ? buffer : -buffer));
         bool valid = (type == POSITION_TYPE_BUY ? (be > sl && be < t.bid)
                                                 : (sl <= 0.0 || be < sl) && be > t.ask);
         if(valid)
           {
            if(g_trade.PositionModify(ticket, be, tp))
              {
               g_meta[mi].beMoved = true;
               g_meta[mi].sl = be;
               SaveMetaState();
               JournalWrite("break_even", ticket, symbol, "exit", 0, volume, current, be, tp,
                            0.0, 0.0, 0.0, "break-even trigger");
              }
           }
        }

      if(InpUsePartial && !g_meta[mi].partialDone && profitDist >= InpPartialR * risk)
        {
         double pct = MathMax(1.0, MathMin(99.0, InpPartialPercent));
         double step = g_spec.volumeStep;
         double closeVol = MathFloor((volume * pct / 100.0) / step) * step;
         closeVol = NormalizeDouble(closeVol, 8);
         if(closeVol >= g_spec.volumeMin && (volume - closeVol) >= g_spec.volumeMin)
           {
            if(g_trade.PositionClosePartial(ticket, closeVol))
              {
               g_meta[mi].partialDone = true;
               SaveMetaState();
               JournalWrite("partial_close", ticket, symbol, "exit", 0, closeVol, current, sl, tp,
                            0.0, 0.0, 0.0, "partial trigger");
              }
           }
        }
     }
  }

#endif // VOL75_EXIT_ENGINE_MQH
