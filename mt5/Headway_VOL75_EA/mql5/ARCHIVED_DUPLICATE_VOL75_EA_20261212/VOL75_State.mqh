#ifndef VOL75_STATE_MQH
#define VOL75_STATE_MQH

#include <Trade\Trade.mqh>
#include "VOL75_Types.mqh"

CTrade   g_trade;
int      g_atrHandle            = INVALID_HANDLE;
bool     g_initialized          = false;
datetime g_lastBarTime          = 0;
string   g_gvPrefix             = "";
int      g_digits               = 0;
double   g_point                = 0.0;
string   g_journalFileName      = "";
string   g_symbol               = "";

double   g_peakEquity           = 0.0;
double   g_dayStartEquity       = 0.0;
int      g_dayKey               = 0;
int      g_tradesToday          = 0;
bool     g_killActive           = false;
bool     g_dayBlocked           = false;
datetime g_lastRiskPersist      = 0;
datetime g_lastKillCloseAttempt = 0;

TradeMeta g_meta[];

#endif // VOL75_STATE_MQH
