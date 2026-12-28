"""Event blackout filter. Offline: you supply a CSV of high-impact events (time in UTC, columns: time,event).
No network source is bundled; if no file is given the filter is OFF and this is reported as a known limitation."""
from __future__ import annotations
import pandas as pd


def load_events(path: str | None) -> list[pd.Timestamp]:
    if not path:
        return []
    return list(pd.to_datetime(pd.read_csv(path)["time"]))


def is_blackout(ts: pd.Timestamp, events: list[pd.Timestamp], before_min: int = 15, after_min: int = 15) -> bool:
    return any(e - pd.Timedelta(minutes=before_min) <= ts <= e + pd.Timedelta(minutes=after_min) for e in events)
