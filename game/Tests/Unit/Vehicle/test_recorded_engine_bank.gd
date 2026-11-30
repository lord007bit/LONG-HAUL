extends GutTest
## Recorded engine sound slot (Stage 3 decision): manifest lookup and
## validation, synth fallback when a truck has no recordings, the
## equal-power rpm / load crossfade, and the synth's engine tone muting.

const DIR: String = "user://test_engine_bank"


func _bank(with_off: bool = true) -> RecordedEngineBank:
	var b: RecordedEngineBank = RecordedEngineBank.new()
	for rpm: float in [800.0, 1600.0, 2400.0]:
		b.loops.append({"file": "on_%d.ogg" % int(rpm), "rpm": rpm, "layer": &"on", "stream": null})
		if with_off:
			b.loops.append({"file": "off_%d.ogg" % int(rpm), "rpm": rpm, "layer": &"off", "stream": null})
	b.sort_loops()
	return b


func _power(m: Array[Dictionary]) -> float:
	var s: float = 0.0
	for e: Dictionary in m:
		s += float(e["gain"]) * float(e["gain"])
	return s


func _gain(b: RecordedEngineBank, m: Array[Dictionary], layer: StringName, rpm: float) -> float:
	for i: int in b.loops.size():
		if b.loops[i]["layer"] == layer and is_equal_approx(float(b.loops[i]["rpm"]), rpm):
			return float(m[i]["gain"])
	return -1.0


func test_manifest_path_convention_and_override() -> void:
	assert_eq(RecordedEngineBank.manifest_path(&"lp1109"), "res://Assets/Audio/Trucks/lp1109/engine.json")
	assert_eq(RecordedEngineBank.manifest_path(&"x", {"sound": {"recorded": "res://Snd/x"}}), "res://Snd/x/engine.json")
	assert_eq(RecordedEngineBank.manifest_path(&"x", {"sound": {"recorded": "res://Snd/x/bank.json"}}), "res://Snd/x/bank.json")


## Stage 6 E1: every roster truck ships a (rendered) bank through the slot,
## covering idle to redline in both layers, looped, and TruckAudio plays it
## with the synth's engine tone muted (guide §5 checks).
func test_every_roster_truck_loads_its_bank() -> void:
	var cat: TruckCatalog = TruckCatalog.shared()
	for id: StringName in cat.ids():
		var data: Dictionary = cat.truck_data(id)
		var b: RecordedEngineBank = RecordedEngineBank.load_for(id, data)
		assert_not_null(b, "%s has a bank" % id)
		if b == null:
			continue
		var idle: float = float(data["engine"]["idle"])
		var red: float = float(data["engine"]["redline"])
		var on: Array[float] = []
		var off: Array[float] = []
		for l: Dictionary in b.loops:
			(on if l["layer"] == &"on" else off).append(float(l["rpm"]))
			var st: AudioStreamOggVorbis = l["stream"] as AudioStreamOggVorbis
			assert_not_null(st, "%s %s is Ogg Vorbis" % [id, l["file"]])
			if st != null:
				assert_true(st.loop, "%s %s imports with loop on (guide 4.3)" % [id, l["file"]])
		on.sort()
		off.sort()
		assert_almost_eq(on[0], idle, idle * 0.05, "%s: an on loop at idle" % id)
		assert_almost_eq(on[on.size() - 1], red, red * 0.05, "%s: an on loop at redline" % id)
		assert_almost_eq(off[0], idle, idle * 0.05, "%s: idle is the bottom of the overrun layer" % id)
		assert_almost_eq(off[off.size() - 1], red, red * 0.05, "%s: overrun up to redline" % id)
		for i: int in range(1, on.size()):
			assert_lte(on[i] / on[i - 1], 1.3, "%s: on loops at most 1.3x apart (guide 3.3)" % id)
	var body: TruckBody = TruckBody.new(TruckSpec.sahyadri_lp1109(0.0))
	add_child_autofree(body)
	var a: TruckAudio = TruckAudio.attach(body)
	assert_not_null(a.bank, "the starter truck plays its bank")
	assert_eq(a.synth.engine_gain, 0.0, "synth engine tone muted; turbo, hiss, rumble and horn stay")
	assert_eq(a.loop_players.size(), a.bank.loops.size())


## A truck without a bank (or with a broken one) keeps the procedural engine.
func test_a_truck_without_a_bank_keeps_the_synth() -> void:
	assert_null(RecordedEngineBank.load_for(&"no_bank_truck", {}), "no manifest, no bank")
	var spec: TruckSpec = TruckSpec.sahyadri_lp1109(0.0)
	var body: TruckBody = TruckBody.new(spec)
	add_child_autofree(body)
	var a: TruckAudio = TruckAudio.new()
	a.truck = body
	a.synth = EngineSynth.for_truck(TruckCatalog.shared().truck_data(spec.id), TruckAudio.MIX_RATE)
	a.bank = RecordedEngineBank.load_for(&"no_bank_truck", {})
	body.add_child(a)
	assert_null(a.bank, "no bank")
	assert_eq(a.synth.engine_gain, 1.0, "procedural engine plays")


