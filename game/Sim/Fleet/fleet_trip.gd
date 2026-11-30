class_name FleetTrip
extends RefCounted
## One AI fleet trip (business-economy §7.1): a truck and a driver working
## through planned legs (empty run to the pickup, loaded legs through any
## drops, the return to the home depot) on the road graph. Legs carry the
## RouteModel estimate (time, diesel, tolls); the macro sim advances the trip
## in fixed steps, scheduling breaks/rest by the hours policy, refuelling,
## rolling events and posting every cost to the ledger. Waits (loading,
## unloading, rest, repairs, delays) pause driving.

const LEG_EMPTY: StringName = &"empty"
const LEG_LOADED: StringName = &"loaded"
const LEG_RETURN: StringName = &"return"
const LEG_REPOSITION: StringName = &"reposition"

const INCIDENT_LIMIT: int = 20

var id: StringName = &""
var truck: StringName = &""
var driver: StringName = &""
var contract: StringName = &""
## [{from, to, kind, km, drive_s, fuel_l, load_kg, tolls_paise, tolls, region, ghat, mode}]
var legs: Array[Dictionary] = []
var leg: int = 0
var leg_s: float = 0.0                 # driving seconds done in the current leg
var wait_s: int = 0                    # remaining wait
var wait_kind: StringName = &""
var after_wait: StringName = &""       # action when the wait ends (deliver, next_leg)
var started_at: int = 0
var finished_at: int = -1
var steps: int = 0
var pend_km: float = 0.0               # km since the last wear application
var pend_load_h: float = 0.0
var km: float = 0.0
var empty_km: float = 0.0
var fuel_l: float = 0.0
var fuel_paise: int = 0
var tolls_paise: int = 0
var repairs_paise: int = 0
var rest_paise: int = 0
var damage: float = 0.0                # cargo damage accumulated (0..1)
var ghat_clean: bool = true
var rain: bool = false
var incidents: Array[Dictionary] = []
var payment_paise: int = 0
var on_time: bool = true
var done: bool = false
var seed: int = 0                      # per-trip random stream seed
## Route of the current leg as last looked up by FleetSim.position (not
## saved; legs never change once planned). Main thread only.
var route_memo: RoadRoute = null
var route_memo_leg: int = -1
var clock_at: int = 0                  # game seconds the trip is simulated up to
var delivered_at: int = -1             # unloading finished (settled on the main thread)
var settled: bool = false
var pend_xp: int = 0
var eta_at: int = -1                   # dispatch estimate of the finish (game s)
var leg_fuel_l: float = 0.0            # diesel burned on the current leg (paid at its end)
var drive_s: float = 0.0               # driving seconds so far
var revenue_est: int = 0               # dispatch estimate (reports)
var profit_est: int = 0


func current() -> Dictionary:
	return legs[leg] if leg >= 0 and leg < legs.size() else {}


func leg_fraction() -> float:
	var l: Dictionary = current()
	return clampf(leg_s / maxf(float(l.get("drive_s", 1.0)), 1.0), 0.0, 1.0)


func remaining_drive_s() -> float:
	var s: float = 0.0
	for i: int in range(leg, legs.size()):
		s += float(legs[i]["drive_s"])
	return maxf(s - leg_s, 0.0)


func add_incident(kind: StringName, at: int, args: Dictionary = {}) -> void:
	var d: Dictionary = args.duplicate()
	d["kind"] = String(kind)
	d["at"] = at
	incidents.append(d)
	if incidents.size() > INCIDENT_LIMIT:
		incidents.pop_front()


## Snaps the float state (see VehicleCondition.quantize).
func quantize() -> void:
	leg_s = snappedf(leg_s, 1e-6)
	drive_s = snappedf(drive_s, 1e-6)
	km = snappedf(km, 1e-6)
	empty_km = snappedf(empty_km, 1e-6)
	fuel_l = snappedf(fuel_l, 1e-6)
	leg_fuel_l = snappedf(leg_fuel_l, 1e-6)
	pend_km = snappedf(pend_km, 1e-6)
	pend_load_h = snappedf(pend_load_h, 1e-6)
	damage = snappedf(damage, 1e-9)


