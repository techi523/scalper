#ifndef VOL75_TRADE_MQH
#define VOL75_TRADE_MQH

#include "VOL75_Inputs.mqh"
#include "VOL75_State.mqh"
#include "VOL75_Utils.mqh"
#include "VOL75_Risk.mqh"

int FindMeta(ulong ticket)
  {
   for(int i=0;i<ArraySize(g_meta);i++) if(g_meta[i].positionId==ticket) return i;
   return -1;
  }
void RemoveMetaAt(int idx){ if(idx>=0 && idx<ArraySize(g_meta)) ArrayRemove(g_meta,idx,1); }
void AddMeta(const TradeMeta &m){ int i=FindMeta(m.positionId); if(i>=0){g_meta[i]=m;return;} int n=ArraySize(g_meta); ArrayResize(g_meta,n+1); g_meta[n]=m; }


int CountOurPositionsOnSymbol(const string symbol)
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

void CloseAllOurPositions(const string symbol)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(!g_trade.PositionClose(ticket))
         LogError(StringFormat("Kill-switch close failed ticket=%I64u retcode=%u %s",
                               ticket, g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription()));
     }
  }

bool SendSignalOrder(const SignalResult &sig, const string symbol, const double lots, string &why)
  {
   why="";
   if(!sig.valid || sig.dir==0) { why="invalid signal"; return false; }
   if(!IsFinitePositive(lots)) { why="invalid volume"; return false; }
   MqlTick t; if(!GetTick(symbol,t)) { why="no tick"; return false; }
   double entry=(sig.dir>0?t.ask:t.bid);
   double sl=NormalizePrice(symbol,sig.sl);
   double tp=NormalizePrice(symbol,sig.tp);
   double point=SymbolInfoDouble(symbol,SYMBOL_POINT);
   double spread=(t.ask-t.bid);
   double minStop=MathMax(InpEnforceMinStopSpreadMult*spread,(double)SymbolInfoInteger(symbol,SYMBOL_TRADE_STOPS_LEVEL)*point);
   double stopDist=MathAbs(entry-sl);
   if(!IsFinitePositive(stopDist)||stopDist<minStop) { why="stop too close at send"; return false; }
   if(sig.dir>0 && (tp<=entry || (tp-entry)<InpMinRR*stopDist)) { why="invalid TP for long"; return false; }
   if(sig.dir<0 && (tp>=entry || (entry-tp)<InpMinRR*stopDist)) { why="invalid TP for short"; return false; }
   if(!SymbolAllowsDirection(symbol,sig.dir)) { why="symbol direction blocked"; return false; }
   if(InpMaxSpreadPoints>0 && CurrentSpreadPoints(symbol)>InpMaxSpreadPoints) { why="spread filter"; return false; }

   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints((ulong)MathMax(0,InpSlippagePoints));
   g_trade.SetTypeFillingBySymbol(symbol);
   g_trade.SetAsyncMode(false);

   int before=0; for(int i=PositionsTotal()-1;i>=0;i--){ ulong ticket=PositionGetTicket(i); if(ticket==0)continue; if(PositionGetString(POSITION_SYMBOL)==symbol && (ulong)PositionGetInteger(POSITION_MAGIC)==InpMagic) before++; }
   bool ok=false; uint retcode=0; string retdesc="";
   string comment=InpTradeComment+" "+sig.engine; if(StringLen(comment)>31) comment=StringSubstr(comment,0,31);
   for(int attempt=1;attempt<=InpMaxOrderRetries;attempt++)
     {
      if(sig.dir>0) ok=g_trade.Buy(lots,symbol,0.0,sl,tp,comment);
      else ok=g_trade.Sell(lots,symbol,0.0,sl,tp,comment);
      retcode=g_trade.ResultRetcode(); retdesc=g_trade.ResultRetcodeDescription();
      if(ok && (retcode==TRADE_RETCODE_DONE || retcode==TRADE_RETCODE_DONE_PARTIAL)) break;
      Sleep(MathMax(10,InpRetryDelayMs));
     }
   if(!ok || (retcode!=TRADE_RETCODE_DONE && retcode!=TRADE_RETCODE_DONE_PARTIAL)) { why=StringFormat("order failed retcode %u %s",retcode,retdesc); return false; }

   // verify actual position
   int after=0; ulong newTicket=0;
   for(int i=PositionsTotal()-1;i>=0;i--){ ulong ticket=PositionGetTicket(i); if(ticket==0)continue; if(PositionGetString(POSITION_SYMBOL)!=symbol) continue; if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue; after++; if((long)PositionGetInteger(POSITION_TIME)>=TimeCurrent()-5) newTicket=ticket; }
   if(after<=before) { why="no position after send"; return false; }
   if(newTicket>0)
     {
      if(!PositionSelectByTicket(newTicket)) { why="cannot select filled position"; return false; }
      double actualSl=PositionGetDouble(POSITION_SL); double actualTp=PositionGetDouble(POSITION_TP); double actualVol=PositionGetDouble(POSITION_VOLUME);
      if(MathAbs(actualSl-sl)>point*2.0 || MathAbs(actualTp-tp)>point*2.0 || MathAbs(actualVol-lots)>SymbolInfoDouble(symbol,SYMBOL_VOLUME_STEP)/2.0)
        { why="actual SL/TP/volume differs from request"; return false; }
      TradeMeta m; m.positionId=newTicket; m.symbol=symbol; m.dir=sig.dir; m.engine=sig.engine; m.entry=entry; m.sl=sl; m.tp=tp; m.initialRisk=stopDist; m.initialVolume=lots; m.riskMoney=lots*stopDist; m.spreadPoints=CurrentSpreadPoints(symbol); m.openTime=(datetime)PositionGetInteger(POSITION_TIME); m.beMoved=false; m.partialDone=false; m.comment=comment;
      AddMeta(m);
     }
   RegisterTrade();
   return true;
  }

