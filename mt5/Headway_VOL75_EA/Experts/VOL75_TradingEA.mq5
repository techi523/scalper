//+------------------------------------------------------------------+
//|                                             VOL75_TradingEA.mq5  |
//|  Headway VOL_75 research/trading EA. Demo-only; master switch OFF.|
//|  No strategy is enabled unless a validated selection is provided. |
//+------------------------------------------------------------------+
#property copyright "Headway VOL75 research"
#property version   "1.00"
#property strict

#include "..\\Include\\VOL75\\EntryEngine.mqh"
#include "..\\Include\\VOL75\\ExitEngine.mqh"
#include "..\\Include\\VOL75\\TradeLogger.mqh"

datetime g_lastBarTime = 0;
datetime g_lastInstanceTouch = 0;
string   g_instanceName = "";
bool     g_initOk = false;
bool     g_lockOwned = false;
bool     g_jsonValueQuoted = false;
double   g_lockToken = 0.0;

ENUM_STRATEGY_ID StrategyIdFromName(const string name)
  {
   string n = name;
   StringToLower(n);
   if(n == "trend") return STRATEGY_TREND;
   if(n == "pullback") return STRATEGY_PULLBACK;
   if(n == "breakout") return STRATEGY_BREAKOUT;
   if(n == "meanrev" || n == "mean_reversion") return STRATEGY_MEANREV;
   if(n == "priceaction" || n == "price_action") return STRATEGY_PRICEACTION;
   if(n == "liquidity") return STRATEGY_LIQUIDITY;
   return STRATEGY_NONE;
  }

ENUM_VOL75_STRATEGY_MODE ModeFromName(const string mode)
  {
   string m = mode;
   StringToLower(m);
   if(m == "both" || m == "long_short") return STRATEGY_BOTH;
   if(m == "buy_only" || m == "long") return STRATEGY_BUY_ONLY;
   if(m == "sell_only" || m == "short") return STRATEGY_SELL_ONLY;
   if(m == "auto") return STRATEGY_AUTO;
   return STRATEGY_DISABLED;
  }

bool JsonSkipWs(const string txt, int &pos)
  {
   int len = StringLen(txt);
   while(pos < len && (txt[pos] == ' ' || txt[pos] == '\t' || txt[pos] == '\r' || txt[pos] == '\n')) pos++;
   return pos < len;
  }

bool JsonPrevNonWsChar(const string txt, int pos, int &ch)
  {
   ch = -1;
   while(pos >= 0)
     {
      pos--;
      if(pos < 0) return false;
      if(txt[pos] == ' ' || txt[pos] == '\t' || txt[pos] == '\r' || txt[pos] == '\n') continue;
      ch = (int)txt[pos];
      return true;
     }
   return false;
  }

int JsonCountKey(const string txt, const string key)
  {
   int count = 0;
   string token = "\"" + key + "\"";
   int pos = StringFind(txt, token);
   while(pos >= 0)
     {
      int prev = -1;
      if(JsonPrevNonWsChar(txt, pos, prev) && (prev == '{' || prev == ',')) count++;
      pos = StringFind(txt, token, pos + StringLen(token));
     }
   return count;
  }

