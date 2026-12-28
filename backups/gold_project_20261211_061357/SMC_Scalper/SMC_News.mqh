//+------------------------------------------------------------------+
//|                                                    SMC_News.mqh  |
//|  High-impact news blackout.                                      |
//|                                                                  |
//|  Live: uses the MT5 economic calendar. If the calendar cannot be  |
//|  read, the EA FAILS CLOSED for new entries (safer than trading    |
//|  blind through news) and raises an alert once.                   |
//|  Tester: the MT5 calendar is not exposed by the Strategy Tester.  |
//|  Use InpNewsCsvFile for a reproducible news file, otherwise the   |
//|  backtest has NO news filter and is optimistic (documented).      |
//+------------------------------------------------------------------+
#ifndef SMC_NEWS_MQH
#define SMC_NEWS_MQH

#include "SMC_Inputs.mqh"
#include "SMC_State.mqh"
#include "SMC_Utils.mqh"

//+------------------------------------------------------------------+
//| Currency filter for this symbol.                                 |
//+------------------------------------------------------------------+
bool NewsCurrencyMatches(const string currency)
  {
   if(currency == "" || StringCompare(currency, "ALL", false) == 0)
      return true;
   string base  = SymbolInfoString(_Symbol, SYMBOL_CURRENCY_BASE);
   string quote = SymbolInfoString(_Symbol, SYMBOL_CURRENCY_PROFIT);
   if(base != "" && StringCompare(currency, base, false) == 0)
      return true;
   if(quote != "" && StringCompare(currency, quote, false) == 0)
      return true;
   return false;
  }

//+------------------------------------------------------------------+
//| Optional CSV fallback. Format, one event per line:               |
//|   2026.12.05 14:30,USD                                           |
//|   2026.12.05 14:30,EUR,HIGH                                      |
//| Lines starting with # are ignored. A missing currency means ALL.  |
//+------------------------------------------------------------------+
bool LoadNewsCsv(const bool commonFolder)
  {
   if(InpNewsCsvFile == "")
      return false;

   int flags = FILE_READ | FILE_TXT | FILE_ANSI;
   if(commonFolder)
      flags |= FILE_COMMON;

   int handle = FileOpen(InpNewsCsvFile, flags);
   if(handle == INVALID_HANDLE)
     {
      if(!g_newsCsvLoadFailed)
        {
         g_newsCsvLoadFailed = true;
         LogError(StringFormat("News CSV '%s' could not be opened (error %d). News filter falls back to the live calendar.",
                               InpNewsCsvFile, GetLastError()));
        }
      return false;
     }

   ArrayResize(g_newsTimes, 0);
   ArrayResize(g_newsCurrencies, 0);
   int count = 0;
   int malformed = 0;

   while(!FileIsEnding(handle))
     {
      string line = FileReadString(handle);
      StringTrimLeft(line);
      StringTrimRight(line);
      if(line == "" || StringGetCharacter(line, 0) == '#')
         continue;

      string parts[];
      int nParts = StringSplit(line, ',', parts);
      if(nParts < 1)
         continue;

      StringTrimLeft(parts[0]);
      StringTrimRight(parts[0]);
      datetime eventTime = StringToTime(parts[0]);
      if(eventTime <= 0)
        {
         malformed++;
         continue;
        }

      string currency = "ALL";
      if(nParts >= 2)
        {
         StringTrimLeft(parts[1]);
         StringTrimRight(parts[1]);
         if(parts[1] != "")
            currency = parts[1];
        }

      ArrayResize(g_newsTimes, count + 1);
      ArrayResize(g_newsCurrencies, count + 1);
      g_newsTimes[count]      = eventTime;
      g_newsCurrencies[count] = currency;
      count++;
     }
   FileClose(handle);

   if(count == 0)
     {
      g_newsCsvLoaded     = false;
      g_newsCsvLoadFailed = true;
      g_newsCsvLoadedName = "";
      LogError(StringFormat("News CSV '%s' contains no valid events (%d malformed line(s)). "
                            "The file is treated as failed; live entries remain fail-closed.",
                            InpNewsCsvFile, malformed));
      return false;
     }

   g_newsCsvLoaded     = true;
   g_newsCsvLoadFailed = false;
   g_newsCsvLoadedName = InpNewsCsvFile;
   LogTradeEvent(StringFormat("Loaded %d news events from CSV '%s' (%d malformed line(s) ignored).",
                              count, InpNewsCsvFile, malformed));
   return true;
  }

void NewsInit()
  {
   if(!InpUseNewsFilter)
      return;

   g_newsCsvLoaded     = false;
   g_newsCsvLoadFailed = false;
   g_newsCsvLoadedName = "";
   g_newsCacheTime     = 0;
   g_newsCacheBlocked  = false;
   g_newsCacheUnavailable = false;
   g_newsCacheReason   = "";
   ArrayResize(g_newsTimes, 0);
   ArrayResize(g_newsCurrencies, 0);

   if(InpNewsCsvFile != "")
      LoadNewsCsv(InpNewsCsvIsCommon);

   if(IsTester() && !g_newsCsvLoaded)
      LogError("Strategy Tester has no news calendar/CSV. New entries will be BLOCKED "
               "(fail-closed). Supply InpNewsCsvFile or set InpUseNewsFilter=false for "
               "a deliberately technical-only test.");
  }

