extends GutTest
## Stage 6 campaign (story-characters §3-5): quest state machine, choices and
## their consequences, locked choices with reasons, branch nodes, leads that
## start in a town, story sites and contracts, phone messages, story drivers,
## world events and save/load of the whole story state.


func cd() -> CareerData:
	return CareerData.shared()


func _career(seed_value: int = 7) -> SimWorld:
	var w: SimWorld = SimWorld.new(seed_value)
	assert_true(w.execute(FleetCommands.SetupStarterCareer.new()).ok)
	w.execute(StoryCommands.StartStory.new())
	return w


## Clicks through the open dialogue; `choices` maps dialogue id -> index.
func _talk(w: SimWorld, choices: Dictionary = {}) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	var guard: int = 0
	while not w.story.dialogue.is_empty() and guard < 60:
		guard += 1
		var did: String = String(w.story.dialogue["id"])
		var n: Dictionary = w.story.current_node()
		var c: int = -1
		if not (n.get("choices", []) as Array).is_empty():
			c = int(choices.get(did, 0))
		var r: SimResult = w.execute(StoryCommands.AdvanceDialogue.new(c))
		assert_true(r.ok, "dialogue %s advances" % did)
		if not r.ok:
			break
		out.append_array(r.events)
	return out


## Marks quests completed (test setup shortcut) and lets the story unlock.
func _complete(w: SimWorld, ids: Array) -> void:
	for id: Variant in ids:
		(w.story.quests[String(id)] as Dictionary)["state"] = StoryState.COMPLETED
	w.story.observe(w, SimEvent.new(&"day_changed", w.clock.game_seconds, {}))


func _has(events: Array[SimEvent], type: StringName) -> bool:
	for e: SimEvent in events:
		if e.type == type:
			return true
	return false


# --- data ---------------------------------------------------------------------------

func test_campaign_has_six_chapters_side_stories_and_three_endings() -> void:
	var chapters: Dictionary = {}
	var side: int = 0
	for id: StringName in cd().quest_ids():
		var q: Dictionary = cd().quest(id)
		if String(q["kind"]) == "main":
			chapters[int(q["chapter"])] = true
		else:
			side += 1
	assert_eq(chapters.size(), 6, "main quests in six chapters")
	assert_gte(side, 25, "about 25 side stories (design doc)")
	assert_eq((cd().story["endings"] as Dictionary).size(), 3, "three endings")
	for n: int in range(1, 7):
		assert_false(StoryState.chapter_def(n).is_empty(), "chapter %d card" % n)


func test_every_story_contract_has_a_road_route() -> void:
	for sid: String in (cd().story["story_contracts"] as Dictionary):
		var s: Dictionary = cd().story["story_contracts"][sid]
		var a: StringName = StringName(cd().industry(StringName(s["origin"]))["place"])
		var b: StringName = StringName(cd().industry(StringName(s["dest"]))["place"])
		assert_true(ContractRoutes.route(a, b).found, "%s: road route %s -> %s" % [sid, a, b])


func test_story_sites_do_not_join_the_freight_economy() -> void:
	assert_false(cd().industry_ids().has(&"yedshi_cane"), "story sites stay off the freight boards")
	assert_eq(String(cd().industry(&"yedshi_cane")["place"]), "yedshi", "but resolve for story contracts")


# --- quest state machine ----------------------------------------------------------

func test_start_activates_the_first_quest_and_locks_the_rest() -> void:
	var w: SimWorld = _career()
	assert_eq(w.story.quest_state(&"ch1_pehla_load"), StoryState.ACTIVE)
	assert_eq(w.story.quest_state(&"ch2_ustad"), StoryState.LOCKED)
	assert_eq(w.story.quest_state(&"ch6_final"), StoryState.LOCKED)
	assert_eq(w.story.chapter, 1)


## The map marks where the story wants the player: the first load waits on
## the Dharashiv board, a main-quest pin with the quest named.
func test_map_targets_point_to_the_first_load() -> void:
	var w: SimWorld = _career(12)
	_talk(w)
	var rows: Array[Dictionary] = StoryViews.map_targets(w)
	assert_false(rows.is_empty())
	var home: Dictionary = {}
	for r: Dictionary in rows:
		if r["place"] == &"dharashiv":
			home = r
	assert_false(home.is_empty(), "Dharashiv is marked: %s" % [rows])
	if home.is_empty():
		return
	assert_true(bool(home["main"]))
	var keys: Array = []
	for l: Dictionary in home["lines"]:
		keys.append(l["key"])
	assert_has(keys, &"MAP_PIN_STORY_PICKUP")


