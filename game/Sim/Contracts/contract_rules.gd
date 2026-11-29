class_name ContractRules
extends RefCounted
## Eligibility, capacity and settlement rules for contracts (contracts-cargo
## sections 2, 3 and 7). Pure functions of world state.


static func cd() -> CareerData:
	return CareerData.shared()


static func max_active(p: RpgProfile) -> int:
	return int(cd().contracts["max_active_base"]) + int(RpgRules.effect(p, "max_active_add"))


static func max_drops(p: RpgProfile) -> int:
	return int(cd().contracts["max_drops_base"]) + int(RpgRules.effect(p, "max_drops_add"))


static func max_extensions(p: RpgProfile) -> int:
	return int(cd().contracts["extensions_base"]) + int(RpgRules.effect(p, "extensions_add"))


## Can `truck` physically carry this cargo? {} if yes, else {key, args}.
static func truck_problem(c: Contract, t: FleetTruck) -> Dictionary:
	if t == null:
		return {"key": &"CON_REASON_NO_TRUCK", "args": {}}
	var cat: TruckCatalog = TruckCatalog.shared()
	var d: Dictionary = cat.truck_data(t.model)
	var is_tractor: bool = (d.get("bodies", []) as Array).is_empty()
	if c.vclass == &"tractor" or c.cargo_class == &"odc":
		if not is_tractor:
			return {"key": &"CON_REASON_NEEDS_TRACTOR", "args": {}}
		if trailer_for(c).is_empty():
			return {"key": &"CON_REASON_TOO_HEAVY", "args": {}}
		return {}
	if is_tractor:
		# A shipper-provided trailer that suits the cargo class and weight.
		return {} if not trailer_for(c).is_empty() else {"key": &"CON_REASON_BODY", "args": {"cargo": {"key": "CARGO_" + String(c.cargo).to_upper()}}}
	var body: Dictionary = cat.body(t.body_id)
	if not (body.get("classes", []) as Array).has(String(c.cargo_class)):
		return {"key": &"CON_REASON_BODY", "args": {"cargo": {"key": "CARGO_" + String(c.cargo).to_upper()}}}
	var s: TruckSpec = t.build_spec(cat)
	var legal: float = s.max_payload_kg() if s != null else 0.0
	var limit: float = legal * (float(cd().tag(&"overload")["weight"][1]) + 0.01) if c.has_tag(&"overload") else legal
	if float(c.weight_kg) > limit + 0.5:
		return {"key": &"CON_REASON_TOO_HEAVY", "args": {"weight": {"mass_kg": c.weight_kg}}}
	return {}


## Trailer id a tractor would use for this contract ("" if none fits).
static func trailer_for(c: Contract) -> StringName:
	var cat: TruckCatalog = TruckCatalog.shared()
	var best: StringName = &""
	var best_cap: float = INF
	for id: StringName in cat.trailer_ids():
		var td: Dictionary = cat.trailer(id)
		var cap: float = float(td.get("max_payload_kg", 0))
		if (td.get("classes", []) as Array).has(String(c.cargo_class)) and cap >= float(c.weight_kg) and cap < best_cap:
			best = id
			best_cap = cap
	return best


## Why the player cannot accept `c` with `t` ({} = eligible). Order: tier,
## skill / certification gates, multi-stop capacity, truck fit.
static func eligibility(world: SimWorld, c: Contract, t: FleetTruck) -> Dictionary:
	var p: RpgProfile = world.profile
	var tier: int = RpgRules.contract_tier(p)
	if c.tier > tier:
		var lv: Array = cd().progression["contract_tier_levels"]
		return {"key": &"CON_REASON_TIER", "args": {"level": int(lv[c.tier - 1])}}
	for id: StringName in c.tags:
		var gate: String = String(cd().tag(id).get("gate", ""))
		if gate != "" and not RpgRules.has_flag(p, gate):
			return {"key": &"CON_REASON_SKILL", "args": {"skill": {"key": "CON_TAG_" + String(id).to_upper()}}}
		var lvl: int = int(cd().tag(id).get("level", 0))
		if lvl > p.level:
			return {"key": &"CON_REASON_TIER", "args": {"level": lvl}}
	if c.drops.size() > max_drops(p):
		return {"key": &"CON_REASON_DROPS", "args": {"count": c.drops.size()}}
	return truck_problem(c, t)


