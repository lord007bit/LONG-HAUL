extends GutTest
## Stage 5 fleet macro simulation: trips earn money only by being simulated,
## costs and fuel are booked per leg, results are repeatable and threaded
## stepping equals serial stepping, and a save mid-trip resumes identically.


func after_each() -> void:
	FleetSim.use_threads = true


func _run_hours(w: SimWorld, hours: int) -> void:
	for i: int in hours:
		w.tick(SimClock.SECONDS_PER_HOUR)


func _income(w: SimWorld) -> int:
	return int(w.ledger.day_pl(0, w.clock.day())["income"])


# --- acceptance: no income without a simulated trip -----------------------------

func test_no_income_without_simulated_trips() -> void:
	var w: SimWorld = FleetFixture.company()
	for i: int in 4:
		var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", FleetFixture.PLACES[i])
		FleetFixture.add_driver(w, t, 6)
	w.business.auto_dispatch = false
	_run_hours(w, 24 * 8)
	assert_eq(_income(w), 0, "idle trucks with drivers never earn")
	assert_eq(w.ledger.balance(&"freight_income"), 0)
	# One simulated trip: income appears only once that trip delivers.
	var t0: FleetTruck = w.fleet.truck(w.fleet.truck_ids()[1])
	var trip: FleetTrip = FleetFixture.start(w, t0, w.business.driver_for_truck(t0.id), FleetFixture.contract(w, t0.location, &"pune", 5000))
	var paid_before_delivery: int = 0
	for h: int in 120:
		w.tick(SimClock.SECONDS_PER_HOUR)
		if trip.delivered_at < 0:
			paid_before_delivery = maxi(paid_before_delivery, w.ledger.balance(&"freight_income"))
		if w.business.trips.is_empty():
			break
	assert_eq(paid_before_delivery, 0, "no freight income before delivery")
	assert_gt(w.ledger.balance(&"freight_income"), 0, "delivered trip earns")
	assert_eq(w.business.history.size(), 1)
	assert_eq(w.ledger.balance(&"freight_income"), int(w.business.history[0]["payment"]))


func test_freight_postings_always_carry_a_trip_cause() -> void:
	var w: SimWorld = FleetFixture.busy_company(6)
	_run_hours(w, 72)
	var carried: Dictionary = {}
	for h: Dictionary in w.business.history:
		carried[StringName(h["contract"])] = true
	var n: int = 0
	for lp: LedgerPosting in w.ledger.postings():
		if lp.credit_account == &"freight_income":
			n += 1
			assert_true(carried.has(lp.cause_id), "freight income from a simulated trip: %s" % lp.cause_id)
	assert_gt(n, 0)


# --- trip outcomes, costs and fuel ----------------------------------------------

func test_trip_books_fuel_tolls_salary_and_reconciles() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 6)
	var c: Contract = FleetFixture.contract(w, &"dharashiv", &"pune", 6000)
	var est: Dictionary = FleetSim.estimate(w, t, d, c)
	var trip: FleetTrip = FleetFixture.start(w, t, d, c)
	_run_hours(w, 96)
	assert_true(w.business.trips.is_empty(), "trip finished")
	var h: Dictionary = w.business.history[0]
	assert_gt(int(h["fuel"]), 0)
	assert_gt(int(h["tolls"]), 0)
	assert_gt(float(h["km"]), 200.0)
	# Fuel litres within 8 % of the estimate (same route model, driver skill).
	assert_almost_eq(float(h["fuel_l"]), float(est["fuel_l"]), float(est["fuel_l"]) * 0.08 + 1.0)
	# Fuel paid = litres x regional diesel within rounding (no depot discount here).
	var price: float = float(w.economy.diesel_paise(&"marathwada"))
	assert_almost_eq(float(h["fuel"]) / float(h["fuel_l"]), price, price * 0.15)
	assert_eq(w.ledger.reconcile(), [] as Array[StringName])
	assert_eq(w.ledger.trial_balance_difference(), 0)
	var by: Dictionary = w.ledger.day_pl(0, w.clock.day(), &"truck", t.id)["by_account"]
	assert_eq(int(by.get(&"fuel", 0)), int(h["fuel"]))
	assert_eq(int(by.get(&"tolls", 0)), int(h["tolls"]))
	assert_eq(trip.truck, t.id)
	assert_eq(d.status, Driver.IDLE)
	assert_eq(d.trips, 1)
	assert_eq(t.location, &"pune", "without a home depot the truck waits at the destination")



