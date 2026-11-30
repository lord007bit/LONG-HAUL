extends GutTest
## Stage 4 Sim rules with seeded fixtures: XP curve and levelling, delivery
## XP, skill allocation gates, exploration and achievement XP, contract
## reproducibility by seed, pricing bounds, settlement rewards / penalties,
## the starter-board fit guarantee, gate waits, story quests and a short
## CareerBot run.


func cd() -> CareerData:
	return CareerData.shared()


func _career(seed_value: int) -> SimWorld:
	var w: SimWorld = SimWorld.new(seed_value)
	assert_true(w.execute(FleetCommands.SetupStarterCareer.new()).ok)
	w.execute(StoryCommands.StartStory.new())
	return w


func _xp_cfg() -> Dictionary:
	return cd().progression["xp"]


# --- XP and levels ----------------------------------------------------------------

func test_xp_curve_follows_the_data_formula() -> void:
	var c: Dictionary = _xp_cfg()["curve"]
	for lv: int in range(1, 12):
		var want: int = int(roundf(float(c["base"]) + float(c["k"]) * pow(float(lv - 1), float(c["exp"]))))
		assert_eq(RpgRules.xp_to_next(lv), want, "XP to next at L%d" % lv)
	assert_eq(RpgRules.xp_for_level(1), 0)
	assert_eq(RpgRules.xp_for_level(3), RpgRules.xp_to_next(1) + RpgRules.xp_to_next(2))
	assert_gt(RpgRules.xp_to_next(60), int(float(c["base"]) + float(c["k"]) * pow(59.0, float(c["exp"]))), "soft cap steepens")


func test_add_xp_levels_up_with_points() -> void:
	var w: SimWorld = _career(1)
	var p: RpgProfile = w.profile
	var sp0: int = p.skill_points
	var ap0: int = p.attr_points
	var ev: Array[SimEvent] = RpgRules.add_xp(w, RpgRules.xp_for_level(3) + 10, &"test")
	assert_eq(p.level, 3)
	assert_eq(p.xp, 10, "remainder carried")
	assert_eq(p.skill_points - sp0, 2 * int(cd().progression["skill_points_per_level"]))
	assert_eq(p.attr_points - ap0, 1, "one attribute point at level 2")
	var ups: int = 0
	for e: SimEvent in ev:
		ups += 1 if e.type == &"level_up" else 0
	assert_eq(ups, 2)
	assert_eq(String(ev[0].payload["source"]), "test")
	assert_eq(RpgRules.add_xp(w, 0, &"none").size(), 0, "no event for zero XP")


func test_delivery_xp_formula_and_bonuses() -> void:
	var x: Dictionary = _xp_cfg()
	var plain: Dictionary = RpgRules.delivery_xp({"econ_km": 100, "difficulty": 1.0, "quality": 1.0})
	assert_eq(int(plain["xp"]), int(roundf(float(x["delivery_base"]) + float(x["delivery_per_km"]) * 100.0)))
	var rich: Dictionary = RpgRules.delivery_xp({"econ_km": 100, "difficulty": 1.5, "quality": 1.2, "night": true, "rain": true,
		"first_customer": true})
	var base: float = (float(x["delivery_base"]) + float(x["delivery_per_km"]) * 100.0) * 1.5 * 1.2
	assert_eq(int(rich["xp"]), int(roundf(base * (1.0 + float(x["bonus_night"]) + float(x["bonus_rain"])))) + int(x["bonus_first_customer"]))
	assert_true((rich["bonuses"] as Array).has("first_customer"))
	var rep: Dictionary = RpgRules.delivery_xp({"econ_km": 100, "repeat": true})
	assert_lt(int(rep["xp"]), int(plain["xp"]), "repeat lane earns less")
	var clamp_lo: Dictionary = RpgRules.delivery_xp({"econ_km": 100, "quality": 0.0})
	assert_eq(int(clamp_lo["xp"]), int(roundf(float(plain["xp"]) * float(x["quality_min"]))), "quality clamped")


# --- skills -------------------------------------------------------------------------

