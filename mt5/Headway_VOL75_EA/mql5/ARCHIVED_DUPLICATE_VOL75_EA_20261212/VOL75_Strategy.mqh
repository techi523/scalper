#ifndef VOL75_STRATEGY_MQH
#define VOL75_STRATEGY_MQH

#include "VOL75_Inputs.mqh"
#include "VOL75_State.mqh"
#include "VOL75_Utils.mqh"

string EngineName(const ENUM_VOL75_ENGINE e)
  {
   switch(e)
     {
      case ENGINE_SMC: return "SMC";
      case ENGINE_TREND_MOMENTUM: return "TREND";
      case ENGINE_MEAN_REVERSION: return "MEANREV";
      case ENGINE_BREAKOUT_RECLAIM: return "BREAKOUT";
      case ENGINE_VOLATILITY_ADAPTIVE: return "VOLADAPT";
      case ENGINE_RANDOM_CONTROL: return "RANDOM";
      default: return "NONE";
     }
  }

double SmaAt(const MqlRates &r[], const int period, const int startShift)
  {
   if(period < 1 || startShift < 1) return 0.0;
   int n = ArraySize(r);
   if(n < startShift + period) return 0.0;
   double sum = 0.0;
   for(int i = startShift; i < startShift + period; i++) sum += r[i].close;
   return sum / (double)period;
  }

double StdDevAt(const MqlRates &r[], const int period, const int startShift)
  {
   if(period < 2 || startShift < 1) return 0.0;
   int n = ArraySize(r);
   if(n < startShift + period) return 0.0;
   double mean = SmaAt(r, period, startShift);
   if(!IsFinitePositive(mean) && mean != 0.0) return 0.0;
   double sum = 0.0;
   for(int i = startShift; i < startShift + period; i++)
     {
      double d = r[i].close - mean;
      sum += d * d;
     }
   return MathSqrt(sum / (double)period);
  }

double HighestHigh(const MqlRates &r[], const int lookback, const int startShift)
  {
   if(lookback < 1 || startShift < 1) return 0.0;
   int n = ArraySize(r);
   if(n < startShift + lookback) return 0.0;
   double hi = -1.0e100;
   for(int i = startShift; i < startShift + lookback; i++) if(r[i].high > hi) hi = r[i].high;
   return (hi > 0.0 ? hi : 0.0);
  }

double LowestLow(const MqlRates &r[], const int lookback, const int startShift)
  {
   if(lookback < 1 || startShift < 1) return 0.0;
   int n = ArraySize(r);
   if(n < startShift + lookback) return 0.0;
   double lo = 1.0e100;
   for(int i = startShift; i < startShift + lookback; i++) if(r[i].low < lo) lo = r[i].low;
   return (lo < 1.0e100 ? lo : 0.0);
  }

double AtrAverage(const MqlRates &r[], const int period, const int startShift)
  {
   if(period < 2 || startShift < 1) return 0.0;
   int n = ArraySize(r);
   if(n < startShift + period) return 0.0;
   double sum = 0.0;
   for(int i = startShift; i < startShift + period; i++) sum += (r[i].high - r[i].low);
   return sum / (double)period;
  }

void ClearSignal(SignalResult &s)
  {
   s.valid = false;
   s.dir = 0;
   s.entry = 0.0;
   s.sl = 0.0;
   s.tp = 0.0;
   s.reason = "";
   s.engine = "";
  }

