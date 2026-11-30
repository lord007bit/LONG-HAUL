extends GutTest
## Stage 4 acceptance: every skill node has a tested, observable effect.
## For every effect id in skills.json (nodes + specialisations) and every
## background perk, a probe reads something the player can see (a price, a
## payment, a board, a HUD readout, a command result) on two identical
## careers: one without the effect and one with it granted. The probe must
## differ. Effects of later-stage systems are listed in
## RpgRules.LATER_STAGE_EFFECTS; nodes of later stages must be locked.

const SEED: int = 4711

var _cat: TruckCatalog = TruckCatalog.shared()


func cd() -> CareerData:
	return CareerData.shared()


func _world(background: StringName) -> SimWorld:
	var w: SimWorld = SimWorld.new(SEED)
	w.execute(FleetCommands.SetupStarterCareer.new())
	w.profile.background = background
	w.profile.level = 40
	# Plenty of cash so paid commands never fail for money.
	w.ledger.post(&"cash", &"owner_equity", 1_000_000_000, &"test", 0, &"FIN_MEMO_STARTING_CAPITAL")
	return w


## Grants an effect at its maximum: highest node rank, the specialisation,
## or the background perk.
func _grant(p: RpgProfile, eid: String) -> void:
	for id: StringName in cd().node_ids():
		var n: Dictionary = cd().node(id)
		if (n.get("effects", {}) as Dictionary).has(eid):
			p.skills[id] = int(n["ranks"])
			return
	for s: StringName in cd().specialisation_ids():
		if (cd().specialisation(s).get("effects", {}) as Dictionary).has(eid):
			p.specialisations.append(s)
			return
	for b: Dictionary in cd().progression["backgrounds"]:
		if (b.get("perk", {}) as Dictionary).has(eid):
			p.background = StringName(b["id"])
			return
	fail_test("no source for effect %s" % eid)


## A background whose perk has none of `eids` (the neutral baseline).
func _neutral_background(eids: Array) -> StringName:
	for b: Dictionary in cd().progression["backgrounds"]:
		var ok: bool = true
		for e: String in eids:
			ok = ok and not (b.get("perk", {}) as Dictionary).has(e)
		if ok:
			return StringName(b["id"])
	return &"khalasi"


func _perk_ids() -> Array[String]:
	var out: Array[String] = []
	for b: Dictionary in cd().progression["backgrounds"]:
		for e: String in b.get("perk", {}):
			if not out.has(e):
				out.append(e)
	return out


# --- fixtures ---------------------------------------------------------------------

## A deterministic offer from the first Dharashiv industry.
func _contract(w: SimWorld) -> Contract:
	var rng: SimRng = SimRng.new(&"test", 99)
	for ind: StringName in cd().industries_at(&"dharashiv"):
		var c: Contract = ContractGenerator.generate(w, ind, rng, true)
		if c != null:
			c.deadline_at = w.clock.game_seconds + int(c.deadline_h * 3600.0)
			c.tags = []
			c.drops = []
			c.tier = 1
			return c
	return null


## Sum of rewards over a fixed batch of offers from every industry (the
## rng draws do not depend on the profile, so only pay multipliers differ).
func _batch_rewards(w: SimWorld) -> int:
	var rng: SimRng = SimRng.new(&"batch", 7)
	var total: int = 0
	for ind: StringName in cd().industry_ids():
		for i: int in 4:
			var c: Contract = ContractGenerator.generate(w, ind, rng)
			if c != null:
				total += c.reward
	return total


func _settle(w: SimWorld, mutate: Callable, report: Dictionary) -> int:
	var c: Contract = _contract(w)
	mutate.call(c)
	var r: Dictionary = report.duplicate()
	r["now"] = c.deadline_at - 3600
	return int(ContractRules.settle(w, c, r)["payment"])


func _gate(w: SimWorld, tag: StringName) -> String:
	var c: Contract = _contract(w)
	c.tags = [tag]
	var why: Dictionary = ContractRules.eligibility(w, c, w.fleet.active())
	return String(why.get("key", ""))