bool JsonGetRaw(const string txt, const string key, string &raw)
  {
   raw = "";
   g_jsonValueQuoted = false;
   string token = "\"" + key + "\"";
   int pos = StringFind(txt, token);
   while(pos >= 0)
     {
      int prev = -1;
      if(!JsonPrevNonWsChar(txt, pos, prev)) break;
      if(prev == '{' || prev == ',') break;
      pos = StringFind(txt, token, pos + StringLen(token));
     }
   if(pos < 0) return false;
   int colon = StringFind(txt, ":", pos + StringLen(token));
   if(colon < 0) return false;
   int start = colon + 1;
   if(!JsonSkipWs(txt, start)) return false;
   int len = StringLen(txt);
   if(start >= len) return false;
   if(txt[start] == '"')
      {
       g_jsonValueQuoted = true;
       int q = start + 1;
       while(q < len)
         {
          if(txt[q] == '\\') { q += 2; continue; }
          if(txt[q] == '"') break;
          q++;
         }
       if(q >= len) return false;
       raw = StringSubstr(txt, start + 1, q - start - 1);
       return true;
      }
   g_jsonValueQuoted = false;
   int end = start;
   while(end < len && txt[end] != ',' && txt[end] != '}' && txt[end] != ']' &&
         txt[end] != ' ' && txt[end] != '\t' && txt[end] != '\r' && txt[end] != '\n') end++;
   raw = StringSubstr(txt, start, end - start);
   return true;
  }

bool JsonGetBool(const string txt, const string key, bool &value)
  {
   string raw = "";
   if(!JsonGetRaw(txt, key, raw)) return false;
   if(g_jsonValueQuoted) return false;
   if(raw == "true") { value = true; return true; }
   if(raw == "false") { value = false; return true; }
   return false;
  }

bool JsonGetString(const string txt, const string key, string &value)
  {
   value = "";
   string raw = "";
   if(!JsonGetRaw(txt, key, raw)) return false;
   if(!g_jsonValueQuoted) return false;
   value = raw;
   return true;
  }

bool JsonGetStringOptional(const string txt, const string key, string &value)
  {
   value = "";
   if(JsonCountKey(txt, key) == 0) return false;
   return JsonGetString(txt, key, value);
  }

bool JsonHasValidated(const string txt)
  {
   int cValidated = JsonCountKey(txt, "validated");
   int cStatus = JsonCountKey(txt, "status");
   int cSelected = JsonCountKey(txt, "selected_strategy");
   int cSha = JsonCountKey(txt, "data_sha256");
   int cMode = JsonCountKey(txt, "selected_mode");
   int cSource = JsonCountKey(txt, "source_data");
   if(cValidated != 1) { PrintFormat("VOL75 selection invalid: validated key count=%d", cValidated); return false; }
   if(cStatus != 1) { PrintFormat("VOL75 selection invalid: status key count=%d", cStatus); return false; }
   if(cSelected != 1) { PrintFormat("VOL75 selection invalid: selected_strategy key count=%d", cSelected); return false; }
   if(cSha != 1) { PrintFormat("VOL75 selection invalid: data_sha256 key count=%d", cSha); return false; }
   if(cMode != 1) { PrintFormat("VOL75 selection invalid: selected_mode key count=%d", cMode); return false; }
   if(cSource != 1) { PrintFormat("VOL75 selection invalid: source_data key count=%d", cSource); return false; }
   bool validated = false;
   bool gotValidated = JsonGetBool(txt, "validated", validated);
   if(!gotValidated || !validated)
     {
      PrintFormat("VOL75 selection invalid: validated parsed=%s value=%s quoted=%s",
                  (gotValidated ? "true" : "false"), (validated ? "true" : "false"),
                  (g_jsonValueQuoted ? "true" : "false"));
      return false;
     }
   string status = "";
   bool gotStatus = JsonGetString(txt, "status", status);
   if(!gotStatus || StringCompare(status, "VALIDATED") != 0)
     {
      PrintFormat("VOL75 selection invalid: status parsed=%s value='%s'", (gotStatus ? "true" : "false"), status);
      return false;
     }
   string selected = "";
   bool gotSelected = JsonGetString(txt, "selected_strategy", selected);
   if(!gotSelected || StringLen(selected) == 0 || selected == "null" || selected == "None")
     {
      PrintFormat("VOL75 selection invalid: selected_strategy parsed=%s value='%s'", (gotSelected ? "true" : "false"), selected);
      return false;
     }
   string mode = "";
   bool gotMode = JsonGetString(txt, "selected_mode", mode);
   if(!gotMode || StringLen(mode) == 0)
     {
      PrintFormat("VOL75 selection invalid: selected_mode parsed=%s value='%s'", (gotMode ? "true" : "false"), mode);
      return false;
     }
   string sourceData = "";
   bool gotSource = JsonGetString(txt, "source_data", sourceData);
   if(!gotSource || StringLen(sourceData) == 0)
     {
      PrintFormat("VOL75 selection invalid: source_data parsed=%s value='%s'", (gotSource ? "true" : "false"), sourceData);
      return false;
     }
   string sha = "";
   bool gotSha = JsonGetString(txt, "data_sha256", sha);
   if(!gotSha || StringLen(sha) != 64)
     {
      PrintFormat("VOL75 selection invalid: data_sha256 parsed=%s len=%d value='%s'",
                  (gotSha ? "true" : "false"), StringLen(sha), sha);
      return false;
     }
   for(int i = 0; i < StringLen(sha); i++)
     {
      if(StringFind("0123456789abcdefABCDEF", StringSubstr(sha, i, 1)) < 0)
        {
         PrintFormat("VOL75 selection invalid: data_sha256 non-hex at %d", i);
         return false;
        }
     }
   return true;
  }

