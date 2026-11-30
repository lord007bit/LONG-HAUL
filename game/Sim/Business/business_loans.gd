class_name BusinessLoans
extends RefCounted
## Business loan rules (business-economy §3 "Loans"; Stage 6 loan picker).
## Working-capital and depot loans: amounts snap to clean steps between a
## minimum and the bank's limit; terms come from a fixed list and longer
## terms carry a small APR premium; a company-wide debt cap (all loans,
## truck loans included, against total assets after the new loan) bounds the
## limit. Pure and integer-paise: the UI quotes exactly what TakeLoan books.

const KINDS: Array[StringName] = [&"working_capital", &"depot"]


static func bd() -> BusinessData:
	return BusinessData.shared()


static func spec(kind: StringName) -> Dictionary:
	return (bd().finance()["loans"] as Dictionary).get(String(kind), {})


static func tenures(kind: StringName) -> Array[int]:
	var out: Array[int] = []
	for t: Variant in spec(kind).get("tenures", []):
		out.append(int(t))
	return out


static func step_paise(kind: StringName) -> int:
	return maxi(int(spec(kind).get("step_inr", 1000)), 1) * 100


static func min_paise(kind: StringName) -> int:
	return int(spec(kind).get("min_inr", 0)) * 100


## APR for `kind` over `tenure` months: base + term premium + skill effects.
static func apr_bp(world: SimWorld, kind: StringName, tenure: int) -> int:
	var s: Dictionary = spec(kind)
	var add: int = int((s.get("term_apr_add_bp", {}) as Dictionary).get(str(tenure), 0))
	return int(s.get("apr_bp", 0)) + add + int(RpgRules.effect(world.profile, "loan_apr_add_bp"))


## Largest loan of this kind before the company debt cap (paise, unrounded).
static func kind_limit(world: SimWorld, kind: StringName, depot_id: StringName = &"") -> int:
	var s: Dictionary = spec(kind)
	if s.is_empty() or not world.business.registered:
		return 0
	if kind == &"working_capital":
		var outstanding: int = 0
		for l: TruckLoan in world.fleet.loans.values():
			if l.kind == &"working_capital":
				outstanding += l.outstanding_paise
		var month_rev: int = int(BusinessViews.pl_days(world, SimClock.DAYS_PER_MONTH * 5)["income"]) / 5
		var cap: int = mini(int(s["max_inr"]) * 100, int(float(month_rev) * float(s["max_revenue_months"])))
		return maxi(cap - outstanding, 0)
	if kind == &"depot":
		var dep: Dictionary = world.business.depots.get_depot(depot_id)
		if dep.is_empty() or not bool(dep.get("owned", false)) or DepotRules.loan_for_depot(world, depot_id) != null:
			return 0
		return int(float(dep.get("book", 0)) * float(s["ltv"]) / 100.0) * 100
	return 0


## Room under the debt cap: the new amount a with (L + a) <= cap * (A + a).
static func debt_room(world: SimWorld) -> int:
	var bs: Dictionary = BusinessViews.balance_sheet(world)
	var cap: float = float(bd().finance().get("max_debt_to_assets", 0.7))
	var room: float = (cap * float(bs["assets"]) - float(bs["liabilities"])) / maxf(1.0 - cap, 0.01)
	return maxi(int(room), 0)


## The bank's offer now: the lower of the kind limit and the debt-cap room,
## rounded down to the step. 0 when that is below the minimum. A new loan
## first repays the overdraft (CreditLine sweep), and that part adds no
## debt, so it does not use debt-cap room: refinancing the line into a term
## loan is always possible up to the kind limit.
static func limit(world: SimWorld, kind: StringName, depot_id: StringName = &"") -> int:
	var raw: int = mini(kind_limit(world, kind, depot_id), debt_room(world) + CreditLine.drawn(world))
	var stepped: int = raw / step_paise(kind) * step_paise(kind)
	return stepped if stepped >= min_paise(kind) else 0


