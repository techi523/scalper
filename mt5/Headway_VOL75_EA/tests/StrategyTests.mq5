//+------------------------------------------------------------------+
//|                                               StrategyTests.mq5 |
//|  Scoring, strategy naming and directional mode checks.           |
//+------------------------------------------------------------------+
#property strict
#include "..\Include\VOL75\EntryEngine.mqh"
#include "TestSupport.mqh"

void OnStart()
  {
   CheckTrue(StrategyName(STRATEGY_TREND) == "trend", "StrategyName trend");
   CheckTrue(StrategyName(STRATEGY_LIQUIDITY) == "liquidity", "StrategyName liquidity");
   CheckFalse(StrategyEnabled(STRATEGY_TREND), "default trend disabled");
   CheckFalse(ModeAllowsDir(1), "disabled mode blocks long");
   CheckClose(Clamp100(-5.0), 0.0, 1.0e-12, "Clamp100 lower");
   CheckClose(Clamp100(120.0), 100.0, 1.0e-12, "Clamp100 upper");

   StrategyContext c;
   ZeroMemory(c);
   c.trend.alignment = 1;
   c.trend.ema9 = 101.0; c.trend.ema20 = 100.0; c.trend.ema50 = 99.0; c.trend.ema100 = 98.0; c.trend.ema200 = 97.0;
   c.trend.ema20Slope = 1.0;
   c.momentum.adx = 30.0; c.momentum.macdHist = 1.0; c.momentum.rsi = 60.0; c.momentum.momentum = 1.0;
   c.structure.trend = 1; c.structure.lastEventDir = 1; c.structure.lastEventType = 1; c.structure.compressionRatio = 0.5;
   c.priceAction.strongBull = true; c.priceAction.consecutiveBull = 2;
   c.volatility.classification = VOL_NORMAL;
   c.regime.regime = REGIME_TREND_UP;
   c.sr.nearestSupport = 99.0; c.sr.nearestResistance = 105.0;

   ScoreBreakdown s = ScoreDirection(c, 1, true, 100.0, 200.0);
   CheckTrue(s.total > 0.0 && s.total <= 100.0, "score total bounded");
   CheckPositive(s.trend, "trend score positive");
   CheckPositive(s.structure, "structure score positive");
   CheckPositive(s.momentum, "momentum score positive");
   CheckPositive(s.priceAction, "price-action score positive");
   CheckPositive(s.volatility, "volatility score positive");
   CheckPositive(s.confirmation, "confirmation score positive");

   Signal sig;
   ResetSignal(sig);
   CheckFalse(sig.valid, "ResetSignal invalid");
   CheckTrue(sig.dir == 0, "ResetSignal dir zero");

   SetupResult setup;
   SetSetup(setup, -1, 101.0, 95.0, STRATEGY_BREAKOUT, "test setup");
   CheckTrue(setup.valid, "SetSetup valid");
   CheckTrue(setup.dir == -1, "SetSetup direction");
   CheckTrue(setup.strategy == STRATEGY_BREAKOUT, "SetSetup strategy");
   TestSummary("StrategyTests");
  }