string JsonSelectedStrategy(const string txt)
  {
   string value = "";
   if(!JsonGetString(txt, "selected_strategy", value)) return "";
   if(StringLen(value) == 0 || StringFind(value, "null") >= 0) return "";
   return value;
  }

ENUM_STRATEGY_ID StrategyIdFromNameOrCombined(const string selected, bool &combined)
  {
   combined = false;
   string s = selected;
   StringToLower(s);
   if(s == "combined") { combined = true; return STRATEGY_NONE; }
   return StrategyIdFromName(selected);
  }

bool ComputeFileSha256(const string path, string &hex)
  {
   hex = "";
   if(StringLen(path) == 0) return false;
   bool localFile = FileIsExist(path);
   bool commonFile = FileIsExist(path, FILE_COMMON);
   if(!localFile && !commonFile) return false;
   int flags = FILE_READ | FILE_BIN;
   if(!localFile && commonFile) flags |= FILE_COMMON;
   int h = FileOpen(path, flags);
   if(h == INVALID_HANDLE) return false;
   ulong fileSize = FileSize(h);
   if(fileSize > 100000000)
     {
      FileClose(h);
      return false;
     }
   int size = (int)fileSize;
   uchar data[];
   ArrayResize(data, size);
   if(size > 0) FileReadArray(h, data, 0, size);
   FileClose(h);
   uchar key[];
   uchar digest[];
   int n = CryptEncode(CRYPT_HASH_SHA256, data, key, digest);
   if(n <= 0 || ArraySize(digest) == 0) return false;
   string digits = "0123456789abcdef";
   for(int i = 0; i < ArraySize(digest); i++)
     {
      int hi = ((int)digest[i]) / 16;
      int lo = ((int)digest[i]) % 16;
      hex += StringSubstr(digits, hi, 1);
      hex += StringSubstr(digits, lo, 1);
     }
   return (StringLen(hex) == 64);
  }

bool VerifySelectionDataHash(const string txt, const string sha)
  {
   string sourceData = "";
   if(!JsonGetString(txt, "source_data", sourceData) || StringLen(sourceData) == 0)
      {
       Print("VOL75 selection is missing source_data for data_sha256 verification");
       return false;
      }
   string actualSha = "";
   if(!ComputeFileSha256(sourceData, actualSha))
      {
       string baseName = sourceData;
       int start = 0;
       int len = StringLen(baseName);
       for(int i = 0; i < len; i++)
         {
          if(baseName[i] == '\\' || baseName[i] == '/') start = i + 1;
         }
       if(start > 0) baseName = StringSubstr(baseName, start);
       if(!ComputeFileSha256(baseName, actualSha))
          {
           PrintFormat("VOL75 cannot read source data for data_sha256 verification: %s", sourceData);
           return false;
          }
      }
   if(StringCompare(actualSha, sha, false) != 0)
      {
       PrintFormat("VOL75 data_sha256 mismatch: expected %s actual %s", sha, actualSha);
       return false;
      }
   return true;
  }

