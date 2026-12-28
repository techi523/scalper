"""Order placement with hard safeguards. The ONLY module that sends orders."""
from __future__ import annotations
from dataclasses import dataclass
from broker_specs import SymbolSpecs
from config import BotConfig
from mt5_connector import Connector, OrderResult
from risk_manager import RiskDecision


@dataclass
class ExecOutcome:
    placed: bool
    reason: str
    result: OrderResult | None = None


class ExecutionEngine:
    def __init__(self, cfg: BotConfig, conn: Connector, specs: SymbolSpecs, store):
        self.cfg, self.conn, self.specs, self.store = cfg, conn, specs, store

    def startup_checks(self) -> list[str]:
        """Return list of blocking problems (empty list == OK to run)."""
        problems = []
        if not self.conn.is_connected():
            problems.append("Not connected to broker terminal")
            return problems
        a = self.conn.account_info()
        if not a["is_demo"] and not self.cfg.live_allowed():
            problems.append("Account is LIVE but live trading is not explicitly authorized (demo-only mode)")
        if self.cfg.account_type == "standard" and a["equity"] < 100:
            problems.append(f"Equity ${a['equity']:.2f}: expect the risk gate to refuse most trades (min-lot constraint)")
        return problems

    def place(self, side: int, decision: RiskDecision, entry_ref: float, sl_dist: float, tp_dist: float,
              bar_key: str, reason: str) -> ExecOutcome:
        if not self.cfg.trading_enabled:
            return ExecOutcome(False, "DRY RUN: trading_enabled=False (order not sent)")
        if not decision.approved:
            return ExecOutcome(False, f"Risk gate refused: {decision.reason}")
        a = self.conn.account_info()
        if not a["is_demo"] and not self.cfg.live_allowed():
            return ExecOutcome(False, "Refused: live account without explicit live authorization")
        if self.store.get("last_order_bar") == bar_key:
            return ExecOutcome(False, "Duplicate order guard: already traded this bar")
        sl = entry_ref - side * sl_dist
        tp = entry_ref + side * tp_dist
        self.store.set("last_order_bar", bar_key)          # set BEFORE sending: never double-send on retry
        try:
            res = self.conn.send_order(self.specs.symbol, side, decision.volume, sl, tp,
                                       int(self.cfg.risk.max_slippage_points), reason)
        except Exception as e:
            return ExecOutcome(False, f"Order send failed (exception): {e}")
        if not res.ok:
            return ExecOutcome(False, f"Order rejected retcode={res.retcode} {res.comment}", res)
        if res.filled_volume + 1e-9 < decision.volume:
            return ExecOutcome(True, f"PARTIAL FILL {res.filled_volume}/{decision.volume}: managing actual volume", res)
        return ExecOutcome(True, "Order placed", res)

    def place_limit(self, side: int, decision: RiskDecision, level: float, sl_dist: float, tp_dist: float,
                    bar_key: str, reason: str, expiration: float) -> ExecOutcome:
        """Pending retest entry (backtester entry_style='limit' parity). No entry slippage is assumed."""
        if not self.cfg.trading_enabled:
            return ExecOutcome(False, "DRY RUN: limit order not sent")
        if not decision.approved:
            return ExecOutcome(False, f"Risk gate refused: {decision.reason}")
        a = self.conn.account_info()
        if not a["is_demo"] and not self.cfg.live_allowed():
            return ExecOutcome(False, "Refused: live account without explicit live authorization")
        if self.store.getf("pending_ticket", 0) > 0:
            return ExecOutcome(False, "Refused: a pending limit order is already active")
        if level <= 0:
            return ExecOutcome(False, "Refused: invalid limit level")
        sl, tp = level - side * sl_dist, level + side * tp_dist
        try:
            res = self.conn.send_limit(self.specs.symbol, side, decision.volume, level, sl, tp, expiration, reason)
        except Exception as e:
            return ExecOutcome(False, f"Limit order send failed (exception): {e}")
        if not res.ok:
            return ExecOutcome(False, f"Limit order rejected retcode={res.retcode} {res.comment}", res)
        self.store.set("last_order_bar", bar_key)
        self.store.set("pending_ticket", res.ticket)
        return ExecOutcome(True, f"Limit order placed @ {level:.2f}", res)
