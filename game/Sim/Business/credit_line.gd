class_name CreditLine
extends RefCounted
## The bank's cash-credit (overdraft) line (business-economy §3 "Loans",
## §11 "Failure and recovery"; Stage 6 follow-up).
##
## Running costs the owner cannot stop once a truck is on the road (roadside
## and accident repairs, fuel, tolls, wages, EMI auto-debits) used to push
## cash below zero. Indian transport operators run on a cash-credit account
## for exactly this: the bank honours those payments up to a sanctioned
## limit, charges interest only on the amount drawn, and every rupee received
## pays the line back first. So:
##   * cash never stays below zero: settle() runs after every command and
##     every tick and draws the shortfall on the "overdraft" liability;
##   * any positive cash repays the line first (the sweep);
##   * the limit is recomputed daily from turnover (finance.overdraft);
##   * interest is posted daily (penal rate on the part over the limit);
##   * discretionary spending (trucks, upgrades, depots, training...) still
##     needs real cash; essentials may use the headroom (available());
##   * over the limit for grace_days in a row, the bank converts the excess
##     into a working-capital term loan (restructuring before any asset is
##     touched; BankRecovery handles what happens if that loan is not paid).
## Pure Sim: integer paise with carried remainders, ledger postings only.

const ACCOUNT: StringName = &"overdraft"
const CAUSE: StringName = &"overdraft"
const MEMO_DRAWN: StringName = &"FIN_MEMO_OVERDRAFT_DRAWN"
const MEMO_REPAID: StringName = &"FIN_MEMO_OVERDRAFT_REPAID"
const MEMO_INTEREST: StringName = &"FIN_MEMO_OVERDRAFT_INTEREST"
const MEMO_CONVERTED: StringName = &"FIN_MEMO_OVERDRAFT_CONVERTED"

## Sanctioned limit (paise), recomputed every game day.
var limit_paise: int = 0
## Consecutive game days that ended over the limit.
var over_days: int = 0
var _interest_carry: int = 0


static func spec() -> Dictionary:
	return BusinessData.shared().finance().get("overdraft", {})


## Amount drawn on the line now (paise, >= 0 between settlements).
static func drawn(world: SimWorld) -> int:
	if not world.ledger.has_account(ACCOUNT):
		return 0
	return world.ledger.balance(ACCOUNT)


## Unused part of the limit.
func headroom(world: SimWorld) -> int:
	return maxi(limit_paise - drawn(world), 0)


## What an essential payment can use: cash in hand plus the unused limit.
func available(world: SimWorld) -> int:
	return world.ledger.balance(&"cash") + headroom(world)


## Cash in hand minus the overdraft: what the owner really has.
static func net_cash(world: SimWorld) -> int:
	return world.ledger.balance(&"cash") - drawn(world)


## Limit from the last 30 days' income, annualised (turnover_share of
## annual turnover), floored at the base limit, capped, stepped down.
func recompute_limit(world: SimWorld) -> void:
	var s: Dictionary = spec()
	if s.is_empty():
		limit_paise = 0
		return
	var income: int = int(BusinessViews.pl_days(world, 30)["income"])
	var by_turnover: int = int(float(income) * float(FleetPricing.DAYS_PER_YEAR) / 30.0 * float(s["turnover_share"]))
	var step: int = maxi(int(s.get("step_inr", 1000)), 1) * 100
	var raw: int = mini(maxi(int(s["base_limit_inr"]) * 100, by_turnover), int(s["max_limit_inr"]) * 100)
	limit_paise = raw / step * step


## No negative cash after a command or tick: draw the shortfall, or sweep
## positive cash back into the line.
func settle(world: SimWorld) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	if not world.ledger.has_account(ACCOUNT):
		return events
	var now: int = world.clock.game_seconds
	var cash: int = world.ledger.balance(&"cash")
	var before: int = drawn(world)
	if cash < 0:
		var amount: int = -cash
		world.ledger.post(&"cash", ACCOUNT, amount, CAUSE, now, MEMO_DRAWN)
		var after: int = before + amount
		if before == 0:
			events.append(SimEvent.new(&"overdraft_drawn", now, {"amount": amount, "drawn": after, "limit": limit_paise}))
		if before <= limit_paise and after > limit_paise:
			events.append(SimEvent.new(&"overdraft_over_limit", now, {"drawn": after, "limit": limit_paise,
				"days_left": int(spec().get("grace_days", 7))}))
	elif cash > 0 and before > 0:
		var amount2: int = mini(cash, before)
		world.ledger.post(ACCOUNT, &"cash", amount2, CAUSE, now, MEMO_REPAID)
		if amount2 == before:
			over_days = 0
			events.append(SimEvent.new(&"overdraft_cleared", now, {"amount": amount2}))
	return events


## One game day: new limit, interest on the drawn amount, the over-limit
## clock and, at its end, conversion of the excess into a term loan.
func daily(world: SimWorld, _day: int) -> Array[SimEvent]:
	var events: Array[SimEvent] = []
	if not world.ledger.has_account(ACCOUNT):
		return events
	recompute_limit(world)
	var s: Dictionary = spec()
	var d: int = drawn(world)
	if d <= 0:
		over_days = 0
		_interest_carry = 0
		return events
	var now: int = world.clock.game_seconds
	var within: int = mini(d, limit_paise)
	var over: int = d - within
	var apr: int = int(s["apr_bp"])
	var num: int = within * apr + over * (apr + int(s["over_limit_add_bp"])) + _interest_carry
	var den: int = 10000 * FleetPricing.DAYS_PER_YEAR
	var interest: int = num / den
	_interest_carry = num % den
	if interest > 0:
		world.ledger.post(&"interest", ACCOUNT, interest, CAUSE, now, MEMO_INTEREST)
		d += interest
	if d <= limit_paise:
		over_days = 0
		return events
	over_days += 1
	var grace: int = int(s["grace_days"])
	if over_days < grace:
		events.append(SimEvent.new(&"overdraft_over_limit", now, {"drawn": d, "limit": limit_paise, "days_left": grace - over_days}))
		return events
	events.append(convert_excess(world, d - limit_paise))
	over_days = 0
	return events


## Restructuring: the bank turns `amount` of the overdraft into a
## working-capital term loan (term_months, apr_bp + conversion_add_bp).
func convert_excess(world: SimWorld, amount: int) -> SimEvent:
	var s: Dictionary = spec()
	var l: TruckLoan = TruckLoan.new()
	l.id = world.ids.allocate(&"loan")
	l.kind = &"working_capital"
	l.principal_paise = amount
	l.outstanding_paise = amount
	l.apr_bp = int(s["apr_bp"]) + int(s["conversion_add_bp"])
	l.tenure_months = int(s["term_months"])
	l.emi_paise = FleetPricing.emi(amount, l.apr_bp, l.tenure_months)
	l.start_day = world.clock.day()
	world.fleet.loans[l.id] = l
	world.ledger.post(ACCOUNT, &"loans", amount, l.id, world.clock.game_seconds, MEMO_CONVERTED, l.dims())
	return SimEvent.new(&"overdraft_converted", world.clock.game_seconds, {"loan": String(l.id), "amount": amount,
		"emi": l.emi_paise, "months": l.tenure_months})


func serialize() -> Dictionary:
	return {"limit": limit_paise, "over_days": over_days, "carry": _interest_carry}


static func deserialize(d: Dictionary) -> CreditLine:
	var c: CreditLine = CreditLine.new()
	c.limit_paise = int(d.get("limit", 0))
	c.over_days = int(d.get("over_days", 0))
	c._interest_carry = int(d.get("carry", 0))
	return c
