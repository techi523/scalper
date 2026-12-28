//+------------------------------------------------------------------+
//|                                                  EntryEngine.mqh |
//|  Causal strategy evaluation and signal construction. No strategy  |
//|  is considered valid merely because its code compiles.            |
//+------------------------------------------------------------------+
#ifndef VOL75_ENTRY_ENGINE_MQH
#define VOL75_ENTRY_ENGINE_MQH

#include "TrendEngine.mqh"
#include "MomentumEngine.mqh"
#include "VolatilityEngine.mqh"
#include "PriceActionEngine.mqh"
#include "MarketStructure.mqh"
#include "SupportResistanceEngine.mqh"
#include "BreakoutEngine.mqh"
#include "MeanReversionEngine.mqh"
#include "LiquidityPatternEngine.mqh"
#include "RegimeEngine.mqh"
#include "StrategyScoringEngine.mqh"

ENUM_VOL75_STRATEGY_MODE EffectiveStrategyMode()
  {
   if(InpAutoSelectStrategy)
      return (g_selectionValidated ? g_selectedMode : STRATEGY_DISABLED);
   return InpStrategyMode;
  }

bool BuildContext(const string symbol, StrategyContext &c)
  {
   AnalyzeTrend(symbol, InpExecTF, c.trend);
   AnalyzeMomentum(symbol, InpExecTF, c.momentum);
   AnalyzeVolatility(symbol, InpExecTF, c.volatility);
   AnalyzePriceAction(symbol, InpExecTF, c.priceAction);
   if(!LoadMarketStructure(symbol, InpExecTF, InpStructureLookback, InpFractalBars, c.structure))
      return false;
   AnalyzeSupportResistance(symbol, InpExecTF, c.sr);
   AnalyzeLiquidityPatterns(symbol, InpExecTF, c.liquidity);
   ClassifyRegime(c, c.regime);
   return IsFinitePositive(c.volatility.atr);
  }

bool ModeAllowsDir(const int dir)
  {
   ENUM_VOL75_STRATEGY_MODE mode = EffectiveStrategyMode();
   if(mode == STRATEGY_DISABLED) return false;
   if(dir > 0 && (!InpAllowLong || mode == STRATEGY_SELL_ONLY)) return false;
   if(dir < 0 && (!InpAllowShort || mode == STRATEGY_BUY_ONLY)) return false;
   return true;
  }

bool StrategyEnabled(const ENUM_STRATEGY_ID id)
  {
   // A validated selection supersedes the manual enable flags. An invalid or
   // missing selection fails closed when auto-selection is requested.
   if(InpAutoSelectStrategy)
     {
      if(!g_selectionValidated) return false;
      if(g_selectedCombined)
         return (id != STRATEGY_RANDOM && id != STRATEGY_NONE);
      return (id == g_selectedStrategy);
     }

   if(id == STRATEGY_TREND) return InpEnableTrend;
   if(id == STRATEGY_PULLBACK) return InpEnablePullback;
   if(id == STRATEGY_BREAKOUT) return InpEnableBreakout;
   if(id == STRATEGY_MEANREV) return InpEnableMeanReversion;
   if(id == STRATEGY_PRICEACTION) return InpEnablePriceAction;
   if(id == STRATEGY_LIQUIDITY) return InpEnableLiquidity;
   if(id == STRATEGY_RANDOM) return InpEnableRandomControl;
   return false;
  }

string StrategyName(const ENUM_STRATEGY_ID id)
  {
   if(id == STRATEGY_TREND) return "trend";
   if(id == STRATEGY_PULLBACK) return "pullback";
   if(id == STRATEGY_BREAKOUT) return "breakout";
   if(id == STRATEGY_MEANREV) return "meanrev";
   if(id == STRATEGY_PRICEACTION) return "priceaction";
   if(id == STRATEGY_LIQUIDITY) return "liquidity";
   if(id == STRATEGY_RANDOM) return "random_control";
   return "none";
  }