## Stage 6 (A1): per-km running upkeep, booked as maintenance on each leg.
func test_running_upkeep_per_km_by_class_care_and_workshop() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var big: FleetTruck = FleetFixture.add_truck(w, &"signa_3523", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 6)
	d.care = 0.5
	var rates: Dictionary = FleetSim.cfg()["upkeep_inr_per_km"]
	var base: int = FleetSim.upkeep_paise(t, d, 100.0)
	assert_eq(base, roundi(100.0 * float(rates[String(FleetSim.truck_class(t))]) * 100.0), "class rate × km at average care")
	assert_gt(FleetSim.upkeep_paise(big, d, 100.0), base, "a heavier, more-axled truck costs more per km")
	d.care = 1.0
	assert_almost_eq(float(FleetSim.upkeep_paise(t, d, 100.0)), float(base) * 0.85, 2.0, "a careful driver: about 15 % less")
	d.care = 0.0
	assert_almost_eq(float(FleetSim.upkeep_paise(t, d, 100.0)), float(base) * 1.15, 2.0, "a careless one: about 15 % more")
	d.care = 0.5
	assert_almost_eq(float(FleetSim.upkeep_paise(t, d, 100.0, 3)), float(base) * 0.76, 2.0, "tier-3 depot workshop: 24 % off")
	# A real trip books it under maintenance with the truck dimension.
	var c: Contract = FleetFixture.contract(w, &"dharashiv", &"pune", 6000)
	var maint0: int = w.ledger.balance(&"maintenance")
	FleetFixture.start(w, t, d, c)
	_run_hours(w, 96)
	var h: Dictionary = w.business.history[0]
	var by: Dictionary = w.ledger.day_pl(0, w.clock.day(), &"truck", t.id)["by_account"]
	assert_gte(int(by.get(&"maintenance", 0)), roundi(float(h["km"]) * float(rates[String(FleetSim.truck_class(t))]) * 100.0 * 0.95),
		"upkeep for every km driven")
	assert_eq(int(h["repairs"]), w.ledger.balance(&"maintenance") - maint0, "trip shows it in repairs")
	assert_eq(w.ledger.trial_balance_difference(), 0)


func test_estimate_matches_simulated_trip_time() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"solapur")
	var d: Driver = FleetFixture.add_driver(w, t, 6)
	var c: Contract = FleetFixture.contract(w, &"solapur", &"nashik", 6000, 96.0)
	var est: Dictionary = FleetSim.estimate(w, t, d, c)
	var trip: FleetTrip = FleetFixture.start(w, t, d, c)
	_run_hours(w, 150)
	var h: Dictionary = w.business.history[0]
	var took_h: float = float(int(h["finished"]) - int(h["started"])) / 3600.0
	var incident_h: float = 0.0
	for inc: Dictionary in trip.incidents:
		incident_h += float(inc.get("minutes", 0)) / 60.0 + float(inc.get("hours", 0.0))
	assert_almost_eq(took_h - incident_h, float(est["hours"]), float(est["hours"]) * 0.2 + 2.0,
		"estimate %.1f h, simulated %.1f h (incidents %.1f h)" % [est["hours"], took_h, incident_h])


func test_hours_policy_forces_rests() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"nagpur")
	var d: Driver = FleetFixture.add_driver(w, t, 6)
	var c: Contract = FleetFixture.contract(w, &"nagpur", &"pune", 6000, 120.0)
	var trip: FleetTrip = FleetFixture.start(w, t, d, c)
	var max_today: int = 0
	var max_cont: int = 0
	for i: int in 200:
		w.tick(SimClock.SECONDS_PER_HOUR)
		max_today = maxi(max_today, d.drive_today_s)
		max_cont = maxi(max_cont, d.drive_cont_s)
		if w.business.trips.is_empty():
			break
	var pol: Dictionary = BusinessRules.hours_policy(w)
	assert_lte(max_cont, int(float(pol["cont_h"]) * 3600.0) + 1)
	assert_lte(max_today, int(float(pol["daily_h"]) * 3600.0) + 1)
	assert_gt(trip.rest_paise, 0, "a long trip pays for food and rest")


