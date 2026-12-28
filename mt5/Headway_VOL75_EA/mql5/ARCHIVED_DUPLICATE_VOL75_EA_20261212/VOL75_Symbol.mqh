#ifndef VOL75_SYMBOL_MQH
#define VOL75_SYMBOL_MQH

#include "VOL75_Inputs.mqh"
#include "VOL75_State.mqh"
#include "VOL75_Utils.mqh"

bool LoadSymbolSpec(const string symbol, SymbolSpec &spec, string &why)
  {
   why = "";
   spec.symbol = symbol;
   spec.digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   spec.point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   spec.tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   spec.tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
   spec.contractSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   spec.volumeMin = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   spec.volumeMax = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   spec.volumeStep = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   spec.spreadPoints = CurrentSpreadPoints(symbol);
   spec.stopsLevel = (long)SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   spec.freezeLevel = (long)SymbolInfoInteger(symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   spec.tradeMode = (long)SymbolInfoInteger(symbol, SYMBOL_TRADE_MODE);

   if(!IsFinitePositive(spec.point) || spec.digits < 0) { why="invalid point/digits"; return false; }
   if(!IsFinitePositive(spec.tickSize)) { why="invalid tick size"; return false; }
   if(!IsFinitePositive(spec.tickValue)) { why="invalid tick value"; return false; }
   if(!IsFinitePositive(spec.contractSize)) { why="invalid contract size"; return false; }
   if(!IsFinitePositive(spec.volumeMin) || !IsFinitePositive(spec.volumeMax) || !IsFinitePositive(spec.volumeStep)) { why="invalid volume limits"; return false; }
   if(spec.volumeMax < spec.volumeMin) { why="volume max < min"; return false; }
   if(spec.tradeMode == SYMBOL_TRADE_MODE_DISABLED) { why="symbol trade disabled"; return false; }
   if(spec.tradeMode == SYMBOL_TRADE_MODE_CLOSEONLY) { why="symbol close-only"; return false; }
   return true;
  }

bool SymbolAllowsDirection(const string symbol, const int dir)
  {
   long mode = SymbolInfoInteger(symbol, SYMBOL_TRADE_MODE);
   if(mode == SYMBOL_TRADE_MODE_LONGONLY && dir < 0) return false;
   if(mode == SYMBOL_TRADE_MODE_SHORTONLY && dir > 0) return false;
   return true;
  }

void LogSymbolSpec(const SymbolSpec &s)
  {
   LogInfo(StringFormat("Resolved symbol: %s | digits=%d point=%.10f tickSize=%.10f tickValue=%.10f contract=%.10f",
                        s.symbol, s.digits, s.point, s.tickSize, s.tickValue, s.contractSize));
   LogInfo(StringFormat("Volume min=%.8f max=%.8f step=%.8f | spread=%.1f pts | stops=%ld freeze=%ld tradeMode=%ld",
                        s.volumeMin, s.volumeMax, s.volumeStep, s.spreadPoints, s.stopsLevel, s.freezeLevel, s.tradeMode));
  }

#endif // VOL75_SYMBOL_MQH