## True when the debt cap, not the kind limit, sets the offer.
static func capped_by_debt(world: SimWorld, kind: StringName, depot_id: StringName = &"") -> bool:
	return debt_room(world) < kind_limit(world, kind, depot_id)


## Snaps a requested amount to the step, inside [min, limit].
static func snap(world: SimWorld, kind: StringName, amount: int, depot_id: StringName = &"") -> int:
	var lim: int = limit(world, kind, depot_id)
	if lim <= 0:
		return 0
	var st: int = step_paise(kind)
	var v: int = int(roundf(float(amount) / float(st))) * st
	return clampi(v, min_paise(kind), lim)


## Quote shown before confirming, and the validation TakeLoan applies.
## {ok, error_key, error_args, principal, apr_bp, emi, total_repayment,
##  total_interest, tenure, limit, min, step}
static func quote(world: SimWorld, kind: StringName, amount: int, tenure: int, depot_id: StringName = &"") -> Dictionary:
	var lim: int = limit(world, kind, depot_id)
	var q: Dictionary = {"ok": false, "error_key": &"", "error_args": {}, "principal": amount, "tenure": tenure,
		"limit": lim, "min": min_paise(kind), "step": step_paise(kind), "apr_bp": 0, "emi": 0, "total_repayment": 0, "total_interest": 0}
	if spec(kind).is_empty():
		q["error_key"] = &"ERR_BIZ_UNKNOWN_LOAN"
		return q
	if not tenures(kind).has(tenure):
		q["error_key"] = &"ERR_BIZ_BAD_TENURE"
		return q
	var apr: int = apr_bp(world, kind, tenure)
	var emi: int = FleetPricing.emi(amount, apr, tenure)
	q["apr_bp"] = apr
	q["emi"] = emi
	q["total_repayment"] = emi * tenure
	q["total_interest"] = maxi(emi * tenure - amount, 0)
	if lim <= 0:
		q["error_key"] = &"ERR_BIZ_DEBT_CAP" if capped_by_debt(world, kind, depot_id) and kind_limit(world, kind, depot_id) > 0 else &"ERR_BIZ_LOAN_LIMIT"
		q["error_args"] = {"amount": {"money": 0}}
	elif amount < min_paise(kind):
		q["error_key"] = &"ERR_BIZ_LOAN_MIN"
		q["error_args"] = {"amount": {"money": min_paise(kind)}}
	elif amount > lim:
		q["error_key"] = &"ERR_BIZ_DEBT_CAP" if capped_by_debt(world, kind, depot_id) else &"ERR_BIZ_LOAN_LIMIT"
		q["error_args"] = {"amount": {"money": lim}}
	elif amount % step_paise(kind) != 0:
		q["error_key"] = &"ERR_BIZ_LOAN_STEP"
		q["error_args"] = {"amount": {"money": step_paise(kind)}}
	else:
		q["ok"] = true
	return q


## Months left on the schedule at the loan's EMI (amortisation formula).
static func months_left(l: TruckLoan) -> int:
	if l.outstanding_paise <= 0 or l.emi_paise <= 0:
		return 0
	var r: float = float(l.apr_bp) / 10000.0 / 12.0
	if r <= 0.0:
		return ceili(float(l.outstanding_paise) / float(l.emi_paise))
	var x: float = 1.0 - r * float(l.outstanding_paise) / float(l.emi_paise)
	if x <= 0.0:
		return l.tenure_months
	return ceili(-log(x) / log(1.0 + r))


## Early payoff: what clearing the loan costs today, and the future interest
## that is waived (the rest of the schedule minus today's payoff).
static func payoff_quote(l: TruckLoan) -> Dictionary:
	var payoff: int = l.payoff_paise()
	var scheduled: int = months_left(l) * l.emi_paise
	return {"payoff": payoff, "remaining_scheduled": scheduled, "interest_saved": maxi(scheduled - payoff, 0), "months_left": months_left(l)}
