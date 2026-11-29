class_name RpgRules
extends RefCounted
## Pure RPG rules (rpg-progression): XP curve, levelling, skill-node
## states, aggregated skill effects, reputation, fatigue and achievements.
## Everything is data-driven from CareerData; every number is (cal).

## The stage whose systems are live. Skill nodes whose effect is consumed by a
## later stage ("stage": 5 in skills.json) are shown but cannot be learned yet,
## so no skill point is ever spent on a node without an observable effect.
const LIVE_STAGE: int = 4
## Effects of live (Stage 4) nodes that act on systems built in a later
## stage (fleet drivers, depots). Shown in tooltips as "from Stage N"; the
## node's other effects work now. Nodes whose stage > LIVE_STAGE are locked.
const LATER_STAGE_EFFECTS: Dictionary = {"fleet_empty_km_mul": 5, "depot_workshop_tier_add": 5}

enum NodeState { LOCKED, AVAILABLE, OWNED, MAXED }


static func cd() -> CareerData:
	return CareerData.shared()


# --- XP and levels -------------------------------------------------------------------

## XP needed to go from level L to L+1: 800 + 450 x (L-1)^1.5 (rpg §4). Past
## the soft cap the cost keeps growing 10 % per level.
static func xp_to_next(level: int) -> int:
	var c: Dictionary = cd().progression["xp"]["curve"]
	var base: float = float(c["base"]) + float(c["k"]) * pow(float(maxi(level - 1, 0)), float(c["exp"]))
	var cap: int = int(c["soft_cap"])
	if level >= cap:
		base *= 1.0 + 0.1 * float(level - cap + 1)
	return int(roundf(base))


## Total XP from level 1 to reach `level`.
static func xp_for_level(level: int) -> int:
	var s: int = 0
	for l: int in range(1, level):
		s += xp_to_next(l)
	return s


## Adds XP and processes level-ups (skill point every level, attribute point
## every second level). Returns xp_gained + level_up events.
static func add_xp(world: SimWorld, amount: int, source: StringName) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	if amount <= 0:
		return out
	var p: RpgProfile = world.profile
	var prog: Dictionary = cd().progression
	p.xp += amount
	p.xp_total += amount
	out.append(SimEvent.new(&"xp_gained", world.clock.game_seconds, {"amount": amount, "source": String(source), "total": p.xp_total}))
	while p.xp >= xp_to_next(p.level):
		p.xp -= xp_to_next(p.level)
		p.level += 1
		p.skill_points += int(prog["skill_points_per_level"])
		var attr_pt: bool = p.level % int(prog["attribute_point_every_levels"]) == 0
		if attr_pt:
			p.attr_points += 1
		out.append(SimEvent.new(&"level_up", world.clock.game_seconds,
			{"level": p.level, "skill_points": p.skill_points, "attribute_point": attr_pt}))
	return out


## Delivery XP (rpg §4.1): (20 + 1.2 x econ km) x difficulty x quality, plus
## the multiplicative condition bonuses and the flat first-customer bonus.
## `ctx` keys: econ_km, difficulty, quality, first_customer, night, rain, ghat,
## zero_damage, early, repeat.
static func delivery_xp(ctx: Dictionary) -> Dictionary:
	var x: Dictionary = cd().progression["xp"]
	var q: float = clampf(float(ctx.get("quality", 1.0)), float(x["quality_min"]), float(x["quality_max"]))
	var base: float = (float(x["delivery_base"]) + float(x["delivery_per_km"]) * float(ctx.get("econ_km", 0))) \
		* float(ctx.get("difficulty", 1.0)) * q
	var bonus: float = 1.0
	var parts: Array[String] = []
	for b: String in ["night", "rain", "ghat", "zero_damage", "early"]:
		if bool(ctx.get(b, false)):
			bonus += float(x["bonus_" + b])
			parts.append(b)
	var total: float = base * bonus
	if bool(ctx.get("repeat", false)):
		total *= float(x["repeat_factor"])
		parts.append("repeat")
	var flat: int = 0
	if bool(ctx.get("first_customer", false)):
		flat = int(x["bonus_first_customer"])
		parts.append("first_customer")
	return {"xp": int(roundf(total)) + flat, "base": int(roundf(base)), "bonuses": parts}


