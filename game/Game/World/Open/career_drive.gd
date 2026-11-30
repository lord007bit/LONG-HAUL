class_name CareerDrive
extends RefCounted
## Live-driving bridge between the open world and the career Sim (Stage 4).
## The driven truck carries the real contract cargo (ContractRules.cargo_load
## on the deck, or empty), starts with the career's diesel and reports what
## it burned; FASTag tolls are debited once per plaza pass; a loaded truck
## crossing a weighbridge is weighed; stopping at a fuel station fills the
## tank; entering a town runs the contract's pickup / drop / delivery step.
## Every change goes through SimHost (Sim commands); this class only decides
## when. Returns toasts as [key, args] pairs for the world to show.

const TOLL_RADIUS: float = 45.0
const SITE_RADIUS: float = 70.0
const LEAVE_RADIUS: float = 450.0
const STOP_MPS: float = 1.5
const MOVING_MPS: float = 0.5
## Fill at a pump only when the tank is below this share.
const FILL_BELOW: float = 0.95

var truck_id: StringName = &""
## FASTag paid since each contract's pickup (contract id -> paise), for
## toll-reimbursed contracts.
var tolls_by_contract: Dictionary = {}
var drive_game_s: float = 0.0
var _handled: Dictionary = {}    # poi id -> true until the truck leaves
## Stage 6 C3: with a road network the pickup and delivery at an industry
## with a freight-site dock happen in its yard (YardRules), not at the town
## edge; reversing into the bay sets `docked` on the delivery. Null = the
## Stage 4 town-edge behaviour (tests, autopilot).
var network: RoadNetwork = null
var _yards: Array[Dictionary] = []


func set_network(p_network: RoadNetwork) -> void:
	network = p_network
	_yards = YardRules.yards(network) if network != null else [] as Array[Dictionary]


func yards() -> Array[Dictionary]:
	return _yards


## The dock a contract step must be done at ({} = at the town edge).
func step_dock(c: Contract, step: Dictionary) -> Dictionary:
	if network == null:
		return {}
	var kind: StringName = StringName(step["kind"])
	if kind != &"pickup" and kind != &"deliver":
		return {}
	var ind: Dictionary = CareerData.shared().industry(c.origin if kind == &"pickup" else c.dest)
	return YardRules.dock_for(_yards, ind)


## Docks this truck's contracts are waiting at (poi ids, sorted); `place`
## limits them to one town.
func pending_docks(w: SimWorld, place: StringName = &"") -> PackedInt32Array:
	var ids: PackedInt32Array = []
	for c: Contract in w.contracts.active_list():
		if c.truck != truck_id:
			continue
		var y: Dictionary = step_dock(c, ContractViews.next_step(c))
		if place != &"" and not y.is_empty() and y["place"] != place:
			continue
		if not y.is_empty() and not ids.has(int(y["poi"])):
			ids.append(int(y["poi"]))
	ids.sort()
	return ids


func _init(p_truck: StringName = &"") -> void:
	truck_id = p_truck


## The contract whose cargo is on this truck (first in transit), or null.
func loaded_contract(w: SimWorld) -> Contract:
	for c: Contract in w.contracts.active_list():
		if c.truck == truck_id and c.state == Contract.IN_TRANSIT:
			return c
	return null


## Tank and deck from the career: called after the body is in the tree (its
## powertrain and wheel rig exist) and after every pickup / delivery.
func apply_to_body(w: SimWorld, body: TruckBody) -> void:
	var ft: FleetTruck = w.fleet.truck(truck_id)
	if ft == null or body == null or body.powertrain == null:
		return
	body.powertrain.fuel_l = clampf(ft.fuel_l, 0.0, body.spec.fuel_tank_l)
	var c: Contract = loaded_contract(w)
	if c == null:
		if body.cargo != null:
			body.load_cargo(null)
		return
	if body.cargo != null and body.cargo.mass_kg == float(c.loaded_kg if c.loaded_kg > 0 else c.weight_kg):
		return
	var deck_l: float = body.spec.body_length_m if body.spec.body_length_m > 0.0 else 5.5
	var deck_w: float = maxf(body.spec.width_m - 0.1, 1.8)
	body.load_cargo(ContractRules.cargo_load(w, c, deck_l, deck_w, TruckCatalog.shared().body(ft.body_id)))


