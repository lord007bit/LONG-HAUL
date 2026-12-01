extends GutTest
## Vehicle audio (procedural EngineSynth) and cockpit (driver eye point,
## steering wheel) — Stage 3 "cockpits and vehicle audio".

const RATE: float = 22050.0


func _steady(s: EngineSynth, p: Dictionary, frames: int = 8192) -> PackedVector2Array:
	s.fill(4096, p)   # let the rpm smoothing settle
	return s.fill(frames, p)


func test_firing_frequency_is_four_stroke() -> void:
	var s: EngineSynth = EngineSynth.new(RATE, 6)
	assert_almost_eq(s.firing_hz(1200.0), 60.0, 0.001, "6-cyl at 1200 rpm fires 60 times a second")
	assert_almost_eq(EngineSynth.new(RATE, 4).firing_hz(2400.0), 80.0, 0.001)


func test_engine_tone_peaks_at_the_firing_frequency() -> void:
	var s: EngineSynth = EngineSynth.new(RATE, 6)
	var buf: PackedVector2Array = _steady(s, {"rpm": 1400.0, "load": 0.3})
	var f: float = s.firing_hz(1400.0)
	var at_f: float = EngineSynth.magnitude_at(buf, f, RATE)
	assert_gt(at_f, 3.0 * EngineSynth.magnitude_at(buf, f * 0.5, RATE), "fundamental above the sub-harmonic")
	assert_gt(at_f, 3.0 * EngineSynth.magnitude_at(buf, f * 1.37, RATE), "fundamental above an unrelated frequency")


func test_pitch_follows_rpm() -> void:
	var lo: PackedVector2Array = _steady(EngineSynth.new(RATE, 6), {"rpm": 800.0})
	var hi: PackedVector2Array = _steady(EngineSynth.new(RATE, 6), {"rpm": 2000.0})
	assert_gt(EngineSynth.magnitude_at(hi, 100.0, RATE), EngineSynth.magnitude_at(lo, 100.0, RATE) * 3.0, "2000 rpm energy at 100 Hz")
	assert_gt(EngineSynth.magnitude_at(lo, 40.0, RATE), EngineSynth.magnitude_at(hi, 40.0, RATE) * 3.0, "800 rpm energy at 40 Hz")


func test_load_is_louder_and_output_is_bounded() -> void:
	var idle: float = EngineSynth.rms(_steady(EngineSynth.new(RATE, 6), {"rpm": 1500.0, "load": 0.0}))
	var full: float = EngineSynth.rms(_steady(EngineSynth.new(RATE, 6), {"rpm": 1500.0, "load": 1.0, "boost": 1.0}))
	assert_gt(full, idle * 1.3, "pulling hard is louder (%.3f vs %.3f)" % [full, idle])
	var loud: PackedVector2Array = _steady(EngineSynth.new(RATE, 6), {"rpm": 2600.0, "load": 1.0, "boost": 1.0, "exhaust_brake": 1.0, "hiss": 1.0, "speed_ms": 30.0, "horn": true})
	for v: Vector2 in loud:
		assert_true(absf(v.x) < 1.0, "soft-clipped below full scale")
		if absf(v.x) >= 1.0:
			break


func test_engine_off_is_silent_and_horn_sounds_twin_tone() -> void:
	var off: PackedVector2Array = _steady(EngineSynth.new(RATE, 6), {"rpm": 1500.0, "running": false})
	assert_lt(EngineSynth.rms(off), 0.001, "engine off, parked: silent")
	var horn: PackedVector2Array = _steady(EngineSynth.new(RATE, 6), {"running": false, "horn": true})
	for hz: float in EngineSynth.HORN_HZ:
		assert_gt(EngineSynth.magnitude_at(horn, hz, RATE), 0.02, "horn tone at %d Hz" % int(hz))


func test_roster_sound_data_shapes_the_voice() -> void:
	var p: Dictionary = {"rpm": 1500.0, "load": 0.5, "boost": 1.0}
	var soft: PackedVector2Array = _steady(EngineSynth.new(RATE, 6, 0.2, true), p)
	var rough: PackedVector2Array = _steady(EngineSynth.new(RATE, 6, 0.9, true), p)
	var f: float = EngineSynth.new(RATE, 6).firing_hz(1500.0)
	var ratio_soft: float = EngineSynth.magnitude_at(soft, f * 4.0, RATE) / EngineSynth.magnitude_at(soft, f, RATE)
	var ratio_rough: float = EngineSynth.magnitude_at(rough, f * 4.0, RATE) / EngineSynth.magnitude_at(rough, f, RATE)
	assert_gt(ratio_rough, ratio_soft * 1.2, "more growl = more upper-harmonic rasp")
	var no_turbo: PackedVector2Array = _steady(EngineSynth.new(RATE, 6, 0.5, false), p)
	var with_turbo: PackedVector2Array = _steady(EngineSynth.new(RATE, 6, 0.5, true), p)
	assert_gt(EngineSynth.magnitude_at(with_turbo, 6000.0, RATE), EngineSynth.magnitude_at(no_turbo, 6000.0, RATE) * 3.0, "turbo whistle only when fitted")
	var mini: EngineSynth = EngineSynth.for_truck(TruckCatalog.shared().truck_data(&"chhota_sathi"))
	assert_eq(mini.cylinders, 2, "mini-truck twin")
	assert_false(mini.turbo, "naturally aspirated")