# --- skills ----------------------------------------------------------------------------

static func tree_points(p: RpgProfile, tree: StringName) -> int:
	var s: int = 0
	for id: StringName in cd().tree_nodes(tree):
		s += p.rank(id)
	return s


## State of one node plus why it is locked: {state, reason_key, args}.
static func node_status(p: RpgProfile, id: StringName) -> Dictionary:
	var n: Dictionary = cd().node(id)
	if n.is_empty():
		return {"state": NodeState.LOCKED, "reason_key": &"ERR_RPG_UNKNOWN_SKILL", "args": {}}
	var r: int = p.rank(id)
	if r >= int(n["ranks"]):
		return {"state": NodeState.MAXED, "reason_key": &"", "args": {}}
	var reason: Dictionary = _lock_reason(p, n)
	if not reason.is_empty():
		return {"state": NodeState.OWNED if r > 0 else NodeState.LOCKED, "reason_key": reason["key"], "args": reason["args"]}
	return {"state": NodeState.OWNED if r > 0 else NodeState.AVAILABLE, "reason_key": &"", "args": {}}


static func _lock_reason(p: RpgProfile, n: Dictionary) -> Dictionary:
	if int(n.get("stage", LIVE_STAGE)) > LIVE_STAGE:
		return {"key": &"RPG_SKILL_LOCK_LATER_STAGE", "args": {}}
	var gate: Dictionary = cd().skills["tier_gates"][str(int(n["tier"]))]
	if p.level < int(gate["level"]):
		return {"key": &"RPG_SKILL_LOCK_LEVEL", "args": {"level": int(gate["level"])}}
	var tp: int = tree_points(p, StringName(n["tree"]))
	if tp < int(gate["tree_points"]):
		return {"key": &"RPG_SKILL_LOCK_TREE_POINTS", "args": {"points": int(gate["tree_points"]), "have": tp}}
	var amin: Dictionary = n.get("attr_min", {})
	for a: String in amin:
		if p.attr(StringName(a)) < int(amin[a]):
			return {"key": &"RPG_SKILL_LOCK_ATTRIBUTE", "args": {"attribute": {"key": "RPG_ATTR_" + a.to_upper()}, "value": int(amin[a])}}
	return {}


## Why a skill point cannot go into `id` now (&"" = it can).
static func allocate_problem(p: RpgProfile, id: StringName) -> Dictionary:
	var n: Dictionary = cd().node(id)
	if n.is_empty():
		return {"key": &"ERR_RPG_UNKNOWN_SKILL", "args": {"skill": String(id)}}
	if p.rank(id) >= int(n["ranks"]):
		return {"key": &"ERR_RPG_SKILL_MAXED", "args": {}}
	var reason: Dictionary = _lock_reason(p, n)
	if not reason.is_empty():
		return {"key": &"ERR_RPG_SKILL_LOCKED", "args": {"reason": {"key": String(reason["key"]), "args": reason["args"]}}}
	if p.skill_points <= 0:
		return {"key": &"ERR_RPG_NO_SKILL_POINTS", "args": {}}
	return {}


## Aggregated value of one effect id over owned skill ranks, chosen
## specialisations and the background perk. *_mul multiply (default 1),
## ids containing "_add" sum (default 0), anything else is a flag (max).
static func effect(p: RpgProfile, eid: String) -> float:
	var is_mul: bool = eid.ends_with("_mul")
	var is_add: bool = eid.contains("_add")
	var v: float = 1.0 if is_mul else 0.0
	var c: CareerData = cd()
	for id: StringName in p.skills:
		var r: int = p.rank(id)
		if r <= 0:
			continue
		var e: Dictionary = c.node(id).get("effects", {})
		if e.has(eid):
			v = _combine(v, float((e[eid] as Array)[mini(r, (e[eid] as Array).size()) - 1]), is_mul, is_add)
	for s: StringName in p.specialisations:
		var se: Dictionary = c.specialisation(s).get("effects", {})
		if se.has(eid):
			v = _combine(v, float(se[eid]), is_mul, is_add)
	var perk: Dictionary = c.background(p.background).get("perk", {})
	if perk.has(eid):
		v = _combine(v, float(perk[eid]), is_mul, is_add)
	return v


