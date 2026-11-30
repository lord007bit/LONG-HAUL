class_name ContractCommands
extends RefCounted
## Typed commands for the contract lifecycle (contracts-cargo section 6).
## The presentation reports where the truck is (`place`); the Sim validates
## it against the contract and owns every price, payment and penalty.


static func cd() -> CareerData:
	return CareerData.shared()


static func _offer_or_fail(world: SimWorld, id: StringName) -> Variant:
	var c: Contract = world.contracts.find_offer(id)
	if c == null:
		return SimResult.failure(&"ERR_CON_UNKNOWN", {"contract": String(id)})
	if c.expires_at <= world.clock.game_seconds:
		return SimResult.failure(&"ERR_CON_EXPIRED")
	return c


static func _active_or_fail(world: SimWorld, id: StringName) -> Variant:
	var c: Contract = world.contracts.get_active(id)
	if c == null:
		return SimResult.failure(&"ERR_CON_NOT_ACTIVE", {"contract": String(id)})
	return c


## Fails an active contract (late beyond the rejection window, abandoned):
## penalty of cancel_fee x reward, reputation hits, stock returned.
static func fail(world: SimWorld, c: Contract, reason: StringName) -> Array[SimEvent]:
	var p: RpgProfile = world.profile
	var rep: Dictionary = cd().progression["reputation"]["deltas"]
	var fee: int = ContractPricing.round_paise(int(float(c.reward) * float(cd().contracts["cancel_fee"])))
	# A failed delivery's penalty is owed: the bank's line may pay it (up to
	# its headroom), so a broke owner is not simply let off.
	fee = mini(fee, maxi(world.credit.available(world), 0))
	if fee > 0:
		world.ledger.post(&"fines", &"cash", fee, c.id, world.clock.game_seconds, &"FIN_MEMO_CONTRACT_PENALTY",
			{"customer": c.customer(), "truck": c.truck} if c.truck != &"" else {"customer": c.customer()})
	RpgRules.adjust_professional(p, float(rep["failed"]))
	RpgRules.adjust_customer(p, c.customer(), float(rep["customer_failed"]))
	RpgRules.adjust_region(p, ContractRoutes.region_of(c.dest_place), float(rep["regional_failed"]))
	if c.state == Contract.ACCEPTED:
		world.economy.add_output_back(c.origin, c.cargo, float(c.weight_kg) / 1000.0)
	c.state = Contract.FAILED
	c.result = {"reason": String(reason), "penalty": fee}
	p.add_stat("failed", 1.0)
	p.stats["damage_free_streak"] = 0
	world.contracts.archive(c)
	return [SimEvent.new(&"contract_failed", world.clock.game_seconds,
		{"contract": String(c.id), "reason": String(reason), "penalty": fee, "cargo": String(c.cargo)})]


## Opens (and if stale, regenerates) the job board at a place.
class OpenJobBoard extends SimCommand:
	var place: StringName

	func _init(p_place: StringName) -> void:
		place = p_place

	func command_name() -> StringName:
		return &"OpenJobBoard"

	func apply(world: SimWorld) -> SimResult:
		if not WorldData.shared().places.has(place):
			return SimResult.failure(&"ERR_CON_UNKNOWN_PLACE", {"place": String(place)})
		var made: int = world.contracts.refresh_board(world, place)
		return SimResult.success([SimEvent.new(&"board_opened", world.clock.game_seconds,
			{"place": String(place), "new": made, "offers": world.contracts.offers(place).size()})])