void ManagePositions(const string symbol)
  {
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong ticket=PositionGetTicket(i); if(ticket==0) continue;
      if(PositionGetString(POSITION_SYMBOL)!=symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagic) continue;
      int mi=FindMeta(ticket); if(mi<0) continue;
      double entry=PositionGetDouble(POSITION_PRICE_OPEN);
      double sl=PositionGetDouble(POSITION_SL);
      double tp=PositionGetDouble(POSITION_TP);
      long type=PositionGetInteger(POSITION_TYPE);
      double vol=PositionGetDouble(POSITION_VOLUME);
      double point=SymbolInfoDouble(symbol,SYMBOL_POINT);
      if(!InpUseBreakEven || g_meta[mi].beMoved) continue;
      MqlTick t; if(!GetTick(symbol,t)) continue;
      double price=(type==POSITION_TYPE_BUY?t.bid:t.ask);
      double risk=MathAbs(entry-sl);
      if(!IsFinitePositive(risk)) continue;
      double profit=(type==POSITION_TYPE_BUY?price-entry:entry-price);
      if(profit >= InpBreakEvenR*risk)
        {
         double be=entry + (type==POSITION_TYPE_BUY?1:-1)*(InpBECoverSpread?(t.ask-t.bid):0.0) + (type==POSITION_TYPE_BUY?1:-1)*InpBEPlusPoints*point;
         be=NormalizePrice(symbol,be);
         if((type==POSITION_TYPE_BUY && be>sl) || (type==POSITION_TYPE_SELL && (sl<=0 || be<sl)))
           {
            if(g_trade.PositionModify(ticket,be,tp)) g_meta[mi].beMoved=true;
           }
        }
     }
  }

void ReconcileClosedMeta()
  {
   for(int i=ArraySize(g_meta)-1;i>=0;i--)
     {
      if(!PositionSelectByTicket(g_meta[i].positionId)) RemoveMetaAt(i);
     }
  }

#endif // VOL75_TRADE_MQH