bool LoadSelection()
  {
   g_selectionValidated = false;
   g_validatedStrategyCount = 0;
   g_selectedStrategy = STRATEGY_NONE;
   g_selectedCombined = false;
   g_selectedMode = STRATEGY_DISABLED;
   if(!InpAutoSelectStrategy) return true;
   bool localSelection = FileIsExist(InpSelectionFile);
   bool commonSelection = FileIsExist(InpSelectionFile, FILE_COMMON);
   if(!localSelection && !commonSelection)
      {
       PrintFormat("VOL75 selection file not found: %s", InpSelectionFile);
       return false;
      }
   int flags = FILE_READ | FILE_TXT | FILE_ANSI;
   if(!localSelection && commonSelection) flags |= FILE_COMMON;
   int h = FileOpen(InpSelectionFile, flags);
   if(h == INVALID_HANDLE) { Print("VOL75 cannot open selection file"); return false; }
   string txt = FileReadString(h, (int)FileSize(h));
   FileClose(h);
   if(!JsonHasValidated(txt))
      {
       PrintFormat("VOL75 selection is not validated: %s", txt);
       return false;
      }
   string sha = "";
   if(!JsonGetString(txt, "data_sha256", sha) || !VerifySelectionDataHash(txt, sha))
      return false;
   if(JsonCountKey(txt, "selected_mode") != 1)
      {
       Print("VOL75 selection has duplicate or missing selected_mode");
       return false;
      }
   string modeText = "";
   if(!JsonGetString(txt, "selected_mode", modeText))
      {
       Print("VOL75 selection is missing selected_mode");
       return false;
      }
   ENUM_VOL75_STRATEGY_MODE mode = ModeFromName(modeText);
   if(mode == STRATEGY_DISABLED)
      {
       PrintFormat("VOL75 selection mode is missing or disabled: %s", modeText);
       return false;
      }
   string selected = JsonSelectedStrategy(txt);
   bool combined = false;
   ENUM_STRATEGY_ID id = StrategyIdFromNameOrCombined(selected, combined);
   if(!combined && id == STRATEGY_NONE)
      {
       PrintFormat("VOL75 selection has no usable selected_strategy: %s", selected);
       return false;
      }
   // Assign shared selection state only after every field has validated.
   g_selectedCombined = combined;
   g_selectedStrategy = id;
   g_validatedStrategyCount = combined ? 6 : 1;
   g_selectedMode = mode;
   g_selectionValidated = true;
   PrintFormat("VOL75 validated selection loaded: %s combined=%s mode=%s", selected, (combined ? "true" : "false"), StrategyModeName(g_selectedMode));
   return true;
  }