func test_synth_is_deterministic() -> void:
	var p: Dictionary = {"rpm": 1700.0, "load": 0.6, "boost": 0.4, "hiss": 0.5, "speed_ms": 15.0}
	assert_eq(_steady(EngineSynth.new(RATE, 6), p), _steady(EngineSynth.new(RATE, 6), p), "same input, same samples")


func test_cab_eye_is_the_right_hand_drivers_seat() -> void:
	for id: StringName in TruckCatalog.shared().ids():
		var spec: TruckSpec = TruckCatalog.shared().spec(id, 0.0)
		var t: TruckBody = TruckBody.new(spec)
		add_child(t)
		var eye: Vector3 = t.cab_eye_local()
		var ground: float = -WheelRig.ORIGIN_HEIGHT
		assert_lt(eye.x, -0.2, "%s: driver right of centre (RHD)" % id)
		# Mini-trucks (SCV) sit ~1.3 m up; HCV cabs ~2.0-2.8 m.
		assert_between(eye.y - ground, 1.2, 3.4, "%s: eye height above the road (%.2f m)" % [id, eye.y - ground])
		if spec.gvw_kg > 9000.0:
			assert_gt(eye.y - ground, 1.7, "%s: a medium/heavy truck seats the driver high" % id)
		var front: float = spec.wheelbase_m * 0.5 + spec.front_overhang_m
		assert_between(front - eye.z, 0.3, spec.cab_length_m, "%s: eye inside the cab, behind the windscreen" % id)
		t.free()


func test_steering_wheel_turns_with_the_road_wheels() -> void:
	var t: TruckBody = TruckBody.new(TruckCatalog.shared().spec(&"lp1109", 0.0))
	add_child(t)
	var v: TruckVisual = t.get_node(^"Visual") as TruckVisual
	assert_not_null(v.steering_wheel, "cab has a steering wheel")
	var b0: Basis = v.steering_wheel.basis
	v.update_wheels(t.rig, 0.1, 0.016)
	var b1: Basis = v.steering_wheel.basis
	assert_gt(b0.x.distance_to(b1.x), 0.5, "0.1 rad road-wheel angle turns the hand wheel ~115°")
	t.free()


func test_truck_audio_maps_telemetry_to_synth() -> void:
	var t: TruckBody = TruckBody.new(TruckCatalog.shared().spec(&"lp1109", 0.0))
	add_child(t)
	var a: TruckAudio = TruckAudio.attach(t)
	await wait_physics_frames(2)
	t.controls.throttle = 0.7
	var p: Dictionary = a.params(0.016)
	assert_almost_eq(float(p["load"]), 0.7, 0.001, "throttle drives load")
	assert_gt(float(p["rpm"]), 300.0, "idling engine rpm reaches the synth")
	var cyl: int = int((TruckCatalog.shared().truck_data(&"lp1109")["engine"] as Dictionary)["cyl"])
	assert_eq(a.synth.cylinders, cyl, "cylinder count from the catalog engine")
	assert_eq(String(a.player.bus), "SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else "Master", "plays on the SFX bus")
	t.free()


## Stage 7 S7-W1: the generator stream must outlive its player (the audio
## thread still reads it while the stopped playback fades out), is reused by
## the next truck, and is released only at quit.
func test_generator_stream_outlives_the_player_until_quit() -> void:
	TruckAudio.settle_before_quit()
	var t: TruckBody = TruckBody.new(TruckCatalog.shared().spec(&"lp1109", 0.0))
	add_child(t)
	var a: TruckAudio = TruckAudio.attach(t)
	await wait_frames(1)
	var gen: AudioStreamGenerator = a.player.stream as AudioStreamGenerator
	assert_not_null(gen, "the engine plays through a generator")
	var weak: WeakRef = weakref(gen)
	gen = null
	t.free()
	assert_not_null(weak.get_ref(), "stream kept after the player is freed")
	assert_eq(TruckAudio.retired_count(), 1, "one retired stream")
	var t2: TruckBody = TruckBody.new(TruckCatalog.shared().spec(&"lp1109", 0.0))
	add_child(t2)
	var a2: TruckAudio = TruckAudio.attach(t2)
	assert_eq(a2.player.stream, weak.get_ref(), "the next truck reuses the retired stream")
	assert_eq(TruckAudio.retired_count(), 0, "taken from the pool")
	t2.free()
	var t0: int = Time.get_ticks_msec()
	TruckAudio.settle_before_quit()
	assert_gte(Time.get_ticks_msec() - t0, TruckAudio.RETIRE_SETTLE_MS - 20, "quit waits for the audio thread to let go")
	assert_eq(TruckAudio.retired_count(), 0, "released at quit")
	assert_null(weak.get_ref(), "stream freed at quit")