func test_driver_skill_saves_fuel() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var c: Contract = FleetFixture.contract(w, &"dharashiv", &"pune", 6000)
	var rookie: Driver = FleetFixture.add_driver(w, t, 1)
	rookie.fuel_eff = 0.2
	var a: float = float(FleetSim.estimate(w, t, rookie, c)["fuel_l"])
	rookie.fuel_eff = 0.95
	var b: float = float(FleetSim.estimate(w, t, rookie, c)["fuel_l"])
	assert_lt(b, a * 0.97, "an economical driver burns less diesel")


func test_empty_leg_and_return_are_planned() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"latur")
	var d: Driver = FleetFixture.add_driver(w, t, 6)
	var legs: Array[Dictionary] = FleetSim.plan_contract(w, t, d, FleetFixture.contract(w, &"solapur", &"pune", 6000))
	assert_eq(StringName(legs[0]["kind"]), FleetTrip.LEG_EMPTY)
	assert_eq(StringName(legs[0]["from"]), &"latur")
	assert_eq(StringName(legs[1]["kind"]), FleetTrip.LEG_LOADED)
	assert_eq(StringName(legs[legs.size() - 1]["to"]), &"pune", "no home depot: no return leg")


# --- determinism ------------------------------------------------------------------

func test_repeatable_runs() -> void:
	var a: SimWorld = FleetFixture.busy_company(30, 99)
	var b: SimWorld = FleetFixture.busy_company(30, 99)
	_run_hours(a, 60)
	_run_hours(b, 60)
	assert_eq(a.state_hash(), b.state_hash())
	assert_eq(a.ledger.balance(&"cash"), b.ledger.balance(&"cash"))


func test_threaded_equals_serial() -> void:
	FleetSim.use_threads = true
	var a: SimWorld = FleetFixture.busy_company(48, 7)
	_run_hours(a, 48)
	FleetSim.use_threads = false
	var b: SimWorld = FleetFixture.busy_company(48, 7)
	_run_hours(b, 48)
	assert_gte(FleetSim.THREAD_MIN_TRIPS, 1)
	assert_eq(a.state_hash(), b.state_hash(), "WorkerThreadPool stepping is identical to serial")
	assert_eq(a.business.history.size(), b.business.history.size())


func test_save_mid_trip_resumes_identically() -> void:
	var a: SimWorld = FleetFixture.busy_company(12, 31)
	_run_hours(a, 17)
	var codec: SaveCodec = SaveCodec.new()
	var r: Dictionary = codec.decode(codec.encode(a.serialize()))
	assert_true(r["ok"])
	var b: SimWorld = SimWorld.deserialize(r["payload"])
	assert_eq(b.state_hash(), a.state_hash(), "round trip")
	assert_eq(b.business.trips.size(), a.business.trips.size())
	_run_hours(a, 40)
	_run_hours(b, 40)
	assert_eq(b.state_hash(), a.state_hash(), "resumed run equals the continuous run")


func test_routine_hours_emit_no_events() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 6)
	FleetFixture.start(w, t, d, FleetFixture.contract(w, &"dharashiv", &"latur", 6000))
	var ev: Array[SimEvent] = FleetSim.hourly(w)
	assert_eq(ev.size(), 0, "progress alone is silent")


# --- dispatch commands ---------------------------------------------------------------