bool AcquireSingleInstance()
  {
   if(MQLInfoInteger(MQL_TESTER)) return true;
   if(!InpSingleInstance) return true;
   g_instanceName = "VOL75_INSTANCE_" + IntegerToString((long)InpMagic);
   string timeName = g_instanceName + "_time";
   g_lockOwned = false;
   g_lockToken = 0.0;
   datetime now = TimeLocal();
   bool claimed = false;
   double previousValue = (GlobalVariableCheck(g_instanceName) ? GlobalVariableGet(g_instanceName) : 0.0);
   datetime last = 0;
   if(GlobalVariableCheck(timeName)) last = (datetime)GlobalVariableGet(timeName);
   else if(previousValue > 0.0 && previousValue < 4102444800.0) last = (datetime)previousValue; // legacy timestamp lock
   if(last > 0 && (now - last) < 120)
      {
       PrintFormat("VOL75 single-instance lock is active (last touch %s)", TimeToString(last));
       g_instanceName = "";
       return false;
      }
   // Per-instance token value + separate timestamp value. GlobalVariableSetOnCondition
   // atomically claims the lock; only the current owner's token may delete it.
   long tokenBase = ((long)now * 1000L) + (long)MathRand();
   if(tokenBase <= 0) tokenBase = 1;
   g_lockToken = (double)tokenBase;
   if(GlobalVariableCheck(g_instanceName))
      claimed = GlobalVariableSetOnCondition(g_instanceName, g_lockToken, previousValue);
   else
      claimed = GlobalVariableSetOnCondition(g_instanceName, g_lockToken, 0.0);
   if(!claimed)
      {
       Print("VOL75 single-instance lock claim failed; another instance owns it");
       g_instanceName = ""; g_lockToken = 0.0;
       return false;
      }
   GlobalVariableSet(timeName, (double)now);
   g_lastInstanceTouch = now;
   g_lockOwned = true;
   return true;
  }

void ReleaseSingleInstance()
  {
   if(g_lockOwned && g_instanceName != "")
     {
      string timeName = g_instanceName + "_time";
      bool owner = false;
      if(GlobalVariableCheck(g_instanceName))
        {
         double current = GlobalVariableGet(g_instanceName);
         owner = (MathAbs(current - g_lockToken) < 0.5);
        }
      if(owner)
        {
         GlobalVariableDel(g_instanceName);
         if(GlobalVariableCheck(timeName)) GlobalVariableDel(timeName);
        }
      else Print("VOL75 lock release skipped; this instance is not current owner");
      g_lockOwned = false; g_lockToken = 0.0;
     }
  }

void TouchSingleInstance()
  {
   if(!g_lockOwned || g_instanceName == "" || MQLInfoInteger(MQL_TESTER)) return;
   datetime now = TimeLocal();
   if(now - g_lastInstanceTouch < 5) return;
   g_lastInstanceTouch = now;
   GlobalVariableSet(g_instanceName + "_time", (double)now);
  }

string MaskLogin(const long login)
  {
   string s = IntegerToString(login);
   if(StringLen(s) <= 4) return s;
   return StringSubstr(s, StringLen(s) - 3, 3);
  }

void LogInitialDiagnostics()
  {
   PrintFormat("VOL75 account=%s ccy=%s balance=%.2f equity=%.2f leverage=%I64d demoOnly=%s",
               MaskLogin(g_account.login), g_account.currency, g_account.balance, g_account.equity,
               g_account.leverage, (InpAllowDemoOnly ? "true" : "false"));
   PrintFormat("VOL75 symbol=%s", InstrumentSummary());
   PrintFormat("VOL75 moneyScale=%.1f verified=%s reason=%s",
               g_moneyScale, (g_moneyScaleVerified ? "true" : "false"), g_moneyScaleReason);
   PrintFormat("VOL75 feasibility=%s budget=%.4f minLotRisk=%.4f (%.2f%%) margin=%.4f reason=%s",
               (g_feasibility.feasible ? "true" : "false"), g_feasibility.riskBudget,
               g_feasibility.minLotRisk, g_feasibility.minLotRiskPct,
               g_feasibility.minLotMargin, g_feasibility.reason);
   PrintFormat("VOL75 risk=%s", RiskSummary());
  }

 int OnInit()
   {
    g_initOk = false;
    g_lockOwned = false;
    string why = "";
    if(!AcquireSingleInstance()) return INIT_FAILED;
    if(!ValidateInputs(why))
      {
       PrintFormat("VOL75 input validation failed: %s", why);
       ReleaseSingleInstance();
       return INIT_FAILED;
      }
    if(!InitInstrument(why))
      {
       PrintFormat("VOL75 init failed: %s", why);
       ReleaseSingleInstance();
       return INIT_FAILED;
      }
    InitRiskState(false);
    MqlRates initRates[];
    double atr = 0.0;
    if(LoadRates(g_resolvedSymbol, InpExecTF, 120, initRates))
       atr = AtrAt(initRates, InpAtrPeriod, 1);
    g_feasibility = EvaluateFeasibility(MathMax(atr * InpAtrStopMult, g_spec.point * 200.0),
                                        g_spec.spreadPoints);
    LoadSelection();
    LogInitialDiagnostics();
    if(InpEnableTrading)
      {
       if(!TradingPermittedRisk(why))
         {
          PrintFormat("VOL75 trading requested but blocked: %s", why);
          ReleaseSingleInstance();
          return INIT_FAILED;
         }
       if(InpRequireValidatedSelection && !g_selectionValidated)
         {
          Print("VOL75 trading requested but no validated selection; refusing initialization");
          ReleaseSingleInstance();
          return INIT_FAILED;
         }
       if(EffectiveStrategyMode() == STRATEGY_DISABLED)
         {
          Print("VOL75 trading requested but strategy mode is disabled");
          ReleaseSingleInstance();
          return INIT_FAILED;
         }
      }
    LoadMetaState();
    JournalHeader();
    InitRiskState(true);
    g_initOk = true;
    return INIT_SUCCEEDED;
   }

