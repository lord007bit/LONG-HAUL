class_name RpgViews
extends RefCounted
## View-models for the profile and skill-tree screens: numbers and String IDs
## only (architecture §6.2 rule 4). Skill effect values are passed as signed
## numbers inside a nested format key so translators control the % sign.


static func cd() -> CareerData:
	return CareerData.shared()


## XpBar view-model.
static func xp_vm(p: RpgProfile) -> Dictionary:
	return {"level": p.level, "xp": p.xp, "xp_to_next": RpgRules.xp_to_next(p.level)}


static func profile_vm(world: SimWorld) -> Dictionary:
	var p: RpgProfile = world.profile
	var bg: Dictionary = cd().background(p.background)
	var attrs: Array[Dictionary] = []
	for a: Variant in cd().progression["attributes"]:
		var ad: Dictionary = a
		attrs.append({"id": StringName(ad["id"]), "name_key": StringName(ad["name_key"]), "desc_key": StringName(ad["desc_key"]),
			"value": p.attr(StringName(ad["id"])), "max": int(cd().progression["attribute_max"])})
	var specs: Array[StringName] = []
	for s: StringName in p.specialisations:
		specs.append(StringName(cd().specialisation(s)["name_key"]))
	return {"xp": xp_vm(p), "background_key": StringName(bg.get("name_key", "")), "background_perk_key": StringName(bg.get("perk_key", "")),
		"background_locked": p.background_locked, "attributes": attrs, "attr_points": p.attr_points, "skill_points": p.skill_points,
		"professional": roundi(p.professional), "professional_tier_key": RpgRules.professional_tier_key(p.professional),
		"contract_tier": RpgRules.contract_tier(p), "specialisations": specs, "fatigue": roundi(p.fatigue),
		"fatigue_level": RpgRules.fatigue_level(p), "integrity": p.integrity, "stats": stat_rows(p)}