func test_dispatch_from_board_and_player_cannot_reuse_truck() -> void:
	var w: SimWorld = FleetFixture.company()
	var tid: StringName = w.fleet.active_truck
	var d: Driver = FleetFixture.add_driver(w, w.fleet.truck(tid), 4)
	w.execute(ContractCommands.OpenJobBoard.new(&"dharashiv"))
	var pick: StringName = &""
	for o: Dictionary in BusinessViews.dispatch_offers(w, &"dharashiv", tid, d.id):
		if bool(o["ok"]):
			pick = o["id"]
			break
	assert_ne(pick, &"", "an offer fits the starter truck")
	var r: SimResult = w.execute(BusinessCommands.DispatchContract.new(pick, tid, d.id))
	assert_true(r.ok, str(r.error_key))
	assert_null(w.contracts.find_offer(pick), "removed from the board")
	assert_not_null(w.business.trip_for_truck(tid))
	var again: SimResult = w.execute(BusinessCommands.DispatchContract.new(pick, tid, d.id))
	assert_false(again.ok)
	w.execute(ContractCommands.OpenJobBoard.new(&"dharashiv"))
	var offers: Array[Contract] = w.contracts.offers(&"dharashiv")
	if not offers.is_empty():
		var acc: SimResult = w.execute(ContractCommands.AcceptContract.new(offers[0].id, tid))
		assert_false(acc.ok, "a truck on a fleet trip cannot take a player job")


func test_unregistered_company_cannot_dispatch() -> void:
	var w: SimWorld = SimWorld.new(5, 6 * SimClock.SECONDS_PER_HOUR)
	w.execute(FleetCommands.SetupStarterCareer.new())
	var t: FleetTruck = w.fleet.active()
	var d: Driver = Driver.new()
	d.id = &"driver.x"
	var c: Contract = FleetFixture.contract(w, &"dharashiv", &"pune", 4000)
	assert_eq(StringName(FleetSim.dispatch_problem(w, c, t, d)["key"]), &"ERR_BIZ_NOT_REGISTERED")


func test_auto_dispatch_keeps_idle_trucks_busy() -> void:
	var w: SimWorld = FleetFixture.company()
	w.profile.skills[&"fleet_management"] = 2
	for i: int in 3:
		var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
		FleetFixture.add_driver(w, t, 5)
	w.execute(BusinessCommands.SetDispatchRules.new(true))
	_run_hours(w, 24 * 3)
	assert_gt(w.business.history.size() + w.business.trips.size(), 0, "dispatch rules start trips")


# --- trucks leaving the fleet mid-trip -------------------------------------------

func test_truck_on_a_trip_cannot_be_sold() -> void:
	var w: SimWorld = FleetFixture.busy_company(2)
	var tid: StringName = w.business.trips[w.business.trip_ids()[0]].truck
	var r: SimResult = w.execute(FleetCommands.SellTruck.new(tid))
	assert_false(r.ok)
	assert_eq(String(r.error_key), "ERR_BIZ_TRUCK_BUSY")
	assert_not_null(w.fleet.truck(tid), "truck still in the fleet")


func test_repossession_aborts_the_trip() -> void:
	var w: SimWorld = FleetFixture.busy_company(2)
	_run_hours(w, 3)
	var trip: FleetTrip = w.business.trips[w.business.trip_ids()[0]]
	var tid: StringName = trip.truck
	var cid: StringName = trip.contract
	var d: Driver = w.business.driver_for_truck(tid)
	w.fleet.dispose(w, w.fleet.truck(tid), 0, true)
	assert_null(w.fleet.truck(tid), "truck gone")
	assert_null(w.business.trip_for_truck(tid), "trip removed with the truck")
	assert_false(w.business.contracts.has(cid), "its contract is dropped")
	assert_eq(d.status, Driver.IDLE, "driver is free again")
	assert_eq(d.truck, &"", "driver no longer assigned to the gone truck")
	assert_eq(w.ledger.trial_balance_difference(), 0)
	# The rest of the company keeps running without errors.
	_run_hours(w, 48)
	assert_eq(w.ledger.trial_balance_difference(), 0)


# --- dispatch realism ------------------------------------------------------------

func test_estimate_counts_hours_already_driven() -> void:
	var w: SimWorld = FleetFixture.company()
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 6)
	_run_hours(w, 24)   # clock well past the start (off-duty times are absolute)
	var c: Contract = FleetFixture.contract(w, &"dharashiv", &"pune", 5000)
	var fresh: float = float(FleetSim.estimate(w, t, d, c)["hours"])
	# Just back from a long day at the wheel: the first rest comes sooner.
	d.drive_today_s = 7 * 3600
	d.drive_day = w.clock.game_seconds
	var tired: float = float(FleetSim.estimate(w, t, d, c)["hours"])
	assert_gt(tired, fresh, "a driver with 7 h on the clock needs a rest on the way")
	# A night off (>= rest_h) resets the clock again.
	d.drive_day = w.clock.game_seconds - 10 * 3600
	assert_almost_eq(float(FleetSim.estimate(w, t, d, c)["hours"]), fresh, 0.05, "rested driver is fresh")