void ResetSignal(Signal &s)
  {
   s.valid = false; s.strategy = STRATEGY_NONE; s.dir = 0;
   s.entry = 0.0; s.sl = 0.0; s.tp = 0.0; s.rr = 0.0; s.atr = 0.0;
   s.spreadPoints = 0.0; s.barTime = 0; s.reason = ""; s.engineName = "";
  }

bool BaseFilters(const string symbol, const StrategyContext &c, const int dir, const double atr)
  {
   if(!ModeAllowsDir(dir)) return false;
   if(!IsFinitePositive(atr)) return false;
   if(InpRequireVolatilityFilter && !VolatilityAllowed(c.volatility)) return false;
   if(InpUseADXFilter)
     {
      if(dir != 0 && c.momentum.adx < 10.0) return false;
     }
   if(!RegimeAllows(c.regime, dir)) return false;
   if(InpUseMtfConfirmation && !MultiTimeframeAligned(symbol, dir, true)) return false;
   return true;
  }

bool FillSignal(const string symbol, const StrategyContext &c, const SetupResult &setup,
                Signal &s, string &why)
  {
   why = "";
   if(!setup.valid || setup.dir == 0) { why = "no setup"; return false; }
   if(!BaseFilters(symbol, c, setup.dir, c.volatility.atr)) { why = "base filter blocked"; return false; }
   MqlTick t;
   if(!GetTickSafe(symbol, t)) { why = "no valid tick"; return false; }
   double point = g_spec.point;
   double spreadPoints = (t.ask - t.bid) / point;
   double maxSpread = InpMaxSpreadPoints;
   if(maxSpread <= 0.0) maxSpread = MathMax(200.0, spreadPoints * 2.0);
   if(spreadPoints > maxSpread) { why = "spread above adaptive limit"; return false; }
   s.entry = (setup.dir > 0 ? t.ask : t.bid);
   s.atr = c.volatility.atr;
   s.spreadPoints = spreadPoints;
   s.barTime = iTime(symbol, InpExecTF, 1);
   s.strategy = setup.strategy;
   s.engineName = StrategyName(setup.strategy);
   s.dir = setup.dir;
   s.reason = setup.reason;
   s.sl = setup.rawStop;
   s.tp = setup.target;
   double minStopPoints = MathMax((double)g_spec.stopsLevel, InpMinStopSpreadMult * spreadPoints);
   double stopDist = MathAbs(s.entry - s.sl);
   stopDist = MathMax(stopDist + InpSLBufferSpreadMult * spreadPoints * point,
                      InpAtrStopMult * c.volatility.atr);
   stopDist = MathMax(stopDist, minStopPoints * point);
   if(!IsFinitePositive(stopDist)) { why = "invalid stop distance"; return false; }
   double targetDist = MathAbs(s.tp - s.entry);
   targetDist = MathMax(targetDist, stopDist * InpTargetRR);
   s.sl = NormalizePrice(symbol, s.entry - (setup.dir > 0 ? 1.0 : -1.0) * stopDist);
   s.tp = NormalizePrice(symbol, s.entry + (setup.dir > 0 ? 1.0 : -1.0) * targetDist);
   stopDist = MathAbs(s.entry - s.sl);
   targetDist = MathAbs(s.tp - s.entry);
   s.rr = SafeDiv(targetDist, stopDist, 0.0);
   if(s.rr < InpMinRR) { why = "RR below minimum after normalization"; return false; }
   s.score = ScoreDirection(c, setup.dir, true, spreadPoints, maxSpread);
   if(InpUseCombinedScoring && s.score.total < InpMinimumScore)
     { why = StringFormat("score %.1f below %.1f", s.score.total, InpMinimumScore); return false; }
   s.valid = true;
   return true;
  }

void SetSetup(SetupResult &setup, const int dir, const double rawStop, const double target,
              const ENUM_STRATEGY_ID id, const string reason)
  {
   setup.valid = true; setup.dir = dir; setup.rawStop = rawStop;
   setup.target = target; setup.strategy = id; setup.reason = reason;
  }

