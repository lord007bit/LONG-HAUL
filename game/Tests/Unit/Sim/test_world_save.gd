extends GutTest
## Determinism (state_hash), save envelope, migrations.


func _scripted_world(seed_value: int) -> SimWorld:
	var w: SimWorld = SimWorld.new(seed_value)
	LedgerFixture.populate(w, 12)
	return w


func test_same_seed_same_hash() -> void:
	assert_eq(_scripted_world(123).state_hash(), _scripted_world(123).state_hash())


func test_different_seed_different_hash() -> void:
	assert_ne(_scripted_world(123).state_hash(), _scripted_world(124).state_hash())


func test_serialize_roundtrip_preserves_hash() -> void:
	var w: SimWorld = _scripted_world(5)
	assert_eq(SimWorld.deserialize(w.serialize()).state_hash(), w.state_hash())


func test_tick_emits_day_changed() -> void:
	var w: SimWorld = SimWorld.new(1, SimClock.SECONDS_PER_DAY - 10)
	var events: Array[SimEvent] = w.tick(20)
	assert_eq(events.size(), 1)
	assert_eq(events[0].type, &"day_changed")
	assert_eq(int(events[0].payload["day"]), 1)


func test_codec_roundtrip() -> void:
	var codec: SaveCodec = SaveCodec.new()
	var w: SimWorld = _scripted_world(9)
	var r: Dictionary = codec.decode(codec.encode(w.serialize(), {"sequence": 3}))
	assert_true(r["ok"])
	assert_eq(int((r["meta"] as Dictionary)["sequence"]), 3)
	assert_eq(SimWorld.deserialize(r["payload"]).state_hash(), w.state_hash())


func test_codec_rejects_tampering() -> void:
	var codec: SaveCodec = SaveCodec.new()
	var text: String = codec.encode(_scripted_world(9).serialize())
	var env: Dictionary = JSON.parse_string(text)
	(env["payload"]["clock"] as Dictionary)["game_seconds"] = 1
	assert_eq(codec.decode(JSON.stringify(env))["error_key"], &"ERR_SAVE_CHECKSUM_MISMATCH")


func test_codec_error_keys() -> void:
	var codec: SaveCodec = SaveCodec.new()
	assert_eq(codec.decode("not json {")["error_key"], &"ERR_SAVE_CORRUPT")
	assert_eq(codec.decode(JSON.stringify({"format": "OTHER"}))["error_key"], &"ERR_SAVE_WRONG_FORMAT")
	var future: Dictionary = {"version": SaveCodec.CURRENT_VERSION + 1}
	assert_eq(codec.decode(codec.encode(future))["error_key"], &"ERR_SAVE_NEWER_VERSION")
	var old: Dictionary = {"version": 0}
	assert_eq(codec.decode(codec.encode(old))["error_key"], &"ERR_SAVE_NO_MIGRATION")


func test_codec_runs_migrations_in_order() -> void:
	var codec: SaveCodec = SaveCodec.new()
	codec.register_migration(0, func(p: Dictionary) -> Dictionary:
		p["migrated_from_zero"] = true
		return p)
	var r: Dictionary = codec.decode(codec.encode({"version": 0}), 1)
	assert_true(r["ok"])
	assert_true((r["payload"] as Dictionary).get("migrated_from_zero", false))
	assert_eq(int((r["payload"] as Dictionary)["version"]), 1)
