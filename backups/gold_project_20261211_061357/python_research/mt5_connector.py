"""Broker connectivity behind a small interface so everything is testable without MT5.

MT5Connector: real, Windows-only (official `MetaTrader5` package). UNTESTED here (no terminal available);
validate it on a DEMO account first. MockConnector: deterministic in-memory broker for tests.
"""
from __future__ import annotations
import time
from dataclasses import dataclass
from typing import Optional, Protocol
import pandas as pd


@dataclass
class OrderResult:
    ok: bool
    ticket: int = 0
    retcode: int = 0
    filled_volume: float = 0.0
    price: float = 0.0
    comment: str = ""


class Connector(Protocol):
    def is_connected(self) -> bool: ...
    def account_info(self) -> dict: ...
    def tick(self, symbol: str) -> Optional[dict]: ...
    def rates(self, symbol: str, timeframe: str, n: int) -> pd.DataFrame: ...
    def positions(self, symbol: str) -> list[dict]: ...
    def send_order(self, symbol: str, side: int, volume: float, sl: float, tp: float,
                   deviation_points: int, comment: str) -> OrderResult: ...
    def send_limit(self, symbol: str, side: int, volume: float, level: float, sl: float, tp: float,
                   expiration: float, comment: str) -> OrderResult: ...
    def cancel_order(self, ticket: int) -> OrderResult: ...
    def order_get(self, ticket: int) -> Optional[dict]: ...
    def close_position(self, ticket: int) -> OrderResult: ...
    def modify_sl(self, ticket: int, sl: float) -> OrderResult: ...


def validate_tick(t: Optional[dict], now: Optional[float] = None, max_age: float = 10.0) -> tuple[bool, str]:
    now = now or time.time()
    if not t:
        return False, "No tick"
    if not (t["bid"] > 0 and t["ask"] > 0 and t["ask"] >= t["bid"]):
        return False, "Invalid tick (non-positive or crossed prices)"
    if now - t["time"] > max_age:
        return False, f"Stale tick ({now - t['time']:.0f}s)"
    return True, "ok"


class MT5Connector:
    TF = {"M1": "TIMEFRAME_M1", "M5": "TIMEFRAME_M5", "M15": "TIMEFRAME_M15"}

    def __init__(self, login: int, password: str, server: str, magic: int = 880011):
        import MetaTrader5 as mt5          # Windows only; imported lazily
        self.mt5, self.magic = mt5, magic
        if not mt5.initialize(login=login, password=password, server=server):
            raise ConnectionError(f"MT5 initialize failed: {mt5.last_error()}")

    def is_connected(self) -> bool:
        ti = self.mt5.terminal_info()
        return bool(ti and ti.connected)

    def account_info(self) -> dict:
        a = self.mt5.account_info()
        if a is None:
            raise ConnectionError("account_info() returned None")
        return dict(balance=a.balance, equity=a.equity, free_margin=a.margin_free, leverage=a.leverage,
                    is_demo=(a.trade_mode == self.mt5.ACCOUNT_TRADE_MODE_DEMO), currency=a.currency)

    def tick(self, symbol):
        t = self.mt5.symbol_info_tick(symbol)
        return None if t is None else dict(bid=t.bid, ask=t.ask, time=t.time)

    def rates(self, symbol, timeframe, n):
        arr = self.mt5.copy_rates_from_pos(symbol, getattr(self.mt5, self.TF[timeframe]), 0, n)
        if arr is None or len(arr) == 0:
            raise ConnectionError("No rates returned")
        df = pd.DataFrame(arr)
        df["time"] = pd.to_datetime(df["time"], unit="s")
        return df.set_index("time")[["open", "high", "low", "close", "spread"]]

    def positions(self, symbol):
        ps = self.mt5.positions_get(symbol=symbol) or []
        return [dict(ticket=p.ticket, side=1 if p.type == 0 else -1, volume=p.volume, price=p.price_open,
                     sl=p.sl, tp=p.tp, time=p.time, profit=p.profit) for p in ps if p.magic == self.magic]

    def _send(self, req) -> OrderResult:
        try:
            r = self.mt5.order_send(req)
        except Exception as e:  # network/terminal failure
            return OrderResult(False, comment=f"exception: {e}")
        if r is None:
            return OrderResult(False, comment=f"order_send None: {self.mt5.last_error()}")
        ok = r.retcode == self.mt5.TRADE_RETCODE_DONE
        return OrderResult(ok, r.order, r.retcode, r.volume, r.price, r.comment)

    def send_order(self, symbol, side, volume, sl, tp, deviation_points, comment):
        t = self.tick(symbol)
        if t is None:
            return OrderResult(False, comment="no tick")
        req = dict(action=self.mt5.TRADE_ACTION_DEAL, symbol=symbol, volume=volume,
                   type=self.mt5.ORDER_TYPE_BUY if side == 1 else self.mt5.ORDER_TYPE_SELL,
                   price=t["ask"] if side == 1 else t["bid"], sl=sl, tp=tp, deviation=deviation_points,
                   magic=self.magic, comment=comment[:30], type_time=self.mt5.ORDER_TIME_GTC,
                   type_filling=self.mt5.ORDER_FILLING_IOC)   # VERIFY filling mode per broker/symbol
        return self._send(req)

    def send_limit(self, symbol, side, volume, level, sl, tp, expiration, comment):
        """Pending retest entry. expiration = unix seconds (ORDER_TIME_SPECIFIED auto-cancels)."""
        req = dict(action=self.mt5.TRADE_ACTION_PENDING, symbol=symbol, volume=volume,
                   type=self.mt5.ORDER_TYPE_BUY_LIMIT if side == 1 else self.mt5.ORDER_TYPE_SELL_LIMIT,
                   price=level, sl=sl, tp=tp, magic=self.magic, comment=comment[:30],
                   type_time=self.mt5.ORDER_TIME_SPECIFIED, expiration=expiration,
                   type_filling=self.mt5.ORDER_FILLING_RETURN)   # VERIFY filling/expiration mode per broker
        return self._send(req)

    def cancel_order(self, ticket):
        req = dict(action=self.mt5.TRADE_ACTION_REMOVE, order=ticket)
        return self._send(req)

    def order_get(self, ticket):
        ps = self.mt5.orders_get(ticket=ticket)
        if not ps:
            return None
        o = ps[0]
        return dict(ticket=o.ticket, side=1 if o.type == self.mt5.ORDER_TYPE_BUY_LIMIT else -1,
                    volume=o.volume_current, price=o.price_open, sl=o.sl, tp=o.tp,
                    time_setup=o.time_setup, time_done=o.done_time)

    def close_position(self, ticket):
        ps = self.mt5.positions_get(ticket=ticket)
        if not ps:
            return OrderResult(False, comment="position not found")
        p = ps[0]
        t = self.mt5.symbol_info_tick(p.symbol)
        req = dict(action=self.mt5.TRADE_ACTION_DEAL, symbol=p.symbol, volume=p.volume, position=ticket,
                   type=self.mt5.ORDER_TYPE_SELL if p.type == 0 else self.mt5.ORDER_TYPE_BUY,
                   price=t.bid if p.type == 0 else t.ask, deviation=20, magic=self.magic,
                   type_time=self.mt5.ORDER_TIME_GTC, type_filling=self.mt5.ORDER_FILLING_IOC)
        return self._send(req)

    def modify_sl(self, ticket, sl):
        """Tighten the stop on an open position (server-side SLTP modification)."""
        ps = self.mt5.positions_get(ticket=ticket)
        if not ps:
            return OrderResult(False, comment="position not found")
        p = ps[0]
        req = dict(action=self.mt5.TRADE_ACTION_SLTP, symbol=p.symbol, position=ticket,
                   sl=sl, tp=p.tp)
        return self._send(req)