bool EvaluateOneStrategy(const string symbol, const StrategyContext &c, const ENUM_STRATEGY_ID id,
                         SetupResult &setup, string &why)
  {
   why = "";
   setup.valid = false; setup.dir = 0; setup.rawStop = 0.0;
   setup.target = 0.0; setup.strategy = id; setup.reason = "";
   if(!StrategyEnabled(id)) { why = "disabled"; return false; }
   double atr = c.volatility.atr;
   if(!IsFinitePositive(atr)) { why = "no ATR"; return false; }
   MqlRates r[];
   if(!LoadRates(symbol, InpExecTF, 180, r)) { why = "no rates"; return false; }
   double close = r[1].close;

   if(id == STRATEGY_TREND)
     {
      int dir = (c.trend.alignment > 0 ? 1 : (c.trend.alignment < 0 ? -1 : 0));
      if(dir == 0) { why = "no EMA alignment"; return false; }
      if(InpUseADXFilter && c.momentum.adx < InpTrendAdxMin) { why = "ADX below trend threshold"; return false; }
      bool confirm = (dir > 0 ? c.priceAction.strongBull || c.momentum.macdHist > 0.0
                              : c.priceAction.strongBear || c.momentum.macdHist < 0.0);
      if(!confirm) { why = "no momentum confirmation"; return false; }
      double stop = (dir > 0 ? LowestLow(r, 5, 1) - atr * 0.1 : HighestHigh(r, 5, 1) + atr * 0.1);
      double tp = close + dir * MathMax(atr * InpAtrTargetMult, MathAbs(close - stop) * InpTargetRR);
      SetSetup(setup, dir, stop, tp, id, "EMA alignment + momentum");
      return true;
     }

   if(id == STRATEGY_PULLBACK)
     {
      int dir = (c.trend.alignment > 0 ? 1 : (c.trend.alignment < 0 ? -1 : 0));
      if(dir == 0 || c.trend.ema20 <= 0.0) { why = "no trend"; return false; }
      double dist = MathAbs(close - c.trend.ema20);
      if(dist > atr * InpPullbackAtrDistance * 1.25) { why = "not near EMA20"; return false; }
      bool rejection = (dir > 0 ? BullishRejection(c.priceAction) : BearishRejection(c.priceAction));
      if(!rejection) { why = "no pullback rejection"; return false; }
      double stop = (dir > 0 ? MathMin(LowestLow(r, 5, 1), c.trend.ema20) - atr * 0.15
                             : MathMax(HighestHigh(r, 5, 1), c.trend.ema20) + atr * 0.15);
      double tp = close + dir * MathMax(atr * InpAtrTargetMult, MathAbs(close - stop) * InpTargetRR);
      SetSetup(setup, dir, stop, tp, id, "EMA20 pullback + rejection");
      return true;
     }

   if(id == STRATEGY_BREAKOUT)
     {
      SetupResult b = EvaluateBreakoutSetup(symbol, InpExecTF, 0, InpBreakoutRequireRetest);
      if(!b.valid) { why = b.reason; return false; }
      b.strategy = id;
      setup = b;
      return true;
     }

   if(id == STRATEGY_MEANREV)
     {
      SetupResult m = EvaluateMeanReversionSetup(symbol, InpExecTF, 0);
      if(!m.valid) { why = m.reason; return false; }
      m.strategy = id;
      setup = m;
      return true;
     }

   if(id == STRATEGY_PRICEACTION)
     {
      int dir = (c.priceAction.strongBull || c.priceAction.bullPin ? 1 :
                (c.priceAction.strongBear || c.priceAction.bearPin ? -1 : 0));
      if(dir == 0) { why = "no directional candle"; return false; }
      bool locOk = (dir > 0 ? (c.sr.nearestSupport > 0.0 && MathAbs(close - c.sr.nearestSupport) < atr * 1.5)
                            : (c.sr.nearestResistance > 0.0 && MathAbs(c.sr.nearestResistance - close) < atr * 1.5));
      if(!locOk) { why = "no nearby level"; return false; }
      double stop = (dir > 0 ? r[1].low - atr * 0.15 : r[1].high + atr * 0.15);
      double tp = close + dir * MathMax(atr * InpAtrTargetMult, MathAbs(close - stop) * InpTargetRR);
      SetSetup(setup, dir, stop, tp, id, "candle at support/resistance");
      return true;
     }

   if(id == STRATEGY_LIQUIDITY)
     {
      int dir = 0;
      if(c.liquidity.sweptLow && (c.liquidity.bullishOrderBlock || c.liquidity.bullishFvg)) dir = 1;
      else if(c.liquidity.sweptHigh && (c.liquidity.bearishOrderBlock || c.liquidity.bearishFvg)) dir = -1;
      if(dir == 0) { why = "no confirmed sweep/zone"; return false; }
      double stop = (dir > 0 ? MathMin(r[1].low, c.liquidity.bullZoneBottom) - atr * 0.15
                             : MathMax(r[1].high, c.liquidity.bearZoneTop) + atr * 0.15);
      double tp = close + dir * MathMax(atr * InpAtrTargetMult, MathAbs(close - stop) * InpTargetRR);
      SetSetup(setup, dir, stop, tp, id, "sweep + FVG/order-block hypothesis");
      return true;
     }

   if(id == STRATEGY_RANDOM)
     {
      if(!MQLInfoInteger(MQL_TESTER)) { why = "random control is research-only"; return false; }
      MathSrand((int)(InpRandomSeed + (int)TimeCurrent()));
      if((MathRand() % 100) >= InpRandomEntryProbability) { why = "random control skipped"; return false; }
      int dir = ((MathRand() % 2) == 0 ? 1 : -1);
      double stop = close - dir * atr * InpAtrStopMult;
      double tp = close + dir * atr * InpAtrTargetMult;
      SetSetup(setup, dir, stop, tp, id, "matched random control");
      return true;
     }
   why = "unknown strategy";
   return false;
  }