class AcceptContract extends SimCommand:
	var contract_id: StringName
	var truck_id: StringName

	func _init(p_contract: StringName, p_truck: StringName = &"") -> void:
		contract_id = p_contract
		truck_id = p_truck

	func command_name() -> StringName:
		return &"AcceptContract"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = ContractCommands._offer_or_fail(world, contract_id)
		if v is SimResult:
			return v
		var c: Contract = v
		var tid: StringName = truck_id if truck_id != &"" else world.fleet.active_truck
		var t: FleetTruck = world.fleet.truck(tid)
		if t == null:
			return SimResult.failure(&"ERR_FLEET_UNKNOWN_TRUCK", {"truck": String(tid)})
		if world.business.trip_for_truck(tid) != null:
			return SimResult.failure(&"ERR_BIZ_TRUCK_BUSY")
		if world.contracts.active.size() >= ContractRules.max_active(world.profile):
			return SimResult.failure(&"ERR_CON_TOO_MANY", {"count": ContractRules.max_active(world.profile)})
		for other: Contract in world.contracts.active_list():
			if other.truck == tid and ContractRules.max_active(world.profile) <= 1:
				return SimResult.failure(&"ERR_CON_TRUCK_BUSY")
		var why: Dictionary = ContractRules.eligibility(world, c, t)
		if not why.is_empty():
			return SimResult.failure(&"ERR_CON_NOT_ELIGIBLE", {"reason": {"key": String(why["key"]), "args": why["args"]}})
		world.contracts.remove_offer(c.id)
		c.state = Contract.ACCEPTED
		c.truck = tid
		c.accepted_at = world.clock.game_seconds
		c.deadline_at = world.clock.game_seconds + int(c.deadline_h * 3600.0)
		world.contracts.active[c.id] = c
		world.economy.take_output(c.origin, c.cargo, float(c.weight_kg) / 1000.0)
		world.profile.background_locked = true
		# High-value loads must be insured (premium on cargo value; the
		# Defensive Driving skill lowers it). Overdraft allowed, like tolls.
		if bool(ContractCommands.cd().tag(&"high_value").get("insurance_required", false)) and c.has_tag(&"high_value"):
			c.insured = true
			c.insurance_paid = ContractRules.insurance_premium(world, c)
			if c.insurance_paid > 0:
				world.ledger.post(&"insurance", &"cash", c.insurance_paid, c.id, world.clock.game_seconds, &"FIN_MEMO_CARGO_INSURANCE",
					{"customer": c.customer(), "truck": c.truck})
		var events: Array[SimEvent] = [SimEvent.new(&"contract_accepted", world.clock.game_seconds,
			{"contract": String(c.id), "origin": String(c.origin_place), "dest": String(c.dest_place), "reward": c.reward,
			"deadline_at": c.deadline_at})]
		if RpgRules.has_flag(world.profile, "aid_return_loads"):
			world.contracts.refresh_board(world, c.dest_place)
		return SimResult.success(events)


## One counter-offer per contract (Contract Negotiation skill). Asks within
## the safe part of the window always succeed; beyond it the chance falls
## linearly to zero at the window edge. A refusal costs customer trust.
class NegotiateContract extends SimCommand:
	var contract_id: StringName
	var ask_bp: int

	func _init(p_contract: StringName, p_ask_bp: int) -> void:
		contract_id = p_contract
		ask_bp = p_ask_bp

	func command_name() -> StringName:
		return &"NegotiateContract"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = ContractCommands._offer_or_fail(world, contract_id)
		if v is SimResult:
			return v
		var c: Contract = v
		var p: RpgProfile = world.profile
		var window: float = ContractCommands.negotiation_window(p)
		if window <= 0.0:
			return SimResult.failure(&"ERR_CON_NEGOTIATION_LOCKED")
		if c.negotiated:
			return SimResult.failure(&"ERR_CON_ALREADY_NEGOTIATED")
		var ask: float = float(ask_bp) / 10000.0
		if ask <= 0.0 or ask > float(ContractCommands.cd().contracts["negotiation"]["max_ask"]):
			return SimResult.failure(&"ERR_CON_BAD_ASK")
		c.negotiated = true
		var safe: float = window * float(ContractCommands.cd().contracts["negotiation"]["safe_fraction"])
		var chance: float = 1.0 if ask <= safe else clampf(1.0 - (ask - safe) / maxf(window - safe, 0.0001), 0.0, 1.0)
		var ok: bool = ask <= safe or world.rng.stream(&"contracts").next_float() < chance
		var events: Array[SimEvent] = []
		if ok:
			var before: int = c.reward
			c.reward = ContractPricing.round_paise(int(float(c.reward) * (1.0 + ask)))
			events.append(SimEvent.new(&"negotiation_succeeded", world.clock.game_seconds,
				{"contract": String(c.id), "before": before, "after": c.reward}))
			events.append_array(RpgRules.add_xp(world, int(ContractCommands.cd().progression["xp"]["negotiation_success"]), &"negotiation"))
		else:
			RpgRules.adjust_customer(p, c.customer(), -2.0)
			events.append(SimEvent.new(&"negotiation_failed", world.clock.game_seconds, {"contract": String(c.id), "reward": c.reward}))
		return SimResult.success(events)


