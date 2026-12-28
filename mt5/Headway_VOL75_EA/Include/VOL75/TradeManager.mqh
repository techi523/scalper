//+------------------------------------------------------------------+
//|                                                  TradeManager.mqh |
//|  Order execution, post-fill verification, position metadata and   |
//|  restart-safe state persistence.                                  |
//+------------------------------------------------------------------+
#ifndef VOL75_TRADE_MANAGER_MQH
#define VOL75_TRADE_MANAGER_MQH

#include "RiskManager.mqh"
#include "PositionScaler.mqh"
#include <Trade\Trade.mqh>

CTrade      g_trade;
TradeMeta   g_meta[];

int FindMeta(const ulong positionId)
  {
   for(int i = 0; i < ArraySize(g_meta); i++) if(g_meta[i].positionId == positionId) return i;
   return -1;
  }

void RemoveMetaAt(const int idx)
  {
   if(idx >= 0 && idx < ArraySize(g_meta)) ArrayRemove(g_meta, idx, 1);
  }

void AddMeta(const TradeMeta &m)
  {
   int idx = FindMeta(m.positionId);
   if(idx >= 0) { g_meta[idx] = m; return; }
   int n = ArraySize(g_meta);
   ArrayResize(g_meta, n + 1);
   g_meta[n] = m;
  }

string MetaFileName() { return "VOL75_meta_" + IntegerToString((long)InpMagic) + ".csv"; }

void SaveMetaState()
  {
   int h = FileOpen(MetaFileName(), FILE_WRITE | FILE_CSV | FILE_ANSI, ',');
   if(h == INVALID_HANDLE) return;
   FileWrite(h, "positionId", "symbol", "dir", "strategy", "engine", "entry", "sl", "tp",
             "initialRisk", "initialVolume", "riskMoney", "spread", "openTime", "be", "partial", "comment");
   for(int i = 0; i < ArraySize(g_meta); i++)
     {
      FileWrite(h, (string)g_meta[i].positionId, g_meta[i].symbol, g_meta[i].dir,
                (int)g_meta[i].strategy, g_meta[i].engineName, g_meta[i].entry, g_meta[i].sl,
                g_meta[i].tp, g_meta[i].initialRisk, g_meta[i].initialVolume, g_meta[i].riskMoney,
                g_meta[i].spreadPoints, (string)g_meta[i].openTime, (g_meta[i].beMoved ? 1 : 0),
                (g_meta[i].partialDone ? 1 : 0), g_meta[i].comment);
     }
   FileClose(h);
  }

void LoadMetaState()
  {
   ArrayResize(g_meta, 0);
   if(!FileIsExist(MetaFileName())) return;
   int h = FileOpen(MetaFileName(), FILE_READ | FILE_CSV | FILE_ANSI, ',');
   if(h == INVALID_HANDLE) return;
   while(!FileIsEnding(h))
     {
      string positionId = FileReadString(h);
      if(positionId == "" || positionId == "positionId") continue;
      TradeMeta m;
      m.positionId = (ulong)StringToInteger(positionId);
      m.symbol = FileReadString(h);
      m.dir = (int)StringToInteger(FileReadString(h));
      m.strategy = (ENUM_STRATEGY_ID)StringToInteger(FileReadString(h));
      m.engineName = FileReadString(h);
      m.entry = StringToDouble(FileReadString(h));
      m.sl = StringToDouble(FileReadString(h));
      m.tp = StringToDouble(FileReadString(h));
      m.initialRisk = StringToDouble(FileReadString(h));
      m.initialVolume = StringToDouble(FileReadString(h));
      m.riskMoney = StringToDouble(FileReadString(h));
      m.spreadPoints = StringToDouble(FileReadString(h));
      m.openTime = (datetime)StringToInteger(FileReadString(h));
      string beText = FileReadString(h);
      string partialText = FileReadString(h);
      StringToLower(beText); StringToLower(partialText);
      m.beMoved = (beText == "1" || beText == "true");
      m.partialDone = (partialText == "1" || partialText == "true");
      m.comment = FileReadString(h);
      if(m.positionId > 0) AddMeta(m);
     }
   FileClose(h);
  }

bool TicketInArray(const ulong &tickets[], const ulong ticket)
  {
   for(int i = 0; i < ArraySize(tickets); i++) if(tickets[i] == ticket) return true;
   return false;
  }

// Identify the ticket of a newly opened position by set-difference against the
// pre-send ticket snapshot. No time-window gate is applied, so a real fill is not
// hidden by server/clock skew or delayed position reflection.
ulong IdentifyNewPositionTicket(const ulong &beforeTickets[], const string symbol)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(TicketInArray(beforeTickets, ticket)) continue;
      return ticket;
     }
   return 0;
  }

int CountOurPositionsExact(const string symbol)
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
         PrintFormat("VOL75 kill-switch close failed ticket=%I64u ret=%u %s",
                     ticket, g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription());
     }
  }

