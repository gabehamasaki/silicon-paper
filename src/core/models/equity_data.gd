class_name EquityData
extends RefCounted
## Capital-market side of one company or of the holding. Who owns how much is in the cap table.

const NO_QUARTER: float = -1.0
const NO_PILL: int = -1

## Zero until the entity is listed on the exchange.
var shares_outstanding: float = 0.0
## Ids of the funding rounds already closed, oldest first.
var rounds_closed: Array[String] = []
## Promises made to investors.
## Entries: { "round_id", "due_month", "target_valuation", "penalty_equity_pct" }.
var covenants: Array[Dictionary] = []
## Revenue of the last closed months, oldest first.
var trailing_revenue: Array[float] = []
var quarter_revenue: float = 0.0
## Revenue of the quarter before the running one, or NO_QUARTER.
var last_quarter_revenue: float = NO_QUARTER
## Mood of the market about this stock, as a share added to its fair price. Fades every month.
var sentiment: float = 0.0
## Month index until which a poison pill keeps raiders away, or NO_PILL.
var pill_until_month: int = NO_PILL