func test_validation_reports_bad_manifests() -> void:
	assert_eq(RecordedEngineBank.validate({"version": 1, "loops": [{"file": "a.ogg", "rpm": 800}, {"file": "b.ogg", "rpm": 1600}]}).size(), 0,
		"two on-load loops are enough")
	assert_gt(RecordedEngineBank.validate({"version": 1, "loops": [{"file": "a.ogg", "rpm": 800}]}).size(), 0, "one loop is not a bank")
	assert_gt(RecordedEngineBank.validate({"version": 2, "loops": []}).size(), 0, "unknown version")
	assert_gt(RecordedEngineBank.validate({"version": 1, "loops": [{"file": "a.ogg", "rpm": 800}, {"file": "b.ogg", "rpm": 1600},
		{"file": "c.ogg", "rpm": 900, "layer": "idle"}]}).size(), 0, "unknown layer")
	assert_gt(RecordedEngineBank.validate({"version": 1, "loops": [{"file": "", "rpm": 800}, {"file": "b.ogg"}]}).size(), 0, "missing fields")


func test_rpm_crossfade_is_equal_power_and_pitched() -> void:
	var b: RecordedEngineBank = _bank()
	var m: Array[Dictionary] = b.mix(1200.0, 1.0)
	assert_almost_eq(_gain(b, m, &"on", 800.0), cos(PI * 0.25), 0.001, "halfway: equal share")
	assert_almost_eq(_gain(b, m, &"on", 1600.0), sin(PI * 0.25), 0.001)
	assert_almost_eq(_gain(b, m, &"off", 800.0), 0.0, 0.001, "full throttle: no overrun layer")
	assert_almost_eq(_power(m), 1.0, 0.001, "constant loudness")
	for i: int in b.loops.size():
		assert_almost_eq(float(m[i]["pitch"]), clampf(1200.0 / float(b.loops[i]["rpm"]), 0.5, 2.0), 0.001, "pitch = rpm / recorded rpm")


func test_load_crossfade_and_overrun() -> void:
	var b: RecordedEngineBank = _bank()
	assert_almost_eq(_power(b.mix(2000.0, 0.5)), 1.0, 0.001, "half throttle: both layers, same loudness")
	var coast: Array[Dictionary] = b.mix(1600.0, 0.0)
	assert_almost_eq(_gain(b, coast, &"off", 1600.0), 1.0, 0.001, "coasting: overrun loop")
	var exb: Array[Dictionary] = b.mix(1600.0, 1.0, 1.0)
	assert_almost_eq(_gain(b, exb, &"off", 1600.0), 1.0, 0.001, "exhaust brake counts as overrun")


func test_edges_and_engine_off() -> void:
	var b: RecordedEngineBank = _bank(false)
	var low: Array[Dictionary] = b.mix(600.0, 0.0)
	assert_almost_eq(_gain(b, low, &"on", 800.0), 1.0, 0.001, "below the lowest loop: lowest loop, on layer only")
	assert_almost_eq(float(low[0]["pitch"]), 0.75, 0.001)
	assert_almost_eq(_gain(b, b.mix(3000.0, 1.0), &"on", 2400.0), 1.0, 0.001, "above the top loop: top loop")
	assert_eq(_power(b.mix(1500.0, 1.0, 0.0, false)), 0.0, "engine off: silent")


func test_muted_synth_engine_keeps_other_layers() -> void:
	var s: EngineSynth = EngineSynth.new(22050.0, 6)
	s.engine_gain = 0.0
	s.fill(4096, {"rpm": 1500.0, "load": 0.8})
	assert_almost_eq(EngineSynth.rms(s.fill(4096, {"rpm": 1500.0, "load": 0.8})), 0.0, 0.0001, "engine tone muted")
	assert_gt(EngineSynth.rms(s.fill(4096, {"rpm": 1500.0, "horn": true})), 0.05, "horn still synthesised")


func test_loads_a_bank_from_a_manifest() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for n: String in ["on_800", "on_1600"]:
		var w: AudioStreamWAV = AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = 22050
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		var data: PackedByteArray = PackedByteArray()
		data.resize(2205 * 2)
		w.data = data
		w.loop_end = 2205
		assert_eq(ResourceSaver.save(w, DIR.path_join(n + ".tres")), OK, "fixture loop saved")
	var m: Dictionary = {"version": 1, "truck": "test", "gain_db": -3.0, "loops": [
		{"file": "on_1600.tres", "rpm": 1600, "layer": "on"}, {"file": "on_800.tres", "rpm": 800, "layer": "on"}]}
	var f: FileAccess = FileAccess.open(DIR.path_join("engine.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(m))
	f.close()
	var b: RecordedEngineBank = RecordedEngineBank.load_for(&"test", {"sound": {"recorded": DIR}})
	assert_not_null(b, "bank loaded")
	assert_eq(b.loops.size(), 2)
	assert_eq(float(b.loops[0]["rpm"]), 800.0, "sorted by rpm")
	assert_not_null(b.loops[0]["stream"], "stream loaded")
	assert_eq(b.gain_db, -3.0)
	(m["loops"] as Array).append({"file": "missing.tres", "rpm": 2400, "layer": "on"})
	f = FileAccess.open(DIR.path_join("engine.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(m))
	f.close()
	assert_null(RecordedEngineBank.load_for(&"test", {"sound": {"recorded": DIR}}), "a missing loop falls back to the synth")
