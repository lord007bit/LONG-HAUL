class_name ContractViews
extends RefCounted
## View-models for the job board, contract details / compare, active job
## tracker and delivery result screens. Numbers and String IDs only.


static func cd() -> CareerData:
	return CareerData.shared()


## Place and cargo names are looked up for every row of the 500-truck
## business tables; both are static data, so the answers are memoised per
## data instance (main thread only: the fleet step's workers never write).
static var _place_keys: Dictionary = {}
static var _place_src: Object = null
static var _cargo_keys: Dictionary = {}
static var _cargo_src: Object = null


static func place_key(place: StringName) -> StringName:
	var src: Object = WorldData.shared()
	if src != _place_src:
		_place_keys.clear()
		_place_src = src
	var k: Variant = _place_keys.get(place)
	if k != null:
		return k
	var key: StringName = StringName(ContractCommands.place_key(place))
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		_place_keys[place] = key
	return key


static func cargo_key(cargo: StringName) -> StringName:
	var cat: TruckCatalog = TruckCatalog.shared()
	if cat != _cargo_src:
		_cargo_keys.clear()
		_cargo_src = cat
	var k: Variant = _cargo_keys.get(cargo)
	if k != null:
		return k
	var key: StringName = StringName(cat.cargo(cargo).get("name_key", "CARGO_" + String(cargo).to_upper()))
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		_cargo_keys[cargo] = key
	return key


## ContractCard view-model.
static func card(world: SimWorld, c: Contract) -> Dictionary:
	var why: Dictionary = ContractRules.eligibility(world, c, world.fleet.active())
	return {"id": c.id, "cargo_key": cargo_key(c.cargo), "from_key": place_key(c.origin_place), "to_key": place_key(c.dest_place),
		"weight_kg": c.weight_kg, "distance_km": c.econ_km, "deadline_hours": roundi(c.deadline_h), "reward": c.reward,
		"eligible": why.is_empty(), "reason_key": StringName(why.get("key", "")), "reason_args": why.get("args", {}),
		"tags": tag_keys(c), "tier": c.tier, "quest": world.story.advances_quest(c)}


static func tag_keys(c: Contract) -> Array[StringName]:
	var out: Array[StringName] = []
	for t: StringName in c.tags:
		var k: String = String(cd().tag(t).get("name_key", ""))
		if k != "":
			out.append(StringName(k))
	return out


