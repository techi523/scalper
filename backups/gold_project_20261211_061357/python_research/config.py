"""Configuration. Trading is DISABLED by default. Secrets come from environment variables only."""
from __future__ import annotations
import os
from dataclasses import dataclass, field


@dataclass
class RiskConfig:
    risk_per_trade_pct: float = 0.5      # % of equity risked per trade (spec: 0.25-0.5)
    max_daily_loss_pct: float = 3.0      # stop new entries after this daily equity loss
    max_drawdown_pct: float = 15.0       # hard stop from peak equity
    max_open_positions: int = 1
    consecutive_loss_limit: int = 3
    cooldown_minutes: int = 60
    max_spread_points: float = 40.0      # in broker points (0.01 for gold => 40 = $0.40)
    max_slippage_points: float = 20.0
    expected_slippage_points: float = 5.0  # cost-model assumption; MUST equal backtester default
    min_free_margin_pct: float = 50.0    # free margin must exceed this % of required margin
    stale_tick_seconds: float = 10.0


@dataclass
class StrategyConfig:
    ema_fast: int = 9
    ema_slow: int = 21
    rsi_period: int = 9
    adx_period: int = 14
    adx_trend_min: float = 25.0
    adx_range_max: float = 20.0
    atr_period: int = 14
    atr_stop_mult: float = 1.5
    reward_risk: float = 1.5
    bb_period: int = 20
    bb_std: float = 2.0
    breakout_lookback: int = 20
    max_hold_bars: int = 30
    min_net_rr: float = 1.0              # reward/risk after costs must exceed this
    breakeven_rr: float = 0.0            # TradeManager: lift SL to entry after N * risk (0 = off; set same as backtest)
    trail_atr_mult: float = 0.0          # TradeManager: trail best price by N * ATR (0 = off)


@dataclass
class BotConfig:
    symbol: str = "XAUUSDc"              # 'c' = cent contract (1 oz/lot): feasible on small accounts. VERIFY exact symbol name.
    timeframe_entry: str = "M5"
    timeframe_trend: str = "M15"
    session_start_hour: int = 7          # allowed UTC hours [start, end) — backtester must match.
    session_end_hour: int = 12           # evidence: tune.py both-half improvement, 3/5 quarters positive
    entry_style: str = "limit"           # 'market' | 'limit' retest entry (backtester must match)
    limit_bars: int = 6                  # pending retest order lifetime in M5 bars
    max_spread_frac_atr: float = 0.15    # skip signals when spread > frac*ATR (backtester must match)
    starting_balance: float = 10.0
    account_type: str = "standard"       # "standard" | "cent"
    trading_enabled: bool = False        # master switch: orders never sent unless True
    demo_only: bool = True               # live requires a separate explicit authorization
    live_authorization_token: str = ""   # must match env LIVE_AUTH_TOKEN to ever go live
    state_db: str = "state.db"
    kill_switch_file: str = "KILL"       # existence of this file halts trading immediately
    risk: RiskConfig = field(default_factory=RiskConfig)
    strategy: StrategyConfig = field(default_factory=StrategyConfig)

    @staticmethod
    def mt5_credentials() -> dict:
        return {
            "login": int(os.environ.get("MT5_LOGIN", "0") or 0),
            "password": os.environ.get("MT5_PASSWORD", ""),
            "server": os.environ.get("MT5_SERVER", ""),
        }

    def live_allowed(self) -> bool:
        tok = os.environ.get("LIVE_AUTH_TOKEN", "")
        return (not self.demo_only) and bool(tok) and tok == self.live_authorization_token
