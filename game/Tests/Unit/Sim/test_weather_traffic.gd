extends GutTest
## Sim-side weather and macro traffic: calendar, determinism, save/load,
## seasonal behaviour and the presence-share spawner rule.


func test_calendar() -> void:
	var c: SimClock = SimClock.new(0)
	assert_eq(c.month_of_year(), SimClock.START_MONTH)
	assert_true(c.is_cane_season(), "career starts in October cane season")
	c.advance(SimClock.SECONDS_PER_DAY * SimClock.DAYS_PER_MONTH * 8)
	assert_eq(c.month_of_year(), 5, "8 months later is June")
	assert_eq(c.season(), &"monsoon")
	assert_false(c.is_cane_season())


func test_weather_deterministic_and_roundtrips() -> void:
	var a: SimWorld = SimWorld.new(42)
	var b: SimWorld = SimWorld.new(42)
	for i: int in 50:
		a.tick(1800)
		b.tick(1800)
	assert_eq(a.state_hash(), b.state_hash())
	var restored: SimWorld = SimWorld.deserialize(JSON.parse_string(JSON.stringify(a.serialize())) as Dictionary)
	assert_eq(restored.state_hash(), a.state_hash())
	restored.tick(SimClock.SECONDS_PER_DAY)
	a.tick(SimClock.SECONDS_PER_DAY)
	assert_eq(restored.state_hash(), a.state_hash(), "continues identically after load")


func test_monsoon_konkan_is_wetter_than_marathwada() -> void:
	var w: SimWorld = SimWorld.new(7, SimClock.SECONDS_PER_DAY * SimClock.DAYS_PER_MONTH * 9)  # July
	assert_eq(w.clock.season(), &"monsoon")
	var konkan: int = 0
	var marathwada: int = 0
	for h: int in 24 * 18:
		w.tick(3600)
		if w.weather.rain_intensity(&"konkan") > 0.0:
			konkan += 1
		if w.weather.rain_intensity(&"marathwada") > 0.0:
			marathwada += 1
	assert_gt(konkan, marathwada, "Konkan %d rainy hours vs Marathwada %d" % [konkan, marathwada])
	assert_gt(konkan, 24 * 18 / 2, "monsoon Konkan rains most hours")


func test_dry_season_has_no_heavy_rain_and_roads_dry() -> void:
	var w: SimWorld = SimWorld.new(3, SimClock.SECONDS_PER_DAY * SimClock.DAYS_PER_MONTH * 5)  # March
	assert_eq(w.clock.season(), &"summer")
	for h: int in 24 * 12:
		w.tick(3600)
		for r: StringName in WorldData.REGIONS:
			assert_ne(w.weather.condition_at(r), WeatherState.Condition.HEAVY_RAIN)
	assert_eq(w.weather.asphalt_surface(&"marathwada"), &"asphalt_dry")


func test_v1_save_migrates() -> void:
	var codec: SaveCodec = SaveCodec.new()
	var payload: Dictionary = SimWorld.new(1).serialize()
	payload.erase("weather")
	payload.erase("traffic")
	payload["version"] = 1
	var r: Dictionary = codec.decode(codec.encode(payload))
	assert_true(bool(r["ok"]), str(r.get("error_key", "")))
	var w: SimWorld = SimWorld.deserialize(r["payload"])
	assert_eq(w.traffic.congestion.size(), 6)


func test_traffic_shares_match_data_by_day() -> void:
	var t: TrafficMacro = TrafficMacro.new()
	var mix: Dictionary = WorldData.shared().traffic_mix()
	for ctx: String in ["expressway", "nh_rural", "sh_rural", "town", "village", "industrial"]:
		var s: PackedFloat32Array = t.shares(StringName(ctx), 12)
		for i: int in s.size():
			assert_almost_eq(s[i] * 100.0, float(mix[ctx][i]), 0.01, "%s %s" % [ctx, TrafficMacro.CLASSES[i]])


func test_night_and_cane_season_modifiers() -> void:
	var t: TrafficMacro = TrafficMacro.new()
	var day: PackedFloat32Array = t.shares(&"nh_rural", 12)
	var night: PackedFloat32Array = t.shares(&"nh_rural", 2)
	assert_gt(night[TrafficMacro.Kind.TRUCK], day[TrafficMacro.Kind.TRUCK], "trucks own the night")
	assert_lt(night[TrafficMacro.Kind.TWO_WHEELER], day[TrafficMacro.Kind.TWO_WHEELER])
	var cane: PackedFloat32Array = t.shares(&"village", 12, 0.0, true, &"marathwada")
	assert_gt(cane[TrafficMacro.Kind.TRACTOR], t.shares(&"village", 12)[TrafficMacro.Kind.TRACTOR], "cane tractors")
	var gujarat: PackedFloat32Array = t.shares(&"village", 12, 0.0, true, &"gujarat")
	assert_almost_eq(gujarat[TrafficMacro.Kind.TRACTOR], t.shares(&"village", 12)[TrafficMacro.Kind.TRACTOR], 1e-6)


func test_pick_class_converges_to_presence_shares() -> void:
	# Agents of each class live for different times (slow tractors linger);
	# the deficit-weighted pick keeps PRESENCE on target anyway.
	var t: TrafficMacro = TrafficMacro.new()
	var target: PackedFloat32Array = t.shares(&"nh_rural", 12)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 99
	var lifetimes: Array[int] = [30, 40, 25, 60, 70, 120, 90]
	var alive: Array = []  # [kind, expires]
	var present: PackedInt32Array = []
	present.resize(7)
	var sums: PackedFloat64Array = []
	sums.resize(7)
	var samples: int = 0
	for tick: int in 6000:
		for i: int in range(alive.size() - 1, -1, -1):
			if int(alive[i][1]) <= tick:
				present[int(alive[i][0])] -= 1
				alive.remove_at(i)
		while alive.size() < 120:
			var k: int = TrafficMacro.pick_class(target, present, rng.randf())
			present[k] += 1
			alive.append([k, tick + lifetimes[k] + rng.randi_range(0, 20)])
		if tick > 600:
			samples += 1
			for i: int in 7:
				sums[i] += float(present[i]) / float(alive.size())
	for i: int in 7:
		assert_almost_eq(sums[i] / samples * 100.0, target[i] * 100.0, 5.0, "presence %s" % TrafficMacro.CLASSES[i])
