class_name BusinessState
extends RefCounted
## The company (business-economy §5–§9): registration and stage, business
## reputation, company policies (driving hours, insurance, dispatch rules),
## hired drivers and recruitment candidates, AI fleet trips and the contracts
## they carry, depots, tax periods and the KPI counters behind the reports.
## Money lives only in the ledger; this holds the operational state.

const HOURS_POLICIES: Array[StringName] = [&"legal", &"extended", &"push"]
const INSURANCE_TIERS: Array[StringName] = [&"none", &"third_party", &"comprehensive"]

var registered: bool = false
var registered_day: int = -1
var stage: int = 1
var business_rep: float = 0.0
var hours_policy: StringName = &"legal"
var insurance: StringName = &"third_party"
var auto_dispatch: bool = false
var service_below: float = 0.4
var drivers: Dictionary = {}          # StringName id -> Driver
var candidates: Dictionary = {}       # StringName place -> Array[Driver]
var candidates_day: Dictionary = {}   # StringName place -> int day generated
var trips: Dictionary = {}            # StringName trip id -> FleetTrip (active)
var contracts: Dictionary = {}        # StringName contract id -> Contract (carried by a fleet trip)
var history: Array[Dictionary] = []   # finished trip summaries (newest last)
var depots: DepotState = DepotState.new()
var claims_days: Array[int] = []      # days of insurance claims (premium loading)
var tax_period_start: int = 0         # game seconds
var tax_paid_total: int = 0
var last_tax: Dictionary = {}
## Lifetime counters for KPIs: km, empty_km, trips, on_time, late, accidents,
## breakdowns, punctures, revenue (paise), driver_days, busy_truck_hours, truck_hours.
var kpi: Dictionary = {}
## Alerts for the dashboard (bounded): {kind, at, args}.
var alerts: Array[Dictionary] = []
var _trip_by_truck: Dictionary = {}    # derived index (not saved)
var _driver_by_truck: Dictionary = {}  # derived index (not saved)
var _driver_index_ok: bool = false
var _trip_ids: Array[StringName] = []  # sorted trip_ids() (not saved)
var _trip_ids_ok: bool = false


func driver(id: StringName) -> Driver:
	return drivers.get(id)


func driver_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: Variant in drivers.keys():
		out.append(StringName(k))
	SimSort.by_text(out)
	return out


func trip(id: StringName) -> FleetTrip:
	return trips.get(id)


## Active trip ids in text order (a copy). The sorted list is kept until a
## trip is added or removed: sorting 500 ids by text cost ~1.5 ms per table
## refresh. Called on the main thread only (views, FleetSim.hourly's setup).
func trip_ids() -> Array[StringName]:
	if not _trip_ids_ok or _trip_ids.size() != trips.size():
		_trip_ids.clear()
		for k: Variant in trips.keys():
			_trip_ids.append(StringName(k))
		SimSort.by_text(_trip_ids)
		_trip_ids_ok = true
	return _trip_ids.duplicate()


## The active trip of a truck, or null (indexed; trip.truck never changes).
func trip_for_truck(truck_id: StringName) -> FleetTrip:
	return _trip_by_truck.get(truck_id)


func add_trip(t: FleetTrip) -> void:
	trips[t.id] = t
	_trip_by_truck[t.truck] = t
	_trip_ids_ok = false


func remove_trip(id: StringName) -> void:
	var t: FleetTrip = trips.get(id)
	if t != null and _trip_by_truck.get(t.truck) == t:
		_trip_by_truck.erase(t.truck)
	trips.erase(id)
	_trip_ids_ok = false


func add_driver(d: Driver) -> void:
	drivers[d.id] = d
	_driver_index_ok = false


func erase_driver(id: StringName) -> void:
	drivers.erase(id)
	_driver_index_ok = false


## Assigns a driver to a truck (or &"" to unassign) and keeps the index.
func set_driver_truck(d: Driver, truck_id: StringName) -> void:
	d.truck = truck_id
	_driver_index_ok = false


## The driver assigned to a truck, or null (index rebuilt after changes;
## the first driver in id order wins if two ever point at one truck).
func driver_for_truck(truck_id: StringName) -> Driver:
	if truck_id == &"":
		return null
	if not _driver_index_ok:
		_driver_by_truck.clear()
		for id: StringName in driver_ids():
			var d: Driver = drivers[id]
			if d.truck != &"" and not _driver_by_truck.has(d.truck):
				_driver_by_truck[d.truck] = d
		_driver_index_ok = true
	return _driver_by_truck.get(truck_id)


func add_kpi(key: String, v: float) -> void:
	kpi[key] = float(kpi.get(key, 0.0)) + v