static func _combine(v: float, x: float, is_mul: bool, is_add: bool) -> float:
	if is_mul:
		return v * x
	if is_add:
		return v + x
	return maxf(v, x)


static func has_flag(p: RpgProfile, eid: String) -> bool:
	return effect(p, eid) > 0.0


## Every effect id in the data, with its current value (profile screen,
## tooltips and the effect-coverage test).
static func all_effect_ids() -> Array[String]:
	var out: Array[String] = []
	for id: StringName in cd().node_ids():
		for e: String in cd().node(id).get("effects", {}):
			if not out.has(e):
				out.append(e)
	for s: StringName in cd().specialisation_ids():
		for e: String in cd().specialisation(s).get("effects", {}):
			if not out.has(e):
				out.append(e)
	out.sort()
	return out


## DIY repair level: Mechanical attribute + Repair Proficiency ranks.
static func diy_level(p: RpgProfile) -> int:
	return p.attr(&"mechanical") + int(effect(p, "diy_level_add"))


## Repair quality cap for DIY work (maintenance.json diy_quality_per_skill):
## 0.5 + 0.07 x DIY level (+ Master Mechanic), at most 1.
static func diy_quality(p: RpgProfile) -> float:
	var per: float = float(TruckCatalog.shared().maintenance().get("diy_quality_per_skill", 0.07))
	return clampf(0.5 + per * float(diy_level(p)) + effect(p, "diy_quality_add"), 0.0, 1.0)


# --- specialisations ---------------------------------------------------------------------

static func specialisation_problem(p: RpgProfile, id: StringName) -> Dictionary:
	var s: Dictionary = cd().specialisation(id)
	if s.is_empty():
		return {"key": &"ERR_RPG_UNKNOWN_SPEC", "args": {}}
	if p.specialisations.has(id):
		return {"key": &"ERR_RPG_SPEC_ALREADY", "args": {}}
	if int(s.get("stage", LIVE_STAGE)) > LIVE_STAGE:
		return {"key": &"ERR_RPG_SPEC_LOCKED", "args": {"reason": {"key": &"RPG_SKILL_LOCK_LATER_STAGE", "args": {}}}}
	var levels: Array = cd().progression["specialisation_levels"]
	var allowed: int = 0
	for l: Variant in levels:
		if p.level >= int(l):
			allowed += 1
	if p.specialisations.size() >= allowed:
		var next: int = int(levels[mini(p.specialisations.size(), levels.size() - 1)])
		return {"key": &"ERR_RPG_SPEC_LOCKED", "args": {"reason": {"key": &"RPG_SKILL_LOCK_LEVEL", "args": {"level": next}}}}
	var tp: int = tree_points(p, StringName(s["tree"]))
	if tp < int(s["tree_points"]):
		return {"key": &"ERR_RPG_SPEC_LOCKED", "args": {"reason": {"key": &"RPG_SKILL_LOCK_TREE_POINTS", "args": {"points": int(s["tree_points"]), "have": tp}}}}
	return {}


# --- reputation ----------------------------------------------------------------------------

static func professional_tier_key(v: float) -> StringName:
	var key: StringName = &""
	for t: Variant in cd().progression["reputation"]["tiers"]:
		if v >= float((t as Dictionary)["min"]):
			key = StringName((t as Dictionary)["key"])
	return key


## Highest contract tier (1..5) open at this level and reputation.
static func contract_tier(p: RpgProfile) -> int:
	var lv: Array = cd().progression["contract_tier_levels"]
	var rp: Array = cd().progression["contract_tier_reputation"]
	var t: int = 1
	for i: int in lv.size():
		if p.level >= int(lv[i]) and p.professional >= float(rp[i]):
			t = i + 1
	return t