## Counter-offer window: skill ranks + 1 % per Negotiation point above 1.
static func negotiation_window(p: RpgProfile) -> float:
	var w: float = RpgRules.effect(p, "negotiation_window_add")
	if w <= 0.0:
		return 0.0
	return w + 0.01 * float(maxi(p.attr(&"negotiation") - 1, 0))


## Cancels before pickup: fee of cancel_fee x reward, trust penalties.
class CancelContract extends SimCommand:
	var contract_id: StringName

	func _init(p_contract: StringName) -> void:
		contract_id = p_contract

	func command_name() -> StringName:
		return &"CancelContract"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = ContractCommands._active_or_fail(world, contract_id)
		if v is SimResult:
			return v
		var c: Contract = v
		if c.state != Contract.ACCEPTED:
			return SimResult.failure(&"ERR_CON_CANNOT_CANCEL")
		var fee: int = ContractPricing.round_paise(int(float(c.reward) * float(ContractCommands.cd().contracts["cancel_fee"])))
		if world.credit.available(world) < fee:    # the cancellation fee is owed either way
			return SimResult.failure(&"ERR_LEDGER_INSUFFICIENT_FUNDS", {"amount": {"money": fee}})
		world.ledger.post(&"fines", &"cash", fee, c.id, world.clock.game_seconds, &"FIN_MEMO_CONTRACT_PENALTY", {"customer": c.customer(), "truck": c.truck})
		var rep: Dictionary = ContractCommands.cd().progression["reputation"]["deltas"]
		RpgRules.adjust_professional(world.profile, float(rep["cancelled"]))
		RpgRules.adjust_customer(world.profile, c.customer(), float(rep["customer_cancelled"]))
		world.economy.add_output_back(c.origin, c.cargo, float(c.weight_kg) / 1000.0)
		c.state = Contract.CANCELLED
		c.result = {"penalty": fee}
		world.contracts.archive(c)
		return SimResult.success([SimEvent.new(&"contract_cancelled", world.clock.game_seconds, {"contract": String(c.id), "fee": fee})])


## Deadline extension (Time-Critical Freight rank 2): +25 % of the window.
class ExtendDeadline extends SimCommand:
	var contract_id: StringName

	func _init(p_contract: StringName) -> void:
		contract_id = p_contract

	func command_name() -> StringName:
		return &"ExtendDeadline"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = ContractCommands._active_or_fail(world, contract_id)
		if v is SimResult:
			return v
		var c: Contract = v
		if c.extensions >= ContractRules.max_extensions(world.profile):
			return SimResult.failure(&"ERR_CON_NO_EXTENSIONS")
		var add: int = int(c.deadline_h * float(ContractCommands.cd().contracts["extension_hours_frac"]) * 3600.0)
		c.deadline_at += add
		c.extensions += 1
		RpgRules.adjust_customer(world.profile, c.customer(), -1.0)
		return SimResult.success([SimEvent.new(&"deadline_extended", world.clock.game_seconds, {"contract": String(c.id), "deadline_at": c.deadline_at})])