## Counts game seconds of actual driving (fatigue / driving-hours input).
func accumulate(delta: float, speed_mps: float) -> void:
	if speed_mps > MOVING_MPS:
		drive_game_s += delta * float(SimHost.TIME_SCALE)


## The RecordTruckUse `use` payload: diesel left in the body's tank and the
## driving seconds since the last report (consumed).
func take_use(body: TruckBody) -> Dictionary:
	var s: int = int(drive_game_s)
	drive_game_s -= float(s)
	return {"fuel_l": body.powertrain.fuel_l if body.powertrain != null else 0.0, "drive_s": s}


## Roadside sites near `g2` (game metres): tolls, weighbridges, fuel.
func roadside(w: SimWorld, network: RoadNetwork, g2: Vector2, speed_mps: float, body: TruckBody, region: StringName) -> Array:
	var toasts: Array = []
	for poi: RoadPoi in network.pois:
		var d: float = poi.pos.distance_to(g2)
		if _handled.has(poi.id):
			if d > LEAVE_RADIUS:
				_handled.erase(poi.id)
			continue
		match poi.kind:
			RoadPoi.KIND_TOLL:
				if d < TOLL_RADIUS:
					_handled[poi.id] = true
					toasts.append_array(_pay_toll(w, poi))
			&"weighbridge":
				if d < SITE_RADIUS and loaded_contract(w) != null:
					_handled[poi.id] = true
					toasts.append_array(_weigh())
			RoadPoi.KIND_FUEL:
				if d < SITE_RADIUS and speed_mps < STOP_MPS:
					_handled[poi.id] = true
					toasts.append_array(_refuel(w, body, region))
	return toasts


func _pay_toll(w: SimWorld, poi: RoadPoi) -> Array:
	var r: SimResult = SimHost.execute(FleetCommands.PayToll.new(truck_id, poi.id))
	if not r.ok or r.events.is_empty():
		return []
	var amount: int = int(r.events[0].payload.get("amount", 0))
	for c: Contract in w.contracts.active_list():
		if c.truck == truck_id and c.state == Contract.IN_TRANSIT:
			tolls_by_contract[c.id] = int(tolls_by_contract.get(c.id, 0)) + amount
	return [[&"HUD_TOLL_PAID", {"name": poi.name_key, "amount": {"money": amount}}]]


func _weigh() -> Array:
	var r: SimResult = SimHost.execute(ContractCommands.WeighbridgeCheck.new(truck_id))
	if not r.ok or r.events.is_empty():
		return []
	var p: Dictionary = r.events[0].payload
	if bool(p.get("overloaded", false)):
		return [[&"HUD_WEIGH_FINED", {"amount": {"money": int(p.get("fine", 0))}, "kg": int(p.get("carried_kg", 0))}]]
	return [[&"HUD_WEIGH_OK", {"kg": int(p.get("carried_kg", 0)), "legal": int(p.get("legal_kg", 0))}]]


func _refuel(w: SimWorld, body: TruckBody, region: StringName) -> Array:
	var ft: FleetTruck = w.fleet.truck(truck_id)
	if ft == null or body == null:
		return []
	# Report the burn so far first, so the Sim's tank matches the gauge.
	SimHost.execute(FleetCommands.RecordTruckUse.new(truck_id, body.condition.serialize(), take_use(body)))
	var tank: float = ft.tank_l(TruckCatalog.shared())
	if ft.fuel_l >= tank * FILL_BELOW:
		return []
	var r: SimResult = SimHost.execute(FleetCommands.BuyFuel.new(truck_id, tank - ft.fuel_l, region))
	if not r.ok or r.events.is_empty():
		return []
	body.powertrain.fuel_l = clampf(ft.fuel_l, 0.0, body.spec.fuel_tank_l)
	var p: Dictionary = r.events[0].payload
	return [[&"HUD_FUEL_BOUGHT", {"litres": roundi(float(p.get("litres", 0.0))), "amount": {"money": int(p.get("cost", 0))}}]]