bool SendSignalOrder(const Signal &sig, const string symbol, const double requestedVolume, string &why)
  {
   why = "";
   if(!sig.valid || sig.dir == 0) { why = "invalid signal"; return false; }
   double volume = ScaleVolume(symbol, requestedVolume, AccountInfoDouble(ACCOUNT_EQUITY));
   if(volume <= 0.0) { why = "invalid/scaled volume"; return false; }
   MqlTick t;
   if(!GetTickSafe(symbol, t)) { why = "no valid tick"; return false; }
   double entry = (sig.dir > 0 ? t.ask : t.bid);
   double point = g_spec.point;
   double spread = t.ask - t.bid;
   double minStop = MathMax((double)g_spec.stopsLevel * point, InpMinStopSpreadMult * spread);
   double sl = NormalizePrice(symbol, sig.sl);
   double tp = NormalizePrice(symbol, sig.tp);
   double stopDist = MathAbs(entry - sl);
   if(!IsFinitePositive(stopDist) || stopDist < minStop) { why = "stop too close at send"; return false; }
   if(sig.dir > 0 && (tp <= entry || (tp - entry) < InpMinRR * stopDist))
     { why = "invalid long TP"; return false; }
   if(sig.dir < 0 && (tp >= entry || (entry - tp) < InpMinRR * stopDist))
     { why = "invalid short TP"; return false; }
   double maxSpread = InpMaxSpreadPoints;
   if(maxSpread <= 0.0) maxSpread = MathMax(200.0, (spread / point) * 2.0);
   if(spread / point > maxSpread) { why = "spread too high at send"; return false; }

   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints((ulong)MathMax(0, InpSlippagePoints));
   g_trade.SetTypeFillingBySymbol(symbol);
   g_trade.SetAsyncMode(false);

   ulong beforeTickets[];
   int beforeCount = CountOurPositionsExact(symbol);
   ArrayResize(beforeTickets, beforeCount);
   int k = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
       ulong ticket = PositionGetTicket(i);
       if(ticket == 0) continue;
       if(PositionGetString(POSITION_SYMBOL) != symbol) continue;
       if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
       beforeTickets[k++] = ticket;
      }

    bool ok = false;
    uint retcode = 0;
    string retdesc = "";
    string comment = InpTradeComment + " " + sig.engineName;
    if(StringLen(comment) > 31) comment = StringSubstr(comment, 0, 31);
    for(int attempt = 1; attempt <= MathMax(1, InpMaxOrderRetries); attempt++)
      {
       // If a previous attempt already filled, do not send another order.
       if(CountOurPositionsExact(symbol) > beforeCount) { ok = true; break; }
       if(sig.dir > 0) ok = g_trade.Buy(volume, symbol, 0.0, sl, tp, comment);
       else ok = g_trade.Sell(volume, symbol, 0.0, sl, tp, comment);
       retcode = g_trade.ResultRetcode();
       retdesc = g_trade.ResultRetcodeDescription();
       if(ok && (retcode == TRADE_RETCODE_DONE || retcode == TRADE_RETCODE_DONE_PARTIAL)) break;
       Sleep(MathMax(10, InpRetryDelayMs));
      }

    // Reconcile the actual fill using the ticket set-difference. The count may stay
    // equal when a concurrent position closes at the same time, so do not reject on
    // count alone; use the set-difference as the primary fill detector.
    ulong newTicket = IdentifyNewPositionTicket(beforeTickets, symbol);
    if(newTicket == 0)
      { why = StringFormat("order failed ret=%u %s", retcode, retdesc); return false; }
    if(!PositionSelectByTicket(newTicket)) { why = "cannot select filled position"; return false; }

    double actualSl = PositionGetDouble(POSITION_SL);
    double actualTp = PositionGetDouble(POSITION_TP);
    double actualVolume = PositionGetDouble(POSITION_VOLUME);
    double step = g_spec.volumeStep;
    if(MathAbs(actualSl - sl) > point * 2.0 || MathAbs(actualTp - tp) > point * 2.0 ||
       MathAbs(actualVolume - volume) > step * 0.5)
      {
       // Do not leave an unverified or mis-sized fill exposed. Retry the protective
       // close with backoff before reporting failure.
       bool closed = false;
       for(int closeAttempt = 1; closeAttempt <= 3; closeAttempt++)
         {
          if(g_trade.PositionClose(newTicket)) { closed = true; break; }
          Sleep(MathMax(10, InpRetryDelayMs));
         }
       if(!closed)
         {
          PrintFormat("VOL75 unsafe fill close failed ticket=%I64u ret=%u %s",
                      newTicket, g_trade.ResultRetcode(), g_trade.ResultRetcodeDescription());
          g_killSwitch = true;
          g_riskReason = "unsafe fill close failed; kill switch";
          SaveRiskState();
         }
       why = "actual SL/TP/volume differs from request; unsafe fill closed";
       return false;
      }

    TradeMeta m;
    m.positionId = newTicket;
    m.symbol = symbol;
    m.dir = sig.dir;
    m.strategy = sig.strategy;
    m.engineName = sig.engineName;
    m.entry = PositionGetDouble(POSITION_PRICE_OPEN);
    m.sl = actualSl;
    m.tp = actualTp;
    m.initialRisk = MathAbs(m.entry - actualSl);
    m.initialVolume = actualVolume;
    m.riskMoney = 0.0;
    double p = 0.0;
    bool calc = (sig.dir > 0)
                ? OrderCalcProfit(ORDER_TYPE_BUY, symbol, actualVolume, m.entry, actualSl, p)
                : OrderCalcProfit(ORDER_TYPE_SELL, symbol, actualVolume, m.entry, actualSl, p);
    if(calc && p < 0.0) m.riskMoney = -p;
    m.spreadPoints = CurrentSpreadPoints(symbol);
    m.openTime = (datetime)PositionGetInteger(POSITION_TIME);
    m.beMoved = false;
    m.partialDone = false;
    m.comment = comment;
    AddMeta(m);
    SaveMetaState();
    RegisterTradeOpened();
    return true;
   }

void ReconcileMeta()
  {
   bool changed = false;
   for(int i = ArraySize(g_meta) - 1; i >= 0; i--)
     {
      if(!PositionSelectByTicket(g_meta[i].positionId)) { RemoveMetaAt(i); changed = true; }
     }
   if(changed) SaveMetaState();
  }

#endif // VOL75_TRADE_MANAGER_MQH
