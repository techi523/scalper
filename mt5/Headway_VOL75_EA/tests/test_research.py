"""Regression tests for the VOL_75 research pipeline.

These tests validate data integrity, causal feature construction and the
mechanics of the backtest. They do not claim market profitability.
"""
from __future__ import annotations

import json
import math
import sys
import unittest
from pathlib import Path

import pandas as pd

PROJECT = Path(__file__).resolve().parents[1]
if str(PROJECT) not in sys.path:
    sys.path.insert(0, str(PROJECT))

from research.engine import (  # noqa: E402
    Costs,
    ResearchConfig,
    Trade,
    evaluate,
    max_drawdown_pct,
    metrics,
)
from research.market_data import build_features, load_bars, resample_htf  # noqa: E402
from research.strategies import direction_series  # noqa: E402

M5 = PROJECT / "data" / "raw" / "VOL_75_M5.csv"


class DataIntegrityTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.base = load_bars(M5)

    def test_columns_and_order(self):
        self.assertGreaterEqual(len(self.base), 9000)
        for col in ["open", "high", "low", "close", "tick_volume"]:
            self.assertIn(col, self.base.columns)
        self.assertTrue(self.base.index.is_monotonic_increasing)
        self.assertFalse(self.base.index.duplicated().any())

    def test_ohlc_sanity(self):
        self.assertTrue((self.base["high"] >= self.base["low"]).all())
        self.assertTrue((self.base[["open", "high", "low", "close"]] > 0).all().all())
        self.assertTrue((self.base["high"] >= self.base[["open", "close"]].max(axis=1)).all())
        self.assertTrue((self.base["low"] <= self.base[["open", "close"]].min(axis=1)).all())


class CausalFeatureTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.base = load_bars(M5)
        cls.features = build_features(cls.base)
        cls.cut = 4000
        cls.truncated = build_features(cls.base.iloc[: cls.cut].copy())

    def test_truncation_does_not_change_history(self):
        cols = [
            "ema9", "ema20", "ema50", "ema100", "ema200", "atr", "rsi", "macd",
            "macd_signal", "macd_hist", "adx", "prior_high", "prior_low", "support",
            "resistance", "sma20", "zscore", "compression", "atr_percentile",
            "m15_ema9", "m15_ema20", "h1_ema9", "h4_ema9", "m15_bias", "h1_bias", "h4_bias",
        ]
        t = self.truncated.index[-1]
        for col in cols:
            a = float(self.features.loc[t, col])
            b = float(self.truncated.loc[t, col])
            if math.isnan(a) and math.isnan(b):
                continue
            self.assertAlmostEqual(a, b, places=10, msg=f"future leak in {col}")

    def test_htf_bar_available_only_after_close(self):
        t = self.features.index[2000]
        base_to_t = self.base.loc[:t]
        specs = [("m15", "15min"), ("h1", "1h"), ("h4", "4h")]
        for prefix, rule in specs:
            htf = resample_htf(base_to_t, rule).copy()
            htf[f"{prefix}_ema9"] = htf["close"].ewm(
                span=9, adjust=False, min_periods=9
            ).mean()
            htf.index = (htf.index + pd.Timedelta(rule)).astype("datetime64[ns]")
            available = htf[htf.index <= t]
            actual = float(self.features.loc[t, f"{prefix}_ema9"])
            if available.empty:
                self.assertTrue(math.isnan(actual))
            else:
                self.assertAlmostEqual(actual, float(available[f"{prefix}_ema9"].iloc[-1]), places=10)

    def test_features_finite_after_warmup(self):
        usable = self.features.iloc[250:]
        for col in ["atr", "ema200", "sma20", "prior_high", "prior_low", "atr_percentile"]:
            self.assertTrue(usable[col].notna().all(), col)


class BacktestMechanicsTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        base = load_bars(M5)
        cls.df = build_features(base).iloc[250:].dropna(
            subset=["atr", "ema200", "prior_high", "sma20"]
        ).copy()
        cls.config = ResearchConfig()

    def test_trade_integrity_and_no_overlap(self):
        directions = direction_series(self.df, "combined", "BOTH")
        from research.engine import simulate_trades

        trades = simulate_trades(self.df, directions, "combined", "BOTH", self.config)
        self.assertGreater(len(trades), 50)
        previous_exit = None
        for trade in trades:
            self.assertGreater(trade.entry_time, trade.signal_time)
            self.assertGreater(trade.stop_distance, 0.0)
            self.assertGreater(trade.min_lot_loss, 0.0)
            if trade.direction > 0:
                self.assertLess(trade.sl, trade.entry)
                self.assertGreater(trade.tp, trade.entry)
            else:
                self.assertGreater(trade.sl, trade.entry)
                self.assertLess(trade.tp, trade.entry)
            if previous_exit is not None:
                self.assertGreater(trade.entry_time, previous_exit)
            previous_exit = trade.exit_time

    def test_metrics(self):
        t = [
            Trade("x", "BOTH", 1, pd.Timestamp("2026-01-01"), pd.Timestamp("2026-01-01 00:05"),
                  pd.Timestamp("2026-01-01 00:10"), 1.0, 1.1, 0.99, 1.2, 0.01, 2.0, 0.02, "target", 1, 10.0),
            Trade("x", "BOTH", -1, pd.Timestamp("2026-01-01 00:15"), pd.Timestamp("2026-01-01 00:20"),
                  pd.Timestamp("2026-01-01 00:25"), 1.0, 1.01, 1.01, 0.9, 0.01, -1.0, -0.01, "stop", 1, 10.0),
        ]
        m = metrics(t, self.config)
        self.assertEqual(m["trades"], 2)
        self.assertAlmostEqual(m["net_r"], 1.0)
        self.assertAlmostEqual(m["profit_factor"], 2.0)
        self.assertAlmostEqual(m["expectancy_r"], 0.5)
        self.assertAlmostEqual(m["max_drawdown_r"], 1.0)
        self.assertGreater(max_drawdown_pct(t, 0.5), 0.0)

    def test_min_lot_currency_math(self):
        costs = Costs()
        self.assertAlmostEqual(costs.currency(0.01, 0.01), 100.0, places=8)
        self.assertAlmostEqual(costs.currency(0.002, 0.01), 20.0, places=8)

    def test_random_control_is_reproducible(self):
        directions = direction_series(self.df, "trend", "BOTH")
        a = evaluate(self.df, "trend", "BOTH", directions, self.config)
        b = evaluate(self.df, "trend", "BOTH", directions, self.config)
        self.assertEqual(a["random_control"]["net_r"], b["random_control"]["net_r"])
        self.assertEqual(a["full"]["trades"], b["full"]["trades"])


class OutputSchemaTests(unittest.TestCase):
    def test_selection_json_schema(self):
        path = PROJECT / "Configuration" / "strategy_selection.json"
        data = json.loads(path.read_text(encoding="utf-8"))
        self.assertIn(data["status"], {"VALIDATED", "NO_VALID_STRATEGY"})
        self.assertIsInstance(data["validated"], bool)
        if not data["validated"]:
            self.assertIsNone(data["selected_strategy"])
        self.assertIn("acceptance", data)


if __name__ == "__main__":
    unittest.main()
