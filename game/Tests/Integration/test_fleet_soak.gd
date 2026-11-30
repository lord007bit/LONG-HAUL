extends GutTest
## Headless soak (testing-strategy §3 "Soak", Stage 5): a company running
## on dispatch rules is ticked exactly as SimHost ticks it (10 Hz, ×20 game
## time) for two real hours of play, then for 30 further game days in
## hourly steps. Checks: no growth in live objects, bounded histories and
## alerts, the ledger reconciles to the paisa throughout, the company keeps
## trading, and a save at the end reloads to the same state.

const HOST_TICKS: int = 2 * 3600 * 10          # two real hours at SimHost's TICK_HZ
const GAME_S_PER_TICK: int = 2                  # TIME_SCALE 20 / TICK_HZ 10
const TRUCKS: int = 40
## Operating-cost accounts (as tools/balance/fleet_probe.gd).
const COSTS: Array[StringName] = [&"fuel", &"salaries", &"tolls", &"maintenance", &"food_rest", &"insurance", &"fines",
	&"depot_costs", &"fees", &"interest", &"business_tax", &"training"]


func _company() -> SimWorld:
	var w: SimWorld = FleetFixture.company(777, 2_000_000_000)
	w.profile.skills[&"fleet_management"] = 2
	for i: int in TRUCKS:
		var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109" if i % 4 != 0 else &"signa_3523", FleetFixture.PLACES[i % FleetFixture.PLACES.size()])
		FleetFixture.add_driver(w, t, 2 + i % 10)
	FleetFixture.staff_office(w, 40)
	w.execute(BusinessCommands.SetDispatchRules.new(true))
	return w


## Objects held by bounded stores: route caches (≤ place pairs), the event
## log (capped) and contract history (capped).
func _cached(w: SimWorld) -> int:
	return ContractRoutes._cache.size() + w.event_log.size() + w.contracts.history.size()


func test_two_hour_soak_and_thirty_days() -> void:
	assert_eq(SimHost.TIME_SCALE / SimHost.TICK_HZ, GAME_S_PER_TICK, "soak cadence matches the live game")
	var w: SimWorld = _company()
	# Warm up one game day so caches, boards and routes exist.
	for i: int in 24:
		w.tick(SimClock.SECONDS_PER_HOUR)
	var objects0: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var postings0: int = w.ledger.posting_count()
	var t0: int = Time.get_ticks_msec()
	for i: int in HOST_TICKS:
		w.tick(GAME_S_PER_TICK)
	var host_ms: int = Time.get_ticks_msec() - t0
	assert_eq(w.ledger.trial_balance_difference(), 0)
	assert_eq(w.ledger.reconcile(), [] as Array[StringName])
	var delivered_a: int = int(w.business.kpi_value("trips"))
	var mid_obj: int = 0
	var mid_post: int = 0
	var cost0: Dictionary = {}
	for acc: StringName in COSTS + [&"cash"] as Array[StringName]:
		cost0[acc] = w.ledger.balance(acc)
	for d: int in 30:
		for h: int in 24:
			w.tick(SimClock.SECONDS_PER_HOUR)
		assert_eq(w.ledger.trial_balance_difference(), 0, "day %d balanced" % d)
		if d == 14:
			mid_obj = int(Performance.get_monitor(Performance.OBJECT_COUNT))
			mid_post = w.ledger.posting_count() + _cached(w)
	var delivered_b: int = int(w.business.kpi_value("trips"))
	# Stage 6 A1: fleet maintenance is 10–15 % of operating cost (business-
	# economy §10 rule of thumb; 8–17 % allowed for seed noise) and the
	# company still makes money.
	var total: int = 0
	for acc2: StringName in COSTS:
		total += w.ledger.balance(acc2) - int(cost0[acc2])
	var maint: float = 100.0 * float(w.ledger.balance(&"maintenance") - int(cost0[&"maintenance"])) / float(maxi(total, 1))
	gut.p("soak: maintenance %.1f %% of operating cost, cash %+d INR over 30 days" % [maint, (w.ledger.balance(&"cash") - int(cost0[&"cash"])) / 100])
	assert_between(maint, 8.0, 17.0, "maintenance share of fleet operating cost")
	assert_gt(w.ledger.balance(&"cash"), int(cost0[&"cash"]), "the fleet is profitable")
	var objects1: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	gut.p("soak: %d host ticks in %d ms; trips %d -> %d; objects %d -> %d; postings %d; history %d; alerts %d" % [HOST_TICKS, host_ms,
		delivered_a, delivered_b, objects0, objects1, w.ledger.posting_count(), w.business.history.size(), w.business.alerts.size()])
	assert_gt(delivered_b, delivered_a + TRUCKS, "the company keeps trading")
	assert_lte(w.business.history.size(), int(BusinessData.shared().fleet()["history_limit"]))
	assert_lte(w.business.alerts.size(), 30)
	# Ledger postings are kept by design (one object each); everything else
	# must stay flat.
	var growth: int = (objects1 - objects0) - (w.ledger.posting_count() - postings0)
	var late: int = (objects1 - mid_obj) - (w.ledger.posting_count() + _cached(w) - mid_post)
	gut.p("soak: object growth excluding ledger postings: %d overall, %d over the last 15 days" % [growth, late])
	assert_lt(late, 40, "no unbounded object growth once caches are warm")
	assert_lte(w.event_log.size(), 500)
	assert_eq(w.ledger.reconcile(), [] as Array[StringName])
	assert_lte(w.business.trips.size(), w.fleet.trucks.size())
	for id: StringName in w.business.trip_ids():
		var trip: FleetTrip = w.business.trip(id)
		assert_lt(w.clock.game_seconds - trip.started_at, 12 * SimClock.SECONDS_PER_DAY, "no trip stuck forever")
	var codec: SaveCodec = SaveCodec.new()
	var r: Dictionary = codec.decode(codec.encode(w.serialize()))
	assert_true(r["ok"])
	assert_eq(SimWorld.deserialize(r["payload"]).state_hash(), w.state_hash())