func serialize() -> Dictionary:
	var ls: Array = []
	for l: Dictionary in legs:
		var c: Dictionary = l.duplicate()
		for k: String in ["from", "to", "kind", "region", "mode"]:
			c[k] = String(c.get(k, ""))
		ls.append(c)
	return {"id": String(id), "truck": String(truck), "driver": String(driver), "contract": String(contract), "legs": ls,
		"leg": leg, "leg_s": leg_s, "wait_s": wait_s, "wait_kind": String(wait_kind), "after": String(after_wait),
		"started": started_at, "finished": finished_at, "steps": steps, "pend_km": pend_km, "pend_load_h": pend_load_h,
		"km": km, "empty_km": empty_km, "fuel_l": fuel_l, "fuel_paise": fuel_paise, "tolls_paise": tolls_paise,
		"repairs_paise": repairs_paise, "rest_paise": rest_paise, "damage": damage, "ghat_clean": ghat_clean, "rain": rain,
		"incidents": incidents.duplicate(true), "payment": payment_paise, "on_time": on_time, "done": done,
		"seed": str(seed), "clock_at": clock_at, "delivered_at": delivered_at, "settled": settled, "pend_xp": pend_xp, "leg_fuel_l": leg_fuel_l, "eta": eta_at,
		"drive_s": drive_s, "rev_est": revenue_est, "profit_est": profit_est}


static func deserialize(d: Dictionary) -> FleetTrip:
	var t: FleetTrip = FleetTrip.new()
	t.id = StringName(d.get("id", ""))
	t.truck = StringName(d.get("truck", ""))
	t.driver = StringName(d.get("driver", ""))
	t.contract = StringName(d.get("contract", ""))
	for l: Variant in d.get("legs", []):
		var c: Dictionary = (l as Dictionary).duplicate()
		for k: String in ["from", "to", "kind", "region", "mode"]:
			c[k] = StringName(c.get(k, ""))
		t.legs.append(c)
	t.leg = int(d.get("leg", 0))
	t.leg_s = float(d.get("leg_s", 0.0))
	t.wait_s = int(d.get("wait_s", 0))
	t.wait_kind = StringName(d.get("wait_kind", ""))
	t.after_wait = StringName(d.get("after", ""))
	t.started_at = int(d.get("started", 0))
	t.finished_at = int(d.get("finished", -1))
	t.steps = int(d.get("steps", 0))
	t.pend_km = float(d.get("pend_km", 0.0))
	t.pend_load_h = float(d.get("pend_load_h", 0.0))
	t.km = float(d.get("km", 0.0))
	t.empty_km = float(d.get("empty_km", 0.0))
	t.fuel_l = float(d.get("fuel_l", 0.0))
	t.fuel_paise = int(d.get("fuel_paise", 0))
	t.tolls_paise = int(d.get("tolls_paise", 0))
	t.repairs_paise = int(d.get("repairs_paise", 0))
	t.rest_paise = int(d.get("rest_paise", 0))
	t.damage = float(d.get("damage", 0.0))
	t.ghat_clean = bool(d.get("ghat_clean", true))
	t.rain = bool(d.get("rain", false))
	for i: Variant in d.get("incidents", []):
		t.incidents.append(i as Dictionary)
	t.payment_paise = int(d.get("payment", 0))
	t.on_time = bool(d.get("on_time", true))
	t.done = bool(d.get("done", false))
	t.seed = String(d.get("seed", "0")).to_int()
	t.clock_at = int(d.get("clock_at", 0))
	t.delivered_at = int(d.get("delivered_at", -1))
	t.settled = bool(d.get("settled", false))
	t.pend_xp = int(d.get("pend_xp", 0))
	t.leg_fuel_l = float(d.get("leg_fuel_l", 0.0))
	t.eta_at = int(d.get("eta", -1))
	t.drive_s = float(d.get("drive_s", 0.0))
	t.revenue_est = int(d.get("rev_est", 0))
	t.profit_est = int(d.get("profit_est", 0))
	t.quantize()
	return t
