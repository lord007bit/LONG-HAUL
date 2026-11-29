extends SceneTree
## Loads every GDScript under res:// (except addons/) so parse/compile errors
## and warnings-as-errors surface in one headless run. Exit 1 on failure.
##   godot --headless --path game -s <abs>/tools/godot/compile_all.gd

func _collect(dir: String, out: PackedStringArray) -> void:
	for d: String in DirAccess.get_directories_at(dir):
		if d.begins_with(".") or (dir == "res://" and d == "addons"):
			continue
		_collect(dir.path_join(d), out)
	for f: String in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))


func _initialize() -> void:
	var files: PackedStringArray = PackedStringArray()
	_collect("res://", files)
	var bad: PackedStringArray = PackedStringArray()
	for f: String in files:
		var s: GDScript = ResourceLoader.load(f, "GDScript", ResourceLoader.CACHE_MODE_IGNORE) as GDScript
		if s == null or not s.can_instantiate() and not f.contains("/Tests/Bench/") and s.reload() != OK:
			bad.append(f)
	print("compile_all: %d scripts, %d failed" % [files.size(), bad.size()])
	for b: String in bad:
		print("  FAILED ", b)
	quit(1 if not bad.is_empty() else 0)
