extends SceneTree
## Regenerates res://Data/World/macro_relief.bin from the authored world
## source (decision D-6 default). Deterministic: the same JSON always gives
## the same bytes (checked by test_world_relief.gd).
##   godot --headless --path game -s ../tools/world/build_relief.gd [-- --check]


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var t0: int = Time.get_ticks_msec()
	var data: WorldData = WorldData.load_from(WorldData.DIR)
	if not data.errors.is_empty():
		for e: String in data.errors:
			printerr("world data: ", e)
		quit(1)
		return
	var m: MacroRelief = MacroRelief.generate(data)
	var bytes: PackedByteArray = m.to_bytes()
	var sha: String = _sha(bytes)
	print("build_relief: %dx%d cells @ %.0f m, %d bytes, sha256 %s, %d ms" % [m.width, m.height, m.cell, bytes.size(), sha, Time.get_ticks_msec() - t0])
	if "--check" in args:
		var current: PackedByteArray = FileAccess.get_file_as_bytes(MacroRelief.BIN_PATH)
		if _sha(current) != sha:
			printerr("build_relief: committed macro_relief.bin is STALE (run without --check)")
			quit(1)
			return
		print("build_relief: committed file is up to date")
		quit(0)
		return
	var err: Error = m.save_bin(MacroRelief.BIN_PATH)
	if err != OK:
		printerr("build_relief: write failed: ", error_string(err))
		quit(1)
		return
	quit(0)


func _sha(b: PackedByteArray) -> String:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(b)
	return ctx.finish().hex_encode()
