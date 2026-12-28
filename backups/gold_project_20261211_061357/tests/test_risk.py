import os, tempfile, unittest
from dataclasses import replace
from broker_specs import DEFAULT_GOLD_SPECS as S, feasibility_report
from config import RiskConfig
from risk_manager import RiskManager
from state import StateStore

NOW = 1_700_000_000.0


class RiskTests(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.db = os.path.join(self.d, "s.db")
        self.kill = os.path.join(self.d, "KILL")
        self.rm = RiskManager(RiskConfig(), S, StateStore(self.db), self.kill)
        self.kw = dict(equity=10_000, free_margin=10_000, price=2000.0, stop_distance=2.0, spread_points=25,
                       open_positions=0, last_tick_age_s=1, now=NOW)

    def ev(self, rm=None, **o):
        return (rm or self.rm).evaluate(**{**self.kw, **o})

    def test_approves_adequate_account_with_correct_size(self):
        d = self.ev()
        self.assertTrue(d.approved, d.reason)
        self.assertAlmostEqual(d.volume, 0.25)
        self.assertLessEqual(d.risk_amount, 10_000 * 0.005 + 1e-9)

    def test_ten_dollar_account_refuses_to_trade(self):
        d = self.ev(equity=10, free_margin=10)
        self.assertFalse(d.approved)
        self.assertIn("Minimum lot", d.reason)

    def test_spread_stale_positions_duplicate(self):
        self.assertIn("Spread", self.ev(spread_points=100).reason)
        self.assertIn("Stale", self.ev(last_tick_age_s=60).reason)
        self.assertIn("Max open", self.ev(open_positions=1).reason)
        self.assertIn("Duplicate", self.ev(duplicate_signal=True).reason)

    def test_min_broker_stop_distance(self):
        rm = RiskManager(RiskConfig(), replace(S, stops_level_points=50), StateStore(":memory:"), self.kill)
        self.assertIn("minimum stop", self.ev(rm, stop_distance=0.2).reason)

    def test_margin_check(self):
        d = self.ev(free_margin=5)
        self.assertFalse(d.approved)
        self.assertIn("free margin", d.reason)

    def test_daily_loss_limit_survives_restart(self):
        self.assertTrue(self.ev().approved)                       # establishes day-start equity 10000
        rm2 = RiskManager(RiskConfig(), S, StateStore(self.db), self.kill)   # simulated restart
        d = self.ev(rm2, equity=9_600, free_margin=9_600)         # -4% >= 3%
        self.assertFalse(d.approved)
        self.assertIn("Daily loss", d.reason)

    def test_max_drawdown(self):
        st = StateStore(self.db)
        st.set("day", StateStore.day_key(NOW)); st.set("day_start_equity", 8000); st.set("peak_equity", 10000)
        d = self.ev(equity=8000, free_margin=8000)
        self.assertIn("drawdown", d.reason)

    def test_cooldown_after_consecutive_losses_and_reset_by_win(self):
        for _ in range(3):
            self.rm.record_trade_result(-1, NOW)
        self.assertIn("cooldown", self.ev().reason)
        self.assertTrue(self.ev(now=NOW + 2 * 3600).approved)
        self.rm.record_trade_result(-1, NOW); self.rm.record_trade_result(1, NOW)
        self.assertEqual(self.rm.store.getf("loss_streak"), 0)

    def test_kill_switch_file_and_emergency_stop(self):
        open(self.kill, "w").close()
        self.assertIn("Kill", self.ev().reason)
        os.remove(self.kill)
        self.assertTrue(self.ev().approved)
        self.rm.emergency_stop()
        self.assertIn("Kill", self.ev().reason)
        self.rm.clear_emergency_stop()
        self.assertTrue(self.ev().approved)

    def test_lot_step_rounding_and_no_risk_escalation_after_losses(self):
        self.assertEqual(self.rm.position_size(10_000, 3.0)[0], 0.16)   # rounds DOWN
        before = self.rm.position_size(10_000, 2.0)
        self.rm.record_trade_result(-5, NOW); self.rm.record_trade_result(-5, NOW)
        self.assertEqual(before, self.rm.position_size(10_000, 2.0))    # no martingale

    def test_feasibility_report(self):
        self.assertFalse(feasibility_report(S, 10, 2000, 0.5, 2.0, 0.3)["feasible_within_risk_budget"])
        self.assertTrue(feasibility_report(S, 10_000, 2000, 0.5, 2.0, 0.3)["feasible_within_risk_budget"])


if __name__ == "__main__":
    unittest.main()
