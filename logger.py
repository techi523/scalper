"""Structured JSON-lines logging."""
from __future__ import annotations
import json, logging, sys, time


class JsonFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        d = {"ts": time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(record.created)),
             "level": record.levelname, "msg": record.getMessage()}
        extra = getattr(record, "data", None)
        if extra:
            d.update(extra)
        return json.dumps(d, default=str)


def get_logger(name: str = "scalper", path: str | None = "scalper.log") -> logging.Logger:
    log = logging.getLogger(name)
    if log.handlers:
        return log
    log.setLevel(logging.INFO)
    h: logging.Handler = logging.StreamHandler(sys.stdout)
    h.setFormatter(JsonFormatter())
    log.addHandler(h)
    if path:
        fh = logging.FileHandler(path)
        fh.setFormatter(JsonFormatter())
        log.addHandler(fh)
    return log


def log_event(log: logging.Logger, msg: str, **data) -> None:
    log.info(msg, extra={"data": data})
