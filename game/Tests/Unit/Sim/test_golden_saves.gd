extends GutTest
## Stage 7 S7-C: golden saves. Tests/Fixtures/Saves/save_vN.lhsave.json was
## written by the code of save version N itself (tools/save/make_golden_saves.sh:
## v1 Stage 1 ... v5 Stage 5). Each must load into the current game: the
## envelope checks, the migrations run up to SimWorld.SAVE_VERSION, money and
## game time are kept, the books balance, the world keeps running, and the
## migrated career saves and loads again through SaveService.

const DIR: String = "res://Tests/Fixtures/Saves"
const VERSIONS: Array[int] = [1, 2, 3, 4, 5]


func _load(v: int) -> Dictionary:
	var text: String = FileAccess.get_file_as_string("%s/save_v%d.lhsave.json" % [DIR, v])
	var expect: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/save_v%d.expect.json" % [DIR, v]))
	return {"text": text, "expect": expect if expect is Dictionary else {}}


func test_every_golden_save_exists_and_has_its_version() -> void:
	for v: int in VERSIONS:
		var g: Dictionary = _load(v)
		assert_false(String(g["text"]).is_empty(), "save_v%d present" % v)
		assert_eq(int((g["expect"] as Dictionary).get("version", 0)), v, "save_v%d was written by save version %d" % [v, v])
		var env: Variant = JSON.parse_string(String(g["text"]))
		assert_eq(int((env as Dictionary).get("version", 0)) if env is Dictionary else 0, v, "envelope version %d" % v)


func test_golden_saves_migrate_and_keep_the_career() -> void:
	var codec: SaveCodec = SaveCodec.new()
	for v: int in VERSIONS:
		var g: Dictionary = _load(v)
		var e: Dictionary = g["expect"]
		var r: Dictionary = codec.decode(String(g["text"]))
		assert_true(bool(r.get("ok", false)), "v%d decodes (%s)" % [v, r.get("error_key", "")])
		if not bool(r.get("ok", false)):
			continue
		var w: SimWorld = SimWorld.deserialize(r["payload"])
		assert_eq(int(w.serialize()["version"]), SimWorld.SAVE_VERSION, "v%d -> v%d" % [v, SimWorld.SAVE_VERSION])
		assert_eq(w.clock.game_seconds, int(e["game_seconds"]), "v%d keeps the game time" % v)
		# v5 -> v6 moves a negative cash balance onto the cash-credit line;
		# the golden careers all have positive cash, so it is unchanged.
		assert_eq(w.ledger.balance(&"cash"), int(e["cash"]), "v%d keeps the cash" % v)
		for id: String in (e["balances"] as Dictionary).keys():
			assert_eq(w.ledger.balance(StringName(id)), int(e["balances"][id]), "v%d keeps account %s" % [v, id])
		assert_eq(w.fleet.trucks.size(), int(e["trucks"]), "v%d keeps its trucks" % v)
		assert_eq(w.ledger.trial_balance_difference(), 0, "v%d books balance after migration" % v)
		# Migrated state is stable through another save / load.
		var again: SimWorld = SimWorld.deserialize(codec.decode(codec.encode(w.serialize()))["payload"])
		assert_eq(again.state_hash(), w.state_hash(), "v%d re-saves identically" % v)
		# And the world keeps running: two more game days without errors.
		for i: int in 48:
			w.tick(3600)
		assert_eq(w.ledger.trial_balance_difference(), 0, "v%d books still balance after two days" % v)


func test_migrated_golden_save_round_trips_through_save_service() -> void:
	var root: String = "user://test_golden_%d" % Time.get_ticks_usec()
	SaveService.root_dir = root
	var codec: SaveCodec = SaveCodec.new()
	var w: SimWorld = SimWorld.deserialize(codec.decode(String(_load(1)["text"]))["payload"])
	assert_eq(SaveService.save_world("career-1", w), OK)
	var back: SimWorld = SaveService.load_world("career-1")
	assert_not_null(back)
	if back != null:
		assert_eq(back.state_hash(), w.state_hash(), "a migrated Stage 1 career saves and loads as v%d" % SimWorld.SAVE_VERSION)
	SaveService.delete_career("career-1")
	DirAccess.remove_absolute(root)
	SaveService.root_dir = SaveService.ROOT