static func stat_rows(p: RpgProfile) -> Array[Dictionary]:
	return [
		{"label_key": &"PRF_STAT_DELIVERIES", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": roundi(p.stat("deliveries"))}},
		{"label_key": &"PRF_STAT_ON_TIME", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": roundi(p.stat("on_time"))}},
		{"label_key": &"PRF_STAT_KM", "value_key": &"GAR_VALUE_KM", "args": {"value": roundi(p.stat("econ_km"))}},
		{"label_key": &"PRF_STAT_TONNES", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": roundi(p.stat("tonnes"))}},
		{"label_key": &"PRF_STAT_INCOME", "money": roundi(p.stat("income"))},
		{"label_key": &"PRF_STAT_CUSTOMERS", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": p.set_size("customers_served")}},
		{"label_key": &"PRF_STAT_REGIONS", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": p.set_size("regions_delivered")}},
		{"label_key": &"PRF_STAT_DIY", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": roundi(p.stat("diy_repairs"))}},
	]


## AchievementCard view-models in data order.
static func achievements_vm(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p: RpgProfile = world.profile
	for a: Variant in cd().progression["achievements"]:
		var ad: Dictionary = a
		var id: StringName = StringName(ad["id"])
		out.append({"id": id, "title_key": StringName(ad["title_key"]), "desc_key": StringName(ad["desc_key"]),
			"target": int(ad["target"]), "progress": mini(roundi(RpgRules.stat_value(p, String(ad["stat"]))), int(ad["target"])),
			"unlocked_day": int(p.achievements.get(id, -1))})
	return out


## SkillTreeCanvas view-model for one tree.
static func tree_vm(world: SimWorld, tree: StringName) -> Dictionary:
	var p: RpgProfile = world.profile
	var nodes: Array[Dictionary] = []
	var by_tier: Dictionary = {}
	for id: StringName in cd().tree_nodes(tree):
		var n: Dictionary = cd().node(id)
		var st: Dictionary = RpgRules.node_status(p, id)
		var pos: Array = n["pos"]
		nodes.append({"id": id, "name_key": StringName(n["name_key"]), "max_rank": int(n["ranks"]), "rank": p.rank(id),
			"pos": Vector2(float(pos[0]), float(pos[1])), "state": int(st["state"])})
		var t: int = int(n["tier"])
		if not by_tier.has(t):
			by_tier[t] = []
		(by_tier[t] as Array).append(id)
	var links: Array[Dictionary] = []
	for t: int in [2, 3]:
		var prev: Array = by_tier.get(t - 1, [])
		var cur: Array = by_tier.get(t, [])
		if prev.is_empty():
			continue
		for i: int in cur.size():
			links.append({"from": prev[mini(i, prev.size() - 1)], "to": cur[i]})
	return {"nodes": nodes, "links": links, "points": RpgRules.tree_points(p, tree)}


## Details panel for one node: rank, state, lock reason and effect lines at
## the current and next rank.
static func node_detail(world: SimWorld, id: StringName) -> Dictionary:
	var p: RpgProfile = world.profile
	var n: Dictionary = cd().node(id)
	if n.is_empty():
		return {}
	var st: Dictionary = RpgRules.node_status(p, id)
	var r: int = p.rank(id)
	var lines: Array[Dictionary] = []
	var e: Dictionary = n.get("effects", {})
	for eid: String in e:
		var vals: Array = e[eid]
		lines.append({"key": StringName("RPG_EFFECT_" + eid.to_upper()),
			"now": effect_arg(eid, float(vals[r - 1])) if r > 0 else {},
			"next": effect_arg(eid, float(vals[r])) if r < vals.size() else {},
			"later_stage": int(RpgRules.LATER_STAGE_EFFECTS.get(eid, 0))})
	return {"id": id, "name_key": StringName(n["name_key"]), "desc_key": StringName(n["desc_key"]), "rank": r,
		"max_rank": int(n["ranks"]), "state": int(st["state"]), "reason_key": st["reason_key"], "reason_args": st["args"],
		"stage": int(n.get("stage", RpgRules.LIVE_STAGE)), "effects": lines, "can_allocate": RpgRules.allocate_problem(p, id).is_empty()}


## Format argument for an effect value: *_mul as a signed percentage,
## *_add as a signed number, flags without a value.
static func effect_arg(eid: String, v: float) -> Dictionary:
	if eid.ends_with("_mul"):
		var pct: int = roundi((v - 1.0) * 100.0)
		return {"value": {"key": &"RPG_FMT_PERCENT", "args": {"value": ("+" if pct > 0 else "") + str(pct)}}}
	if eid.contains("_add"):
		var shown: float = v * 100.0 if eid == "dock_bonus_add" or eid == "negotiation_window_add" or eid == "diy_quality_add" else v
		var txt: String = str(roundi(shown)) if absf(shown - roundf(shown)) < 0.01 else "%.1f" % shown
		if eid == "loan_apr_add_bp":
			txt = "%.1f" % (v / 100.0)
			return {"value": {"key": &"RPG_FMT_PERCENT_POINTS", "args": {"value": ("+" if v > 0 else "") + txt}}}
		var pct_kind: bool = eid == "dock_bonus_add" or eid == "negotiation_window_add" or eid == "diy_quality_add"
		return {"value": {"key": &"RPG_FMT_PERCENT" if pct_kind else &"RPG_FMT_NUMBER", "args": {"value": ("+" if v > 0 else "") + txt}}}
	return {}


## Specialisation rows: {id, name_key, desc_key, chosen, problem_key}.
static func specialisations_vm(world: SimWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: StringName in cd().specialisation_ids():
		var d: Dictionary = cd().specialisation(s)
		var prob: Dictionary = RpgRules.specialisation_problem(world.profile, s)
		out.append({"id": s, "name_key": StringName(d["name_key"]), "desc_key": StringName(d["desc_key"]),
			"tree_key": StringName("RPG_TREE_" + String(d["tree"]).to_upper()),
			"chosen": world.profile.specialisations.has(s), "available": prob.is_empty(),
			"reason": (prob.get("args", {}) as Dictionary).get("reason", {})})
	return out