class MockConnector:
    """Deterministic fake broker with injectable failures."""
    def __init__(self, equity=10_000.0, is_demo=True, bid=2000.0, spread=0.25, rates: pd.DataFrame | None = None):
        self.equity, self.is_demo, self.bid, self.spread = equity, is_demo, bid, spread
        self.connected, self.stale, self.reject_next, self.partial_fill, self.raise_on_send = True, False, False, False, False
        self._rates, self._pos, self._ticket, self.sent = rates, [], 1000, []
        self._orders = {}

    def is_connected(self): return self.connected
    def account_info(self):
        if not self.connected:
            raise ConnectionError("disconnected")
        return dict(balance=self.equity, equity=self.equity, free_margin=self.equity, leverage=500, is_demo=self.is_demo, currency="USD")
    def tick(self, symbol):
        return dict(bid=self.bid, ask=self.bid + self.spread, time=time.time() - (60 if self.stale else 0))
    def rates(self, symbol, timeframe, n):
        if self._rates is None:
            raise ConnectionError("no rates")
        return self._rates.tail(n)
    def positions(self, symbol): return list(self._pos)
    def send_order(self, symbol, side, volume, sl, tp, deviation_points, comment):
        if self.raise_on_send:
            raise ConnectionError("network down")
        self.sent.append(dict(side=side, volume=volume, sl=sl, tp=tp))
        if self.reject_next:
            return OrderResult(False, retcode=10006, comment="rejected")
        self._ticket += 1
        fv = volume / 2 if self.partial_fill else volume
        self._pos.append(dict(ticket=self._ticket, side=side, volume=fv, price=self.bid, sl=sl, tp=tp, time=time.time(), profit=0.0))
        return OrderResult(True, self._ticket, 10009, fv, self.bid, "done")

    def send_limit(self, symbol, side, volume, level, sl, tp, expiration, comment):
        if self.raise_on_send:
            raise ConnectionError("network down")
        if self.reject_next:
            return OrderResult(False, retcode=10006, comment="rejected")
        self._ticket += 1
        self._orders[self._ticket] = dict(ticket=self._ticket, side=side, volume=volume, price=level,
                                          sl=sl, tp=tp, expiration=expiration)
        return OrderResult(True, self._ticket, 10009, volume, level, "limit placed")

    def cancel_order(self, ticket):
        self._orders.pop(ticket, None)
        return OrderResult(True, ticket, 10009)

    def order_get(self, ticket):
        return self._orders.get(ticket)

    def fill_pending(self, ticket=None):
        """TESTS ONLY: move one pending order to an open position (broker accepts the retest fill)."""
        if not self._orders:
            return None
        if ticket is None:
            ticket = min(self._orders)
        o = self._orders.pop(ticket)
        self._pos.append(dict(ticket=o["ticket"], side=o["side"], volume=o["volume"], price=o["price"],
                              sl=o["sl"], tp=o["tp"], time=time.time(), profit=0.0))
        return o["ticket"]
    def close_position(self, ticket):
        self._pos = [p for p in self._pos if p["ticket"] != ticket]
        return OrderResult(True, ticket, 10009)

    def modify_sl(self, ticket, sl):
        for p in self._pos:
            if p["ticket"] == ticket:
                p["sl"] = sl
                return OrderResult(True, ticket, 10009, p["volume"], p["price"], "sl modified")
        return OrderResult(False, comment="position not found")
