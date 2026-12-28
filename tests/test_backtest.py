import unittest
from unittest.mock import patch
import numpy as np
import pandas as pd
from backtester import BTConfig, run_backtest
from broker_specs import DEFAULT_GOLD_SPECS as S
from config import RiskConfig, StrategyConfig
from data import make_synthetic
from indicators import build_features
from performance import check_acceptance, max_drawdown_pct, metrics, monte_carlo
import strategy_engine as se


def flat_df(n=400):
    idx = pd.date_range("2024-01-02", periods=n, freq="5min")
    return pd.DataFrame(dict(open=2000.0, high=2000.0, low=2000.0, close=2000.0, spread=20.0), index=idx)


def run_with_signal(df, side, bar_high, bar_low):
    df = df.copy()
    df.iloc[251, df.columns.get_loc("high")] = bar_high
    df.iloc[251, df.columns.get_loc("low")] = bar_low
    calls = {"n": 0}

    def fake(*a, **k):
        calls["n"] += 1
        if calls["n"] == 1:
            return se.Decision(se.Signal("T", side, 1.0, 1.0, "test"), "t")
        return se.Decision(None, "none")
    with patch("backtester.se.decide", side_effect=fake):
        return run_backtest(df, S, StrategyConfig(), RiskConfig(), BTConfig(slippage_points=5)).trades