## Settlement of a delivery (pure; DeliverContract applies it). `report`:
## damage 0..1, tolls_paid (paise), docked (bool), now (game seconds).
static func settle(world: SimWorld, c: Contract, report: Dictionary) -> Dictionary:
	var s: Dictionary = cd().contracts["scoring"]
	var p: RpgProfile = world.profile
	var now: int = int(report.get("now", world.clock.game_seconds))
	var late_h: float = maxf(float(now - c.deadline_at) / 3600.0, 0.0)
	var left_h: float = maxf(float(c.deadline_at - now) / 3600.0, 0.0)
	var early: float = 0.0
	if late_h <= 0.0 and c.deadline_h > 0.0:
		early = float(s["early_bonus_max"]) * clampf(left_h / (c.deadline_h * 0.25), 0.0, 1.0)
	var late: float = minf(late_h * float(s["late_penalty_per_h"]), float(s["late_penalty_cap"]))
	var damage: float = clampf(float(report.get("damage", 0.0)) * RpgRules.effect(p, "cargo_damage_mul"), 0.0, 1.0)
	# Cold Chain: reefer loads tolerate temperature excursions better.
	if c.cargo_class == &"reefer":
		damage /= 1.0 + float(s["reefer_tolerance_per_point"]) * RpgRules.effect(p, "reefer_tolerance_add")
	# Insurance pays back most of the damage deduction.
	var damage_cut: float = damage * (1.0 - float(s["insurance_cover"])) if c.insured else damage
	var dock: float = 0.0
	if bool(report.get("docked", false)):
		dock = RpgRules.effect(p, "dock_bonus_add")
	var base: float = float(c.reward) * (1.0 + early - late + dock) * (1.0 - damage_cut)
	var tolls: int = int(report.get("tolls_paid", 0)) if c.toll_reimbursed else 0
	var pay: int = int(roundf(base / 100.0)) * 100 + tolls
	return {"payment": maxi(pay, 0), "early": snappedf(early, 0.0001), "late": snappedf(late, 0.0001),
		"late_h": snappedf(late_h, 0.01), "damage": snappedf(damage, 0.0001), "dock": dock, "tolls": tolls,
		"on_time": late_h <= 0.0}


## Cargo insurance premium (paise): value x rate x insurance_mul.
static func insurance_premium(world: SimWorld, c: Contract) -> int:
	var value_inr: float = float(TruckCatalog.shared().cargo(c.cargo).get("value_inr_per_t", 0)) * float(c.weight_kg) / 1000.0
	return int(roundf(value_inr * 100.0 * float(cd().contracts["scoring"]["insurance_premium"]) * RpgRules.effect(world.profile, "insurance_mul")))


## The physical load for a contract (open world): cargo data, the agreed
## mass and the deck of the truck's body or trailer; Heavy Loads raises the
## securing rating.
static func cargo_load(world: SimWorld, c: Contract, deck_length_m: float, deck_width_m: float, body: Dictionary = {}) -> CargoLoad:
	var cat: TruckCatalog = TruckCatalog.shared()
	var l: CargoLoad = CargoLoad.from_data(cat.cargo(c.cargo), float(c.loaded_kg if c.loaded_kg > 0 else c.weight_kg), deck_length_m, deck_width_m, body)
	l.securing_g *= RpgRules.effect(world.profile, "securing_mul")
	return l


## XP difficulty: product of tag difficulties, capped at 3.
static func difficulty(c: Contract) -> float:
	var d: float = 1.0
	for id: StringName in c.tags:
		d *= float(cd().tag(id).get("difficulty", 1.0))
	return minf(d, 3.0)