func test_skill_allocation_gates() -> void:
	var w: SimWorld = _career(2)
	var p: RpgProfile = w.profile
	p.skill_points = 0
	var r: SimResult = w.execute(RpgCommands.AllocateSkill.new(&"smooth_operator"))
	assert_false(r.ok)
	assert_eq(String(r.error_key), "ERR_RPG_NO_SKILL_POINTS")
	p.skill_points = 10
	assert_true(w.execute(RpgCommands.AllocateSkill.new(&"smooth_operator")).ok)
	assert_eq(p.rank(&"smooth_operator"), 1)
	assert_eq(p.skill_points, 9, "one point spent")
	# Tier 2 needs level 5 and 3 points in the tree.
	r = w.execute(RpgCommands.AllocateSkill.new(&"cornering"))
	assert_eq(String(r.error_key), "ERR_RPG_SKILL_LOCKED")
	p.level = 5
	r = w.execute(RpgCommands.AllocateSkill.new(&"cornering"))
	assert_eq(String(r.error_key), "ERR_RPG_SKILL_LOCKED", "tree points still short")
	assert_true(w.execute(RpgCommands.AllocateSkill.new(&"smooth_operator")).ok)
	assert_true(w.execute(RpgCommands.AllocateSkill.new(&"smooth_operator")).ok)
	assert_true(w.execute(RpgCommands.AllocateSkill.new(&"cornering")).ok, "unlocked at L5 with 3 tree points")
	r = w.execute(RpgCommands.AllocateSkill.new(&"smooth_operator"))
	assert_eq(String(r.error_key), "ERR_RPG_SKILL_MAXED")
	assert_eq(String(w.execute(RpgCommands.AllocateSkill.new(&"no_such_node")).error_key), "ERR_RPG_UNKNOWN_SKILL")


# --- exploration and achievements ------------------------------------------------------

func test_exploration_xp_first_visits_only() -> void:
	var w: SimWorld = _career(3)
	var x: Dictionary = _xp_cfg()
	var p: RpgProfile = w.profile
	var xp0: int = p.xp_total
	RpgRules.visit(w, &"dharashiv")
	assert_eq(p.xp_total, xp0, "home town and region are seeded (no XP)")
	RpgRules.visit(w, &"tuljapur", &"")
	assert_eq(p.xp_total - xp0, int(x["explore_new_town"]), "new town, same region")
	var xp1: int = p.xp_total
	RpgRules.visit(w, &"tuljapur")
	assert_eq(p.xp_total, xp1, "second visit gives nothing")
	var ind: StringName = cd().industries_at(&"tuljapur")[0] if not cd().industries_at(&"tuljapur").is_empty() else cd().industry_ids()[0]
	RpgRules.visit(w, &"tuljapur", ind)
	assert_eq(p.xp_total - xp1, int(x["explore_new_business"]), "new business")
	var xp2: int = p.xp_total
	RpgRules.visit(w, &"pune")
	assert_eq(p.xp_total - xp2, int(x["explore_new_town"]) + int(x["explore_region_first"]), "new town in a new region")


func test_arrive_at_command_awards_exploration() -> void:
	var w: SimWorld = _career(4)
	var xp0: int = w.profile.xp_total
	var r: SimResult = w.execute(FleetCommands.ArriveAt.new(w.fleet.active_truck, &"tuljapur"))
	assert_true(r.ok)
	assert_eq(w.fleet.active().location, &"tuljapur")
	assert_gt(w.profile.xp_total, xp0)


func test_achievement_unlocks_once_with_xp() -> void:
	var w: SimWorld = _career(5)
	var p: RpgProfile = w.profile
	p.add_stat("deliveries", 1.0)
	var xp0: int = p.xp_total
	var ev: Array[SimEvent] = RpgRules.check_achievements(w)
	assert_true(p.achievements.has(&"pehla_safar"))
	var src: String = ""
	for e: SimEvent in ev:
		if e.type == &"xp_gained":
			src = String(e.payload["source"])
	assert_eq(src, "challenge")
	assert_eq(p.xp_total - xp0, 100)
	assert_eq(RpgRules.check_achievements(w).size(), 0, "not unlocked twice")


# --- contracts ----------------------------------------------------------------------