func test_first_load_completes_the_first_quest_and_opens_chapter_one() -> void:
	var w: SimWorld = _career(11)
	_talk(w)
	var story: Contract = null
	for c: Contract in w.contracts.offers(&"dharashiv"):
		if c.has_tag(&"story"):
			story = c
	assert_not_null(story, "keys dialogue spawned the first load")
	if story == null:
		return
	assert_true(w.execute(ContractCommands.AcceptContract.new(story.id, w.fleet.active().id)).ok)
	var s: Dictionary = ContractAutopilot.run(w, story.id)
	assert_true(bool(s["ok"]), "delivered")
	assert_eq(w.story.quest_state(&"ch1_pehla_load"), StoryState.COMPLETED)
	assert_eq(w.story.quest_state(&"ch1_mandi_rules"), StoryState.ACTIVE, "next quests unlock")
	assert_eq(w.story.quest_state(&"ch1_anwars_garage"), StoryState.ACTIVE)


func test_patil_choice_sets_flag_integrity_and_relationship() -> void:
	for pick: int in [0, 1]:
		var w: SimWorld = _career(20 + pick)
		_talk(w)
		_complete(w, ["ch1_pehla_load", "ch1_mandi_rules"])
		assert_eq(w.story.quest_state(&"ch1_patil_offer"), StoryState.ACTIVE)
		_talk(w, {"ch1_patil": pick})
		assert_eq(w.story.quest_state(&"ch1_patil_offer"), StoryState.COMPLETED, "the answer completes the quest")
		if pick == 0:
			assert_eq(w.story.flag("patil_accepted"), 1)
			assert_eq(w.profile.integrity, -10)
			assert_gt(w.story.rel_of("patil"), 0)
		else:
			assert_eq(w.story.flag("patil_refused"), 1)
			assert_eq(w.profile.integrity, 10)
			assert_lt(w.story.rel_of("patil"), 0)


func test_lead_starts_only_in_its_town() -> void:
	var w: SimWorld = _career(30)
	_talk(w)
	w.profile.level = 5
	_complete(w, ["ch1_pehla_load", "ch1_the_emi", "ch1_patil_offer"])
	_talk(w)
	assert_eq(w.story.quest_state(&"ch2_ustad"), StoryState.AVAILABLE, "a lead, not yet active")
	var unread: int = w.story.unread_messages()
	var tg: Array[Dictionary] = w.story.targets(w)
	var found: bool = false
	for t: Dictionary in tg:
		found = found or (String(t["quest"]) == "ch2_ustad" and String(t["place"]) == "solapur")
	assert_true(found, "the journal points to Solapur")
	w.execute(ContractCommands.OpenJobBoard.new(&"pune"))
	assert_eq(w.story.quest_state(&"ch2_ustad"), StoryState.AVAILABLE, "another town does not start it")
	var r: SimResult = w.execute(ContractCommands.OpenJobBoard.new(&"solapur"))
	assert_true(r.ok)
	assert_eq(w.story.quest_state(&"ch2_ustad"), StoryState.ACTIVE)
	assert_eq(String(w.story.dialogue.get("id", "")), "ch2_ustad", "Ustad-ji is waiting at the dhaba")
	assert_eq(w.story.chapter, 2, "chapter 2 begins")
	assert_gte(w.story.unread_messages(), unread, "no message is lost by starting the lead")
	var ev: Array[SimEvent] = _talk(w)
	assert_true(_has(ev, &"relationship_changed"))
	assert_eq(w.story.quest_state(&"ch2_ustad"), StoryState.COMPLETED)
	assert_true(w.story.tracks.has("kulwant"), "Ustad-ji is now someone you know")


