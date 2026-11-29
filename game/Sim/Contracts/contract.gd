class_name Contract
extends RefCounted
## One freight contract (contracts-cargo section 6). Lifecycle:
##   offered -> accepted (en route to pickup) -> [loading] -> in_transit
##   -> [unloading] -> completed | failed | cancelled   (offers may expire)
## Loading and unloading are timed steps inside PickUpCargo / DeliverContract
## (their minutes are returned so the presentation advances the clock).

const OFFERED: StringName = &"offered"
const ACCEPTED: StringName = &"accepted"
const IN_TRANSIT: StringName = &"in_transit"
const COMPLETED: StringName = &"completed"
const FAILED: StringName = &"failed"
const CANCELLED: StringName = &"cancelled"
const EXPIRED: StringName = &"expired"

var id: StringName = &""
var state: StringName = OFFERED
var origin: StringName = &""          # industry (the shipper = the customer)
var dest: StringName = &""            # industry (the consignee)
var origin_place: StringName = &""
var dest_place: StringName = &""
## Intermediate drop places for multi-stop contracts, in route order.
var drops: Array[StringName] = []
var drops_done: Array[StringName] = []
var cargo: StringName = &""
var cargo_class: StringName = &""
var weight_kg: int = 0
var econ_km: int = 0
var route_hours: float = 0.0
var ghat: bool = false
var tags: Array[StringName] = []
var tier: int = 1
var vclass: StringName = &"icv"
## Agreed base payment (paise) before timing / damage adjustments.
var reward: int = 0
var deadline_h: float = 0.0
var offered_at: int = 0
var expires_at: int = 0
var deadline_at: int = 0
var toll_reimbursed: bool = false
var negotiated: bool = false
var extensions: int = 0
var truck: StringName = &""
var accepted_at: int = -1
var picked_at: int = -1
var delivered_at: int = -1
var loaded_kg: int = 0
## Expected queue at the shipper's gate before loading (hours; longer when
## its stock is low). Part of the deadline; a time skip at pickup.
var wait_h: float = 0.0
## Cargo insurance bought at acceptance (high-value loads); premium paid.
var insured: bool = false
var insurance_paid: int = 0
## Settlement breakdown once completed / failed / cancelled.
var result: Dictionary = {}


func customer() -> StringName:
	return origin


func has_tag(t: StringName) -> bool:
	return tags.has(t)


func is_active() -> bool:
	return state == ACCEPTED or state == IN_TRANSIT


func serialize() -> Dictionary:
	var tg: Array[String] = []
	for t: StringName in tags:
		tg.append(String(t))
	var dr: Array[String] = []
	for d: StringName in drops:
		dr.append(String(d))
	var dd: Array[String] = []
	for d: StringName in drops_done:
		dd.append(String(d))
	return {"id": String(id), "state": String(state), "origin": String(origin), "dest": String(dest),
		"origin_place": String(origin_place), "dest_place": String(dest_place), "drops": dr, "drops_done": dd,
		"cargo": String(cargo), "class": String(cargo_class), "kg": weight_kg, "km": econ_km, "hours": route_hours,
		"ghat": ghat, "tags": tg, "tier": tier, "vclass": String(vclass), "reward": reward, "deadline_h": deadline_h,
		"offered_at": offered_at, "expires_at": expires_at, "deadline_at": deadline_at, "toll_reimbursed": toll_reimbursed,
		"negotiated": negotiated, "extensions": extensions, "truck": String(truck), "accepted_at": accepted_at,
		"picked_at": picked_at, "delivered_at": delivered_at, "loaded_kg": loaded_kg, "wait_h": snappedf(wait_h, 0.01), "insured": insured, "insurance_paid": insurance_paid, "result": result.duplicate(true)}


static func deserialize(d: Dictionary) -> Contract:
	var c: Contract = Contract.new()
	c.id = StringName(d.get("id", ""))
	c.state = StringName(d.get("state", "offered"))
	c.origin = StringName(d.get("origin", ""))
	c.dest = StringName(d.get("dest", ""))
	c.origin_place = StringName(d.get("origin_place", ""))
	c.dest_place = StringName(d.get("dest_place", ""))
	for x: Variant in d.get("drops", []):
		c.drops.append(StringName(x as String))
	for x: Variant in d.get("drops_done", []):
		c.drops_done.append(StringName(x as String))
	c.cargo = StringName(d.get("cargo", ""))
	c.cargo_class = StringName(d.get("class", ""))
	c.weight_kg = int(d.get("kg", 0))
	c.econ_km = int(d.get("km", 0))
	c.route_hours = float(d.get("hours", 0.0))
	c.ghat = bool(d.get("ghat", false))
	for x: Variant in d.get("tags", []):
		c.tags.append(StringName(x as String))
	c.tier = int(d.get("tier", 1))
	c.vclass = StringName(d.get("vclass", "icv"))
	c.reward = int(d.get("reward", 0))
	c.deadline_h = float(d.get("deadline_h", 0.0))
	c.offered_at = int(d.get("offered_at", 0))
	c.expires_at = int(d.get("expires_at", 0))
	c.deadline_at = int(d.get("deadline_at", 0))
	c.toll_reimbursed = bool(d.get("toll_reimbursed", false))
	c.negotiated = bool(d.get("negotiated", false))
	c.extensions = int(d.get("extensions", 0))
	c.truck = StringName(d.get("truck", ""))
	c.accepted_at = int(d.get("accepted_at", -1))
	c.picked_at = int(d.get("picked_at", -1))
	c.delivered_at = int(d.get("delivered_at", -1))
	c.loaded_kg = int(d.get("loaded_kg", 0))
	c.wait_h = float(d.get("wait_h", 0.0))
	c.insured = bool(d.get("insured", false))
	c.insurance_paid = int(d.get("insurance_paid", 0))
	c.result = (d.get("result", {}) as Dictionary).duplicate(true)
	return c