## A rest stop where the truck stands (stopped): a meal at a dhaba, else a
## sleep in the cab. The clock advances by the rest's minutes.
func rest(w: SimWorld, network: RoadNetwork, g2: Vector2, speed_mps: float, region: StringName) -> Array:
	if speed_mps > STOP_MPS:
		return [[&"HUD_REST_STOP_FIRST", {}]]
	var kind: StringName = &"sleep_cab"
	for poi: RoadPoi in network.pois:
		if poi.kind == RoadPoi.KIND_DHABA and poi.pos.distance_to(g2) < SITE_RADIUS:
			kind = &"meal"
			break
	var r: SimResult = SimHost.execute_timed(RpgCommands.Rest.new(kind, region))
	if not r.ok or r.events.is_empty():
		return []
	var p: Dictionary = r.events[0].payload
	return [[&"HUD_RESTED", {"rest": StringName("RPG_REST_" + String(kind).to_upper()), "value": roundi(float(p.get("after", 0.0)))}]]


## Roadside events (Stage 5, carry-over 5): a failure drawn on the road
## (the body's VehicleCondition) prompts the fix the player can do on the
## spot. `mode` is VehicleCondition.failure_mode; `key` names the binding.
## Without the Roadside Rescue skill a breakdown says why no rescue comes
## and where the skill is (`skills_key` opens the tree); the world then
## routes the GPS to the nearest workshop (OpenWorld.guide_to_workshop).
func on_failure(mode: StringName, key: String, w: SimWorld = null, skills_key: String = "") -> Array:
	if mode == &"puncture":
		return [[&"HUD_ROADSIDE_PUNCTURE", {"key": key}]]
	var comp: StringName = &""
	for c: StringName in VehicleCondition.COMPONENTS:
		if VehicleCondition.failure_mode(c) == mode:
			comp = c
	var part: StringName = FleetViews.component_key(TruckCatalog.shared(), comp)
	if w != null and not RpgRules.has_flag(w.profile, "unlock_roadside_fix"):
		return [[&"HUD_ROADSIDE_NO_RESCUE", {"part": part, "skill": &"RPG_SKILL_ROADSIDE_RESCUE",
			"tree": &"RPG_TREE_MECHANIC", "key": skills_key}]]
	return [[&"HUD_ROADSIDE_BREAKDOWN", {"part": part, "key": key}]]


## True while this truck has a failure the player cannot fix on the spot
## (anything but a puncture, without Roadside Rescue): limp to a workshop.
func needs_workshop(w: SimWorld) -> bool:
	var ft: FleetTruck = w.fleet.truck(truck_id) if w != null else null
	if ft == null or RpgRules.has_flag(w.profile, "unlock_roadside_fix"):
		return false
	for c: Variant in ft.condition.failures.keys():
		if StringName(c) != &"tyres":
			return true
	return false


## The player's roadside fix (stopped): fits the spare after a puncture,
## else a Roadside Rescue temporary fix of the first failed part; without
## the skill the truck must limp to a workshop. The body's condition must
## already be reported (RecordTruckUse); the fixed condition goes back to
## the body. Time passes (the command's minutes).
func roadside_fix(w: SimWorld, body: TruckBody, speed_mps: float) -> Array:
	var ft: FleetTruck = w.fleet.truck(truck_id)
	if ft == null:
		return []
	if ft.condition.failures.is_empty():
		return [[&"HUD_ROADSIDE_NOTHING", {}]]
	if speed_mps > STOP_MPS:
		return [[&"HUD_ROADSIDE_STOP_FIRST", {}]]
	var r: SimResult
	var comp: StringName = &"tyres"
	if ft.condition.failures.has(&"tyres"):
		r = SimHost.execute_timed(FleetCommands.ChangeSpareWheel.new(truck_id))
	else:
		for c: StringName in VehicleCondition.COMPONENTS:
			if ft.condition.failures.has(c):
				comp = c
				break
		if not RpgRules.has_flag(w.profile, "unlock_roadside_fix"):
			return [[&"HUD_ROADSIDE_LIMP", {"part": FleetViews.component_key(TruckCatalog.shared(), comp)}]]
		r = SimHost.execute_timed(FleetCommands.RoadsideFix.new(truck_id, comp))
	if r == null or not r.ok:
		return []
	if body != null:
		body.condition.failures = ft.condition.failures.duplicate()
		body.condition.condition = ft.condition.condition.duplicate()
		body.refresh_condition()
	var minutes: int = int(r.events[0].payload.get("minutes", 0)) if not r.events.is_empty() else 0
	return [[&"HUD_ROADSIDE_FIXED", {"part": FleetViews.component_key(TruckCatalog.shared(), comp), "minutes": minutes}]]