static func adjust_professional(p: RpgProfile, delta: float) -> void:
	p.professional = clampf(p.professional + delta, 0.0, 100.0)


static func adjust_customer(p: RpgProfile, id: StringName, delta: float) -> void:
	p.customers[id] = clampf(p.customer_rel(id) + delta, -100.0, 100.0)


static func adjust_region(p: RpgProfile, id: StringName, delta: float) -> void:
	p.regions[id] = clampf(p.region_rel(id) + delta, -100.0, 100.0)


## Daily decay towards the baseline (professional) or zero (customer,
## regional; Customer Management halves the customer decay). No events.
static func daily(world: SimWorld) -> void:
	var p: RpgProfile = world.profile
	var rep: Dictionary = cd().progression["reputation"]
	var base: float = float(rep["baseline_professional"])
	p.professional = move_toward(p.professional, base, absf(p.professional - base) * float(rep["decay_per_day"]))
	var cdecay: float = float(rep["customer_decay_per_day"]) * effect(p, "rel_decay_mul")
	var keys: Array = p.customers.keys()
	SimSort.by_text(keys)
	for k: StringName in keys:
		var v: float = float(p.customers[k])
		p.customers[k] = snappedf(v - v * cdecay, 0.0001)
	var rkeys: Array = p.regions.keys()
	SimSort.by_text(rkeys)
	for k: StringName in rkeys:
		var v: float = float(p.regions[k])
		p.regions[k] = snappedf(v - v * float(rep["regional_decay_per_day"]), 0.0001)
	p.professional = snappedf(p.professional, 0.0001)


# --- fatigue (rpg §9) --------------------------------------------------------------------------

## Accumulates fatigue for `seconds` of driving that ended at the current
## clock time. Night (22-06) and deep night (02-05) multiply the gain,
## Endurance divides it, Long Haul reduces night fatigue. Returns events only
## when a warning threshold is crossed (command-driven, not a routine tick).
static func drive(world: SimWorld, seconds: int) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	if seconds <= 0:
		return out
	var p: RpgProfile = world.profile
	var f: Dictionary = cd().progression["fatigue"]
	if p.drive_day != world.clock.day():
		p.drive_day = world.clock.day()
		p.drive_today_s = 0
	var before: float = p.fatigue
	var end: int = world.clock.game_seconds
	var t: int = maxi(end - seconds, 0)
	var gain: float = 0.0
	while t < end:
		var step: int = mini(SimClock.SECONDS_PER_HOUR - t % SimClock.SECONDS_PER_HOUR, end - t)
		gain += float(step) / 3600.0 * float(f["gain_per_hour"]) * fatigue_multiplier(p, (t % SimClock.SECONDS_PER_DAY) / 3600, world.clock.season())
		t += step
	p.fatigue = clampf(snappedf(p.fatigue + gain, 0.0001), 0.0, 100.0)
	p.drive_cont_s += seconds
	p.drive_today_s += seconds
	for th: String in ["warn", "severe", "microsleep"]:
		if before < float(f[th]) and p.fatigue >= float(f[th]):
			out.append(SimEvent.new(&"fatigue_warning", world.clock.game_seconds, {"level": th, "fatigue": p.fatigue}))
	if p.drive_cont_s >= continuous_limit_s(p) and p.drive_cont_s - seconds < continuous_limit_s(p):
		out.append(SimEvent.new(&"rest_advised", world.clock.game_seconds, {"hours": float(p.drive_cont_s) / 3600.0}))
	return out


static func fatigue_multiplier(p: RpgProfile, hour: int, season: StringName) -> float:
	var f: Dictionary = cd().progression["fatigue"]
	var m: float = 1.0
	if hour >= 2 and hour < 5:
		m *= float(f["deep_night_mul"]) * effect(p, "night_fatigue_mul")
	elif hour >= 22 or hour < 6:
		m *= float(f["night_mul"]) * effect(p, "night_fatigue_mul")
	if season == &"summer" and hour >= 11 and hour < 17:
		m *= float(f["heat_mul"]) * (1.0 - float(f["heat_endurance_per_point"]) * float(p.attr(&"endurance")) * 0.5)
	m *= 1.0 - float(f["endurance_per_point"]) * float(p.attr(&"endurance"))
	return maxf(m, 0.3)


