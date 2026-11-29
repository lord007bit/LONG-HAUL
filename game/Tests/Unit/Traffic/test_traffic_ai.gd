extends GutTest
## Traffic AI v1: headless Indian traffic-mix probe (10 game-minutes,
## +-5 percentage points per class), IDM following, MOBIL/sub-lane basics
## and agent budgets.

const TOLERANCE_PP: float = 5.0


func _sim(seed_value: int = 42) -> TrafficSim:
	return TrafficSim.new(RoadNetwork.shared(), TrafficMacro.new(WorldData.shared()), MacroRelief.shared(), seed_value)


func test_indian_traffic_mix_probe() -> void:
	# Rural NH around Dharashiv at midday, dry, outside cane season.
	var ts: TrafficSim = _sim()
	ts.focus = WorldData.shared().places[&"dharashiv"]["pos"]
	ts.set_conditions(12, {}, false)
	var sums: PackedInt32Array = [0, 0, 0, 0, 0, 0, 0]
	var dt: float = 0.1
	for i: int in int(600.0 / dt):
		ts.step(dt)
		if i % 50 == 49:
			var pr: Dictionary = ts.present_by_context()
			var cur: PackedInt32Array = pr.get(&"nh_rural", PackedInt32Array([0, 0, 0, 0, 0, 0, 0]))
			for k: int in 7:
				sums[k] += cur[k]
	var n: int = 0
	for v: int in sums:
		n += v
	assert_gt(n, 1000, "enough samples")
	var target: PackedFloat32Array = ts.macro.shares(&"nh_rural", 12)
	var line: String = ""
	for k: int in 7:
		var got: float = 100.0 * float(sums[k]) / float(maxi(n, 1))
		line += "%s %.1f/%.1f  " % [TrafficMacro.CLASSES[k], got, target[k] * 100.0]
		assert_almost_eq(got, target[k] * 100.0, TOLERANCE_PP, "nh_rural %s share" % TrafficMacro.CLASSES[k])
	gut.p("mix probe (present/target %): " + line)


func test_every_context_mix_around_both_hubs() -> void:
	# Same probe for every road context present around Dharashiv and
	# Solapur (NH, state highway, town): +-5 pp per class. A state-highway leg
	# holds only ~7 agents at a time (one tractor = 14 pp), so a single
	# 10-minute run is sampling noise, not a measurement: small contexts are
	# pooled over up to three seeds until each has >= POOL_TARGET samples.
	# (Stage 3 finding: one-seed solapur sh_rural swung 7-17 % cycles across
	# seeds while the six-seed mean was within 4 pp of every target.)
	const POOL_TARGET: int = 1500
	for place: StringName in [&"dharashiv", &"solapur"]:
		var sums: Dictionary = {}
		var shares: Dictionary = {}
		for seed_value: int in [42, 1, 2]:
			var ts: TrafficSim = _sim(seed_value)
			ts.focus = WorldData.shared().places[place]["pos"]
			for i: int in 6000:
				ts.step(0.1)
				if i % 100 == 99:
					var pr: Dictionary = ts.present_by_context()
					for c: StringName in pr:
						var acc: PackedInt32Array = sums.get(c, PackedInt32Array([0, 0, 0, 0, 0, 0, 0]))
						var cur: PackedInt32Array = pr[c]
						for k: int in 7:
							acc[k] += cur[k]
						sums[c] = acc
						shares[c] = ts.macro.shares(c, 12)
			var need_more: bool = false
			for c3: StringName in sums:
				var n3: int = _total(sums[c3])
				if n3 >= 300 and n3 < POOL_TARGET:
					need_more = true
			if not need_more:
				break
		for c2: StringName in sums:
			var acc2: PackedInt32Array = sums[c2]
			var n: int = _total(acc2)
			if n < 300:
				continue  # too few vehicle-samples for a +-5 pp claim
			var target: PackedFloat32Array = shares[c2]
			var line: String = ""
			for k2: int in 7:
				var got: float = 100.0 * float(acc2[k2]) / float(n)
				line += "%.0f/%.0f " % [got, target[k2] * 100.0]
				assert_almost_eq(got, target[k2] * 100.0, TOLERANCE_PP, "%s %s %s share" % [place, c2, TrafficMacro.CLASSES[k2]])
			gut.p("%s %s n=%d: %s" % [place, c2, n, line])


static func _total(a: PackedInt32Array) -> int:
	var n: int = 0
	for v: int in a:
		n += v
	return n


func test_traffic_step_budget() -> void:
	# Traffic AI v1 runs at 20 Hz on the main thread; a step around the
	# busiest hub must stay well inside the frame (headless sandbox).
	var ts: TrafficSim = _sim(42)
	ts.focus = WorldData.shared().places[&"solapur"]["pos"]
	for i: int in 200:
		ts.step(0.05)
	var total: int = 0
	var worst: int = 0
	for i2: int in 400:
		var t0: int = Time.get_ticks_usec()
		ts.step(0.05)
		var us: int = Time.get_ticks_usec() - t0
		total += us
		worst = maxi(worst, us)
	gut.p("traffic step around Solapur: %d agents, avg %.2f ms, worst %.2f ms" % [ts.agents.size(), total / 400000.0, worst / 1000.0])
	assert_lt(total / 400, 4000, "average step < 4 ms")
	assert_lt(worst, 12000, "worst step < 12 ms")