## Contract steps at `place` for this truck (pickup, drop, delivery). A step
## at an industry with a dock only tells the player where to go (the yard
## runs it: at_yard).
func arrive(w: SimWorld, place: StringName, body: TruckBody, region: StringName) -> Array:
	var toasts: Array = []
	for c: Contract in w.contracts.active_list():
		if c.truck != truck_id:
			continue
		var step: Dictionary = ContractViews.next_step(c)
		if StringName(step["place"]) != place:
			continue
		var dock: Dictionary = step_dock(c, step)
		if not dock.is_empty():
			toasts.append([&"HUD_DOCK_GO_LOAD" if StringName(step["kind"]) == &"pickup" else &"HUD_DOCK_GO_UNLOAD",
				{"site": StringName(dock["name_key"])}])
			continue
		toasts.append_array(_run_step(w, c, step, place, body, region, false))
	if not toasts.is_empty():
		apply_to_body(w, body)
	return toasts


## The truck stands still in a yard (`stand` from YardRules.stand): runs the
## pickup or delivery of every contract waiting at this dock. A delivery
## reports `docked` when the truck is reversed into the bay.
func at_yard(w: SimWorld, yard: Dictionary, stand: Dictionary, body: TruckBody, region: StringName) -> Array:
	var toasts: Array = []
	if yard.get("role", &"") != &"dock":
		return toasts
	for c: Contract in w.contracts.active_list():
		if c.truck != truck_id:
			continue
		var step: Dictionary = ContractViews.next_step(c)
		var dock: Dictionary = step_dock(c, step)
		if dock.is_empty() or int(dock["poi"]) != int(yard["poi"]):
			continue
		var docked: bool = StringName(step["kind"]) == &"deliver" and bool(stand.get("docked", false))
		if docked:
			toasts.append([&"HUD_DOCK_DOCKED", {}])
		toasts.append_array(_run_step(w, c, step, StringName(step["place"]), body, region, docked))
	if not toasts.is_empty():
		apply_to_body(w, body)
	return toasts


## One contract step through SimHost (pickup, drop or delivery); toasts.
func _run_step(w: SimWorld, c: Contract, step: Dictionary, place: StringName, body: TruckBody, region: StringName, docked: bool) -> Array:
	var toasts: Array = []
	match StringName(step["kind"]):
		&"pickup":
			var r: SimResult = SimHost.execute_timed(ContractCommands.PickUpCargo.new(c.id, place))
			if r.ok:
				tolls_by_contract[c.id] = 0
				toasts.append([&"HUD_CARGO_LOADED", {"cargo": ContractViews.cargo_key(c.cargo), "kg": c.loaded_kg,
					"to": ContractViews.place_key(c.dest_place)}])
		&"drop":
			var rd: SimResult = SimHost.execute_timed(ContractCommands.DropAtStop.new(c.id, place))
			if rd.ok:
				toasts.append([&"HUD_CARGO_DROPPED", {"place": ContractViews.place_key(place)}])
		&"deliver":
			var dmg: float = body.cargo.damage if body != null and body.cargo != null else 0.0
			var report: Dictionary = {"damage": snappedf(dmg, 0.0001), "tolls_paid": int(tolls_by_contract.get(c.id, 0)),
				"docked": docked, "rain": w.weather.rain_intensity(region) > 0.0, "ghat_clean": dmg < 0.02}
			var rr: SimResult = SimHost.execute(ContractCommands.DeliverContract.new(c.id, place, report))
			if rr.ok:
				tolls_by_contract.erase(c.id)
				var p: Dictionary = rr.events[0].payload
				toasts.append([&"JOB_TOAST_DELIVERED", {"amount": {"money": int(p.get("payment", 0))}, "xp": int(p.get("xp", 0))}])
	return toasts
