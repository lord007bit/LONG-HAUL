extends GutTest
## Stage 4 integration: new career -> job board -> accept -> autopilot
## (empty run, pickup, loaded legs, fuel, tolls, rest) -> payment + XP, and
## the same seed + commands reproduce the same state hash.


func _career(seed_value: int) -> SimWorld:
	var w: SimWorld = SimWorld.new(seed_value)
	assert_true(w.execute(FleetCommands.SetupStarterCareer.new()).ok)
	w.execute(StoryCommands.StartStory.new())
	return w


## First eligible offer on the Dharashiv board.
func _first_eligible(w: SimWorld) -> Contract:
	var r: SimResult = w.execute(ContractCommands.OpenJobBoard.new(&"dharashiv"))
	assert_true(r.ok, "board opens")
	for c: Contract in w.contracts.offers(&"dharashiv"):
		if ContractRules.eligibility(w, c, w.fleet.active()).is_empty():
			return c
	return null


func _run_one(seed_value: int) -> Dictionary:
	var w: SimWorld = _career(seed_value)
	var c: Contract = _first_eligible(w)
	assert_not_null(c, "the starter truck has at least one job on day 0")
	if c == null:
		return {}
	var cash0: int = w.ledger.balance(&"cash")
	var xp0: int = w.profile.xp_total
	var r: SimResult = w.execute(ContractCommands.AcceptContract.new(c.id))
	assert_true(r.ok, "accept: %s" % r.error_key)
	var s: Dictionary = ContractAutopilot.run(w, c.id)
	return {"w": w, "c": c, "s": s, "cash0": cash0, "xp0": xp0}


func test_accept_autopilot_deliver_pays_and_awards_xp() -> void:
	var o: Dictionary = _run_one(4242)
	if o.is_empty():
		return
	var w: SimWorld = o["w"]
	var c: Contract = o["c"]
	var s: Dictionary = o["s"]
	assert_true(bool(s["ok"]), "autopilot delivered: %s" % s.get("error", ""))
	assert_gt(int(s.get("payment", 0)), 0, "freight paid")
	assert_gt(int(s.get("xp", 0)), 0, "delivery XP")
	assert_eq(w.profile.xp_total - int(o["xp0"]) >= int(s["xp"]), true, "XP reached the profile")
	assert_eq(w.ledger.balance(&"freight_income") < 0 or w.ledger.balance(&"freight_income") > 0, true, "freight income posted")
	assert_null(w.contracts.get_active(c.id), "contract settled")
	assert_eq(w.fleet.truck(c.truck).location, c.dest_place, "truck ends at the destination")
	assert_gt(float(s["km"]), 0.0)
	assert_eq(w.profile.stat("deliveries"), 1.0)
	assert_true(w.profile.background_locked, "background locks after the first contract")
	var found: bool = false
	for e: SimEvent in s["events"]:
		found = found or e.type == &"contract_completed"
	assert_true(found, "contract_completed event emitted")


func test_same_seed_same_commands_same_hash() -> void:
	var a: Dictionary = _run_one(777)
	var b: Dictionary = _run_one(777)
	if a.is_empty() or b.is_empty():
		return
	assert_eq((a["w"] as SimWorld).state_hash(), (b["w"] as SimWorld).state_hash())


func test_save_load_mid_contract_round_trips() -> void:
	var w: SimWorld = _career(99)
	var c: Contract = _first_eligible(w)
	if c == null:
		fail_test("no eligible job")
		return
	assert_true(w.execute(ContractCommands.AcceptContract.new(c.id)).ok)
	var codec: SaveCodec = SaveCodec.new()
	var d: Dictionary = codec.decode(codec.encode(w.serialize()))
	assert_true(bool(d["ok"]))
	var w2: SimWorld = SimWorld.deserialize(d["payload"])
	assert_eq(w2.state_hash(), w.state_hash())
	var s1: Dictionary = ContractAutopilot.run(w, c.id)
	var s2: Dictionary = ContractAutopilot.run(w2, c.id)
	assert_eq(int(s1.get("payment", -1)), int(s2.get("payment", -2)))
	assert_eq(w2.state_hash(), w.state_hash(), "loaded world continues identically")
