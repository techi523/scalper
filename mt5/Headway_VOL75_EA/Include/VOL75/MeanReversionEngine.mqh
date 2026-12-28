//+------------------------------------------------------------------+
//|                                          MeanReversionEngine.mqh |
//|  Statistical overextension with reversal confirmation. Blind     |
//|  "oversold = buy" logic is deliberately rejected.                |
//+------------------------------------------------------------------+
#ifndef VOL75_MEAN_REVERSION_ENGINE_MQH
#define VOL75_MEAN_REVERSION_ENGINE_MQH

#include "MomentumEngine.mqh"

SetupResult EvaluateMeanReversionSetup(const string symbol, const ENUM_TIMEFRAMES tf,
                                       const int dirFilter)
  {
   SetupResult s;
   s.valid = false; s.dir = 0; s.rawStop = 0.0; s.target = 0.0; s.reason = "";
   int need = 160;
   MqlRates r[];
   if(!LoadRates(symbol, tf, need, r)) { s.reason = "insufficient rates"; return s; }
   double atr = AtrAt(r, InpAtrPeriod, 1);
   if(!IsFinitePositive(atr)) { s.reason = "invalid ATR"; return s; }
   double mean = SmaAt(r, 20, 1);
   double sd = StdDevAt(r, 20, 1);
   if(!IsFinitePositive(mean) || !IsFinitePositive(sd)) { s.reason = "invalid distribution"; return s; }
   double z = (r[1].close - mean) / sd;
   double rsi = RsiAt(r, 14, 1);
   if(z <= -InpMeanRevZThreshold && rsi <= InpMeanRevRsiLow &&
      (r[1].close > r[1].open || BullishRejectionFallback(symbol, tf)) &&
      (dirFilter == 0 || dirFilter > 0))
     {
      s.valid = true; s.dir = 1;
      s.rawStop = LowestLow(r, 4, 1) - atr * 0.15;
      s.target = mean;
      s.reason = "negative z-score + RSI extreme + bullish reversal";
     }
   else if(z >= InpMeanRevZThreshold && rsi >= InpMeanRevRsiHigh &&
           (r[1].close < r[1].open || BearishRejectionFallback(symbol, tf)) &&
           (dirFilter == 0 || dirFilter < 0))
     {
      s.valid = true; s.dir = -1;
      s.rawStop = HighestHigh(r, 4, 1) + atr * 0.15;
      s.target = mean;
      s.reason = "positive z-score + RSI extreme + bearish reversal";
     }
   return s;
  }

//--- These fallbacks avoid a cross-module include cycle. They are simple
//--- completed-candle reversals and are intentionally conservative.
bool BullishRejectionFallback(const string symbol, const ENUM_TIMEFRAMES tf)
  {
   MqlRates r[];
   if(!LoadRates(symbol, tf, 20, r)) return false;
   double body = MathAbs(r[1].close - r[1].open);
   double range = r[1].high - r[1].low;
   if(range <= 0.0) return false;
   double lower = MathMin(r[1].open, r[1].close) - r[1].low;
   return (lower > body * 1.5 && r[1].close > r[1].low + range * 0.5);
  }
bool BearishRejectionFallback(const string symbol, const ENUM_TIMEFRAMES tf)
  {
   MqlRates r[];
   if(!LoadRates(symbol, tf, 20, r)) return false;
   double body = MathAbs(r[1].close - r[1].open);
   double range = r[1].high - r[1].low;
   if(range <= 0.0) return false;
   double upper = r[1].high - MathMax(r[1].open, r[1].close);
   return (upper > body * 1.5 && r[1].close < r[1].high - range * 0.5);
  }

#endif // VOL75_MEAN_REVERSION_ENGINE_MQH
