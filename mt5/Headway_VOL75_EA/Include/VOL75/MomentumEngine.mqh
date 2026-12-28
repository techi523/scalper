//+------------------------------------------------------------------+
//|                                                MomentumEngine.mqh |
//|  RSI, MACD, momentum, ROC, stochastic, ADX/DI and divergence.     |
//+------------------------------------------------------------------+
#ifndef VOL75_MOMENTUM_ENGINE_MQH
#define VOL75_MOMENTUM_ENGINE_MQH

#include "MarketData.mqh"

double RsiAt(const MqlRates &r[], const int period, const int shift)
  {
   if(period < 2 || shift < 1 || ArraySize(r) < shift + period + 1) return 50.0;
   double gain = 0.0, loss = 0.0;
   for(int i = shift; i < shift + period; i++)
     {
      double d = r[i].close - r[i + 1].close;
      if(d > 0.0) gain += d; else loss -= d;
     }
   if(loss <= 0.0) return 100.0;
   double rs = gain / loss;
   return 100.0 - 100.0 / (1.0 + rs);
  }

double MacdAt(const MqlRates &r[], const int shift, double &signal)
  {
   signal = 0.0;
   if(ArraySize(r) < shift + 60) return 0.0;
   double e12 = EmaAt(r, 12, shift);
   double e26 = EmaAt(r, 26, shift);
   double macd = e12 - e26;
   //--- Simple 9-period signal from rolling EMA values.
   double sum = 0.0;
   for(int i = 0; i < 9; i++)
     {
      double s = 0.0;
      double a = EmaAt(r, 12, shift + i);
      double b = EmaAt(r, 26, shift + i);
      s = a - b;
      sum += s;
     }
   signal = sum / 9.0;
   return macd;
  }

double StochKAt(const MqlRates &r[], const int period, const int shift)
  {
   if(period < 2 || shift < 1 || ArraySize(r) < shift + period) return 50.0;
   double hh = HighestHigh(r, period, shift);
   double ll = LowestLow(r, period, shift);
   if(!IsFinitePositive(hh) || !IsFinitePositive(ll) || hh <= ll) return 50.0;
   return 100.0 * (r[shift].close - ll) / (hh - ll);
  }

void AdxAt(const MqlRates &r[], const int period, const int shift, double &adx, double &plusDi, double &minusDi)
  {
   adx = 0.0; plusDi = 0.0; minusDi = 0.0;
   if(period < 2 || shift < 1 || ArraySize(r) < shift + period + 2) return;
   double trSum = 0.0, plusSum = 0.0, minusSum = 0.0;
   for(int i = shift; i < shift + period; i++)
     {
      double up = r[i].high - r[i + 1].high;
      double dn = r[i + 1].low - r[i].low;
      plusSum += (up > dn && up > 0.0 ? up : 0.0);
      minusSum += (dn > up && dn > 0.0 ? dn : 0.0);
      double pc = r[i + 1].close;
      trSum += MathMax(r[i].high - r[i].low,
                 MathMax(MathAbs(r[i].high - pc), MathAbs(r[i].low - pc)));
     }
   if(trSum <= 0.0) return;
   plusDi = 100.0 * plusSum / trSum;
   minusDi = 100.0 * minusSum / trSum;
   double diSum = plusDi + minusDi;
   adx = (diSum > 0.0 ? 100.0 * MathAbs(plusDi - minusDi) / diSum : 0.0);
  }

int MomentumDivergence(const MqlRates &r[], const int lookback, const int rsiPeriod)
  {
   if(lookback < 5 || ArraySize(r) < lookback + 5) return 0;
   int lowIdx = -1, highIdx = -1;
   double low = 1.0e100, high = -1.0e100;
   for(int i = 1; i <= lookback; i++)
     {
      if(r[i].low < low) { low = r[i].low; lowIdx = i; }
      if(r[i].high > high) { high = r[i].high; highIdx = i; }
     }
   if(lowIdx < 1 || highIdx < 1) return 0;
   double rsiLow = RsiAt(r, rsiPeriod, lowIdx);
   double rsiNow = RsiAt(r, rsiPeriod, 1);
   double lowOlder = LowestLow(r, lookback, MathMax(lowIdx + 1, 1));
   if(lowOlder > 0.0 && r[1].low <= lowOlder && rsiNow > rsiLow + 2.0) return 1;
   double rsiHigh = RsiAt(r, rsiPeriod, highIdx);
   double highOlder = HighestHigh(r, lookback, MathMax(highIdx + 1, 1));
   if(highOlder > 0.0 && r[1].high >= highOlder && rsiNow < rsiHigh - 2.0) return -1;
   return 0;
  }

void AnalyzeMomentum(const string symbol, const ENUM_TIMEFRAMES tf, MomentumState &m)
  {
   int need = MathMax(260, InpVolLookback + 30);
   MqlRates r[];
   if(!LoadRates(symbol, tf, need, r)) return;
   m.rsi = RsiAt(r, 14, 1);
   m.macd = MacdAt(r, 1, m.macdSignal);
   m.macdHist = m.macd - m.macdSignal;
   m.momentum = r[1].close - r[11].close;
   m.roc = (r[11].close != 0.0 ? 100.0 * m.momentum / r[11].close : 0.0);
   m.stochasticK = StochKAt(r, 14, 1);
   m.stochasticD = (StochKAt(r, 14, 1) + StochKAt(r, 14, 2) + StochKAt(r, 14, 3)) / 3.0;
   AdxAt(r, InpAtrPeriod, 1, m.adx, m.plusDi, m.minusDi);
   m.divergence = MomentumDivergence(r, 40, 14);
  }

#endif // VOL75_MOMENTUM_ENGINE_MQH