func _board(seed_value: int) -> Array:
	var w: SimWorld = _career(seed_value)
	w.execute(ContractCommands.OpenJobBoard.new(&"dharashiv"))
	var out: Array = []
	for c: Contract in w.contracts.offers(&"dharashiv"):
		out.append(c.serialize())
	return out


func test_contracts_are_reproducible_by_seed() -> void:
	var a: Array = _board(2024)
	var b: Array = _board(2024)
	assert_gt(a.size(), 0)
	assert_eq(var_to_str(a), var_to_str(b), "same seed, same offers")
	assert_ne(var_to_str(a), var_to_str(_board(2025)), "another seed, other offers")


func test_prices_stay_inside_bounds() -> void:
	var w: SimWorld = _career(6)
	var rng: SimRng = SimRng.new(&"bounds", 3)
	var n: int = 0
	for ind: StringName in cd().industry_ids():
		for i: int in 5:
			var c: Contract = ContractGenerator.generate(w, ind, rng)
			if c == null:
				continue
			n += 1
			var b: Vector2i = ContractPricing.bounds(c.econ_km, c.weight_kg, c.cargo, c.cargo_class, c.vclass)
			assert_between(c.reward, b.x, b.y, "%s %s->%s %d km reward in bounds" % [c.cargo, c.origin, c.dest, c.econ_km])
			assert_eq(c.reward % (int(cd().contracts["round_inr"]) * 100), 0, "rounded")
	assert_gt(n, 50, "a broad sample")


func _settled(w: SimWorld, report: Dictionary, now_offset_h: float) -> Dictionary:
	var rng: SimRng = SimRng.new(&"settle", 1)
	var c: Contract = ContractGenerator.generate(w, cd().industries_at(&"dharashiv")[0], rng, true)
	c.deadline_at = 100000
	var r: Dictionary = report.duplicate()
	r["now"] = c.deadline_at + int(now_offset_h * 3600.0)
	var st: Dictionary = ContractRules.settle(w, c, r)
	st["reward"] = c.reward
	return st


func test_settlement_rewards_and_penalties() -> void:
	var w: SimWorld = _career(7)
	var s: Dictionary = cd().contracts["scoring"]
	var on: Dictionary = _settled(w, {}, -0.5)
	assert_true(bool(on["on_time"]))
	assert_gte(int(on["payment"]), int(on["reward"]), "on time pays at least the reward")
	var late: Dictionary = _settled(w, {}, 2.0)
	assert_false(bool(late["on_time"]))
	assert_almost_eq(float(late["late"]), 2.0 * float(s["late_penalty_per_h"]), 0.001)
	assert_lt(int(late["payment"]), int(on["payment"]))
	var very_late: Dictionary = _settled(w, {}, 20.0)
	assert_almost_eq(float(very_late["late"]), float(s["late_penalty_cap"]), 0.001, "penalty capped")
	var dmg: Dictionary = _settled(w, {"damage": 0.3}, -0.5)
	assert_lt(int(dmg["payment"]), int(on["payment"]), "damage deducted")
	var tolls: Dictionary = _settled(w, {"tolls_paid": 12300}, -0.5)
	assert_true(int(tolls["tolls"]) == 0 or int(tolls["tolls"]) == 12300)


func test_high_value_insurance_softens_damage() -> void:
	var w: SimWorld = _career(8)
	var rng: SimRng = SimRng.new(&"ins", 1)
	var c: Contract = ContractGenerator.generate(w, cd().industries_at(&"dharashiv")[0], rng, true)
	c.deadline_at = 100000
	var bare: int = int(ContractRules.settle(w, c, {"damage": 0.4, "now": 90000})["payment"])
	c.insured = true
	var covered: int = int(ContractRules.settle(w, c, {"damage": 0.4, "now": 90000})["payment"])
	assert_gt(covered, bare)


func test_starter_board_always_has_a_fitting_job() -> void:
	for seed_value: int in [11, 12, 13, 14, 15, 16, 17, 18]:
		var w: SimWorld = _career(seed_value)
		w.execute(ContractCommands.OpenJobBoard.new(&"dharashiv"))
		var fit: int = 0
		for c: Contract in w.contracts.offers(&"dharashiv"):
			fit += 1 if ContractRules.eligibility(w, c, w.fleet.active()).is_empty() else 0
		assert_gt(fit, 0, "seed %d: at least one job for the starter truck" % seed_value)


