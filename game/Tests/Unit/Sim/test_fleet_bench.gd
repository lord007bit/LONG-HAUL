extends GutTest
## 500-truck fleet benchmark (performance-strategy, Stage 5 acceptance):
## one game hour of the macro fleet step (all trips advanced, outcomes
## applied) must cost ≤ 50 ms, and the business view-models the screens read
## must build in < 16 ms. Timed here, outside the Sim (Sim code never reads
## the wall clock).

const TRUCKS: int = 500
const HOUR_BUDGET_MS: float = 50.0
const VIEW_BUDGET_MS: float = 16.0

var _w: SimWorld


func before_all() -> void:
	_w = FleetFixture.busy_company(TRUCKS, 2026)


func after_all() -> void:
	_w = null
	FleetSim.use_threads = true


func test_500_trucks_one_game_hour_within_budget() -> void:
	assert_eq(_w.business.trips.size(), TRUCKS)
	var worst: float = 0.0
	var total: float = 0.0
	var hours: int = 12
	for h: int in hours:
		_w.clock.game_seconds += SimClock.SECONDS_PER_HOUR
		var t0: int = Time.get_ticks_usec()
		FleetSim.hourly(_w)
		var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		worst = maxf(worst, ms)
		total += ms
	var mean: float = total / float(hours)
	gut.p("fleet step, %d trucks: mean %.2f ms, worst %.2f ms per game hour (threads %s, %d trips last)" % [TRUCKS, mean, worst,
		FleetSim.use_threads, FleetSim.last_trip_count])
	assert_lt(mean, HOUR_BUDGET_MS, "mean per game hour")
	assert_lt(worst, HOUR_BUDGET_MS * 2.0, "worst game hour (first hour includes loading starts)")
	assert_eq(_w.ledger.trial_balance_difference(), 0)


func test_business_view_models_within_frame_budget() -> void:
	var views: Dictionary = {
		"dashboard": func() -> Variant: return BusinessViews.dashboard(_w),
		"fleet_rows": func() -> Variant: return BusinessViews.fleet_rows(_w),
		"trip_rows": func() -> Variant: return BusinessViews.trip_rows(_w),
		"driver_rows": func() -> Variant: return BusinessViews.driver_rows(_w),
		"pl_rows": func() -> Variant: return BusinessViews.pl_rows(_w, 30),
		"by_truck": func() -> Variant: return BusinessViews.by_dimension(_w, &"truck", 30),
		"depots": func() -> Variant: return BusinessViews.depot_rows(_w),
		# Physical promotion query (open world, every 2 s): walks all trips.
		"promotion": func() -> Variant: return FleetSim.promotion_candidates(_w, Vector2.ZERO),
	}
	for k: String in views:
		(views[k] as Callable).call()   # warm caches
		# Best of three: one sample on a shared 2-core runner swings by +-20 %.
		var ms: float = INF
		var v: Variant = null
		for rep: int in 3:
			var t0: int = Time.get_ticks_usec()
			v = (views[k] as Callable).call()
			ms = minf(ms, float(Time.get_ticks_usec() - t0) / 1000.0)
		gut.p("%s: %.2f ms" % [k, ms])
		assert_not_null(v)
		assert_lt(ms, VIEW_BUDGET_MS, "%s builds within a frame" % k)


## The fleet table's fast paths match the full P&L and valuation for every truck.
func test_fast_truck_profit_matches_the_pl() -> void:
	var rows: Array[Dictionary] = BusinessViews.fleet_rows(_w)
	var checked: int = 0
	for r: Dictionary in rows:
		var pl: Dictionary = BusinessViews.pl_days(_w, 30, &"truck", StringName(r["id"]))
		assert_eq(int(r["profit_30"]), int(pl["profit"]), "truck %s profit" % r["id"])
		assert_eq(int(r["income_30"]), int(pl["income"]), "truck %s income" % r["id"])
		var t: FleetTruck = _w.fleet.truck(StringName(r["id"]))
		assert_eq(int(r["condition"]), roundi(t.condition.overall(TruckCatalog.shared().components()) * 100.0), "truck %s condition" % r["id"])
		if int(pl["income"]) != 0 or int(pl["expense"]) != 0:
			checked += 1
	assert_gt(checked, 10, "trucks with activity in the window")
	for r: Dictionary in BusinessViews.driver_rows(_w):
		var pl: Dictionary = BusinessViews.pl_days(_w, 30, &"driver", StringName(r["id"]))
		assert_eq(int(r["profit_30"]), int(pl["profit"]), "driver %s profit" % r["id"])


## The trip table reads each truck's status from the row's own trip; it must
## match the general truck_status for every trip.
func test_trip_table_status_matches_truck_status() -> void:
	var n: int = 0
	for r: Dictionary in BusinessViews.trip_rows(_w):
		var tr: FleetTrip = _w.business.trip(StringName(r["id"]))
		assert_eq(r["status_key"], BusinessViews.truck_status(_w, _w.fleet.truck(tr.truck)))
		n += 1
	assert_eq(n, _w.business.trips.size())


## FleetSim.position finds the segment by binary search on the route's
## running km; it must agree with a plain walk along the route.
func test_position_matches_a_walk_along_the_route() -> void:
	var net: RoadNetwork = RoadNetwork.shared()
	var moving: int = 0
	for id: StringName in _w.business.trip_ids():
		var trip: FleetTrip = _w.business.trip(id)
		var pos: Dictionary = FleetSim.position(trip)
		if pos.is_empty():
			continue
		moving += 1
		var r: RoadRoute = pos["route"]
		var l: Dictionary = trip.legs[trip.leg]
		var target: float = r.real_km * clampf(trip.leg_s / maxf(float(l["drive_s"]), 1.0), 0.0, 1.0)
		var acc: float = 0.0
		var want: int = r.segments.size() - 1
		for i: int in r.segments.size():
			if acc + net.segments[r.segments[i]].real_km >= target:
				want = i
				break
			acc += net.segments[r.segments[i]].real_km
		assert_eq(int(pos["index"]), want, "segment index of %s" % id)
		assert_eq(int(pos["segment"]), r.segments[want])
	assert_gt(moving, 0, "some trips are on the road")