func test_locked_final_choice_reports_why_and_refuses() -> void:
	var w: SimWorld = _career(40)
	_talk(w)
	w.story._queue_dialogue(w, "ch6_final")
	_talk_until_choice(w)
	var vm: Dictionary = StoryViews.dialogue_vm(w)
	var choices: Array = vm["choices"]
	assert_eq(choices.size(), 3)
	assert_true(bool((choices[0] as Dictionary)["enabled"]), "merging is always possible")
	assert_false(bool((choices[1] as Dictionary)["enabled"]), "co-op needs integrity")
	assert_eq(StringName((choices[1] as Dictionary)["reason_key"]), &"STORY_REQ_INTEGRITY")
	assert_false(bool((choices[2] as Dictionary)["enabled"]), "Patil Roadlines needs Bhaskar's redemption")
	var r: SimResult = w.execute(StoryCommands.AdvanceDialogue.new(1))
	assert_false(r.ok)
	assert_eq(r.error_key, &"ERR_STORY_CHOICE_LOCKED")
	w.profile.integrity = 30
	w.story.flags["patil_redeemed"] = 1
	vm = StoryViews.dialogue_vm(w)
	assert_true(bool((vm["choices"][1] as Dictionary)["enabled"]))
	assert_true(bool((vm["choices"][2] as Dictionary)["enabled"]))
	var ev: Array[SimEvent] = _talk(w, {"ch6_final": 1})
	assert_true(_has(ev, &"campaign_ended"))
	assert_eq(w.story.ending, "independent")
	var e: Dictionary = StoryViews.ending_vm(w)
	assert_true(bool(e["ended"]))
	assert_gt((e["body_keys"] as Array).size(), 2, "epilogue paragraphs by flags")


func _talk_until_choice(w: SimWorld) -> void:
	var guard: int = 0
	while not w.story.dialogue.is_empty() and (w.story.current_node().get("choices", []) as Array).is_empty() and guard < 20:
		guard += 1
		w.execute(StoryCommands.AdvanceDialogue.new(-1))


func test_hours_policy_branches_sandys_night_run() -> void:
	for policy: StringName in [&"legal", &"extended"]:
		var w: SimWorld = _career(50)
		_talk(w)
		w.business.hours_policy = policy
		w.story._queue_dialogue(w, "ch4_night")
		var cash0: int = w.ledger.balance(&"cash")
		_talk(w)
		if policy == &"extended":
			assert_eq(w.story.flag("sandy_accident"), 1, "extended hours: the accident")
			assert_lt(w.ledger.balance(&"cash"), cash0, "the damaged load costs money")
		else:
			assert_eq(w.story.flag("sandy_praised"), 1, "legal hours: Sandy praised")
			assert_eq(w.story.flag("sandy_accident"), 0)


func test_story_driver_joins_only_a_registered_company() -> void:
	var w: SimWorld = _career(60)
	_talk(w)
	w.story._effect(w, {"story_driver": "sandy"})
	assert_eq(w.business.drivers.size(), 0, "no company, no employee")
	w.business.registered = true
	var ev: Array[SimEvent] = w.story._effect(w, {"story_driver": "sandy"})
	assert_true(_has(ev, &"driver_hired"))
	assert_eq(w.business.drivers.size(), 1)
	w.story._effect(w, {"story_driver": "sandy"})
	assert_eq(w.business.drivers.size(), 1, "Sandy joins once")


func test_story_site_contract_and_objective_progress() -> void:
	var w: SimWorld = _career(70)
	_talk(w)
	_complete(w, ["ch1_pehla_load", "ch1_mandi_rules"])
	_talk(w)
	assert_eq(w.story.quest_state(&"ch1_sugar_season"), StoryState.ACTIVE)
	var cane: Contract = null
	for c: Contract in w.contracts.offers(&"yedshi"):
		if c.has_tag(&"sugar_cane"):
			cane = c
	assert_not_null(cane, "Shinde Kaka's cane waits at Yedshi")
	if cane == null:
		return
	assert_true(w.story.advances_quest(cane), "the board marks it")
	assert_true(bool(ContractViews.card(w, cane)["quest"]), "card view-model carries the mark")
	assert_eq(cane.cargo, &"sugarcane")
	var t: FleetTruck = w.fleet.active()
	assert_true(w.execute(ContractCommands.AcceptContract.new(cane.id, t.id)).ok)
	assert_true(bool(ContractAutopilot.run(w, cane.id)["ok"]))
	assert_eq(w.story.quest_state(&"ch1_sugar_season"), StoryState.COMPLETED)


func test_messages_arrive_unread_and_read_all() -> void:
	var w: SimWorld = _career(80)
	_talk(w)
	var ev: Array[SimEvent] = w.story._effect(w, {"message": "ch3_client"})
	assert_true(_has(ev, &"message_received"))
	assert_eq(w.story.unread_messages(), 1)
	var vm: Array[Dictionary] = StoryViews.messages_vm(w)
	assert_eq(vm.size(), 1)
	assert_eq(StringName(vm[0]["from_key"]), &"DLG_SPEAKER_DATTA")
	assert_true(w.execute(StoryCommands.ReadMessages.new()).ok)
	assert_eq(w.story.unread_messages(), 0)


