"""Symbol/contract specifications. NEVER hardcode broker values: load from MT5 at runtime.

DEFAULT_GOLD_SPECS is an ASSUMPTION used only by tests/backtests when no terminal is available.
It must be replaced by `load_specs_from_mt5` before any demo trading.
"""
from __future__ import annotations
import math
from dataclasses import dataclass


@dataclass(frozen=True)
class SymbolSpecs:
    symbol: str
    point: float              # smallest price increment (e.g. 0.01)
    tick_size: float
    tick_value: float         # account-currency value of one tick for 1.0 lot
    contract_size: float      # units per 1.0 lot (gold typically 100 oz)
    volume_min: float
    volume_max: float
    volume_step: float
    stops_level_points: float # min SL/TP distance from price
    leverage: float
    commission_per_lot: float = 0.0   # round-turn, account currency (VERIFY)

    def value_per_price_unit(self) -> float:
        """Account-currency P/L per 1.0 price unit move for 1.0 lot."""
        return self.tick_value / self.tick_size

    def round_volume(self, vol: float) -> float:
        steps = math.floor(vol / self.volume_step + 1e-9)
        return round(steps * self.volume_step, 8)

    def margin_required(self, price: float, volume: float) -> float:
        return price * self.contract_size * volume / self.leverage


# ASSUMED standard-account gold specs (UNVERIFIED). Feasible only for accounts where the min lot
# can size down to the risk budget (>= ~$200 with 1.5xATR stops).
DEFAULT_GOLD_SPECS = SymbolSpecs(
    symbol="XAUUSD", point=0.01, tick_size=0.01, tick_value=1.0, contract_size=100.0,
    volume_min=0.01, volume_max=50.0, volume_step=0.01, stops_level_points=0,
    leverage=500.0, commission_per_lot=0.0)


# Read live from Headway MT5 demo terminal (symbol_info, 2026-10-20). 1 lot = 1 oz, so the
# minimum lot 0.01 = 0.01 oz and a $1 price move moves P/L by $0.01: real position sizing IS
# possible on tiny accounts. Always re-verify with load_specs_from_mt5 on your own terminal.
DEFAULT_CENT_GOLD_SPECS = SymbolSpecs(
    symbol="XAUUSDc", point=0.01, tick_size=0.01, tick_value=0.01, contract_size=1.0,
    volume_min=0.01, volume_max=1000.0, volume_step=0.01, stops_level_points=0,
    leverage=1000.0, commission_per_lot=0.0)


def load_specs_from_mt5(mt5, symbol: str, leverage: float) -> SymbolSpecs:
    """Read real specs from an initialized MetaTrader5 module/connector."""
    if not mt5.symbol_select(symbol, True):
        raise RuntimeError(f"Symbol {symbol!r} not found/selectable on this broker")
    i = mt5.symbol_info(symbol)
    if i is None:
        raise RuntimeError(f"symbol_info({symbol}) returned None")
    return SymbolSpecs(symbol=symbol, point=i.point, tick_size=i.trade_tick_size,
                       tick_value=i.trade_tick_value, contract_size=i.trade_contract_size,
                       volume_min=i.volume_min, volume_max=i.volume_max,
                       volume_step=i.volume_step, stops_level_points=i.trade_stops_level,
                       leverage=leverage)


def feasibility_report(specs: SymbolSpecs, equity: float, price: float, risk_pct: float,
                       stop_distance_price: float, typical_spread_price: float) -> dict:
    """Can this account trade this instrument within its risk budget? Honest numeric answer."""
    vpu = specs.value_per_price_unit()
    risk_budget = equity * risk_pct / 100.0
    loss_at_min = specs.volume_min * stop_distance_price * vpu
    spread_cost_min = specs.volume_min * typical_spread_price * vpu
    margin_min = specs.margin_required(price, specs.volume_min)
    max_stop_in_budget = risk_budget / (specs.volume_min * vpu)
    return {
        "equity": equity, "risk_budget": round(risk_budget, 4),
        "min_lot": specs.volume_min,
        "loss_at_min_lot_for_stop": round(loss_at_min, 4),
        "loss_pct_of_equity": round(100 * loss_at_min / equity, 2),
        "spread_cost_min_lot": round(spread_cost_min, 4),
        "margin_required_min_lot": round(margin_min, 4),
        "max_stop_distance_within_budget": round(max_stop_in_budget, 4),
        "feasible_within_risk_budget": loss_at_min <= risk_budget and margin_min < equity,
    }
