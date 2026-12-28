//+------------------------------------------------------------------+
//|                                                  TradeLogger.mqh |
//|  CSV journal for signals, executions, closures and risk state.    |
//+------------------------------------------------------------------+
#ifndef VOL75_TRADE_LOGGER_MQH
#define VOL75_TRADE_LOGGER_MQH

#include "TradeManager.mqh"

void JournalHeader()
  {
   if(!InpEnableJournal) return;
   if(FileIsExist(InpJournalFile)) return;
   int h = FileOpen(InpJournalFile, FILE_WRITE | FILE_CSV | FILE_ANSI, ',');
   if(h == INVALID_HANDLE) return;
   FileWrite(h, "time", "event", "ticket", "symbol", "strategy", "dir", "volume", "price",
             "sl", "tp", "risk", "spread", "score", "reason");
   FileClose(h);
  }

void JournalWrite(const string event, const ulong ticket, const string symbol,
                  const string strategy, const int dir, const double volume,
                  const double price, const double sl, const double tp, const double risk,
                  const double spread, const double score, const string reason)
  {
   if(!InpEnableJournal) return;
   JournalHeader();
   int h = FileOpen(InpJournalFile, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI, ',');
   if(h == INVALID_HANDLE) return;
   FileSeek(h, 0, SEEK_END);
   FileWrite(h, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), event,
             (string)ticket, symbol, strategy, dir, volume, price, sl, tp,
             risk, spread, score, reason);
   FileClose(h);
  }

void LogSignal(const Signal &s)
  {
   JournalWrite("signal", 0, _Symbol, StrategyName(s.strategy), s.dir, 0.0,
                s.entry, s.sl, s.tp, 0.0, s.spreadPoints, s.score.total, s.reason);
  }

void LogRiskReject(const Signal &s, const string why)
  {
   JournalWrite("risk_reject", 0, _Symbol, StrategyName(s.strategy), s.dir, 0.0,
                s.entry, s.sl, s.tp, 0.0, s.spreadPoints, s.score.total, why);
  }

void LogOrderResult(const Signal &s, const RiskDecision &d, const bool ok, const string why)
  {
   JournalWrite(ok ? "order_open" : "order_error", 0, _Symbol, StrategyName(s.strategy), s.dir,
                d.volume, s.entry, s.sl, s.tp, d.riskMoney, s.spreadPoints, s.score.total, why);
  }

void LogClosedDeal(const ulong dealTicket)
  {
   if(!HistoryDealSelect(dealTicket)) return;
   if((ulong)HistoryDealGetInteger(dealTicket, DEAL_MAGIC) != InpMagic) return;
   long entry = HistoryDealGetInteger(dealTicket, DEAL_ENTRY);
   if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_INOUT && entry != DEAL_ENTRY_OUT_BY) return;
   double profit = HistoryDealGetDouble(dealTicket, DEAL_PROFIT) +
                   HistoryDealGetDouble(dealTicket, DEAL_SWAP) +
                   HistoryDealGetDouble(dealTicket, DEAL_COMMISSION) +
                   HistoryDealGetDouble(dealTicket, DEAL_FEE);
   JournalWrite("trade_close", dealTicket, HistoryDealGetString(dealTicket, DEAL_SYMBOL),
                "closed", 0, HistoryDealGetDouble(dealTicket, DEAL_VOLUME),
                HistoryDealGetDouble(dealTicket, DEAL_PRICE), 0.0, 0.0, profit, 0.0, 0.0,
                "deal profit=" + DoubleToString(profit, 2));
  }

void LogRiskState()
  {
   JournalWrite("risk_state", 0, _Symbol, "system", 0, 0.0, 0.0, 0.0, 0.0,
                0.0, 0.0, 0.0, RiskSummary());
  }

#endif // VOL75_TRADE_LOGGER_MQH