bool FinalizeSignal(const string symbol, const int dir, const double rawSl,
                    const double atr, const string engine, const string reason,
                    SignalResult &sig)
  {
   ClearSignal(sig);
   if(dir == 0 || !IsFinitePositive(atr)) return false;
   MqlTick t;
   if(!GetTick(symbol, t)) return false;
   double entry = (dir > 0 ? t.ask : t.bid);
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   double spread = MathMax(0.0, t.ask - t.bid);
   if(!IsFinitePositive(point) || !IsFinitePositive(entry)) return false;

   double minStop = MathMax(atr * InpSLBufferAtrMult, spread * InpSLBufferSpreadMult);
   minStop = MathMax(minStop, spread * InpEnforceMinStopSpreadMult);
   minStop = MathMax(minStop, (double)SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL) * point);
   if(!IsFinitePositive(minStop)) minStop = atr;

   double sl = rawSl;
   if(!IsFinitePositive(sl)) sl = (dir > 0 ? entry - minStop : entry + minStop);
   if(dir > 0) sl = MathMin(sl, entry - minStop);
   else sl = MathMax(sl, entry + minStop);
   sl = NormalizePrice(symbol, sl);
   double risk = MathAbs(entry - sl);
   if(!IsFinitePositive(risk) || risk < minStop)
     {
      sl = NormalizePrice(symbol, dir > 0 ? entry - minStop : entry + minStop);
      risk = MathAbs(entry - sl);
     }
   if(!IsFinitePositive(risk)) return false;

   double tpDist = MathMax(risk * InpMinRR, risk + spread * InpTPBufferSpreadMult + InpTPBufferPoints * point);
   if(!IsFinitePositive(tpDist)) return false;
   double tp = NormalizePrice(symbol, dir > 0 ? entry + tpDist : entry - tpDist);
   if(dir > 0 && (sl >= entry || tp <= entry)) return false;
   if(dir < 0 && (sl <= entry || tp >= entry)) return false;

   sig.valid = true;
   sig.dir = dir;
   sig.entry = entry;
   sig.sl = sl;
   sig.tp = tp;
   sig.engine = engine;
   sig.reason = reason;
   return true;
  }

bool EvaluateTrend(const SymbolSpec &spec, const MqlRates &rates[], const double atr, SignalResult &out)
  {
   int fast = MathMax(2, InpTrendFastPeriod);
   int slow = MathMax(fast + 1, InpTrendSlowPeriod);
   double f = SmaAt(rates, fast, 1);
   double s = SmaAt(rates, slow, 1);
   double fPrev = SmaAt(rates, fast, 2);
   double sPrev = SmaAt(rates, slow, 2);
   if(!IsFinitePositive(f) || !IsFinitePositive(s) || !IsFinitePositive(fPrev) || !IsFinitePositive(sPrev)) return false;
   if(InpAllowLong && f > s && f > fPrev && rates[1].close > f && rates[1].close > rates[2].close)
      return FinalizeSignal(spec.symbol, 1, LowestLow(rates, 3, 1) - atr * 0.1, atr, EngineName(ENGINE_TREND_MOMENTUM), "trend SMA alignment + positive close", out);
   if(InpAllowShort && f < s && f < fPrev && rates[1].close < f && rates[1].close < rates[2].close)
      return FinalizeSignal(spec.symbol, -1, HighestHigh(rates, 3, 1) + atr * 0.1, atr, EngineName(ENGINE_TREND_MOMENTUM), "trend SMA alignment + negative close", out);
   return false;
  }

bool EvaluateMeanReversion(const SymbolSpec &spec, const MqlRates &rates[], const double atr, SignalResult &out)
  {
   int period = MathMax(5, InpMeanRevPeriod);
   double mean = SmaAt(rates, period, 1);
   double sd = StdDevAt(rates, period, 1);
   if(!IsFinitePositive(mean) || !IsFinitePositive(sd)) return false;
   double z = (rates[1].close - mean) / sd;
   if(InpAllowLong && z <= -InpMeanRevZThreshold && rates[1].close > rates[1].open)
      return FinalizeSignal(spec.symbol, 1, LowestLow(rates, 4, 1) - atr * 0.15, atr, EngineName(ENGINE_MEAN_REVERSION), "z-score fade + bullish reversal", out);
   if(InpAllowShort && z >= InpMeanRevZThreshold && rates[1].close < rates[1].open)
      return FinalizeSignal(spec.symbol, -1, HighestHigh(rates, 4, 1) + atr * 0.15, atr, EngineName(ENGINE_MEAN_REVERSION), "z-score fade + bearish reversal", out);
   return false;
  }