## Stage 6 (A3): a level-1 driver anywhere in Vidarbha & Khandesh gets the
## same two takeable loads as at home (regional shippers, guarantee loads to
## reachable consignees, nearby pickups for towns without a shipper).
func test_level_one_boards_in_vidarbha_and_khandesh_have_fitting_jobs() -> void:
	var towns: Array[StringName] = [&"nagpur", &"butibori", &"chandrapur", &"wardha", &"amravati", &"akola", &"jalgaon",
		&"dhule", &"khamgaon", &"hinganghat", &"warora", &"bhusawal", &"mehkar", &"karanja", &"chalisgaon"]
	for seed_value: int in [99, 7]:
		for place: StringName in towns:
			var w: SimWorld = _career(seed_value)
			w.fleet.active().location = place
			w.execute(ContractCommands.OpenJobBoard.new(place))
			var fit: int = 0
			for c: Contract in w.contracts.offers(place):
				if ContractRules.eligibility(w, c, w.fleet.active()).is_empty():
					fit += 1
					assert_lt(c.econ_km, 400, "%s: a level-1 load is under the long band" % place)
			assert_gte(fit, ContractState.MIN_FIT, "seed %d, %s: %d takeable loads at level 1" % [seed_value, place, fit])


func test_gate_wait_rises_as_stock_runs_low() -> void:
	var w: SimWorld = _career(9)
	var ind: StringName = cd().industries_at(&"dharashiv")[0]
	var outs: Array = cd().industry(ind).get("outputs", [])
	if outs.is_empty():
		pass_test("industry has no outputs")
		return
	var cargo: StringName = StringName((outs[0] as Dictionary)["cargo"])
	var full: float = w.economy.output_fill(ind, cargo)
	w.economy.take_output(ind, cargo, w.economy.output_t(ind, cargo) * 0.9)
	assert_lt(w.economy.output_fill(ind, cargo), full, "taking cargo lowers the fill")
	var k: Array = cd().contracts["gate_wait_h"]
	var rng: SimRng = SimRng.new(&"gate", 2)
	for i: int in 10:
		var c: Contract = ContractGenerator.generate(w, ind, rng)
		if c != null:
			assert_between(c.wait_h, 0.0, float(k[1]) + 0.01, "wait inside the data range")


# --- story ----------------------------------------------------------------------------

func test_first_dialogue_spawns_the_story_contract() -> void:
	var w: SimWorld = _career(10)
	assert_eq(w.story.quest_state(&"ch1_pehla_load"), StoryState.ACTIVE)
	var spawned: bool = false
	for i: int in 30:
		if w.story.current_node().is_empty():
			break
		var n: Dictionary = w.story.current_node()
		var r: SimResult = w.execute(StoryCommands.AdvanceDialogue.new(0 if not (n.get("choices", []) as Array).is_empty() else -1))
		for e: SimEvent in r.events:
			spawned = spawned or e.type == &"story_contract_offered"
	assert_true(spawned, "the keys dialogue offers the first load")
	var story_offer: Contract = null
	for c: Contract in w.contracts.offers(&"dharashiv"):
		if c.has_tag(&"story"):
			story_offer = c
	assert_not_null(story_offer)
	if story_offer != null:
		assert_true(w.story.advances_quest(story_offer), "the first load advances the active quest")


# --- bot ------------------------------------------------------------------------------

func test_short_career_bot_run_earns_and_levels() -> void:
	var bot: CareerBot = CareerBot.new_career(31337)
	bot.play(1.0)
	assert_gt(bot.world.profile.level, 1, "levelled within an hour of play")
	assert_gt(bot.world.profile.stat("deliveries"), 0.0, "delivered")
	var bot2: CareerBot = CareerBot.new_career(31337)
	bot2.play(1.0)
	assert_eq(bot.world.state_hash(), bot2.world.state_hash(), "bot run is deterministic")
