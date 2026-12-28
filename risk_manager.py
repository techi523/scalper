"""Independent risk module. Strategies and optimizers cannot bypass it.

Every decision returns a RiskDecision with an explicit, human-readable reason.
"""
from __future__ import annotations
import os, time
from dataclasses import dataclass
from broker_specs import SymbolSpecs
from config import RiskConfig
from state import StateStore


@dataclass
class RiskDecision:
    approved: bool
    volume: float = 0.0
    reason: str = ""
    risk_amount: float = 0.0


class RiskManager:
    def __init__(self, cfg: RiskConfig, specs: SymbolSpecs, store: StateStore,
                 kill_file: str = "KILL"):
        self.cfg, self.specs, self.store, self.kill_file = cfg, specs, store, kill_file

    # ---- state helpers -------------------------------------------------
    def update_equity(self, equity: float, now: float | None = None) -> None:
        today = StateStore.day_key(now)
        if self.store.get("day") != today:
            self.store.set("day", today)
            self.store.set("day_start_equity", equity)
        peak = max(self.store.getf("peak_equity", equity), equity)
        self.store.set("peak_equity", peak)

    def record_trade_result(self, pnl: float, now: float | None = None) -> None:
        now = now or time.time()
        streak = int(self.store.getf("loss_streak", 0))
        streak = streak + 1 if pnl < 0 else 0
        self.store.set("loss_streak", streak)
        if streak >= self.cfg.consecutive_loss_limit:
            self.store.set("cooldown_until", now + self.cfg.cooldown_minutes * 60)
            self.store.set("loss_streak", 0)

    def emergency_stop(self) -> None:
        self.store.set("emergency_stop", 1)

    def clear_emergency_stop(self) -> None:
        self.store.set("emergency_stop", 0)

    def kill_active(self) -> bool:
        return os.path.exists(self.kill_file) or self.store.getf("emergency_stop", 0) == 1

    # ---- sizing --------------------------------------------------------
    def position_size(self, equity: float, stop_distance: float) -> tuple[float, float]:
        """Return (volume, risk_amount_at_that_volume). volume may be < volume_min => 0."""
        vpu = self.specs.value_per_price_unit()
        budget = equity * self.cfg.risk_per_trade_pct / 100.0
        raw = budget / (stop_distance * vpu)
        vol = min(self.specs.round_volume(raw), self.specs.volume_max)
        return vol, vol * stop_distance * vpu

    # ---- the gate ------------------------------------------------------
    def evaluate(self, *, equity: float, free_margin: float, price: float,
                 stop_distance: float, spread_points: float, open_positions: int,
                 last_tick_age_s: float, now: float | None = None,
                 duplicate_signal: bool = False) -> RiskDecision:
        now = now or time.time()
        c = self.cfg
        self.update_equity(equity, now)

        if self.kill_active():
            return RiskDecision(False, reason="Kill switch / emergency stop active")
        if duplicate_signal:
            return RiskDecision(False, reason="Duplicate signal: order already placed for this bar")
        if last_tick_age_s > c.stale_tick_seconds:
            return RiskDecision(False, reason=f"Stale price data ({last_tick_age_s:.0f}s old)")
        if stop_distance <= 0 or price <= 0:
            return RiskDecision(False, reason="Invalid stop distance or price")
        if stop_distance < self.specs.stops_level_points * self.specs.point:
            return RiskDecision(False, reason="Stop closer than broker minimum stop distance")
        if spread_points > c.max_spread_points:
            return RiskDecision(False, reason=f"Spread {spread_points:.0f} pts > max {c.max_spread_points:.0f}")
        if open_positions >= c.max_open_positions:
            return RiskDecision(False, reason="Max open positions reached")
        if now < self.store.getf("cooldown_until", 0):
            return RiskDecision(False, reason="Consecutive-loss cooldown active")

        start = self.store.getf("day_start_equity", equity)
        if start > 0 and (start - equity) / start * 100 >= c.max_daily_loss_pct:
            return RiskDecision(False, reason="Daily loss limit reached")
        peak = self.store.getf("peak_equity", equity)
        if peak > 0 and (peak - equity) / peak * 100 >= c.max_drawdown_pct:
            return RiskDecision(False, reason="Max drawdown limit reached")

        vol, risk_amt = self.position_size(equity, stop_distance)
        budget = equity * c.risk_per_trade_pct / 100.0
        if vol < self.specs.volume_min:
            # Would need to trade the minimum lot; check what that would actually risk.
            min_risk = self.specs.volume_min * stop_distance * self.specs.value_per_price_unit()
            return RiskDecision(
                False, reason=(f"Minimum lot {self.specs.volume_min} would risk ${min_risk:.2f} "
                               f"({100*min_risk/equity:.1f}% of equity) > budget ${budget:.2f} "
                               f"({c.risk_per_trade_pct}%). Trade skipped."),
                risk_amount=min_risk)
        margin = self.specs.margin_required(price, vol)
        if free_margin < margin * (1 + c.min_free_margin_pct / 100.0):
            return RiskDecision(False, reason=f"Insufficient free margin (need ~${margin:.2f})")
        return RiskDecision(True, volume=vol, risk_amount=risk_amt,
                            reason=f"Approved {vol} lots risking ${risk_amt:.2f}")
