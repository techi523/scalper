import os, tempfile, time, unittest
from unittest.mock import patch
import pandas as pd
from broker_specs import DEFAULT_GOLD_SPECS as S
from config import BotConfig, StrategyConfig
from data import make_synthetic
from execution_engine import ExecutionEngine
from logger import get_logger
from main import run_once
from mt5_connector import MockConnector, validate_tick
from risk_manager import RiskDecision, RiskManager
from state import StateStore
import strategy_engine as se
from trade_manager import TradeManager

OK = RiskDecision(True, 0.1, "ok", 20.0)


def fake_signal(*a, **k):
    return se.Decision(se.Signal("T", 1, 2.0, 3.0, "test setup"), "T: test setup", "TREND")


class ExecTests(unittest.TestCase):
    def setUp(self):
        self.cfg, self.conn, self.store = BotConfig(), MockConnector(), StateStore(":memory:")
        self.ex = ExecutionEngine(self.cfg, self.conn, S, self.store)

    def test_trading_disabled_by_default(self):
        self.assertFalse(BotConfig().trading_enabled)
        o = self.ex.place(1, OK, 2000, 2, 3, "bar1", "r")
        self.assertFalse(o.placed)
        self.assertEqual(self.conn.sent, [])

    def test_places_with_correct_sl_tp_and_blocks_duplicates(self):
        self.cfg.trading_enabled = True
        o = self.ex.place(1, OK, 2000, 2, 3, "bar1", "r")
        self.assertTrue(o.placed)
        self.assertEqual((self.conn.sent[0]["sl"], self.conn.sent[0]["tp"]), (1998, 2003))
        self.assertFalse(self.ex.place(1, OK, 2000, 2, 3, "bar1", "r").placed)
        self.assertEqual(len(self.conn.sent), 1)

    def test_short_sl_tp_direction(self):
        self.cfg.trading_enabled = True
        self.ex.place(-1, OK, 2000, 2, 3, "b", "r")
        self.assertEqual((self.conn.sent[0]["sl"], self.conn.sent[0]["tp"]), (2002, 1997))

    def test_rejected_partial_exception_and_risk_refusal(self):
        self.cfg.trading_enabled = True
        self.conn.reject_next = True
        self.assertIn("rejected", self.ex.place(1, OK, 2000, 2, 3, "a", "r").reason)
        self.conn.reject_next, self.conn.partial_fill = False, True
        self.assertIn("PARTIAL", self.ex.place(1, OK, 2000, 2, 3, "b", "r").reason)
        self.conn.partial_fill, self.conn.raise_on_send = False, True
        o = self.ex.place(1, OK, 2000, 2, 3, "c", "r")
        self.assertFalse(o.placed)
        self.assertFalse(self.ex.place(1, OK, 2000, 2, 3, "c", "r").placed)   # retry same bar blocked
        self.assertFalse(self.ex.place(1, RiskDecision(False, reason="nope"), 2000, 2, 3, "d", "r").placed)

    def test_live_account_blocked_without_authorization(self):
        self.cfg.trading_enabled = True
        self.conn.is_demo = False
        self.assertTrue(any("LIVE" in p for p in self.ex.startup_checks()))
        self.assertIn("live", self.ex.place(1, OK, 2000, 2, 3, "x", "r").reason.lower())
        self.cfg.demo_only, self.cfg.live_authorization_token = False, "abc"
        with patch.dict(os.environ, {"LIVE_AUTH_TOKEN": "abc"}):
            self.assertTrue(self.cfg.live_allowed())
        with patch.dict(os.environ, {"LIVE_AUTH_TOKEN": "wrong"}):
            self.assertFalse(self.cfg.live_allowed())

    def test_startup_disconnected_and_tick_validation(self):
        self.conn.connected = False
        self.assertTrue(self.ex.startup_checks())
        self.assertFalse(validate_tick({"bid": 2001, "ask": 2000, "time": 0}, now=1)[0])      # crossed
        self.assertFalse(validate_tick({"bid": 2000, "ask": 2000.2, "time": 0}, now=100)[0])  # stale
        self.assertTrue(validate_tick({"bid": 2000, "ask": 2000.2, "time": 99}, now=100)[0])

    def test_trade_manager_time_exit(self):
        self.cfg.trading_enabled = True
        self.ex.place(1, OK, 2000, 2, 3, "t", "r")
        tm = TradeManager(self.conn, S.symbol, 600)
        self.assertEqual(tm.manage(now=self.conn._pos[0]["time"] + 10), [])
        self.assertEqual(len(tm.manage(now=self.conn._pos[0]["time"] + 601)), 1)
        self.assertEqual(self.conn.positions(S.symbol), [])

    def test_place_limit_sets_sl_tp_and_blocks_second(self):
        self.cfg.trading_enabled = True
        o = self.ex.place_limit(1, OK, 1999.0, 2, 3, "bar1", "r", 1234567890)
        self.assertTrue(o.placed)
        pend = self.conn._orders[o.result.ticket]
        self.assertEqual((pend["sl"], pend["tp"]), (1997.0, 2002.0))
        self.assertFalse(self.ex.place_limit(1, OK, 1998.0, 2, 3, "b2", "r", 1).placed)   # one pending at a time

    def test_limit_refused_when_trading_disabled_and_bad_level(self):
        o = self.ex.place_limit(1, OK, 1999.0, 2, 3, "b", "r", 1)
        self.assertFalse(o.placed)
        self.assertIn("DRY RUN", o.reason)
        self.cfg.trading_enabled = True
        self.assertIn("invalid", self.ex.place_limit(1, OK, 0.0, 2, 3, "b", "r", 1).reason)