## Board cards in offer order, with the filter ids the board UI uses.
static func board(world: SimWorld, place: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Contract in world.contracts.offers(place):
		if c.expires_at > world.clock.game_seconds:
			out.append(card(world, c))
	return out


## Trip cost estimate for `truck` (fuel by class and load + FASTag tolls).
## Without Route Planning 2 (or the Commerce background) the estimate is
## shown as a +/-15 % range, as the dashboard aid is not yet learned.
static func estimate(world: SimWorld, c: Contract, t: FleetTruck) -> Dictionary:
	var cat: TruckCatalog = TruckCatalog.shared()
	var vclass: StringName = c.vclass
	var axles: int = 2
	var load_frac: float = 0.8
	if t != null:
		var s: TruckSpec = t.build_spec(cat)
		if s != null:
			vclass = ContractPricing.class_of_spec(s, s.is_tractor())
			axles = s.axles.size()
			load_frac = float(c.weight_kg) / maxf(s.max_payload_kg(), 1.0)
	var empty_km: int = 0
	var r: RoadRoute = ContractRoutes.route(c.origin_place, c.dest_place)
	var region: StringName = ContractRoutes.region_of(c.origin_place)
	var litres: float = float(c.econ_km) / ContractPricing.kmpl(vclass, load_frac) * RpgRules.effect(world.profile, "fuel_mul")
	var fuel: int = int(roundf(litres * float(world.economy.diesel_paise(region))))
	var toll: int = ContractRoutes.toll_paise(r, axles) if r.found else 0
	if c.toll_reimbursed:
		toll = 0
	var cost: int = fuel + toll
	var exact: bool = RpgRules.has_flag(world.profile, "aid_exact_estimates")
	var xp: Dictionary = RpgRules.delivery_xp({"econ_km": c.econ_km, "difficulty": ContractRules.difficulty(c), "quality": 1.0,
		"first_customer": not world.profile.in_set("customers_served", String(c.customer())), "ghat": c.ghat})
	return {"fuel_l": roundi(litres), "fuel": fuel, "toll": toll, "cost": cost, "profit": c.reward - cost,
		"cost_lo": cost if exact else int(float(cost) * 0.85), "cost_hi": cost if exact else int(float(cost) * 1.15),
		"exact": exact, "empty_km": empty_km, "xp": int(xp["xp"]), "per_km": c.reward / maxi(c.econ_km, 1)}


## Detail rows for one offer or active contract.
static func detail(world: SimWorld, c: Contract) -> Dictionary:
	var e: Dictionary = estimate(world, c, world.fleet.truck(c.truck) if c.truck != &"" else world.fleet.active())
	var rows: Array[Dictionary] = [
		{"label_key": &"CON_DETAIL_CARGO", "value_key": cargo_key(c.cargo), "args": {}},
		{"label_key": &"CON_DETAIL_CUSTOMER", "value_key": StringName(cd().industry(c.origin).get("name_key", "")), "args": {}},
		{"label_key": &"CON_DETAIL_CONSIGNEE", "value_key": StringName(cd().industry(c.dest).get("name_key", "")), "args": {}},
		{"label_key": &"CON_WEIGHT", "value_key": &"GAR_VALUE_KG", "args": {"value": c.weight_kg}},
		{"label_key": &"CON_DISTANCE", "value_key": &"GAR_VALUE_KM", "args": {"value": c.econ_km}},
		{"label_key": &"CON_DEADLINE", "value_key": &"CON_VALUE_HOURS", "args": {"value": roundi(c.deadline_h)}},
		{"label_key": &"CON_DETAIL_VCLASS", "value_key": StringName("CON_VCLASS_" + String(c.vclass).to_upper()), "args": {}},
		{"label_key": &"CON_DETAIL_REWARD", "money": c.reward},
		{"label_key": &"CON_DETAIL_PER_KM", "money": int(e["per_km"])},
		{"label_key": &"CON_DETAIL_FUEL", "money": int(e["fuel"])},
		{"label_key": &"CON_DETAIL_TOLLS", "value_key": &"CON_VALUE_TOLL_REIMBURSED", "args": {}} if c.toll_reimbursed
			else {"label_key": &"CON_DETAIL_TOLLS", "money": int(e["toll"])},
		{"label_key": &"CON_DETAIL_PROFIT", "money": int(e["profit"])} if bool(e["exact"])
			else {"label_key": &"CON_DETAIL_PROFIT", "value_key": &"CON_VALUE_MONEY_RANGE",
				"args": {"lo": {"money": c.reward - int(e["cost_hi"])}, "hi": {"money": c.reward - int(e["cost_lo"])}}},
		{"label_key": &"CON_DETAIL_XP", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": int(e["xp"])}},
		{"label_key": &"CON_DETAIL_RELATIONSHIP", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": roundi(world.profile.customer_rel(c.customer()))}},
	]
	var modes: Array[StringName] = DriveAids.planner_modes(world.profile)
	if modes.size() > 1:
		for m: StringName in modes:
			var r: RoadRoute = ContractRoutes.route(c.origin_place, c.dest_place, m)
			if r != null and r.found:
				rows.append({"label_key": StringName("CON_ROUTE_" + String(m).to_upper()), "value_key": &"CON_VALUE_ROUTE",
					"args": {"km": roundi(r.real_km), "hours": "%.1f" % r.hours}})
	var stops: Array[StringName] = []
	for d: StringName in c.drops:
		stops.append(place_key(d))
	var why: Dictionary = ContractRules.eligibility(world, c, world.fleet.active())
	return {"card": card(world, c), "rows": rows, "estimate": e, "stops": stops, "ghat": c.ghat,
		"can_negotiate": ContractCommands.negotiation_window(world.profile) > 0.0 and not c.negotiated and c.state == Contract.OFFERED,
		"negotiation_window_bp": roundi(ContractCommands.negotiation_window(world.profile) * 10000.0),
		"eligible": why.is_empty(), "reason": why}


## Side-by-side comparison of offers (2-3 ids): one column per contract.
static func compare(world: SimWorld, ids: Array[StringName]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: StringName in ids:
		var c: Contract = world.contracts.find_offer(id)
		if c == null:
			continue
		var e: Dictionary = estimate(world, c, world.fleet.active())
		out.append({"id": id, "cargo_key": cargo_key(c.cargo), "to_key": place_key(c.dest_place), "reward": c.reward,
			"km": c.econ_km, "per_km": int(e["per_km"]), "profit": int(e["profit"]), "deadline_h": roundi(c.deadline_h),
			"xp": int(e["xp"]), "tier": c.tier, "eligible": ContractRules.eligibility(world, c, world.fleet.active()).is_empty()})
	return out


## What the player must do next for an active contract.
static func next_step(c: Contract) -> Dictionary:
	if c.state == Contract.ACCEPTED:
		return {"kind": &"pickup", "place": c.origin_place, "key": &"CON_STEP_PICKUP", "args": {"place": place_key(c.origin_place)}}
	var d: StringName = ContractCommands.next_drop(c)
	if d != &"":
		return {"kind": &"drop", "place": d, "key": &"CON_STEP_DROP", "args": {"place": place_key(d)}}
	return {"kind": &"deliver", "place": c.dest_place, "key": &"CON_STEP_DELIVER", "args": {"place": place_key(c.dest_place)}}


static func active(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Contract in world.contracts.active_list():
		var left_h: float = float(c.deadline_at - world.clock.game_seconds) / 3600.0
		var step: Dictionary = next_step(c)
		out.append({"id": c.id, "card": card(world, c), "state": c.state, "step_key": step["key"], "step_args": step["args"],
			"step_place": step["place"], "step_kind": step["kind"], "hours_left": snappedf(left_h, 0.1), "late": left_h < 0.0,
			"can_cancel": c.state == Contract.ACCEPTED, "can_extend": c.extensions < ContractRules.max_extensions(world.profile)})
	return out


## Delivery-result rows for a settled contract.
static func result(c: Contract) -> Dictionary:
	var r: Dictionary = c.result
	var rows: Array[Dictionary] = [{"label_key": &"RES_BASE", "money": c.reward}]
	if float(r.get("early", 0.0)) > 0.0:
		rows.append({"label_key": &"RES_EARLY", "value_key": &"RPG_FMT_PERCENT", "args": {"value": "+" + str(roundi(float(r["early"]) * 100.0))}})
	if float(r.get("late", 0.0)) > 0.0:
		rows.append({"label_key": &"RES_LATE", "value_key": &"RPG_FMT_PERCENT", "args": {"value": "-" + str(roundi(float(r["late"]) * 100.0))}})
	if float(r.get("damage", 0.0)) > 0.0:
		rows.append({"label_key": &"RES_DAMAGE", "value_key": &"RPG_FMT_PERCENT", "args": {"value": "-" + str(roundi(float(r["damage"]) * 100.0))}})
	if float(r.get("dock", 0.0)) > 0.0:
		rows.append({"label_key": &"RES_DOCK", "value_key": &"RPG_FMT_PERCENT", "args": {"value": "+" + str(roundi(float(r["dock"]) * 100.0))}})
	if int(r.get("tolls", 0)) > 0:
		rows.append({"label_key": &"RES_TOLLS", "money": int(r["tolls"])})
	rows.append({"label_key": &"RES_PAYMENT", "money": int(r.get("payment", 0))})
	rows.append({"label_key": &"RES_XP", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": int(r.get("xp", 0))}})
	var bonus: Array[StringName] = []
	for b: Variant in r.get("xp_bonuses", []):
		bonus.append(StringName("RES_BONUS_" + String(b).to_upper()))
	return {"id": c.id, "state": c.state, "cargo_key": cargo_key(c.cargo), "from_key": place_key(c.origin_place),
		"to_key": place_key(c.dest_place), "on_time": bool(r.get("on_time", false)), "payment": int(r.get("payment", 0)),
		"xp": int(r.get("xp", 0)), "rows": rows, "bonus_keys": bonus}


## Offers at the destination of `c` heading back (Cargo Scheduling 2).
static func return_loads(world: SimWorld, c: Contract) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not RpgRules.has_flag(world.profile, "aid_return_loads"):
		return out
	var home: StringName = ContractRoutes.region_of(c.origin_place)
	for o: Contract in world.contracts.offers(c.dest_place):
		if ContractRoutes.region_of(o.dest_place) == home:
			out.append(card(world, o))
	return out
