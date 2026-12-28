//+------------------------------------------------------------------+
//|                                                   SMC_State.mqh |
//|  Process-wide state. Kept deliberately small and explicit.        |
//+------------------------------------------------------------------+
#ifndef SMC_STATE_MQH
#define SMC_STATE_MQH

#include <Trade\Trade.mqh>
#include "SMC_Types.mqh"

//--- Terminal / symbol
CTrade   g_trade;
int      g_atrHandle            = INVALID_HANDLE;
bool     g_initialized          = false;
datetime g_lastBarTime          = 0;
string   g_gvPrefix             = "";
int      g_digits               = 0;
double   g_point                = 0.0;
string   g_journalFileName      = "";

//--- Account-level survival state (persisted through global variables)
double   g_peakEquity           = 0.0;
double   g_dayStartEquity       = 0.0;
int      g_dayKey               = 0;
int      g_tradesToday          = 0;
bool     g_killActive           = false;
bool     g_dayBlocked           = false;
datetime g_lastRiskPersist      = 0;
datetime g_lastKillCloseAttempt = 0;

//--- Open-trade metadata, keyed by position identifier
TradeMeta g_meta[];

//--- News-filter cache and optional CSV data
bool     g_newsCsvLoaded        = false;
bool     g_newsCsvLoadFailed    = false;
string   g_newsCsvLoadedName    = "";
datetime g_newsTimes[];
string   g_newsCurrencies[];
bool     g_newsCalendarWarned   = false;
datetime g_newsCacheTime        = 0;
bool     g_newsCacheBlocked     = false;
bool     g_newsCacheUnavailable = false;
string   g_newsCacheReason      = "";

#endif // SMC_STATE_MQH
//+------------------------------------------------------------------+