bool FindSignal(const string symbol, const ENUM_STRATEGY_ID onlyStrategy, Signal &out, string &why)
  {
   why = "";
   ResetSignal(out);
   if(EffectiveStrategyMode() == STRATEGY_DISABLED) { why = "strategy mode disabled"; return false; }
   StrategyContext c;
   if(!BuildContext(symbol, c)) { why = "incomplete market context"; return false; }

   ENUM_STRATEGY_ID ids[7] = {STRATEGY_TREND, STRATEGY_PULLBACK, STRATEGY_BREAKOUT,
                              STRATEGY_MEANREV, STRATEGY_PRICEACTION, STRATEGY_LIQUIDITY,
                              STRATEGY_RANDOM};
   Signal best; ResetSignal(best);
   bool haveBest = false;
   string lastWhy = "";
   for(int i = 0; i < 7; i++)
     {
      if(onlyStrategy != STRATEGY_NONE && ids[i] != onlyStrategy) continue;
      SetupResult setup;
      string subWhy = "";
      if(!EvaluateOneStrategy(symbol, c, ids[i], setup, subWhy)) { lastWhy = StrategyName(ids[i]) + ": " + subWhy; continue; }
      Signal candidate; ResetSignal(candidate);
      if(!FillSignal(symbol, c, setup, candidate, subWhy)) { lastWhy = StrategyName(ids[i]) + ": " + subWhy; continue; }
      if(!haveBest || candidate.score.total > best.score.total)
        { best = candidate; haveBest = true; }
     }
   if(!haveBest) { why = (lastWhy == "" ? "no setup" : lastWhy); return false; }
   out = best;
   return true;
  }

#endif // VOL75_ENTRY_ENGINE_MQH
