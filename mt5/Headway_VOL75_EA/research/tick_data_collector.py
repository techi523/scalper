#!/usr/bin/env python3
"""Bounded genuine Headway VOL_75 tick collector with integrity metadata.

The collector never synthesizes ticks. It writes only what MT5 returns and
records missing/anomalous data explicitly.
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import sys
from pathlib import Path

import numpy as np
import pandas as pd


def parse_time(value: str) -> dt.datetime:
    return dt.datetime.fromisoformat(value)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--symbol", default="VOL_75")
    ap.add_argument("--start", help="Inclusive start, e.g. 2026-12-11T10:00:00")
    ap.add_argument("--end", help="Exclusive end, e.g. 2026-12-11T10:10:00")
    ap.add_argument("--days", type=float, default=0.25, help="Used when --start is omitted")
    ap.add_argument("--chunk-minutes", type=int, default=30)
    ap.add_argument("--max-ticks", type=int, default=200000)
    ap.add_argument("--out-dir", default=str(Path(__file__).resolve().parents[1] / "data" / "ticks"))
    args = ap.parse_args()

    try:
        import MetaTrader5 as mt5
    except ImportError:
        print("MetaTrader5 package is not installed", file=sys.stderr)
        return 1
    if not mt5.initialize():
        print(f"MT5 initialize failed: {mt5.last_error()}", file=sys.stderr)
        return 1
    try:
        if not mt5.symbol_select(args.symbol, True):
            print(f"symbol_select failed: {args.symbol} {mt5.last_error()}", file=sys.stderr)
            return 1
        info = mt5.symbol_info(args.symbol)
        account = mt5.account_info()
        if info is None or account is None:
            print("symbol/account info unavailable", file=sys.stderr)
            return 1
        end = parse_time(args.end) if args.end else dt.datetime.now()
        start = parse_time(args.start) if args.start else end - dt.timedelta(days=args.days)
        if start >= end:
            print("start must be before end", file=sys.stderr)
            return 1
        chunks = []
        cursor = start
        collected = 0
        while cursor < end and collected < args.max_ticks:
            chunk_end = min(cursor + dt.timedelta(minutes=max(1, args.chunk_minutes)), end)
            ticks = mt5.copy_ticks_range(args.symbol, cursor, chunk_end, mt5.COPY_TICKS_ALL)
            if ticks is not None and len(ticks):
                frame = pd.DataFrame(ticks)
                chunks.append(frame)
                collected += len(frame)
            cursor = chunk_end
        if not chunks:
            print("no ticks returned; no synthetic substitute written", file=sys.stderr)
            return 2
        df = pd.concat(chunks, ignore_index=True).drop_duplicates(subset=["time_msc"]).sort_values("time_msc")
        if len(df) > args.max_ticks:
            df = df.iloc[: args.max_ticks].copy()
        df["time"] = pd.to_datetime(df["time"], unit="s", utc=True)
        df["time_msc_utc"] = pd.to_datetime(df["time_msc"], unit="ms", utc=True)
        anomalies = int(((df["bid"] <= 0) | (df["ask"] <= 0) | (df["ask"] < df["bid"])).sum())
        spread_points = (df["ask"] - df["bid"]) / float(info.point)
        gaps = df["time_msc"].diff().dropna()
        out_dir = Path(args.out_dir)
        out_dir.mkdir(parents=True, exist_ok=True)
        stamp = start.strftime("%Y%m%d_%H%M%S")
        csv_path = out_dir / f"{args.symbol}_ticks_{stamp}.csv"
        meta_path = out_dir / f"{args.symbol}_ticks_{stamp}_metadata.json"
        df.to_csv(csv_path, index=False)
        metadata = {
            "symbol": args.symbol,
            "symbol_path": info.path,
            "description": info.description,
            "digits": info.digits,
            "point": info.point,
            "tick_size": info.trade_tick_size,
            "tick_value": info.trade_tick_value,
            "volume_min": info.volume_min,
            "account_currency": account.currency,
            "source": "MetaTrader5.copy_ticks_range(COPY_TICKS_ALL)",
            "requested_start": start.isoformat(),
            "requested_end": end.isoformat(),
            "first_time_utc": df["time_msc_utc"].iloc[0].isoformat(),
            "last_time_utc": df["time_msc_utc"].iloc[-1].isoformat(),
            "tick_count": int(len(df)),
            "duplicate_time_msc_removed": int(sum(len(x) for x in chunks) - len(df)),
            "price_anomalies": anomalies,
            "spread_points": {
                "min": float(spread_points.min()),
                "median": float(spread_points.median()),
                "p95": float(spread_points.quantile(0.95)),
                "max": float(spread_points.max()),
            },
            "largest_gap_ms": int(gaps.max()) if len(gaps) else 0,
            "max_ticks_cap": args.max_ticks,
            "truncated_by_cap": bool(collected >= args.max_ticks),
            "time_label_caveat": "MT5 tick epochs are terminal/broker timestamps; UTC normalization is applied here but broker-server alignment remains unverified.",
        }
        meta_path.write_text(json.dumps(metadata, indent=2), encoding="utf-8")
        print(json.dumps({"csv": str(csv_path), "metadata": str(meta_path), **metadata}, indent=2))
        return 0
    finally:
        mt5.shutdown()


if __name__ == "__main__":
    raise SystemExit(main())