func test_budget_and_no_overlaps_in_lane() -> void:
	var ts: TrafficSim = _sim(3)
	ts.focus = WorldData.shared().places[&"solapur"]["pos"]
	var worst_overlap: float = 0.0
	for i: int in 3000:
		ts.step(0.1)
		assert_true(ts.agents.size() <= TrafficSim.MAX_AGENTS)
		if i % 100 == 99:
			for a: TrafficAgent in ts.agents:
				# Junction merges are not conflict-resolved in v1 (agents may
				# briefly overlap where segments join); check open road only.
				var seg_len: float = RoadNetwork.shared().segments[a.seg].length
				if a.p < 40.0 or a.p > seg_len - 40.0:
					continue
				var l: Dictionary = ts.leader(a, a.x, a.width())
				if not l.is_empty() and float(l["gap"]) < 100.0:
					worst_overlap = minf(worst_overlap, float(l["gap"]))
	assert_gt(worst_overlap, -1.0, "followers keep non-negative gaps on open road; worst %.2f m" % worst_overlap)


func test_nobody_stays_stuck() -> void:
	var ts: TrafficSim = _sim(11)
	ts.focus = WorldData.shared().places[&"solapur"]["pos"]
	for i: int in 3000:
		ts.step(0.1)
	var stopped: int = 0
	for a: TrafficAgent in ts.agents:
		if a.v < 0.5:
			stopped += 1
	assert_lt(float(stopped) / float(maxi(ts.agents.size(), 1)), 0.25, "%d of %d stopped" % [stopped, ts.agents.size()])


func test_idm_free_road_and_emergency() -> void:
	var a: TrafficAgent = TrafficAgent.new()
	a.cls = TrafficMacro.Kind.CAR
	assert_almost_eq(TrafficSim.idm(0.0, 20.0, INF, 0.0, a), a.param("a"), 0.01, "free road: full acceleration")
	assert_almost_eq(TrafficSim.idm(20.0, 20.0, INF, 0.0, a), 0.0, 0.01, "at desired speed")
	assert_lt(TrafficSim.idm(20.0, 20.0, 5.0, 20.0, a), -5.0, "closing fast on a stopped leader: hard braking")


func test_follower_behind_slow_truck_stays_behind_on_single_lane() -> void:
	var net: RoadNetwork = RoadNetwork.shared()
	var seg: RoadSegment = null
	for s: RoadSegment in net.segments:
		if s.lanes_per_dir == 1 and s.median_w == 0.0 and not s.is_local and s.ghat == &"" and s.length > 1500.0:
			seg = s
			break
	assert_not_null(seg)
	var ts: TrafficSim = _sim(5)
	ts.focus = seg.point_at(seg.length * 0.5)
	ts._populated = true  # no spawning: a controlled two-vehicle test
	ts._lengths_focus = ts.focus
	ts._lengths = {}
	var slow: TrafficAgent = ts._add_agent(TrafficMacro.Kind.TRACTOR, seg.id, 1, 300.0)
	var car: TrafficAgent = ts._add_agent(TrafficMacro.Kind.CAR, seg.id, 1, 240.0)
	slow.v = 6.0
	car.v = 20.0
	var min_gap: float = INF
	for i: int in 200:
		ts.step(0.05)
		if car.seg == slow.seg and car.x > 0.0 and slow.p > car.p:
			min_gap = minf(min_gap, slow.p - car.p - (slow.length() + car.length()) * 0.5)
	assert_gt(min_gap, 0.5, "IDM keeps a gap behind the tractor (or the car overtook through the opposing lane)")


func test_two_wheelers_ride_the_kerb_side() -> void:
	var ts: TrafficSim = _sim(9)
	ts.focus = WorldData.shared().places[&"dharashiv"]["pos"]
	for i: int in 1200:
		ts.step(0.1)
	var checked: int = 0
	var kerb: int = 0
	for a: TrafficAgent in ts.agents:
		if a.cls != TrafficMacro.Kind.TWO_WHEELER:
			continue
		var s: RoadSegment = RoadNetwork.shared().segments[a.seg]
		checked += 1
		if a.x >= TrafficSim.new(RoadNetwork.shared()).lane_x(s, 0) - 0.05:
			kerb += 1
	assert_gt(checked, 0)
	assert_gt(float(kerb) / float(maxi(checked, 1)), 0.7, "two-wheelers keep left of the lane centre (%d of %d)" % [kerb, checked])


func test_physics_bodies_keep_their_agent_and_never_spawn_inside_the_truck() -> void:
	var prev: PackedInt32Array = [-1, -1, -1]
	# Agents 7 (5 m away: too close for a new body), 3 (20 m), 9 (30 m), 4 (40 m).
	var out: PackedInt32Array = TrafficSystem.plan_assignment(prev, [[7, 5.0], [3, 20.0], [9, 30.0], [4, 40.0]], 14.0)
	assert_eq(out, PackedInt32Array([3, 9, 4]), "nearest eligible agents, none within 14 m")
	# Next frame agent 7 moved away, agent 9 left the radius: 3 and 4 keep
	# their slots, 9's slot goes to 7.
	var out2: PackedInt32Array = TrafficSystem.plan_assignment(out, [[3, 15.0], [7, 18.0], [4, 41.0]], 14.0)
	assert_eq(out2[0], 3, "agent 3 keeps body 0")
	assert_eq(out2[2], 4, "agent 4 keeps body 2")
	assert_eq(out2[1], 7, "freed body 1 takes agent 7")
	# A bound agent that comes close to the truck keeps its body (a real
	# contact), it is only *new* bindings that need clearance.
	var out3: PackedInt32Array = TrafficSystem.plan_assignment(out2, [[3, 2.0], [7, 18.0], [4, 41.0]], 14.0)
	assert_eq(out3, out2)
