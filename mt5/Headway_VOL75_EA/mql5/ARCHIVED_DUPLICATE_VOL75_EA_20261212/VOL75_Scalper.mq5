//+------------------------------------------------------------------+
//|                                                VOL75_Scalper.mq5 |
//|  VOL_75 synthetic-index research/execution shell.                 |
//|                                                                  |
//|  SAFETY: demo-only, trading disabled by default, and no strategy  |
//|  is claimed to have an edge. Every candidate is a research        |
//|  hypothesis; live trading is not supported.                        |
//+------------------------------------------------------------------+
#property copyright "VOL75 research project"
#property version   "1.00"
#property strict

#include "VOL75_Inputs.mqh"
#include "VOL75_Types.mqh"
#include "VOL75_State.mqh"
#include "VOL75_Utils.mqh"
#include "VOL75_Symbol.mqh"
#include "VOL75_Risk.mqh"
#include "VOL75_Trade.mqh"
#include "VOL75_Strategy.mqh"

bool   g_tradeDisabledLogged = false;
datetime g_lastPersist    = 0;
SymbolSpec g_spec;

int TodayKey()
  {
   MqlDateTime dt; TimeCurrent(dt);
   return dt.year * 10000 + dt.mon * 100 + dt.day;
  }

void SaveRiskState()
  {
   GVSetInt("day", (long)g_dayKey);
   GVSetDouble("dayEq", g_dayStartEquity);
   GVSetDouble("peakEq", g_peakEquity);
   GVSetInt("trades", (long)g_tradesToday);
   GVSetInt("kill", g_killActive ? 1 : 0);
   GVSetInt("blocked", g_dayBlocked ? 1 : 0);
   g_lastPersist = TimeCurrent();
  }

void LoadRiskState()
  {
   g_dayKey          = (int)GVGetInt("day", (long)TodayKey());
   g_dayStartEquity  = GVGetDouble("dayEq", AccountInfoDouble(ACCOUNT_EQUITY));
   g_peakEquity      = GVGetDouble("peakEq", AccountInfoDouble(ACCOUNT_EQUITY));
   g_tradesToday     = (int)GVGetInt("trades", 0);
   g_killActive      = (GVGetInt("kill", 0) != 0);
   g_dayBlocked      = (GVGetInt("blocked", 0) != 0);
   if(InpResetKillSwitch)
     {
      g_killActive = false;
      g_dayBlocked = false;
      GVSetInt("kill", 0);
      GVSetInt("blocked", 0);
      LogWarn("InpResetKillSwitch=true: persisted kill switch cleared explicitly.");
     }
   if(g_dayKey != TodayKey())
     {
      g_dayKey = TodayKey();
      g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      g_tradesToday = 0;
      g_dayBlocked = false;
     }
   if(!IsFinitePositive(g_peakEquity)) g_peakEquity = AccountInfoDouble(ACCOUNT_EQUITY);
  }