# --- world events --------------------------------------------------------------------

func test_world_event_raises_pay_changes_weather_and_ends() -> void:
	var w: SimWorld = _career(90)
	var base: float = w.events.pay_mul(&"desh")
	w.story._effect(w, {"world_event": "monsoon_flood_desh"})
	assert_true(w.events.active.has("monsoon_flood_desh"))
	assert_gt(w.events.pay_mul(&"desh"), base, "relief pays more in Desh")
	assert_eq(w.events.pay_mul(&"vidarbha"), base, "other regions untouched")
	assert_lt(w.events.board_mul(&"desh"), 1.0, "thinner boards")
	assert_eq(StoryViews.world_events_vm(w).size(), 1, "news lists it")
	for h: int in 24 * 6:
		w.tick(SimClock.SECONDS_PER_HOUR)
	assert_false(w.events.active.has("monsoon_flood_desh"), "the flood recedes")


func test_fuel_shock_raises_diesel_price() -> void:
	var w: SimWorld = _career(91)
	var p0: int = w.economy.diesel_paise(&"marathwada")
	w.story._effect(w, {"world_event": "fuel_shock"})
	assert_gt(w.economy.diesel_paise(&"marathwada"), p0)


func test_story_state_survives_save_and_load() -> void:
	var w: SimWorld = _career(100)
	_talk(w)
	w.story._effect(w, {"world_event": "diwali_rush"})
	w.story._effect(w, {"message": "ch3_client"})
	w.story._effect(w, {"rel": {"anwar": 7}})
	w.profile.integrity = 12
	var w2: SimWorld = SimWorld.deserialize(w.serialize())
	assert_eq(w2.state_hash(), w.state_hash(), "round trip")
	assert_true(w2.events.active.has("diwali_rush"))
	assert_eq(w2.story.rel_of("anwar"), 7)
	assert_eq(w2.story.unread_messages(), 1)
	assert_eq(w2.profile.integrity, 12)


func test_objective_matching_reads_bools_numbers_and_tags() -> void:
	assert_true(StoryRules.matches({"on_time": "true"}, {"on_time": true}))
	assert_false(StoryRules.matches({"on_time": "true"}, {"on_time": false}))
	assert_true(StoryRules.matches({"overloaded": "false"}, {"overloaded": false}))
	assert_true(StoryRules.matches({"tags": "sugar_cane"}, {"tags": ["story", "sugar_cane"]}))
	assert_true(StoryRules.matches({"place": "talegaon"}, {"place": &"talegaon"}))
	assert_false(StoryRules.matches({"place": "talegaon"}, {}))
	assert_true(StoryRules.at_least({"econ_km": 300}, {"econ_km": 312.5}))


## A story load is sized to the truck it is offered to, so a player who
## drives a mini truck can still finish the quest (it once had a 500 kg floor
## on a 1 t minimum payload: 800 kg relief kits for a 600 kg Chhota Sathi).
func test_story_load_fits_a_small_truck() -> void:
	var w: SimWorld = _career(90)
	_talk(w)
	var t: FleetTruck = w.fleet.active()
	t.model = &"chhota_sathi"
	var cap: float = t.build_spec(TruckCatalog.shared()).max_payload_kg()
	var c: Contract = w.story.spawn_story_contract(w, &"relief_pune")
	assert_not_null(c)
	if c == null:
		return
	assert_lte(float(c.weight_kg), cap, "the load fits (%d kg on %.0f kg)" % [c.weight_kg, cap])
	assert_gt(c.weight_kg, 0)
	assert_eq(ContractRules.truck_problem(c, t), {}, "nothing stops this truck taking it")


## A main-quest load never hangs on the body: the MalGaadi parcels (fragile)
## go on the starter's open body, and a half-body truck gets the boxed-goods
## fallback instead, which it can take.
func test_main_story_load_fits_any_goods_body() -> void:
	var w: SimWorld = _career(91)
	_talk(w)
	var t: FleetTruck = w.fleet.active()
	var c: Contract = w.story.spawn_story_contract(w, &"malgaadi_run")
	assert_eq(c.cargo, &"parcels", "the story's own cargo when the body takes it")
	t.body_id = &"half_body"
	c = w.story.spawn_story_contract(w, &"malgaadi_run")
	assert_eq(c.cargo, &"fmcg_pallets", "fallback cargo for a half body")
	assert_eq(ContractRules.truck_problem(c, t), {}, "nothing stops this truck taking it")