class MainCycleTests(unittest.TestCase):
    def setUp(self):
        os.chdir(tempfile.mkdtemp())
        self.cfg, self.log = BotConfig(), get_logger("t", path=None)
        self.conn = MockConnector(equity=10_000, rates=make_synthetic(700, "trending", 2))
        self.store = StateStore(":memory:")
        self.rm = RiskManager(self.cfg.risk, S, self.store, "KILLFILE")
        self.ex = ExecutionEngine(self.cfg, self.conn, S, self.store)
        self.tm = TradeManager(self.conn, S.symbol, 1e9)

    def cycle(self, fresh=False):
        if fresh:
            self.store.set("last_bar", "")
        return run_once(self.cfg, self.conn, S, self.rm, self.ex, self.tm, self.store, log=self.log)

    def test_kill_disconnect_stale_data(self):
        self.rm.emergency_stop()
        self.assertIn("Kill", self.cycle()["reason"])
        self.rm.clear_emergency_stop()
        self.conn.connected = False
        self.assertIn("Disconnected", self.cycle()["reason"])
        self.conn.connected, self.conn.stale = True, True
        self.assertIn("Bad market data", self.cycle()["reason"])

    def test_one_decision_per_closed_bar(self):
        self.cycle()
        self.assertIn("Waiting", self.cycle()["reason"])

    def test_dry_run_then_enabled_flow(self):
        with patch("main.se.decide", fake_signal):
            self.assertIn("DRY RUN", self.cycle()["reason"])
            self.assertEqual(self.conn.sent, [])
            self.cfg.trading_enabled = True
            self.store.set("last_bar", "")
            out = self.cycle()
            self.assertEqual(out["action"], "order", out)
            self.assertEqual(len(self.conn.sent), 1)

    def test_ten_dollar_account_rejected_by_risk_gate(self):
        self.conn.equity = 10.0
        self.cfg.trading_enabled = True
        with patch("main.se.decide", fake_signal):
            out = self.cycle()
        self.assertIn("REJECTED by risk gate", out["reason"])
        self.assertIn("Minimum lot", out["reason"])
        self.assertEqual(self.conn.sent, [])

    def test_pending_limit_lifecycle(self):
        self.cfg.trading_enabled = True
        idx = pd.date_range("2024-01-02", periods=6, freq="5min")
        rates = pd.DataFrame(dict(open=2000.0, high=2000.5, low=1999.9, close=2000.2, spread=20.0), index=idx)
        self.conn._rates = rates
        ticket = self.conn._ticket + 7
        self.conn._orders[ticket] = dict(ticket=ticket, side=1, volume=0.1, price=1999.0,
                                         sl=1997.0, tp=2002.0, expiration=time.time() + 9999)
        self.store.set("pending_ticket", ticket)
        self.store.set("pending_side", 1)
        self.store.set("pending_level", 1999.0)
        self.store.set("pending_sl_dist", 2.0)
        self.store.set("pending_expires", str(pd.Timestamp("2024-01-02 00:40")))
        out = self.cycle(fresh=True)
        self.assertIn("Pending limit active", out["reason"])
        self.conn.fill_pending(ticket)
        out = self.cycle(fresh=True)
        self.assertIn("filled", out["reason"])
        self.assertEqual(self.store.getf("pending_ticket", 0), 0)
        self.assertEqual(len(self.conn.positions(S.symbol)), 1)

    def test_pending_limit_cancelled_on_stop_side(self):
        self.cfg.trading_enabled = True
        idx = pd.date_range("2024-01-02", periods=6, freq="5min")
        rates = pd.DataFrame(dict(open=1999.5, high=1999.8, low=1996.5, close=1997.0, spread=20.0), index=idx)
        self.conn._rates = rates
        ticket = self.conn._ticket + 7
        self.conn._orders[ticket] = dict(ticket=ticket, side=1, volume=0.1, price=1999.0,
                                         sl=1997.0, tp=2002.0, expiration=time.time() + 9999)
        self.store.set("pending_ticket", ticket)
        self.store.set("pending_side", 1)
        self.store.set("pending_level", 1999.0)
        self.store.set("pending_sl_dist", 2.0)
        self.store.set("pending_expires", str(pd.Timestamp("2024-01-02 00:40")))
        out = self.cycle(fresh=True)
        self.assertIn("stop side", out["reason"])
        self.assertEqual(self.conn._orders, {})
        self.assertEqual(self.store.getf("pending_ticket", 0), 0)

    def test_trade_manager_breakeven_never_widens(self):
        tm = TradeManager(self.conn, S.symbol, 1e9, StrategyConfig(breakeven_rr=1.0, trail_atr_mult=2.0))
        self.conn._pos.append(dict(ticket=1, side=1, volume=0.1, price=2000.0, sl=1998.0,
                                   tp=2004.0, time=time.time(), profit=0.0))
        self.conn.bid = 2003.0          # +1.5R favourable move -> lift SL to entry
        tm.manage()
        self.assertAlmostEqual(self.conn.positions(S.symbol)[0]["sl"], 2000.0)
        self.conn._pos[0]["sl"] = 2001.0        # already above entry -> must NOT widen back down
        tm.manage()
        self.assertAlmostEqual(self.conn.positions(S.symbol)[0]["sl"], 2001.0)
        self.assertFalse(tm.protect(dict(side=1, price=2000.0, sl=0.0)))   # no initial stop: nothing to protect


if __name__ == "__main__":
    unittest.main()
