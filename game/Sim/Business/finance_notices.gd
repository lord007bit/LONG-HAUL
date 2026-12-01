class_name FinanceNotices
extends RefCounted
## What the bank tells the owner (Stage 6 follow-up; business-economy §11):
## company-dashboard alerts and HUD toasts for the cash-credit line, missed
## EMIs and bank recovery. ETS2 sends a letter when the account goes into the
## red; here the bank's notices are alerts (kept on the dashboard) and toasts
## (shown once while driving). Pure Sim: keys and args only, no text.
##
## Alert kinds map to BIZ_ALERT_<KIND>; toasts to FIN_TOAST_<EVENT>.

## Events that leave a dashboard alert. overdraft_over_limit only alerts on
## the day it starts and on the last day of grace, so the list is not
## flooded while the clock runs.
const ALERT_EVENTS: Array[StringName] = [&"overdraft_over_limit", &"overdraft_converted", &"emi_missed",
	&"repossession_held", &"truck_sold_by_bank", &"truck_repossessed", &"loan_restructured"]

const TOAST_EVENTS: Array[StringName] = [&"overdraft_drawn", &"overdraft_over_limit", &"overdraft_cleared",
	&"overdraft_converted", &"emi_missed", &"repossession_held", &"truck_sold_by_bank", &"truck_repossessed",
	&"loan_restructured"]


## Called for every event the world produces (SimWorld._follow_ups).
static func observe(world: SimWorld, e: SimEvent) -> void:
	if not ALERT_EVENTS.has(e.type):
		return
	var p: Dictionary = e.payload
	if e.type == &"emi_missed" and String(p.get("kind", "truck")) == "depot":
		return
	if e.type == &"overdraft_over_limit":
		var left: int = int(p.get("days_left", 0))
		if left != 1 and left != int(CreditLine.spec().get("grace_days", 7)):
			return
	world.business.add_alert(e.type, e.at_seconds, _alert_args(p))


static func _alert_args(p: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: String in ["truck", "plate", "amount", "drawn", "limit", "days_left", "emi", "months", "count", "proceeds"]:
		if p.has(k):
			out[k] = p[k]
	return out


## Toasts for a finance event: [[key, args], ...] with display args
## (money already wrapped).
static func toasts(world: SimWorld, e: SimEvent) -> Array[Array]:
	var out: Array[Array] = []
	if not TOAST_EVENTS.has(e.type):
		return out
	var p: Dictionary = e.payload
	if e.type == &"emi_missed" and String(p.get("kind", "truck")) == "depot":
		return out    # depot mortgages have their own seizure alert
	out.append([StringName("FIN_TOAST_" + String(e.type).to_upper()), display_args(world, p)])
	return out


## Payload -> LocaleService args (money, plates, counts).
static func display_args(world: SimWorld, p: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	# "limit" is money (the overdraft limit) except on emi_missed, where it is
	# the number of missed EMIs the bank allows (it carries "count" too).
	var limit_is_count: bool = p.has("count") and p.has("truck")
	for k: String in ["amount", "drawn", "limit", "emi", "proceeds", "old_emi"]:
		if p.has(k) and not (k == "limit" and limit_is_count):
			out[k] = {"money": int(p[k])}
	if limit_is_count and p.has("limit"):
		out["limit"] = int(p["limit"])
	for k2: String in ["days_left", "months", "count"]:
		if p.has(k2):
			out[k2] = int(p[k2])
	var plate: String = String(p.get("plate", ""))
	if plate == "" and p.has("truck"):
		var t: FleetTruck = world.fleet.truck(StringName(p["truck"]))
		plate = t.plate if t != null else ""
	out["plate"] = plate
	return out