## A choice that costs money needs the cash: it is shown locked with the
## price, refused if picked, and opens once the player can pay. Paying takes
## exactly the price.
func test_costly_choice_needs_the_cash() -> void:
	var w: SimWorld = _career(95)
	_talk(w)
	var cash: int = w.ledger.balance(&"cash")
	w.execute(LedgerCommands.RecordExpense.new(&"food_rest", cash - 1000000, &"test_drain"))
	w.story._queue_dialogue(w, "ch5_kavita")
	_talk_until_choice(w)
	var vm: Dictionary = StoryViews.dialogue_vm(w)
	var own: Dictionary = (vm["choices"] as Array)[1]
	assert_true(bool(((vm["choices"] as Array)[0] as Dictionary)["enabled"]), "the free choice stays open")
	assert_false(bool(own["enabled"]), "₹2 lakh of software with ₹10,000 in hand")
	assert_eq(StringName(own["reason_key"]), &"STORY_REQ_CASH")
	assert_eq(int(((own["reason_args"] as Dictionary)["amount"] as Dictionary)["money"]), 20000000)
	var r: SimResult = w.execute(StoryCommands.AdvanceDialogue.new(1))
	assert_false(r.ok)
	assert_eq(r.error_key, &"ERR_STORY_CHOICE_LOCKED")
	w.ledger.post(&"cash", &"freight_income", 25000000, &"test", w.clock.game_seconds, &"FIN_MEMO_STORY_REWARD")
	var before: int = w.ledger.balance(&"cash")
	assert_true(bool((StoryViews.dialogue_vm(w)["choices"][1] as Dictionary)["enabled"]))
	_talk(w, {"ch5_kavita": 1})
	assert_eq(w.story.flag("own_systems"), 1)
	assert_eq(w.ledger.balance(&"cash"), before - 20000000, "the price is paid once")


## "Two Trucks": Anwar's sister LP 1109 is set aside at the dealer at a
## starter-like price when the quest starts; it is offered once, outlives the
## weekly stock refresh and a save, lists first, and buying it (any second
## truck) completes the quest.
func test_two_trucks_sets_aside_a_fair_truck() -> void:
	var w: SimWorld = _career(97)
	_talk(w)
	var ld: Dictionary = (StoryState.story_data()["story_listings"] as Dictionary)["anwar_lp1109"]
	var ev: Array[SimEvent] = w.story._activate(w, &"ch4_second_truck")
	assert_true(_has(ev, &"story_listing_added"))
	assert_eq(w.story.unread_messages() > 0, true, "Anwar's message")
	assert_true(w.story._effect(w, {"dealer_listing": "anwar_lp1109"}).is_empty(), "offered once")
	var cat: TruckCatalog = TruckCatalog.shared()
	w.fleet.refresh_listings(w, cat, &"dharashiv")
	w2_roundtrip(w)
	var rows: Array[Dictionary] = FleetViews.dealer_used_rows(w, cat, &"dharashiv")
	assert_true(bool(rows[0]["story"]), "the held truck lists first")
	assert_eq(StringName(rows[0]["model"]), &"lp1109")
	assert_eq(int(rows[0]["price"]), int(ld["price_inr"]) * 100)
	var held: int = 0
	for r: Dictionary in rows:
		held += 1 if bool(r["story"]) else 0
	assert_eq(held, 1, "still there after the refresh, once")
	w.ledger.post(&"cash", &"freight_income", 20000000, &"test", w.clock.game_seconds, &"FIN_MEMO_STORY_REWARD")
	var price: int = int(rows[0]["price"])
	var r2: SimResult = w.execute(FleetCommands.BuyUsedTruck.new(&"dharashiv", int(rows[0]["listing"]), FleetPricing.min_down_paise(cat, price, true), 36))
	assert_true(r2.ok, "bought at the held price: %s" % [r2.error_key])
	assert_eq(w.fleet.trucks.size(), 2)
	w.execute(StoryCommands.AdvanceDialogue.new(-1))
	_talk(w)
	assert_eq(w.story.quest_state(&"ch4_second_truck"), StoryState.COMPLETED)


func w2_roundtrip(w: SimWorld) -> void:
	var w2: SimWorld = SimWorld.deserialize(w.serialize())
	assert_eq(w2.state_hash(), w.state_hash(), "story listing survives a save")
	var found: bool = false
	for it: Variant in w2.fleet.dealer_listings(&"dharashiv"):
		found = found or String((it as Dictionary).get("story", "")) == "anwar_lp1109"
	assert_true(found)
