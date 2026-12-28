#!/usr/bin/env python3
"""Collect genuine Headway VOL_75 bars through the MetaTrader5 Python bridge.

Only bounded copy_rates_from_pos calls are used. H4/H1 large requests were
observed to hang on this installation, so the collector uses M1/M5/M15 and
records exactly what the terminal returns. Run from the project root or pass
--out. No synthetic or padded bars are created.
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import json
import sys
from pathlib import Path

import MetaTrader5 as mt5

TERMINAL = r"C:\Program Files\Headway MT5 Terminal\terminal64.exe"
SYMBOL = "VOL_75"


def iso_utc(epoch: int) -> str:
    return dt.datetime.fromtimestamp(int(epoch), dt.timezone.utc).strftime("%Y-%m-%d %H:%M:%S")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(Path(__file__).resolve().parents[1] / "data" / "raw"))
    ap.add_argument("--terminal", default=TERMINAL)
    args = ap.parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)

    if not mt5.initialize(path=args.terminal):
        print("initialize failed:", mt5.last_error(), file=sys.stderr)
        return 1
    try:
        account = mt5.account_info()
        if account is None:
            print("account_info failed:", mt5.last_error(), file=sys.stderr)
            return 1
        if not mt5.symbol_select(SYMBOL, True):
            print("symbol_select failed:", mt5.last_error(), file=sys.stderr)
            return 1
        info = mt5.symbol_info(SYMBOL)
        if info is None:
            print("symbol_info failed:", mt5.last_error(), file=sys.stderr)
            return 1
        if info.name != SYMBOL or "(1s)" in info.name:
            print("wrong symbol:", info.name, file=sys.stderr)
            return 1

        specs = {
            "collected_at_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
            "terminal_path": args.terminal,
            "account_currency": account.currency,
            "account_balance": account.balance,
            "account_equity": account.equity,
            "account_leverage": account.leverage,
            "symbol": info.name,
            "description": info.description,
            "path": info.path,
            "digits": info.digits,
            "point": info.point,
            "tick_size": info.trade_tick_size,
            "tick_value": info.trade_tick_value,
            "contract_size": info.trade_contract_size,
            "volume_min": info.volume_min,
            "volume_max": info.volume_max,
            "volume_step": info.volume_step,
            "stops_level": info.trade_stops_level,
            "freeze_level": info.trade_freeze_level,
            "spread_points": info.spread,
            "trade_mode": info.trade_mode,
            "filling_mode": info.filling_mode,
            "bid": info.bid,
            "ask": info.ask,
            "time": info.time,
        }

        requested = [("M1", mt5.TIMEFRAME_M1, 30000), ("M5", mt5.TIMEFRAME_M5, 10000),
                     ("M15", mt5.TIMEFRAME_M15, 5000)]
        results = {}
        for name, tf, count in requested:
            rates = mt5.copy_rates_from_pos(SYMBOL, tf, 0, count)
            if rates is None:
                results[name] = {"requested": count, "count": 0,
                                 "error": str(mt5.last_error())}
                continue
            path = out / f"VOL_75_{name}.csv"
            with path.open("w", newline="", encoding="utf-8") as fh:
                writer = csv.writer(fh)
                writer.writerow(["time", "time_utc_label", "open", "high", "low",
                                 "close", "tick_volume", "spread", "real_volume"])
                for row in rates:
                    writer.writerow([
                        int(row["time"]), iso_utc(int(row["time"])),
                        f"{float(row['open']):.10f}", f"{float(row['high']):.10f}",
                        f"{float(row['low']):.10f}", f"{float(row['close']):.10f}",
                        int(row["tick_volume"]), int(row["spread"]), int(row["real_volume"]),
                    ])
            results[name] = {
                "requested": count,
                "count": int(len(rates)),
                "first_server_epoch": int(rates[0]["time"]),
                "last_server_epoch": int(rates[-1]["time"]),
                "first_utc_label": iso_utc(int(rates[0]["time"])),
                "last_utc_label": iso_utc(int(rates[-1]["time"])),
                "path": str(path),
            }
            print(name, len(rates), results[name]["first_utc_label"], results[name]["last_utc_label"])

        specs["bars"] = results
        meta_path = out / "VOL_75_collection_metadata.json"
        meta_path.write_text(json.dumps(specs, indent=2), encoding="utf-8")
        print("metadata:", meta_path)
        return 0
    finally:
        mt5.shutdown()


if __name__ == "__main__":
    raise SystemExit(main())
