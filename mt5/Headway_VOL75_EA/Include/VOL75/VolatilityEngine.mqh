//+------------------------------------------------------------------+
//|                                             VolatilityEngine.mqh |
//|  ATR, Bollinger width, standard deviation, realized and rolling  |
//|  volatility plus a percentile-based environment classification.   |
//+------------------------------------------------------------------+
#ifndef VOL75_VOLATILITY_ENGINE_MQH
#define VOL75_VOLATILITY_ENGINE_MQH

#include "MarketData.mqh"

double BollingerWidthAt(const MqlRates &r[], const int period, const double k, const int shift)
  {
   double mean = SmaAt(r, period, shift);
   double sd = StdDevAt(r, period, shift);
   if(!IsFinitePositive(mean) || !IsFinitePositive(sd)) return 0.0;
   return (2.0 * k * sd) / mean;
  }

void AnalyzeVolatility(const string symbol, const ENUM_TIMEFRAMES tf, VolatilityState &v)
  {
   int need = MathMax(260, InpVolLookback + 40);
   MqlRates r[];
   if(!LoadRates(symbol, tf, need, r)) return;
   v.atr = AtrAt(r, InpAtrPeriod, 1);
   v.stdDev = StdDevAt(r, 20, 1);
   v.bbWidth = BollingerWidthAt(r, 20, 2.0, 1);
   v.realizedVol = RealizedVolatility(r, 30, 1);
   v.rollingVol = RealizedVolatility(r, 10, 1);
   double atrHist[];
   ArrayResize(atrHist, InpVolLookback);
   for(int i = 0; i < InpVolLookback; i++) atrHist[i] = AtrAt(r, InpAtrPeriod, i + 1);
   double medianAtr = Median(atrHist);
   v.atrRelative = SafeDiv(v.atr, medianAtr, 1.0);
   v.atrPercentile = PercentileRank(atrHist, v.atr);
   double bbHist[];
   ArrayResize(bbHist, InpVolLookback);
   for(int i = 0; i < InpVolLookback; i++) bbHist[i] = BollingerWidthAt(r, 20, 2.0, i + 1);
   v.bbWidthPercentile = PercentileRank(bbHist, v.bbWidth);

   v.classification = VOL_NORMAL;
   if(v.atrPercentile < 20.0) v.classification = VOL_LOW;
   else if(v.atrPercentile >= 90.0 || v.atrRelative >= 2.0) v.classification = VOL_EXTREME;
   else if(v.atrPercentile >= 70.0 || v.atrRelative >= 1.3) v.classification = VOL_HIGH;
  }

bool VolatilityAllowed(const VolatilityState &v)
  {
   if(v.classification == VOL_LOW && !InpTradeLowVol) return false;
   if(v.classification == VOL_NORMAL && !InpTradeNormalVol) return false;
   if(v.classification == VOL_HIGH && !InpTradeHighVol) return false;
   if(v.classification == VOL_EXTREME && !InpTradeExtremeVol) return false;
   return true;
  }

#endif // VOL75_VOLATILITY_ENGINE_MQH
