//+------------------------------------------------------------------+
//|                                        StrategyScoringEngine.mqh |
//|  Transparent weighted scoring for research. Weights are inputs,   |
//|  not proof of an edge. A score never overrides risk gates.        |
//+------------------------------------------------------------------+
#ifndef VOL75_STRATEGY_SCORING_ENGINE_MQH
#define VOL75_STRATEGY_SCORING_ENGINE_MQH

#include "PriceActionEngine.mqh"

double Clamp100(const double v) { return MathMax(0.0, MathMin(100.0, v)); }

double TrendScore(const StrategyContext &c, const int dir)
  {
   double s = 0.0;
   if(c.trend.alignment == dir) s += 30.0;
   else if(c.trend.alignment == 0) s += 10.0;
   if(dir > 0 && c.trend.ema20 > 0.0 && c.trend.ema9 > c.trend.ema20) s += 20.0;
   if(dir < 0 && c.trend.ema20 > 0.0 && c.trend.ema9 < c.trend.ema20) s += 20.0;
   if(c.trend.ema20Slope * dir > 0.0) s += 20.0;
   s += Clamp100(c.momentum.adx >= InpTrendAdxMin ? 25.0 : 0.0);
   if(c.structure.trend == dir) s += 20.0;
   return Clamp100(s);
  }

double StructureScore(const StrategyContext &c, const int dir)
  {
   double s = 20.0;
   if(c.structure.trend == dir) s += 30.0;
   if(c.structure.lastEventDir == dir) s += 20.0;
   if(c.structure.lastEventType == 2 && c.structure.lastEventDir == dir) s += 15.0;
   if(c.structure.compressionRatio < 0.75) s += 10.0;
   if(dir > 0 && c.sr.nearestSupport > 0.0) s += 5.0;
   if(dir < 0 && c.sr.nearestResistance > 0.0) s += 5.0;
   return Clamp100(s);
  }

double MomentumScore(const StrategyContext &c, const int dir)
  {
   double s = 0.0;
   if(dir > 0 && c.momentum.macdHist > 0.0) s += 25.0;
   if(dir < 0 && c.momentum.macdHist < 0.0) s += 25.0;
   if(dir > 0 && c.momentum.rsi > 50.0 && c.momentum.rsi < 80.0) s += 20.0;
   if(dir < 0 && c.momentum.rsi < 50.0 && c.momentum.rsi > 20.0) s += 20.0;
   if(c.momentum.divergence == dir) s += 20.0;
   if(c.momentum.adx >= InpTrendAdxMin) s += 20.0;
   if(dir > 0 && c.momentum.momentum > 0.0) s += 15.0;
   if(dir < 0 && c.momentum.momentum < 0.0) s += 15.0;
   return Clamp100(s);
  }

double PriceActionScore(const StrategyContext &c, const int dir)
  {
   double s = 20.0;
   if(dir > 0 && BullishRejection(c.priceAction)) s += 30.0;
   if(dir < 0 && BearishRejection(c.priceAction)) s += 30.0;
   if(dir > 0 && c.priceAction.strongBull) s += 20.0;
   if(dir < 0 && c.priceAction.strongBear) s += 20.0;
   if(dir > 0 && c.priceAction.consecutiveBull >= 2) s += 10.0;
   if(dir < 0 && c.priceAction.consecutiveBear >= 2) s += 10.0;
   if(c.priceAction.insideBar) s += 10.0;
   if(c.priceAction.failedBreakout) s += 10.0;
   return Clamp100(s);
  }

double VolatilityScore(const StrategyContext &c, const int dir)
  {
   if(c.volatility.classification == VOL_NORMAL) return 80.0;
   if(c.volatility.classification == VOL_HIGH) return 60.0;
   if(c.volatility.classification == VOL_LOW) return 35.0;
   return 0.0;
  }

double ConfirmationScore(const StrategyContext &c, const int dir, const bool mtfAligned,
                         const double spreadPoints, const double maxSpreadPoints)
  {
   double s = mtfAligned ? 60.0 : 10.0;
   if(c.regime.regime == REGIME_TREND_UP && dir > 0) s += 20.0;
   if(c.regime.regime == REGIME_TREND_DOWN && dir < 0) s += 20.0;
   if(c.regime.regime == REGIME_RANGE) s += 10.0;
   if(maxSpreadPoints > 0.0 && spreadPoints <= maxSpreadPoints) s += 20.0;
   else if(maxSpreadPoints <= 0.0) s += 10.0;
   return Clamp100(s);
  }

ScoreBreakdown ScoreDirection(const StrategyContext &c, const int dir, const bool mtfAligned,
                              const double spreadPoints, const double maxSpreadPoints)
  {
   ScoreBreakdown s;
   s.trend = TrendScore(c, dir);
   s.structure = StructureScore(c, dir);
   s.momentum = MomentumScore(c, dir);
   s.priceAction = PriceActionScore(c, dir);
   s.volatility = VolatilityScore(c, dir);
   s.confirmation = ConfirmationScore(c, dir, mtfAligned, spreadPoints, maxSpreadPoints);
   double weightSum = InpWeightTrend + InpWeightStructure + InpWeightMomentum +
                      InpWeightPriceAction + InpWeightVolatility + InpWeightConfirmation;
   if(weightSum <= 0.0) { s.total = 0.0; return s; }
   s.total = (s.trend * InpWeightTrend +
              s.structure * InpWeightStructure +
              s.momentum * InpWeightMomentum +
              s.priceAction * InpWeightPriceAction +
              s.volatility * InpWeightVolatility +
              s.confirmation * InpWeightConfirmation) / weightSum;
   s.total = Clamp100(s.total);
   return s;
  }

#endif // VOL75_STRATEGY_SCORING_ENGINE_MQH