## Advised continuous driving before a break (5 h + Long Haul's 45 min).
static func continuous_limit_s(p: RpgProfile) -> int:
	var f: Dictionary = cd().progression["fatigue"]
	return int(float(f["advise_continuous_h"]) * 3600.0 + effect(p, "safe_drive_add_min") * 60.0)


static func fatigue_level(p: RpgProfile) -> StringName:
	var f: Dictionary = cd().progression["fatigue"]
	if p.fatigue >= float(f["microsleep"]):
		return &"microsleep"
	if p.fatigue >= float(f["severe"]):
		return &"severe"
	if p.fatigue >= float(f["warn"]):
		return &"warn"
	return &"ok"


## Fatigue recovered by a rest option (Endurance improves rest quality).
static func rest_recovery(p: RpgProfile, kind: StringName) -> float:
	var f: Dictionary = cd().progression["fatigue"]
	var r: Dictionary = (f["rests"] as Dictionary).get(String(kind), {})
	return float(r.get("recover", 0.0)) * (1.0 + float(f["rest_endurance_per_point"]) * float(p.attr(&"endurance")))


# --- achievements ----------------------------------------------------------------------------

## Progress value of an achievement stat.
static func stat_value(p: RpgProfile, stat: String) -> float:
	match stat:
		"level":
			return float(p.level)
		"regions_delivered", "cargo_classes", "meal_regions":
			return float(p.set_size(stat))
		"trusted_customers":
			var n: int = 0
			var trusted: float = float(cd().progression["reputation"]["trusted_min"])
			for k: StringName in p.customers:
				if float(p.customers[k]) >= trusted:
					n += 1
			return float(n)
	return p.stat(stat)


## Unlocks every achievement whose target is now met.
static func check_achievements(world: SimWorld) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var p: RpgProfile = world.profile
	for a: Variant in cd().progression["achievements"]:
		var ad: Dictionary = a
		var id: StringName = StringName(ad["id"])
		if p.achievements.has(id):
			continue
		if stat_value(p, String(ad["stat"])) >= float(ad["target"]):
			p.achievements[id] = world.clock.day()
			out.append(SimEvent.new(&"achievement_unlocked", world.clock.game_seconds, {"id": String(id), "title_key": String(ad["title_key"]),
				"xp": int(ad.get("xp", 0))}))
			if int(ad.get("xp", 0)) > 0:
				out.append_array(add_xp(world, int(ad["xp"]), &"challenge"))
	return out


# --- exploration -----------------------------------------------------------------------------

## First visit to a town (+explore_new_town), a region (+explore_region_first)
## and an industry (+explore_new_business, at pickup / delivery). The home
## town and region count as visited from the start (see seed_home).
static func visit(world: SimWorld, place: StringName, industry: StringName = &"") -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	if place == &"":
		return out
	var p: RpgProfile = world.profile
	var x: Dictionary = cd().progression["xp"]
	if p.add_to_set("towns_visited", String(place)):
		out.append_array(add_xp(world, int(x["explore_new_town"]), &"explore_town"))
		out.append(SimEvent.new(&"place_discovered", world.clock.game_seconds, {"place": String(place)}))
	var region: StringName = ContractRoutes.region_of(place)
	if region != &"" and p.add_to_set("regions_visited", String(region)):
		out.append_array(add_xp(world, int(x["explore_region_first"]), &"explore_region"))
		out.append(SimEvent.new(&"region_discovered", world.clock.game_seconds, {"region": String(region)}))
	if industry != &"" and p.add_to_set("businesses_found", String(industry)):
		out.append_array(add_xp(world, int(x["explore_new_business"]), &"explore_business"))
	return out


## The career's home town and region are known from the start (no XP).
static func seed_home(p: RpgProfile, place: StringName) -> void:
	p.add_to_set("towns_visited", String(place))
	var region: StringName = ContractRoutes.region_of(place)
	if region != &"":
		p.add_to_set("regions_visited", String(region))
