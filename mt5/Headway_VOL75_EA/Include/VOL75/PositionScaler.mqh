//+------------------------------------------------------------------+
//|                                             PositionScaler.mqh   |
//|  Optional capacity scaling. It is inert until an independently    |
//|  validated selection exists.                                      |
//+------------------------------------------------------------------+
#ifndef VOL75_POSITION_SCALER_MQH
#define VOL75_POSITION_SCALER_MQH

#include "MarketData.mqh"

double CapacityMultiplier(const double equity)
  {
   if(!InpUseCapacityScaling || !g_selectionValidated || g_validatedStrategyCount <= 0) return 1.0;
   if(equity < InpCapacityThreshold1) return 1.0;
   if(equity < InpCapacityThreshold2) return 1.25;
   if(equity < InpCapacityThreshold3) return 1.50;
   return 2.00;
  }

double ScaleVolume(const string symbol, const double volume, const double equity)
  {
   // Capacity scaling may permit more independent positions after validation, but it
   // must never multiply a risk-approved volume: doing so would silently exceed the
   // per-trade risk budget. Dynamic monetary growth already comes from CalculateVolume()
   // using current equity, so this function preserves the approved volume.
   if(volume <= 0.0) return 0.0;
   double v = NormalizeVolume(symbol, volume);
   if(v <= 0.0) return 0.0;
   return v;
  }

#endif // VOL75_POSITION_SCALER_MQH