void OnDeinit(const int reason)
   {
    if(g_initOk)
      {
       SaveMetaState();
       SaveRiskState();
       ReleaseSingleInstance();
      }
    else
      {
       PrintFormat("VOL75 deinit after failed initialization; state save skipped reason=%d", reason);
       ReleaseSingleInstance();
      }
    PrintFormat("VOL75 deinit reason=%d", reason);
   }

void OnTick()
  {
   if(!g_initOk) return;
   TouchSingleInstance();
   RefreshRiskState();
   if(g_killSwitch)
     {
      if(InpCloseOnKillSwitch) CloseAllOurPositions(g_resolvedSymbol);
      return;
     }
   ManageExits(g_resolvedSymbol);
   if(!InpEnableTrading) return;
   string why = "";
   if(!TradingPermittedRisk(why)) return;
   if(InpRequireValidatedSelection && !g_selectionValidated) return;
   datetime bar = iTime(g_resolvedSymbol, InpExecTF, 1);
   if(bar == 0 || bar == g_lastBarTime) return;

   Signal sig;
   ENUM_STRATEGY_ID only = g_selectedStrategy;
   if(!FindSignal(g_resolvedSymbol, only, sig, why))
     {
      if(InpLogLevel >= LOG_ALL) PrintFormat("VOL75 no signal: %s", why);
      g_lastBarTime = bar;
      return;
     }
   g_lastBarTime = bar;
   LogSignal(sig);
   if(InpLogLevel >= LOG_SETUPS)
      PrintFormat("VOL75 signal %s dir=%d entry=%.6f sl=%.6f tp=%.6f rr=%.2f score=%.1f",
                  sig.engineName, sig.dir, sig.entry, sig.sl, sig.tp, sig.rr, sig.score.total);
   RiskDecision decision;
   if(!RiskAllowsSignal(g_resolvedSymbol, sig, decision))
     {
      LogRiskReject(sig, decision.reason);
      if(InpLogLevel >= LOG_TRADES) PrintFormat("VOL75 risk reject: %s", decision.reason);
      return;
     }
   string sendWhy = "";
   bool ok = SendSignalOrder(sig, g_resolvedSymbol, decision.volume, sendWhy);
   LogOrderResult(sig, decision, ok, sendWhy);
   if(ok)
      PrintFormat("VOL75 order opened volume=%.4f risk=%.4f", decision.volume, decision.riskMoney);
   else
      PrintFormat("VOL75 order failed: %s", sendWhy);
  }

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
      LogClosedDeal(trans.deal);
  }

double OnTester()
  {
   return 0.0;
  }