## Loads the cargo at the origin. The caller advances the clock by the
## event's "minutes" (loading time) and loads the physical cargo.
class PickUpCargo extends SimCommand:
	var contract_id: StringName
	var place: StringName

	func _init(p_contract: StringName, p_place: StringName) -> void:
		contract_id = p_contract
		place = p_place

	func command_name() -> StringName:
		return &"PickUpCargo"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = ContractCommands._active_or_fail(world, contract_id)
		if v is SimResult:
			return v
		var c: Contract = v
		if c.state != Contract.ACCEPTED:
			return SimResult.failure(&"ERR_CON_ALREADY_LOADED")
		if place != c.origin_place:
			return SimResult.failure(&"ERR_CON_WRONG_PLACE", {"place": {"key": ContractCommands.place_key(c.origin_place)}})
		c.state = Contract.IN_TRANSIT
		c.picked_at = world.clock.game_seconds
		var visit: Array[SimEvent] = ContractCommands._move_truck(world, c.truck, place, c.origin)
		c.loaded_kg = c.weight_kg
		var minutes: int = ContractCommands.loading_minutes(world, c)
		var ev: Array[SimEvent] = [SimEvent.new(&"cargo_loaded", world.clock.game_seconds,
			{"contract": String(c.id), "cargo": String(c.cargo), "kg": c.loaded_kg, "minutes": minutes,
			"trailer": String(ContractRules.trailer_for(c)) if c.vclass == &"tractor" or c.cargo_class == &"odc" else ""})]
		ev.append_array(visit)
		return SimResult.success(ev)


## Multi-stop drop: part of the load at an intermediate place (route order
## unless the Multi-Stop skill allows any order).
class DropAtStop extends SimCommand:
	var contract_id: StringName
	var place: StringName

	func _init(p_contract: StringName, p_place: StringName) -> void:
		contract_id = p_contract
		place = p_place

	func command_name() -> StringName:
		return &"DropAtStop"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = ContractCommands._active_or_fail(world, contract_id)
		if v is SimResult:
			return v
		var c: Contract = v
		if c.state != Contract.IN_TRANSIT or not c.drops.has(place) or c.drops_done.has(place):
			return SimResult.failure(&"ERR_CON_WRONG_PLACE", {"place": {"key": ContractCommands.place_key(place)}})
		var next: StringName = ContractCommands.next_drop(c)
		if not ContractCommands.drop_order_ok(world.profile, c, place):
			return SimResult.failure(&"ERR_CON_DROP_ORDER", {"place": {"key": ContractCommands.place_key(next)}})
		c.drops_done.append(place)
		var visit: Array[SimEvent] = ContractCommands._move_truck(world, c.truck, place)
		@warning_ignore("integer_division")
		var share: int = c.loaded_kg / (c.drops.size() + 1)
		c.loaded_kg -= share
		var ev: Array[SimEvent] = [SimEvent.new(&"stop_dropped", world.clock.game_seconds,
			{"contract": String(c.id), "place": String(place), "kg_left": c.loaded_kg, "minutes": 30})]
		ev.append_array(visit)
		return SimResult.success(ev)


static func next_drop(c: Contract) -> StringName:
	for d: StringName in c.drops:
		if not c.drops_done.has(d):
			return d
	return &""


static func place_key(place: StringName) -> String:
	return String((WorldData.shared().places.get(place, {}) as Dictionary).get("name_key", place))


## RTO weighbridge: weighs the truck; beyond the 5 % tolerance over the
## legal GVW a fine is posted (fixed + per tonne over) and reputation drops.
class WeighbridgeCheck extends SimCommand:
	var truck_id: StringName

	func _init(p_truck: StringName) -> void:
		truck_id = p_truck

	func command_name() -> StringName:
		return &"WeighbridgeCheck"

	func apply(world: SimWorld) -> SimResult:
		var t: FleetTruck = world.fleet.truck(truck_id)
		if t == null:
			return SimResult.failure(&"ERR_FLEET_UNKNOWN_TRUCK", {"truck": String(truck_id)})
		var cat: TruckCatalog = TruckCatalog.shared()
		var s: TruckSpec = t.build_spec(cat)
		var legal: float = s.max_payload_kg()
		var carried: int = 0
		for c: Contract in world.contracts.active_list():
			if c.truck == truck_id and c.state == Contract.IN_TRANSIT:
				carried += c.loaded_kg
		var o: Dictionary = ContractCommands.cd().contracts["overload"]
		var over_kg: float = float(carried) - legal * (1.0 + float(o["tolerance"]))
		var fine: int = 0
		if over_kg > 0.0:
			fine = (int(o["fine_inr"]) + int(o["fine_per_tonne_inr"]) * ceili((float(carried) - legal) / 1000.0)) * 100
			world.ledger.post(&"fines", &"cash", fine, &"weighbridge", world.clock.game_seconds, &"FIN_MEMO_OVERLOAD_FINE", {"truck": truck_id})
			RpgRules.adjust_professional(world.profile, float(ContractCommands.cd().progression["reputation"]["deltas"]["fine"]))
			world.profile.add_stat("fines", 1.0)
		return SimResult.success([SimEvent.new(&"weighbridge_checked", world.clock.game_seconds,
			{"truck": String(truck_id), "carried_kg": carried, "legal_kg": int(legal), "overloaded": over_kg > 0.0, "fine": fine})])