bool EvaluateBreakout(const SymbolSpec &spec, const MqlRates &rates[], const double atr, SignalResult &out)
  {
   int lookback = MathMax(5, InpBreakoutLookback);
   double priorHigh = HighestHigh(rates, lookback, 2);
   double priorLow = LowestLow(rates, lookback, 2);
   if(!IsFinitePositive(priorHigh) || !IsFinitePositive(priorLow)) return false;
   if(InpAllowLong && rates[1].close > priorHigh && rates[1].close > rates[1].open)
      return FinalizeSignal(spec.symbol, 1, MathMin(rates[1].low, priorHigh - atr * 0.5), atr, EngineName(ENGINE_BREAKOUT_RECLAIM), "close above prior high", out);
   if(InpAllowShort && rates[1].close < priorLow && rates[1].close < rates[1].open)
      return FinalizeSignal(spec.symbol, -1, MathMax(rates[1].high, priorLow + atr * 0.5), atr, EngineName(ENGINE_BREAKOUT_RECLAIM), "close below prior low", out);
   return false;
  }

bool EvaluateVolatilityAdaptive(const SymbolSpec &spec, const MqlRates &rates[], const double atr, SignalResult &out)
  {
   double baseline = AtrAverage(rates, 100, 1);
   if(!IsFinitePositive(baseline)) return false;
   if(atr < baseline * InpVolExpansionMult) return false;
   if(InpAllowLong && rates[1].close > rates[1].open && rates[1].close > rates[2].close)
      return FinalizeSignal(spec.symbol, 1, LowestLow(rates, 3, 1) - atr * 0.1, atr, EngineName(ENGINE_VOLATILITY_ADAPTIVE), "expanded ATR + bullish close", out);
   if(InpAllowShort && rates[1].close < rates[1].open && rates[1].close < rates[2].close)
      return FinalizeSignal(spec.symbol, -1, HighestHigh(rates, 3, 1) + atr * 0.1, atr, EngineName(ENGINE_VOLATILITY_ADAPTIVE), "expanded ATR + bearish close", out);
   return false;
  }

bool EvaluateRandomControl(const SymbolSpec &spec, const MqlRates &rates[], const double atr, SignalResult &out)
  {
   double p = (double)MathRand() / 32767.0 * 100.0;
   if(p > InpRandomEntryProbability) return false;
   int dir = ((MathRand() % 2) == 0 ? 1 : -1);
   if(dir > 0 && !InpAllowLong) dir = -1;
   if(dir < 0 && !InpAllowShort) dir = 1;
   double rawSl = (dir > 0 ? LowestLow(rates, 3, 1) - atr * 0.1 : HighestHigh(rates, 3, 1) + atr * 0.1);
   return FinalizeSignal(spec.symbol, dir, rawSl, atr, EngineName(ENGINE_RANDOM_CONTROL), "random-entry control", out);
  }

bool EvaluateStrategy(const SymbolSpec &spec, SignalResult &sig)
  {
   ClearSignal(sig);
   int need = MathMax(120, MathMax(InpStructureLookbackBars, InpBiasLookbackBars) + 5);
   MqlRates rates[];
   if(!LoadRates(InpExecTF, need, rates)) return false;
   if(g_atrHandle == INVALID_HANDLE) return false;
   double atrBuf[];
   ArraySetAsSeries(atrBuf, true);
   if(CopyBuffer(g_atrHandle, 0, 1, 1, atrBuf) < 1) return false;
   double atr = atrBuf[0];
   if(!IsFinitePositive(atr)) return false;

   if(InpEnableSMCStrategy)
     {
      // SMC is an optional, unproven research hypothesis. It is deliberately
      // not wired into the execution path until its causal rules are validated.
      return false;
     }
   if(InpEnableTrendMomentum && EvaluateTrend(spec, rates, atr, sig)) return true;
   if(InpEnableMeanReversion && EvaluateMeanReversion(spec, rates, atr, sig)) return true;
   if(InpEnableBreakoutReclaim && EvaluateBreakout(spec, rates, atr, sig)) return true;
   if(InpEnableVolatilityAdaptive && EvaluateVolatilityAdaptive(spec, rates, atr, sig)) return true;
   if(InpEnableRandomControl && EvaluateRandomControl(spec, rates, atr, sig)) return true;
   return false;
  }

#endif // VOL75_STRATEGY_MQH
