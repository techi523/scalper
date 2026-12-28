"""Static HTML monitoring dashboard generated from state.db + decisions.jsonl.
Usage: python dashboard.py  -> writes reports/dashboard.html (open in a browser; re-run to refresh)."""
from __future__ import annotations
import html, json, os, time
from state import StateStore


def build(state_db="state.db", decisions="decisions.jsonl", out="reports/dashboard.html", acct: dict | None = None) -> str:
    s = StateStore(state_db)
    rows = []
    if os.path.exists(decisions):
        rows = [json.loads(l) for l in open(decisions).read().splitlines()[-25:]][::-1]
    start, peak = s.getf("day_start_equity"), s.getf("peak_equity")
    eq = (acct or {}).get("equity", float("nan"))
    kill = s.getf("emergency_stop") == 1 or os.path.exists("KILL")
    dd = (peak - eq) / peak * 100 if peak and eq == eq else float("nan")
    daily = eq - start if eq == eq else float("nan")
    cool = max(0, s.getf("cooldown_until") - time.time())
    cards = [("Equity", f"${eq:,.2f}"), ("Daily P/L", f"${daily:,.2f}"), ("Drawdown from peak", f"{dd:.2f}%"),
             ("Cooldown", f"{cool/60:.0f} min" if cool else "none"), ("Loss streak", int(s.getf("loss_streak"))),
             ("Emergency stop", "ACTIVE" if kill else "off")]
    last = rows[0] if rows else {}
    cards += [("Last regime", last.get("regime", "-")), ("Last action", last.get("action", "-"))]
    c = "".join(f"<div class=c><small>{html.escape(k)}</small><b>{html.escape(str(v))}</b></div>" for k, v in cards)
    t = "".join(f"<tr><td>{time.strftime('%H:%M:%S', time.gmtime(r['ts']))}</td><td>{html.escape(r['action'])}</td>"
                f"<td>{html.escape(r['reason'])}</td></tr>" for r in rows)
    page = f"""<!doctype html><meta charset=utf-8><title>Scalper dashboard</title>
<style>body{{font:14px system-ui;margin:24px;background:#fff;color:#111}}@media(prefers-color-scheme:dark){{body{{background:#111;color:#eee}}}}
.g{{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:10px}}.c{{border:1px solid #8884;border-radius:8px;padding:10px}}
.c small{{display:block;opacity:.7}}.c b{{font-size:18px}}table{{border-collapse:collapse;width:100%;margin-top:16px}}td{{border-bottom:1px solid #8883;padding:6px;vertical-align:top}}</style>
<h2>Scalper monitor (DEMO)</h2><div class=g>{c}</div><h3>Recent decisions and rejection reasons</h3><table>{t}</table>"""
    os.makedirs(os.path.dirname(out), exist_ok=True)
    open(out, "w").write(page)
    return out


if __name__ == "__main__":
    print(build())
