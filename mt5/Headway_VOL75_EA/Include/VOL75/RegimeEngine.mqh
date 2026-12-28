//+------------------------------------------------------------------+
//|                                                  RegimeEngine.mqh |
//|  Combines volatility and structural evidence into a conservative  |
//|  market regime. Filtering is optional and defaults to disabled.    |
//+------------------------------------------------------------------+
#ifndef VOL75_REGIME_ENGINE_MQH
#define VOL75_REGIME_ENGINE_MQH

#include "VolatilityEngine.mqh"
#include "MarketStructure.mqh"

void ClassifyRegime(const StrategyContext &c, RegimeState &r)
  {
   r.regime = REGIME_UNKNOWN;
   r.volClass = c.volatility.classification;
   r.trendDirection = c.structure.trend;
   r.trendStrength = c.momentum.adx;
   double atr = c.volatility.atr;
   r.rangeWidthAtr = (atr > 0.0 ? (c.structure.rangeHigh - c.structure.rangeLow) / atr : 0.0);
   r.reason = "insufficient evidence";
   if(c.volatility.classification == VOL_EXTREME)
     { r.regime = REGIME_VOLATILE; r.reason = "extreme volatility percentile"; return; }
   bool strongTrend = (c.momentum.adx >= InpTrendAdxMin);
   bool weakTrend = (c.momentum.adx <= InpRangeAdxMax);
   if(strongTrend && c.structure.trend != 0 && c.structure.compressionRatio >= 0.85)
     {
      r.regime = (c.structure.trend > 0 ? REGIME_TREND_UP : REGIME_TREND_DOWN);
      r.reason = "ADX + directional structure";
      return;
     }
   if(weakTrend && r.rangeWidthAtr > 0.0 && r.rangeWidthAtr < 6.0)
     { r.regime = REGIME_RANGE; r.reason = "low ADX + contained range"; return; }
   r.regime = REGIME_TRANSITION;
   r.reason = "mixed trend/range evidence";
  }

bool RegimeAllows(const RegimeState &r, const int dir)
  {
   if(!InpUseRegimeFilter) return true;
   if(r.regime == REGIME_TREND_UP && dir > 0 && InpTradeTrendRegime) return true;
   if(r.regime == REGIME_TREND_DOWN && dir < 0 && InpTradeTrendRegime) return true;
   if(r.regime == REGIME_RANGE && InpTradeRangeRegime) return true;
   if(r.regime == REGIME_TRANSITION && InpTradeTransitionRegime) return true;
   return false;
  }

#endif // VOL75_REGIME_ENGINE_MQH