func test_idle_truck_repositions_to_a_busier_board() -> void:
	var w: SimWorld = FleetFixture.company()
	w.clock.game_seconds += 2 * SimClock.SECONDS_PER_DAY   # idle times below must stay >= 0
	w.profile.skills[&"fleet_management"] = 2
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"jalgaon")
	var d: Driver = FleetFixture.add_driver(w, t, 5)
	# Nothing at Jalgaon fits (its cotton loads are all beyond tier/distance).
	# (A full board of 60 t loads, so the refresh does not top it up.)
	var junk: Array = []
	for i: int in ContractGenerator.board_size(w.profile):
		junk.append(FleetFixture.contract(w, &"jalgaon", &"nagpur", 60000))
	w.contracts.boards[&"jalgaon"] = {"day": w.clock.day(), "offers": junk}
	d.drive_day = w.clock.game_seconds - 13 * 3600
	var near: StringName = FleetSim.reposition_target(w, t, d, &"jalgaon")
	if near != &"":
		assert_true(ContractRoutes.econ_km(&"jalgaon", near) <= int(FleetSim.cfg()["reposition_max_km"]), "short idle: nearby boards only")
	# Stuck a full day: the truck looks further afield and finds work.
	d.drive_day = w.clock.game_seconds - int(float(FleetSim.cfg()["reposition_far_after_h"]) + 1.0) * 3600
	var to: StringName = FleetSim.reposition_target(w, t, d, &"jalgaon")
	assert_ne(to, &"", "a board within range has more jobs for this truck")
	assert_true(ContractRoutes.econ_km(&"jalgaon", to) <= int(FleetSim.cfg()["reposition_far_km"]))
	assert_eq(t.location, &"jalgaon", "the search is a pure query")


func test_nearby_boards_start_home_nearest_first_within_range() -> void:
	var lim: int = int(FleetSim.cfg()["auto_dispatch_board_km"])
	for place: StringName in [&"dharashiv", &"pune", &"nagpur"]:
		var b: Array[StringName] = FleetSim.nearby_boards(place)
		assert_eq(b[0], place, "the truck's own town first")
		var last: int = 0
		for i: int in range(1, b.size()):
			var km: int = ContractRoutes.econ_km(place, b[i])
			assert_true(km > 0 and km <= lim, "%s within the board radius" % b[i])
			assert_true(km >= last, "nearest first")
			last = km
	assert_true(FleetSim.nearby_boards(&"dharashiv").size() > 1, "Dharashiv sees neighbouring boards")


func test_duty_state_previews_off_duty_recovery_without_mutating() -> void:
	var w: SimWorld = FleetFixture.company()
	w.clock.game_seconds += SimClock.SECONDS_PER_DAY
	var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109", &"dharashiv")
	var d: Driver = FleetFixture.add_driver(w, t, 5)
	d.drive_today_s = 6 * 3600
	d.fatigue = 50.0
	d.drive_day = w.clock.game_seconds - 2 * 3600
	var s: Vector2 = FleetSim.duty_state(w, d)
	assert_almost_eq(s.x, 6.0, 0.001, "short break: today's hours still count")
	assert_lt(s.y, 50.0, "fatigue recovers while idle")
	d.drive_day = w.clock.game_seconds - int(float(FleetSim.cfg()["rest_h"]) + 1.0) * 3600
	var s2: Vector2 = FleetSim.duty_state(w, d)
	assert_eq(s2.x, 0.0, "a full rest resets the day")
	assert_true(s2.y <= s.y)
	assert_eq(d.drive_today_s, 6 * 3600, "read-only preview")
	assert_eq(d.fatigue, 50.0)
	# The preview matches what recover_off_duty then applies.
	FleetSim.recover_off_duty(w, d)
	assert_almost_eq(float(d.drive_today_s) / 3600.0, s2.x, 0.001)
	assert_almost_eq(d.fatigue, s2.y, 0.001)