func _cmd(w: SimWorld, cmd: SimCommand) -> String:
	var r: SimResult = w.execute(cmd)
	return "ok" if r.ok else String(r.error_key)


func _event_minutes(w: SimWorld, cmd: SimCommand) -> int:
	var r: SimResult = w.execute(cmd)
	if not r.ok:
		return -1
	return int(r.events[0].payload.get("minutes", -1))


func _first_valued_cargo() -> StringName:
	for id: StringName in _cat.cargo_ids():
		if float(_cat.cargo(id).get("value_inr_per_t", 0)) > 0.0:
			return id
	return &""


## DriveAids readout of one aid for telemetry `t` / context `ctx` ({} if
## the aid is not owned).
func _aid(w: SimWorld, id: String, t: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	for r: Dictionary in DriveAids.readouts(w.profile, t, ctx):
		if String(r["id"]) == id:
			return r
	return {}


const T_DRIVE: Dictionary = {"speed_kmh": 40.0, "rpm": 1400.0, "gear": 5, "brake_temp_c": 190.0, "fade_start_c": 250.0,
	"surface": &"mud", "diff_lock": false, "articulation_deg": 30.0, "coupled": true, "steer_deg": 10.0,
	"lateral_g": 0.3, "long_g": 0.25}
const T_REVERSE: Dictionary = {"gear": -1, "steer_deg": 12.0, "rpm": 900.0}


## eid -> probe(world) -> Variant. Each probe returns what the player sees.
func _probes() -> Dictionary:
	var vcargo: StringName = _first_valued_cargo()
	return {
		# Contracts: pay, board, settlement, limits.
		"agri_season_pay_mul": func(w: SimWorld) -> Variant: return _batch_rewards(w),
		"ghat_pay_mul": func(w: SimWorld) -> Variant: return _batch_rewards(w),
		"mandi_pay_mul": func(w: SimWorld) -> Variant: return _batch_rewards(w),
		"cargo_damage_mul": func(w: SimWorld) -> Variant: return _settle(w, func(_c: Contract) -> void: pass, {"damage": 0.2}),
		"reefer_tolerance_add": func(w: SimWorld) -> Variant:
			return _settle(w, func(c: Contract) -> void: c.cargo_class = &"reefer", {"damage": 0.2}),
		"dock_bonus_add": func(w: SimWorld) -> Variant: return _settle(w, func(_c: Contract) -> void: pass, {"docked": true}),
		"extensions_add": func(w: SimWorld) -> Variant: return ContractRules.max_extensions(w.profile),
		"max_active_add": func(w: SimWorld) -> Variant: return ContractRules.max_active(w.profile),
		"max_drops_add": func(w: SimWorld) -> Variant: return ContractRules.max_drops(w.profile),
		"negotiation_window_add": func(w: SimWorld) -> Variant: return ContractCommands.negotiation_window(w.profile),
		"extra_contact": func(w: SimWorld) -> Variant: return ContractGenerator.board_size(w.profile),
		"insurance_mul": func(w: SimWorld) -> Variant:
			var c: Contract = _contract(w)
			c.cargo = vcargo
			return ContractRules.insurance_premium(w, c),
		"securing_mul": func(w: SimWorld) -> Variant:
			return ContractRules.cargo_load(w, _contract(w), 6.0, 2.4).securing_g,
		"odc_loading_mul": func(w: SimWorld) -> Variant:
			var c: Contract = _contract(w)
			c.cargo_class = &"odc"
			c.wait_h = 0.0
			return ContractCommands.loading_minutes(w, c),
		"unlock_free_order": func(w: SimWorld) -> Variant:
			var c: Contract = _contract(w)
			c.drops = [&"tuljapur", &"solapur"]
			return ContractCommands.drop_order_ok(w.profile, c, &"solapur"),
		"aid_exact_estimates": func(w: SimWorld) -> Variant:
			return bool(ContractViews.estimate(w, _contract(w), w.fleet.active())["exact"]),
		"fuel_mul": func(w: SimWorld) -> Variant: return int(ContractViews.estimate(w, _contract(w), w.fleet.active())["fuel"]),
		"aid_return_loads": func(w: SimWorld) -> Variant:
			var c: Contract = _contract(w)
			w.contracts.refresh_board(w, c.dest_place)
			var n: int = 0
			for o: Contract in w.contracts.offers(c.dest_place):
				n += 1 if ContractRoutes.region_of(o.dest_place) == ContractRoutes.region_of(c.origin_place) else 0
			# Without the skill the list is empty even when such offers exist.
			return ContractViews.return_loads(w, c).size() if n > 0 else -1,
		"recurring_slots_add": func(w: SimWorld) -> Variant:
			for ind: StringName in ContractGenerator.source_industries(w, &"dharashiv"):
				w.profile.customers[ind] = 60.0
			w.contracts.refresh_board(w, &"dharashiv")
			return w.contracts.offers(&"dharashiv").size(),
		"aid_planner_modes": func(w: SimWorld) -> Variant: return (ContractViews.detail(w, _contract(w))["rows"] as Array).size(),
		# Contract gates (skill / certification) -> eligibility reason.
		"unlock_express": func(w: SimWorld) -> Variant: return _gate(w, &"express"),
		"unlock_heavy": func(w: SimWorld) -> Variant: return _gate(w, &"heavy"),
		"unlock_mav": func(w: SimWorld) -> Variant: return _gate(w, &"mav"),
		"unlock_mine": func(w: SimWorld) -> Variant: return _gate(w, &"mine"),
		"unlock_tanker": func(w: SimWorld) -> Variant: return _gate(w, &"tanker"),
		"unlock_part_load": func(w: SimWorld) -> Variant: return _gate(w, &"part_load"),
		"unlock_pharma": func(w: SimWorld) -> Variant: return _gate(w, &"pharma"),
		"unlock_precision_dock": func(w: SimWorld) -> Variant: return _gate(w, &"precision"),
		"unlock_project_cargo": func(w: SimWorld) -> Variant: return _gate(w, &"project"),
		"unlock_legend": func(w: SimWorld) -> Variant: return _gate(w, &"legend"),
		"cert_ghat": func(w: SimWorld) -> Variant: return _gate(w, &"ghat_heavy"),
		"cert_odc": func(w: SimWorld) -> Variant: return _gate(w, &"odc"),
		"cert_tractor_trailer": func(w: SimWorld) -> Variant: return _gate(w, &"tractor"),
		# Fleet: prices, finance, wear, workshop and DIY.
		"loan_apr_add_bp": func(w: SimWorld) -> Variant:
			return int(FleetViews.finance_quote(_cat, 300_000_000, false, 60_000_000, 24, w)["apr_bp"]),
		"processing_fee_mul": func(w: SimWorld) -> Variant:
			return int(FleetViews.finance_quote(_cat, 300_000_000, false, 60_000_000, 24, w)["fee"]),
		"new_truck_price_mul": func(w: SimWorld) -> Variant: return FleetCommands.new_truck_price(w, _cat, w.fleet.active().model),
		"misdiagnosis_mul": func(w: SimWorld) -> Variant: return FleetCommands.misdiagnosis(w, _cat.workshop_tier(1)),
		"aid_detect_misdiagnosis": func(w: SimWorld) -> Variant:
			var spotted: int = 0
			for i: int in 40:
				w.execute(FleetCommands.InspectTruck.new(w.fleet.active_truck, 1))
				spotted += 1 if String(w.fleet.active().last_inspection.get("suspect", "")) != "" else 0
			return spotted,
		"service_cost_mul": func(w: SimWorld) -> Variant: return FleetCommands.full_service_cost(w, _cat, 2),
		"mentor_known": func(w: SimWorld) -> Variant: return FleetCommands.full_service_cost(w, _cat, 2),
		"wear_mul": func(w: SimWorld) -> Variant: return FleetCommands.wear_skill_mul(w.profile, &"engine"),
		"tyre_wear_mul": func(w: SimWorld) -> Variant: return FleetCommands.wear_skill_mul(w.profile, &"tyres"),
		"lift_tyre_wear_mul": func(w: SimWorld) -> Variant: return FleetCommands.wear_skill_mul(w.profile, &"tyres", 0.0, 1.0),
		"rough_wear_mul": func(w: SimWorld) -> Variant: return FleetCommands.wear_skill_mul(w.profile, &"suspension", 1.0),
		"brake_wear_mul": func(w: SimWorld) -> Variant: return FleetCommands.wear_skill_mul(w.profile, &"brakes"),
		"diy_time_mul": func(w: SimWorld) -> Variant: return FleetCommands.diy_hours(w, _cat, &"brakes"),
		"diy_level_add": func(w: SimWorld) -> Variant: return RpgRules.diy_quality(w.profile),
		"diy_quality_add": func(w: SimWorld) -> Variant: return RpgRules.diy_quality(w.profile),
		"unlock_diy_service": func(w: SimWorld) -> Variant: return _cmd(w, FleetCommands.DiyService.new(w.fleet.active_truck)),
		"aid_engine_diag": func(w: SimWorld) -> Variant: return _cmd(w, FleetCommands.DiyInspect.new(w.fleet.active_truck)),
		"unlock_roadside_fix": func(w: SimWorld) -> Variant:
			w.fleet.active().condition.failures[&"brakes"] = &"fade"
			return _cmd(w, FleetCommands.RoadsideFix.new(w.fleet.active_truck, &"brakes")),
		"puncture_time_mul": func(w: SimWorld) -> Variant:
			w.fleet.active().condition.failures[&"tyres"] = &"puncture"
			return _event_minutes(w, FleetCommands.ChangeSpareWheel.new(w.fleet.active_truck)),
		"aid_cashflow": func(w: SimWorld) -> Variant: return FleetViews.planner_rows(w, _cat, w.fleet.active()).size(),
		"aid_service_calendar": func(w: SimWorld) -> Variant: return FleetViews.planner_rows(w, _cat, w.fleet.active()).size(),
		# Driver: fatigue, reputation.
		"night_fatigue_mul": func(w: SimWorld) -> Variant: return RpgRules.fatigue_multiplier(w.profile, 3, &"winter"),
		"safe_drive_add_min": func(w: SimWorld) -> Variant: return RpgRules.continuous_limit_s(w.profile),
		"rel_decay_mul": func(w: SimWorld) -> Variant:
			w.profile.customers[&"test_customer"] = 50.0
			RpgRules.daily(w)
			return w.profile.customer_rel(&"test_customer"),
		# Driving aids (HUD readouts) and options.
		"aid_brake_gauge": func(w: SimWorld) -> Variant: return _aid(w, "aid_brake_gauge", T_DRIVE),
		"aid_fade_early": func(w: SimWorld) -> Variant: return _aid(w, "aid_brake_gauge", T_DRIVE),
		"aid_eco_band": func(w: SimWorld) -> Variant: return _aid(w, "aid_eco_band", T_DRIVE, {"eco_rpm": Vector2(1100, 1700)}),
		"aid_rollover": func(w: SimWorld) -> Variant: return _aid(w, "aid_rollover", T_DRIVE),
		"aid_offtrack": func(w: SimWorld) -> Variant: return _aid(w, "aid_offtrack", T_DRIVE),
		"aid_hazard_cues": func(w: SimWorld) -> Variant: return _aid(w, "aid_hazard_cues", T_DRIVE, {"weather": &"fog", "visibility_m": 300.0}),
		"aid_reverse_path": func(w: SimWorld) -> Variant: return _aid(w, "aid_reverse_path", T_REVERSE),
		"aid_coupling": func(w: SimWorld) -> Variant: return _aid(w, "aid_coupling", T_DRIVE, {"tractor": true}),
		"aid_diff_lock": func(w: SimWorld) -> Variant: return _aid(w, "aid_diff_lock", T_DRIVE),
		"aid_slosh": func(w: SimWorld) -> Variant: return _aid(w, "aid_slosh", T_DRIVE, {"cargo_class": &"liquid"}),
		"aid_route_envelope": func(w: SimWorld) -> Variant: return _aid(w, "aid_route_envelope", T_DRIVE, {"odc_dims": Vector3(3.6, 4.2, 18.0)}),
		"aid_smoothness": func(w: SimWorld) -> Variant: return _aid(w, "aid_smoothness", T_DRIVE, {"cargo_class": &"fragile"}),
		"option_exhaust_blend": func(w: SimWorld) -> Variant: return DriveAids.exhaust_blend(w.profile),
		# Business (Stage 5): HR, depots, fleet routing, key accounts.
		"candidates_add": func(w: SimWorld) -> Variant: return BusinessRules.candidates_per_place(w),
		"aid_reveal_traits": func(w: SimWorld) -> Variant:
			w.execute(BusinessCommands.RegisterCompany.new())
			BusinessRules.refresh_candidates(w, &"dharashiv")
			var shown: Array = []
			for row: Dictionary in BusinessViews.candidate_rows(w, &"dharashiv"):
				shown.append(row.get("traits", []))
			return shown,
		"training_cost_mul": func(w: SimWorld) -> Variant: return BusinessRules.course_cost(w, &"defensive"),
		"management_capacity_add": func(w: SimWorld) -> Variant: return BusinessRules.management_capacity(w),
		"depot_cost_mul": func(w: SimWorld) -> Variant:
			_depot(w, &"solapur_midc", [])
			return DepotRules.daily_cost(w, &"solapur_midc"),
		"depot_capacity_mul": func(w: SimWorld) -> Variant:
			_depot(w, &"solapur_midc", [&"parking", &"parking"])
			return DepotRules.module_value(w, &"solapur_midc", &"parking"),
		"depot_workshop_tier_add": func(w: SimWorld) -> Variant:
			_depot(w, &"solapur_midc", [&"workshop"])
			return DepotRules.module_value(w, &"solapur_midc", &"workshop"),
		"unlock_depot_regions": func(w: SimWorld) -> Variant: return DepotRules.region_allowed(w, &"hazira"),
		"unlock_key_accounts": func(w: SimWorld) -> Variant:
			w.execute(BusinessCommands.RegisterCompany.new())
			var c: Contract = _contract(w)
			w.profile.customers[c.customer()] = 100.0
			return FleetSim.fleet_reward(w, c),
		"fleet_empty_km_mul": func(w: SimWorld) -> Variant:
			return float(FleetSim.make_leg(w, w.fleet.active(), &"dharashiv", &"solapur", FleetTrip.LEG_EMPTY, 0.0)["fuel_l"]),
		"fleet_route_eff_mul": func(w: SimWorld) -> Variant:
			return float(FleetSim.make_leg(w, w.fleet.active(), &"dharashiv", &"solapur", FleetTrip.LEG_LOADED, 5000.0)["fuel_l"]),
	}


## A depot owned by the company with `modules` built (one level each entry).
func _depot(w: SimWorld, id: StringName, modules: Array) -> void:
	w.profile.level = 40
	w.execute(BusinessCommands.RegisterCompany.new())
	assert_true(w.execute(BusinessCommands.AcquireDepot.new(id, true)).ok, "depot %s acquired" % id)
	for m: StringName in modules:
		assert_true(w.execute(BusinessCommands.BuildDepotModule.new(id, m)).ok, "module %s built" % m)


## Extra effects granted to BOTH careers so the probed one is visible
## (Ghat Ustad's early warning modifies the Brake Master gauge).
const ALSO: Dictionary = {"aid_fade_early": ["aid_brake_gauge"], "aid_cashflow": [], "aid_service_calendar": []}


func test_every_effect_has_a_probe_or_is_later_stage() -> void:
	var probes: Dictionary = _probes()
	var missing: Array[String] = []
	var ids: Array[String] = RpgRules.all_effect_ids()
	for e: String in _perk_ids():
		if not ids.has(e):
			ids.append(e)
	for e: String in ids:
		if probes.has(e) or RpgRules.LATER_STAGE_EFFECTS.has(e) or _only_later_stage_nodes(e):
			continue
		missing.append(e)
	assert_eq(missing, [] as Array[String], "effects without an observable probe")


func test_every_probed_effect_changes_what_the_player_sees() -> void:
	var probes: Dictionary = _probes()
	var keys: Array = probes.keys()
	keys.sort()
	for e: String in keys:
		var also: Array = ALSO.get(e, [])
		var bg: StringName = _neutral_background([e] + also)
		var base: SimWorld = _world(bg)
		var with: SimWorld = _world(bg)
		for a: String in also:
			_grant(base.profile, a)
			_grant(with.profile, a)
		_grant(with.profile, e)
		assert_true(RpgRules.has_flag(with.profile, e) or RpgRules.effect(with.profile, e) != RpgRules.effect(base.profile, e),
			"%s granted" % e)
		var a0: Variant = (probes[e] as Callable).call(base)
		var a1: Variant = (probes[e] as Callable).call(with)
		assert_ne(var_to_str(a0), var_to_str(a1), "%s: observable effect (without %s, with %s)" % [e, var_to_str(a0), var_to_str(a1)])


func test_stage_gating_follows_live_stage() -> void:
	# Nodes above LIVE_STAGE are locked; Stage 5 nodes (Entrepreneur) are now
	# open to anyone who meets their normal requirements.
	var p: RpgProfile = _world(&"khalasi").profile
	p.skill_points = 50
	var stage5: int = 0
	for id: StringName in cd().node_ids():
		var st: int = int(cd().node(id).get("stage", RpgRules.LIVE_STAGE))
		if st > RpgRules.LIVE_STAGE:
			var why: String = String(RpgRules.allocate_problem(p, id).get("key", ""))
			assert_eq(why, "ERR_RPG_SKILL_LOCKED", "%s locked until its stage" % id)
		elif st == 5:
			stage5 += 1
			assert_ne(String(RpgRules.node_status(p, id)["reason_key"]), "RPG_SKILL_LOCK_LATER_STAGE", "%s is live in Stage 5" % id)
	assert_eq(stage5, 6, "six Stage 5 Entrepreneur nodes")


func test_no_effect_is_flagged_later_stage_once_live() -> void:
	# Stage 5 made every Entrepreneur effect live: no tooltip may still say
	# "later stage" for a node at or below LIVE_STAGE.
	var w: SimWorld = _world(&"khalasi")
	for id: StringName in [&"logistics_optimization", &"fleet_management", &"depot_management"]:
		for line: Dictionary in RpgViews.node_detail(w, id)["effects"]:
			assert_eq(int(line["later_stage"]), 0, "%s %s is live" % [id, line["key"]])


func _only_later_stage_nodes(eid: String) -> bool:
	var found: bool = false
	for id: StringName in cd().node_ids():
		var n: Dictionary = cd().node(id)
		if (n.get("effects", {}) as Dictionary).has(eid):
			found = true
			if int(n.get("stage", RpgRules.LIVE_STAGE)) <= RpgRules.LIVE_STAGE:
				return false
	for s: StringName in cd().specialisation_ids():
		var sp: Dictionary = cd().specialisation(s)
		if (sp.get("effects", {}) as Dictionary).has(eid):
			found = true
			if int(sp.get("stage", RpgRules.LIVE_STAGE)) <= RpgRules.LIVE_STAGE:
				return false
	return found
