# $10 standard-account feasibility (XAU/USD)
**Specs below are ASSUMED typical values (0.01 min lot, 100 oz contract, 1:500, 0.01 tick). They are UNVERIFIED for Headway.**
The bot reads real values from MT5 at startup (`load_specs_from_mt5`); re-run `feasibility_report` with them.

| Quantity | Value |
|---|---|
| Risk budget (0.5% of $10) | $0.05 |
| P/L per $1 gold move at 0.01 lot | $1.00 |
| Loss at 0.01 lot with a $2.00 stop (about 1.3x M5 ATR) | $2.00 = 20% of equity |
| Largest stop that fits the budget | $0.05 |
| Typical spread cost at 0.01 lot ($0.30) | $0.30 = 3% of equity per trade |
| Margin at 0.01 lot, 1:500, price 2000 | about $4.00 (40% of equity) |

**Conclusion:** the account cannot trade gold within a 0.5% risk budget. The bot refuses every trade and says why
(verified in tests and in the account-enforced backtest: signals generated, 0 trades taken). Forcing trades would mean
risking ~20% of the account per trade, and a few consecutive losses would wipe it out.
Options: a cent account (verify availability), a larger standard balance, or accept refusal.