## Delivers at the destination: settlement (timing, damage, docking, toll
## reimbursement), payment to freight income, XP, reputation, stats and the
## consignee's stock. `report`: damage 0..1, tolls_paid, docked, rain, ghat_clean.
class DeliverContract extends SimCommand:
	var contract_id: StringName
	var place: StringName
	var report: Dictionary

	func _init(p_contract: StringName, p_place: StringName, p_report: Dictionary = {}) -> void:
		contract_id = p_contract
		place = p_place
		report = p_report

	func command_name() -> StringName:
		return &"DeliverContract"

	func apply(world: SimWorld) -> SimResult:
		var v: Variant = ContractCommands._active_or_fail(world, contract_id)
		if v is SimResult:
			return v
		var c: Contract = v
		if c.state != Contract.IN_TRANSIT:
			return SimResult.failure(&"ERR_CON_NOT_LOADED")
		if place != c.dest_place:
			return SimResult.failure(&"ERR_CON_WRONG_PLACE", {"place": {"key": ContractCommands.place_key(c.dest_place)}})
		if c.drops_done.size() < c.drops.size():
			return SimResult.failure(&"ERR_CON_DROPS_PENDING", {"place": {"key": ContractCommands.place_key(ContractCommands.next_drop(c))}})
		var visit: Array[SimEvent] = ContractCommands._move_truck(world, c.truck, place, c.dest)
		var ev: Array[SimEvent] = ContractCommands.complete(world, c, report)
		ev.append_array(visit)
		return SimResult.success(ev)


## Moves the truck to `place` and awards first-visit exploration XP.
static func _move_truck(world: SimWorld, truck_id: StringName, place: StringName, industry: StringName = &"") -> Array[SimEvent]:
	var t: FleetTruck = world.fleet.truck(truck_id)
	if t != null:
		t.location = place
	return RpgRules.visit(world, place, industry)


