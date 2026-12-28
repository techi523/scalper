"""Persistent risk state (SQLite). Restarting cannot reset daily loss, peak equity or cooldowns."""
from __future__ import annotations
import sqlite3, time


class StateStore:
    def __init__(self, path: str = "state.db"):
        self.db = sqlite3.connect(path)
        self.db.execute("CREATE TABLE IF NOT EXISTS kv (k TEXT PRIMARY KEY, v TEXT)")
        self.db.commit()

    def get(self, k: str, default: str | None = None) -> str | None:
        r = self.db.execute("SELECT v FROM kv WHERE k=?", (k,)).fetchone()
        return r[0] if r else default

    def set(self, k: str, v) -> None:
        self.db.execute("INSERT OR REPLACE INTO kv VALUES (?,?)", (k, str(v)))
        self.db.commit()

    def getf(self, k: str, default: float = 0.0) -> float:
        v = self.get(k)
        return float(v) if v is not None else default

    @staticmethod
    def day_key(ts: float | None = None) -> str:
        return time.strftime("%Y-%m-%d", time.gmtime(ts or time.time()))