//+------------------------------------------------------------------+
//| CSV blackout check.                                              |
//+------------------------------------------------------------------+
bool CsvBlackout(const datetime now, const string windowReason, string &why)
  {
   if(!g_newsCsvLoaded)
      return false;

   long windowSec = (long)InpNewsWindowMinutes * 60;
   for(int i = 0; i < ArraySize(g_newsTimes); i++)
     {
      if(!NewsCurrencyMatches(g_newsCurrencies[i]))
         continue;
      long diff = (long)g_newsTimes[i] - (long)now;
      if(diff < 0)
         diff = -diff;
      if(diff <= windowSec)
        {
         why = StringFormat("%s: CSV news %s %s (%s)",
                            windowReason,
                            TimeToString(g_newsTimes[i], TIME_DATE | TIME_MINUTES),
                            g_newsCurrencies[i], "high-impact");
         return true;
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
//| Live calendar blackout check with a small cache.                 |
//+------------------------------------------------------------------+
bool CalendarBlackout(const datetime now, string &why, bool &unavailable)
  {
   unavailable = false;
   if(IsTester())
     {
      unavailable = true;
      return false;
     }

   if(g_newsCacheTime > 0 && (long)(now - g_newsCacheTime) <= (long)InpNewsCacheSeconds)
     {
      unavailable = g_newsCacheUnavailable;
      why = g_newsCacheReason;
      return g_newsCacheBlocked;
     }

   long windowSec = (long)InpNewsWindowMinutes * 60;
   datetime from = (datetime)((long)now - windowSec);
   datetime to   = (datetime)((long)now + windowSec);

   MqlCalendarValue values[];
   ResetLastError();
   int n = CalendarValueHistory(values, from, to, NULL, NULL);
   if(n < 0)
     {
      int err = GetLastError();
      if(!g_newsCalendarWarned)
        {
         g_newsCalendarWarned = true;
         LogError(StringFormat("Economic calendar unavailable (error %d). "
                               "Live trading is blocked until calendar access recovers or a news CSV is supplied.", err));
         if(!IsTester())
            Alert("SMC EA: economic calendar unavailable - new entries blocked (fail-closed).");
        }
      unavailable = true;
      g_newsCacheTime = now;
      g_newsCacheBlocked = false;
      g_newsCacheUnavailable = true;
      g_newsCacheReason = "economic calendar unavailable";
      return false;
     }

   g_newsCalendarWarned = false;
   g_newsCacheUnavailable = false;
   string blockedReason = "";
   bool blocked = false;
   bool metadataFailed = false;

   for(int i = 0; i < n; i++)
     {
      MqlCalendarEvent event;
      if(!CalendarEventById(values[i].event_id, event))
        {
         metadataFailed = true;
         continue;
        }
      if(event.importance != CALENDAR_IMPORTANCE_HIGH)
         continue;

      MqlCalendarCountry country;
      if(!CalendarCountryById(event.country_id, country))
        {
         metadataFailed = true;
         continue;
        }
      if(!NewsCurrencyMatches(country.currency))
         continue;

      long diff = (long)values[i].time - (long)now;
      if(diff < 0)
         diff = -diff;
      if(diff > windowSec)
         continue;

      blocked = true;
      blockedReason = StringFormat("high-impact news %s (%s) at %s, window +/- %d min",
                                   event.name, country.currency,
                                   TimeToString(values[i].time, TIME_DATE | TIME_MINUTES),
                                   InpNewsWindowMinutes);
      break;
     }

   //--- If any calendar event/country metadata cannot be resolved we cannot
   //--- prove the window is safe. Fail closed instead of silently trading.
   if(metadataFailed && !blocked)
     {
      g_newsCacheTime        = now;
      g_newsCacheBlocked     = false;
      g_newsCacheUnavailable = true;
      g_newsCacheReason      = "economic calendar metadata unavailable";
      why = g_newsCacheReason;
      return false;
     }

   g_newsCacheTime   = now;
   g_newsCacheBlocked = blocked;
   g_newsCacheReason  = blockedReason;
   why = blockedReason;
   return blocked;
  }

//+------------------------------------------------------------------+
//| Public gate. Returns true only when entries must be blocked.     |
//------------------------------------------------------------------+
bool IsNewsBlackout(const datetime now, string &why)
  {
   why = "";
   if(!InpUseNewsFilter)
      return false;

   //--- a configured CSV is mandatory evidence. If it cannot be loaded, do
   //--- not silently fall back to "no news filter".
   if(InpNewsCsvFile != "")
     {
      if(!g_newsCsvLoaded && !g_newsCsvLoadFailed)
         LoadNewsCsv(InpNewsCsvIsCommon);
      if(!g_newsCsvLoaded)
        {
         why = "configured news CSV could not be loaded (fail-closed)";
         return true;
        }
     }

   if(CsvBlackout(now, "news window", why))
      return true;

   //--- The Strategy Tester does not expose the live calendar. A CSV is the
   //--- only reliable tester evidence; without it, refuse to pretend the
   //--- test is news-safe.
   if(IsTester())
     {
      if(!g_newsCsvLoaded)
        {
         why = "Strategy Tester has no news calendar or CSV (fail-closed; "
               "supply InpNewsCsvFile or set InpUseNewsFilter=false for a "
               "technical-only test)";
         return true;
        }
      return false;
     }

   bool unavailable = false;
   if(CalendarBlackout(now, why, unavailable))
      return true;

   //--- Calendar outages and metadata failures are never overridden by a CSV;
   //--- CSV events are checked above, but they cannot prove the live calendar
   //--- is complete. Fail closed for entries.
   if(unavailable)
     {
      why = "economic calendar unavailable or incomplete (fail-closed)";
      return true;
     }

   return false;
  }

#endif // SMC_NEWS_MQH
//+------------------------------------------------------------------+