func kpi_value(key: String) -> float:
	return float(kpi.get(key, 0.0))


## Snaps all float state after a step (see VehicleCondition.quantize).
func quantize() -> void:
	_driver_index_ok = false
	business_rep = snappedf(business_rep, 1e-9)
	for k: Variant in kpi.keys():
		kpi[k] = snappedf(float(kpi[k]), 1e-6)
	for d: Driver in drivers.values():
		d.quantize()
	for t: FleetTrip in trips.values():
		t.quantize()
	for arr: Variant in candidates.values():
		for c: Driver in arr:
			c.quantize()


func add_alert(kind: StringName, at: int, args: Dictionary = {}) -> void:
	alerts.append({"kind": String(kind), "at": at, "args": args.duplicate(true)})
	while alerts.size() > 30:
		alerts.pop_front()


func add_history(entry: Dictionary, limit: int) -> void:
	history.append(entry)
	while history.size() > limit:
		history.pop_front()


func serialize() -> Dictionary:
	var ds: Dictionary = {}
	for id: StringName in driver_ids():
		ds[String(id)] = (drivers[id] as Driver).serialize()
	var cs: Dictionary = {}
	var places: Array = candidates.keys()
	SimSort.by_text(places)
	for p: Variant in places:
		var arr: Array = []
		for d: Driver in candidates[p]:
			arr.append(d.serialize())
		cs[String(p)] = arr
	var cday: Dictionary = {}
	for p: Variant in candidates_day.keys():
		cday[String(p)] = int(candidates_day[p])
	var ts: Dictionary = {}
	for id: StringName in trip_ids():
		ts[String(id)] = (trips[id] as FleetTrip).serialize()
	var con: Dictionary = {}
	var cids: Array = contracts.keys()
	SimSort.by_text(cids)
	for id: Variant in cids:
		con[String(id)] = (contracts[id] as Contract).serialize()
	return {"registered": registered, "registered_day": registered_day, "stage": stage, "rep": business_rep,
		"policy": String(hours_policy), "insurance": String(insurance), "auto": auto_dispatch, "service_below": service_below,
		"drivers": ds, "candidates": cs, "candidates_day": cday, "trips": ts, "contracts": con,
		"history": history.duplicate(true), "depots": depots.serialize(), "claims": claims_days.duplicate(),
		"tax_start": tax_period_start, "tax_total": tax_paid_total, "last_tax": last_tax.duplicate(true),
		"kpi": kpi.duplicate(), "alerts": alerts.duplicate(true)}


static func deserialize(d: Dictionary) -> BusinessState:
	var s: BusinessState = BusinessState.new()
	s.registered = bool(d.get("registered", false))
	s.registered_day = int(d.get("registered_day", -1))
	s.stage = int(d.get("stage", 1))
	s.business_rep = float(d.get("rep", 0.0))
	s.hours_policy = StringName(d.get("policy", "legal"))
	s.insurance = StringName(d.get("insurance", "third_party"))
	s.auto_dispatch = bool(d.get("auto", false))
	s.service_below = float(d.get("service_below", 0.4))
	var ds: Dictionary = d.get("drivers", {})
	for k: Variant in ds.keys():
		s.drivers[StringName(k)] = Driver.deserialize(ds[k] as Dictionary)
	var cs: Dictionary = d.get("candidates", {})
	for p: Variant in cs.keys():
		var arr: Array[Driver] = []
		for c: Variant in cs[p]:
			arr.append(Driver.deserialize(c as Dictionary))
		s.candidates[StringName(p)] = arr
	var cday: Dictionary = d.get("candidates_day", {})
	for p: Variant in cday.keys():
		s.candidates_day[StringName(p)] = int(cday[p])
	var ts: Dictionary = d.get("trips", {})
	for k: Variant in ts.keys():
		s.add_trip(FleetTrip.deserialize(ts[k] as Dictionary))
	var con: Dictionary = d.get("contracts", {})
	for k: Variant in con.keys():
		s.contracts[StringName(k)] = Contract.deserialize(con[k] as Dictionary)
	for h: Variant in d.get("history", []):
		s.history.append(h as Dictionary)
	s.depots = DepotState.deserialize(d.get("depots", {}))
	for c: Variant in d.get("claims", []):
		s.claims_days.append(int(c))
	s.tax_period_start = int(d.get("tax_start", 0))
	s.tax_paid_total = int(d.get("tax_total", 0))
	s.last_tax = (d.get("last_tax", {}) as Dictionary).duplicate(true)
	s.kpi = (d.get("kpi", {}) as Dictionary).duplicate()
	for a: Variant in d.get("alerts", []):
		s.alerts.append(a as Dictionary)
	s.quantize()
	return s