## Applies a delivery (shared by DeliverContract and the autopilot).
static func complete(world: SimWorld, c: Contract, report: Dictionary) -> Array[SimEvent]:
	var p: RpgProfile = world.profile
	var now: int = world.clock.game_seconds
	var r: Dictionary = report.duplicate()
	r["now"] = now
	var st: Dictionary = ContractRules.settle(world, c, r)
	var pay: int = int(st["payment"])
	if pay > 0:
		world.ledger.post(&"cash", &"freight_income", pay, c.id, now, &"FIN_MEMO_FREIGHT_PAYMENT", {"customer": c.customer(), "truck": c.truck})
	var region: StringName = ContractRoutes.region_of(c.dest_place)
	var hour: int = world.clock.hour_of_day()
	var lane: String = "%s|%s" % [c.origin_place, c.dest_place]
	var first: bool = not p.in_set("customers_served", String(c.customer()))
	var repeat: bool = p.recent_lanes.has(lane) and world.clock.day() - int(p.recent_lanes[lane]) <= int(cd().progression["xp"]["repeat_window_days"])
	var damage: float = float(st["damage"])
	var quality: float = clampf(1.15 - float(st["late"]) * 1.5 - damage * 3.0 + (0.25 if float(st["early"]) > 0.0 else 0.0), 0.5, 1.5)
	var xp: Dictionary = RpgRules.delivery_xp({"econ_km": c.econ_km, "difficulty": ContractRules.difficulty(c), "quality": quality,
		"first_customer": first, "night": hour >= 22 or hour < 6, "rain": bool(r.get("rain", false)), "ghat": c.ghat,
		"zero_damage": damage < 0.005, "early": float(st["early"]) > 0.0, "repeat": repeat})
	# Reputation.
	var d: Dictionary = cd().progression["reputation"]["deltas"]
	if bool(st["on_time"]):
		RpgRules.adjust_professional(p, float(d["on_time"]))
		RpgRules.adjust_customer(p, c.customer(), float(d["customer_success"]))
	else:
		RpgRules.adjust_professional(p, float(d["late"]))
		RpgRules.adjust_customer(p, c.customer(), float(d["customer_late"]))
	if damage >= float(cd().contracts["scoring"]["damage_threshold"]):
		RpgRules.adjust_professional(p, float(d["damaged"]))
	RpgRules.adjust_region(p, region, float(d["regional_success"]))
	# Stats and sets (achievements read these).
	p.add_stat("deliveries", 1.0)
	p.add_stat("econ_km", float(c.econ_km))
	p.add_stat("tonnes", float(c.weight_kg) / 1000.0)
	p.add_stat("income", float(pay))
	if bool(st["on_time"]):
		p.add_stat("on_time", 1.0)
	if damage < 0.005:
		p.add_stat("damage_free_streak", 1.0)
		p.max_stat("damage_free_streak_best", p.stat("damage_free_streak"))
	else:
		p.stats["damage_free_streak"] = 0
	if bool(r.get("rain", false)):
		p.add_stat("rain_deliveries", 1.0)
	if hour >= 22 or hour < 6:
		p.add_stat("night_deliveries", 1.0)
	if c.ghat and bool(r.get("ghat_clean", false)) and float(c.weight_kg) >= 0.9 * _payload(world, c):
		p.add_stat("ghat_full_clean", 1.0)
	p.max_stat("longest_delivery_km", float(c.econ_km))
	p.add_to_set("customers_served", String(c.customer()))
	p.add_to_set("regions_delivered", String(region))
	p.add_to_set("cargo_classes", String(c.cargo_class))
	p.recent_lanes[lane] = world.clock.day()
	world.economy.add_input(c.dest, c.cargo, float(c.weight_kg) / 1000.0)
	c.state = Contract.COMPLETED
	c.delivered_at = now
	st["xp"] = int(xp["xp"])
	st["xp_bonuses"] = xp["bonuses"]
	st["first_customer"] = first
	c.result = st
	world.contracts.archive(c)
	var events: Array[SimEvent] = [SimEvent.new(&"contract_completed", now, {"contract": String(c.id), "payment": pay,
		"xp": int(xp["xp"]), "on_time": bool(st["on_time"]), "damage": damage, "cargo": String(c.cargo),
		"origin": String(c.origin), "origin_tag": _origin_tag(c), "dest": String(c.dest), "econ_km": c.econ_km,
		"tags": StoryState.contract_payload(c)["tags"], "origin_place": String(c.origin_place), "dest_place": String(c.dest_place)})]
	events.append_array(RpgRules.add_xp(world, int(xp["xp"]), &"delivery"))
	return events


## Minutes at the shipper: gate queue plus loading (Project Cargo halves
## ODC loading).
static func loading_minutes(world: SimWorld, c: Contract) -> int:
	var load_h: float = ContractGenerator.loading_hours(c.cargo, c.cargo_class)
	if c.cargo_class == &"odc":
		load_h *= RpgRules.effect(world.profile, "odc_loading_mul")
	return int((load_h + c.wait_h) * 60.0)


## Drops go in route order unless Multi-Stop 2 (unlock_free_order).
static func drop_order_ok(p: RpgProfile, c: Contract, place: StringName) -> bool:
	return place == next_drop(c) or RpgRules.has_flag(p, "unlock_free_order")


static func _origin_tag(c: Contract) -> String:
	var tags: Array = cd().industry(c.origin).get("tags", [])
	return String(tags[0]) if not tags.is_empty() else ""


static func _payload(world: SimWorld, c: Contract) -> float:
	var t: FleetTruck = world.fleet.truck(c.truck)
	if t == null:
		return float(c.weight_kg)
	var s: TruckSpec = t.build_spec(TruckCatalog.shared())
	return s.max_payload_kg() if s != null else float(c.weight_kg)
