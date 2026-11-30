class_name TruckLoan
extends RefCounted
## Truck finance (business-economy §3 "Loans", §1 "Time accounting"):
## interest accrues daily on the outstanding balance; the instalment accrues
## daily at EMI × 12 / 365, and both are billed at the end of each compressed
## calendar month (SimClock.DAYS_PER_MONTH game days). A month that cannot be
## paid is a missed EMI (penalty, arrears carried); after
## finance.repossess_after_missed consecutive misses the truck is repossessed.
## All arithmetic is integer paise with carried remainders, so the ledger's
## "loans" account always equals the sum of outstanding balances.

var id: StringName = &""
var truck_id: StringName = &""
## Stage 5: business loans share this schedule. "truck" (default), or
## "working_capital" / "depot" (depot_id = the mortgaged depot).
var kind: StringName = &"truck"
var depot_id: StringName = &""
var principal_paise: int = 0
var outstanding_paise: int = 0
var apr_bp: int = 0
var tenure_months: int = 0
var emi_paise: int = 0
var start_day: int = 0
var missed: int = 0
var arrears_paise: int = 0
var paid_paise: int = 0
var interest_paid_paise: int = 0
## Times the bank rescheduled this loan (FleetCommands.RestructureLoan).
var restructures: int = 0
## Accrued since the last bill (not yet in the ledger).
var accrued_interest_paise: int = 0
var accrued_instalment_paise: int = 0
var _interest_carry: int = 0
var _instalment_carry: int = 0


## One game day of accrual (interest on the balance, plus the instalment).
func accrue_day() -> void:
	var num: int = outstanding_paise * apr_bp + _interest_carry
	var den: int = 10000 * FleetPricing.DAYS_PER_YEAR
	accrued_interest_paise += num / den
	_interest_carry = num % den
	var inum: int = emi_paise * 12 + _instalment_carry
	accrued_instalment_paise += inum / FleetPricing.DAYS_PER_YEAR
	_instalment_carry = inum % FleetPricing.DAYS_PER_YEAR


## Amount due at this bill (arrears included, never more than the payoff).
func bill_amount() -> int:
	return mini(accrued_instalment_paise + arrears_paise, outstanding_paise + accrued_interest_paise)


## Payoff today: outstanding plus interest accrued but not yet billed.
func payoff_paise() -> int:
	return outstanding_paise + accrued_interest_paise


func days_per_bill() -> int:
	return SimClock.DAYS_PER_MONTH


func serialize() -> Dictionary:
	var out: Dictionary = _base()
	if kind != &"truck":
		out["kind"] = String(kind)
		out["depot"] = String(depot_id)
	if restructures > 0:
		out["restructures"] = restructures
	return out


func dims() -> Dictionary:
	if truck_id != &"":
		return {"truck": truck_id}
	if depot_id != &"":
		return {"depot": depot_id}
	return {}


func _base() -> Dictionary:
	return {"id": String(id), "truck": String(truck_id), "principal": principal_paise, "outstanding": outstanding_paise,
		"apr_bp": apr_bp, "tenure": tenure_months, "emi": emi_paise, "start_day": start_day, "missed": missed,
		"arrears": arrears_paise, "paid": paid_paise, "interest_paid": interest_paid_paise,
		"acc_int": accrued_interest_paise, "acc_inst": accrued_instalment_paise,
		"int_carry": _interest_carry, "inst_carry": _instalment_carry}


static func deserialize(d: Dictionary) -> TruckLoan:
	var l: TruckLoan = TruckLoan.new()
	l.id = StringName(d.get("id", ""))
	l.truck_id = StringName(d.get("truck", ""))
	l.principal_paise = int(d.get("principal", 0))
	l.outstanding_paise = int(d.get("outstanding", 0))
	l.apr_bp = int(d.get("apr_bp", 0))
	l.tenure_months = int(d.get("tenure", 0))
	l.emi_paise = int(d.get("emi", 0))
	l.start_day = int(d.get("start_day", 0))
	l.missed = int(d.get("missed", 0))
	l.arrears_paise = int(d.get("arrears", 0))
	l.paid_paise = int(d.get("paid", 0))
	l.interest_paid_paise = int(d.get("interest_paid", 0))
	l.accrued_interest_paise = int(d.get("acc_int", 0))
	l.accrued_instalment_paise = int(d.get("acc_inst", 0))
	l._interest_carry = int(d.get("int_carry", 0))
	l._instalment_carry = int(d.get("inst_carry", 0))
	l.kind = StringName(d.get("kind", "truck"))
	l.depot_id = StringName(d.get("depot", ""))
	l.restructures = int(d.get("restructures", 0))
	return l