class BacktestTests(unittest.TestCase):
    @staticmethod
    def _set(df, i, **kw):
        for c, v in kw.items():
            df.iloc[i, df.columns.get_loc(c)] = v

    @classmethod
    def _limit_run(cls, df, side, n=600):
        df = df.copy()
        calls = {"n": 0}

        def fake(*a, **k):
            calls["n"] += 1
            if calls["n"] == 1:
                return se.Decision(se.Signal("A_pullback", side, 1.0, 1.0, "test"), "t")
            return se.Decision(None, "none")
        bt = BTConfig(slippage_points=5, entry_style="limit", limit_bars=6, warmup=251)
        with patch("backtester.se.decide", side_effect=fake):
            return run_backtest(df, S, StrategyConfig(), RiskConfig(), bt)

    def test_limit_entry_fills_better_than_market(self):
        df = flat_df(600)                                        # all 2000.0
        self._set(df, 251, close=2003.0, high=2003.5)            # resume bar well above the EMA level
        res = self._limit_run(df, 1)
        self.assertEqual(len(res.trades), 1)
        self.assertAlmostEqual(res.trades.iloc[0]["entry"], 2000.0)   # limit at the retest, no entry slippage
        self.assertLess(res.trades.iloc[0]["entry"], 2000.25)         # cheaper than a market fill (spread+slip)

    def test_limit_entry_cancels_on_stop_side_touch(self):
        df = flat_df(600)
        self._set(df, 251, close=2003.0, high=2003.5)
        self._set(df, 252, open=1999.5, high=1999.8, low=1998.0, close=1998.5)  # crashes through level-sldist
        res = self._limit_run(df, 1)
        self.assertEqual(len(res.trades), 0)
        self.assertEqual(res.rejections["LIMIT: stop-side touched"], 1)

    def test_limit_entry_expires(self):
        df = flat_df(600)
        self._set(df, 251, close=2003.0, high=2003.5)
        for k in range(252, 262):   # price never retests the level within the 6-bar lifetime
            self._set(df, k, close=2004.0, high=2004.5, low=2003.5)
        res = self._limit_run(df, 1)
        self.assertEqual(len(res.trades), 0)
        self.assertEqual(res.rejections["LIMIT: timeout"], 1)
        self.assertEqual(res.n_signals, 1)

    def test_limit_short_fills_above_market(self):
        df = flat_df(600)
        self._set(df, 251, close=1997.0, low=1996.5)             # bearish resume bar below the EMA level
        res = self._limit_run(df, -1)
        self.assertEqual(len(res.trades), 1)
        self.assertAlmostEqual(res.trades.iloc[0]["entry"], 2000.0)   # sell limit fills at level (bid), ask side touched

    def test_no_lookahead_in_features(self):
        # Cut at several points INCLUDING mid-15-minute-bar cuts (2001, 2002), which expose a partial HTF bar.
        df = make_synthetic(3000, "trending", 3)
        sp = StrategyConfig()
        full = build_features(df, sp)
        for k in (2000, 2001, 2002, 2003, 2500):
            part = build_features(df.iloc[:k], sp)
            pd.testing.assert_frame_equal(full.iloc[:k], part, check_exact=False, rtol=1e-9, atol=1e-9,
                                          obj=f"features cut at {k}")

    def test_future_shock_cannot_change_past_features(self):
        # Adversarial: replace everything after the cut with a +50% / -40% jump. If ANY feature (notably the
        # M15 trend, which is aggregated from partial bars) peeks at the future, rows before the cut change.
        df = make_synthetic(3000, "trending", 3)
        sp = StrategyConfig()
        base = build_features(df, sp)
        for k in (2001, 2002, 2500, 2501):          # includes cuts in the middle of a 15-minute bar
            for mult in (1.5, 0.6):
                d2 = df.copy()
                d2.iloc[k:, d2.columns.get_indexer(["open", "high", "low", "close"])] *= mult
                shocked = build_features(d2, sp)
                pd.testing.assert_frame_equal(base.iloc[:k], shocked.iloc[:k], check_exact=False,
                                              rtol=1e-9, atol=1e-9, obj=f"cut={k} mult={mult}")

    def test_breakout_levels_use_only_prior_bars(self):
        df = make_synthetic(600, "random_walk", 4)
        sp = StrategyConfig()
        f = build_features(df, sp)
        for i in (300, 420, 555):
            n = sp.breakout_lookback
            self.assertAlmostEqual(f["hh"].iloc[i], df["high"].iloc[i - n:i].max())   # excludes bar i
            self.assertAlmostEqual(f["ll"].iloc[i], df["low"].iloc[i - n:i].min())
        # a close can exceed the prior-range high (impossible if the current bar were included)
        self.assertTrue((df["close"].iloc[250:] > f["hh"].iloc[250:]).any())

    def test_no_lookahead_in_trades(self):
        df = make_synthetic(6000, "trending", 5)
        a = run_backtest(df.iloc[:4000], S, StrategyConfig(), RiskConfig(), BTConfig()).trades
        b = run_backtest(df, S, StrategyConfig(), RiskConfig(), BTConfig()).trades
        cols = ["entry_time", "exit_time", "side", "pnl"]
        self.assertGreater(len(a), 5)
        pd.testing.assert_frame_equal(a[cols].reset_index(drop=True), b[cols].iloc[:len(a)].reset_index(drop=True))

    def test_long_fills_at_ask_plus_slippage_and_sl_wins_ties(self):
        t = run_with_signal(flat_df(), 1, 2002.0, 1998.0)      # both SL and TP touched in same bar
        self.assertEqual(len(t), 1)
        self.assertEqual(t.iloc[0]["exit_reason"], "SL")
        self.assertAlmostEqual(t.iloc[0]["entry"], 2000.0 + 0.20 + 0.05)   # ask = bid+spread, +slippage
        self.assertLess(t.iloc[0]["pnl"], 0)

    def test_long_take_profit(self):
        t = run_with_signal(flat_df(), 1, 2001.5, 2000.0)
        self.assertEqual(t.iloc[0]["exit_reason"], "TP")
        self.assertGreater(t.iloc[0]["pnl"], 0)

    def test_short_fills_at_bid_minus_slippage(self):
        t = run_with_signal(flat_df(), -1, 2000.0, 1998.5)
        self.assertAlmostEqual(t.iloc[0]["entry"], 2000.0 - 0.05)
        self.assertEqual(t.iloc[0]["exit_reason"], "TP")

    def test_account_enforced_mode_blocks_all_trades_at_10_dollars(self):
        df = make_synthetic(8000, "trending", 9)
        res = run_backtest(df, S, StrategyConfig(), RiskConfig(), BTConfig(enforce_account=True, start_equity=10.0))
        self.assertGreater(res.n_signals, 0)
        self.assertEqual(len(res.trades), 0)
        self.assertEqual(res.final_equity, 10.0)

    def test_metrics_and_drawdown(self):
        tr = pd.DataFrame(dict(pnl=[1.0, -1.0, 2.0, -1.0], r=[1, -1, 2, -1.0], equity=[11, 10, 12, 11.0],
                               exit_time=pd.date_range("2024-01-01", periods=4, freq="D")))
        m = metrics(tr, 10.0)
        self.assertAlmostEqual(m["win_rate"], 0.5)
        self.assertAlmostEqual(m["profit_factor"], 1.5)
        self.assertAlmostEqual(m["expectancy_r"], 0.25)
        self.assertAlmostEqual(max_drawdown_pct(np.array([100, 110, 99, 120.0])), 10.0)

    def test_monte_carlo_and_acceptance_fail_on_few_trades(self):
        mc = monte_carlo(np.array([1.5, -1.0] * 50))
        self.assertGreaterEqual(mc["dd_p95"], mc["dd_median"])
        self.assertFalse(check_acceptance(dict(n_trades=10, expectancy_r=0.5, profit_factor=2, max_drawdown_pct=5), mc, 1.0)["passed"])


if __name__ == "__main__":
    unittest.main()