int OnInit()
  {
   g_initialized = false;
   if(InpMagic == 20261205)
     { LogError("InpMagic collides with the gold EA magic. Choose a distinct VOL75 magic."); return INIT_FAILED; }
   if(InpAllowLiveTrading)
     { LogError("InpAllowLiveTrading must remain false; this project is demo-only."); return INIT_FAILED; }
   if(InpAllowDemoOnly && AccountInfoInteger(ACCOUNT_TRADE_MODE) == ACCOUNT_TRADE_MODE_REAL)
     { LogError("REAL account blocked. Attach VOL75 only to a demo account."); return INIT_FAILED; }

   string resolved = "";
   if(!ResolveVol75Symbol(resolved))
     { LogError("Could not resolve a Volatility 75 symbol in Market Watch. Add it first."); return INIT_FAILED; }
   if(resolved != _Symbol)
     { LogError("EA must be attached to the resolved VOL75 symbol '" + resolved + "' (chart is '" + _Symbol + "')."); return INIT_FAILED; }

   g_symbol = resolved;
   SymbolSelect(g_symbol, true);
   g_digits = (int)SymbolInfoInteger(g_symbol, SYMBOL_DIGITS);
   g_point  = SymbolInfoDouble(g_symbol, SYMBOL_POINT);
   g_gvPrefix = "VOL75_" + IntegerToString((long)InpMagic) + "_" + SafeGVToken(g_symbol) + "_";
   g_journalFileName = InpJournalFile;

   string whySpec = "";
   if(!LoadSymbolSpec(g_symbol, g_spec, whySpec))
     { LogError("Invalid VOL75 symbol specification: " + whySpec); return INIT_FAILED; }
   LogSymbolSpec(g_spec);
   LogInfo(StringFormat("Account: login=%I64d currency=%s mode=%s leverage=%I64d balance=%.2f equity=%.2f",
                        AccountInfoInteger(ACCOUNT_LOGIN), AccountInfoString(ACCOUNT_CURRENCY),
                        EnumToString((ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE)),
                        AccountInfoInteger(ACCOUNT_LEVERAGE), AccountInfoDouble(ACCOUNT_BALANCE),
                        AccountInfoDouble(ACCOUNT_EQUITY)));

   InitMoneyScale(g_symbol);
   if(g_moneyScaleVerified) LogInfo(StringFormat("Money scale verified: %s (%s)", DoubleToString(g_moneyScale,2), g_moneyScaleReason));
   else LogWarn("Money scale NOT verified: " + g_moneyScaleReason + ". Entries will be blocked.");

   g_atrHandle = iATR(g_symbol, InpExecTF, InpAtrPeriod);
   if(g_atrHandle == INVALID_HANDLE)
     { LogError("Could not create ATR handle."); return INIT_FAILED; }

   LoadRiskState();
   g_trade.SetExpertMagicNumber(InpMagic);
   g_trade.SetDeviationInPoints((ulong)MathMax(0, InpSlippagePoints));
   g_trade.SetTypeFillingBySymbol(g_symbol);
   g_trade.SetAsyncMode(false);

   if(!InpEnableSMCStrategy && !InpEnableTrendMomentum && !InpEnableMeanReversion &&
      !InpEnableBreakoutReclaim && !InpEnableVolatilityAdaptive && !InpEnableRandomControl)
      LogWarn("No strategy engine is enabled. EA will only manage risk/positions.");

   g_initialized = true;
   LogInfo("Initialized. InpEnableTrading=" + (InpEnableTrading ? "true" : "false") +
           " demoOnly=" + (InpAllowDemoOnly ? "true" : "false") +
           " engineCount=" + IntegerToString((InpEnableSMCStrategy?1:0)+(InpEnableTrendMomentum?1:0)+
                                             (InpEnableMeanReversion?1:0)+(InpEnableBreakoutReclaim?1:0)+
                                             (InpEnableVolatilityAdaptive?1:0)+(InpEnableRandomControl?1:0)));
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   if(g_atrHandle != INVALID_HANDLE)
     { IndicatorRelease(g_atrHandle); g_atrHandle = INVALID_HANDLE; }
   if(g_initialized) SaveRiskState();
   g_initialized = false;
  }

void LogTradeDisabledOnce(const string why)
  {
   datetime bar = iTime(g_symbol, InpExecTF, 0);
   static datetime lastBar = 0;
   if(bar == lastBar) return;
   lastBar = bar;
   LogInfo("Entries blocked: " + why);
  }

void OnTick()
  {
   if(!g_initialized) return;

   ReconcileClosedMeta();
   ManagePositions(g_symbol);
   UpdateDayState();

   if(g_killActive && InpCloseOnKillSwitch)
     {
      CloseAllOurPositions(g_symbol);
      if(TimeCurrent() - g_lastKillCloseAttempt > 30)
        { g_lastKillCloseAttempt = TimeCurrent(); SaveRiskState(); }
     }

   if(TimeCurrent() - g_lastPersist > 30) SaveRiskState();

   string why = "";
   if(!TradingPermitted(why)) { LogTradeDisabledOnce(why); return; }
   if(!IsSessionAllowed(TimeCurrent())) return;
   if(CountOurPositionsOnSymbol(g_symbol) >= InpMaxOpenPositions) return;

   datetime barTime = iTime(g_symbol, InpExecTF, 0);
   if(barTime == g_lastBarTime) return;
   g_lastBarTime = barTime;

   MqlTick tick;
   if(!GetTick(g_symbol, tick)) { LogDecision("skip: no valid tick"); return; }
   if(InpStaleTickSeconds > 0 && TimeCurrent() - tick.time > InpStaleTickSeconds)
     { LogDecision("skip: stale tick"); return; }

   SignalResult sig;
   if(!EvaluateStrategy(g_spec, sig))
     { LogDecision("skip: no strategy signal"); return; }
   if((sig.dir > 0 && !InpAllowLong) || (sig.dir < 0 && !InpAllowShort))
     { LogDecision("skip: direction disabled"); return; }

   double lots = 0.0;
   if(!RiskAllowsNewTrade(g_symbol, sig.dir, sig.entry, sig.sl, lots, why))
     { LogDecision("skip: " + why); return; }

   string sendWhy = "";
   if(!SendSignalOrder(sig, g_symbol, lots, sendWhy))
     { LogError("Entry failed: " + sendWhy); return; }
   SaveRiskState();
   LogTradeEvent(StringFormat("ENTRY %s %s lots=%.8f entry=%.5f sl=%.5f tp=%.5f",
                              sig.engine, (sig.dir>0?"BUY":"SELL"), lots, sig.entry, sig.sl, sig.tp));
  }
