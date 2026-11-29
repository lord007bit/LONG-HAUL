extends Node
## Autoload "SaveService": file IO for career saves (architecture §6.5).
## user://saves/<career>/slot_A.lhsave and slot_B.lhsave, written through
## FileAccess.open_compressed (Zstd). Writes always go to the older/invalid
## slot, so a crash mid-write never destroys the last good save (A/B flip).

signal saved(career: String, slot: String)
signal loaded(career: String, slot: String)

const ROOT: String = "user://saves"
const SLOTS: PackedStringArray = ["A", "B"]

var root_dir: String = ROOT
var codec: SaveCodec = SaveCodec.new()


func slot_path(career: String, slot: String) -> String:
	return "%s/%s/slot_%s.lhsave" % [root_dir, career, slot]


func _read_slot(career: String, slot: String) -> Dictionary:
	var p: String = slot_path(career, slot)
	if not FileAccess.file_exists(p):
		return {"ok": false, "error_key": &"ERR_SAVE_NOT_FOUND"}
	var f: FileAccess = FileAccess.open_compressed(p, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {"ok": false, "error_key": &"ERR_SAVE_CORRUPT"}
	var text: String = f.get_as_text()
	f.close()
	return codec.decode(text)


## Returns the newest valid slot ("A"/"B") or "" if none.
func newest_valid_slot(career: String) -> String:
	var best: String = ""
	var best_seq: int = -1
	for s: String in SLOTS:
		var r: Dictionary = _read_slot(career, s)
		if r["ok"]:
			var seq: int = int((r["meta"] as Dictionary).get("sequence", 0))
			if seq > best_seq:
				best_seq = seq
				best = s
	return best


func save_world(career: String, world: SimWorld, meta: Dictionary = {}) -> Error:
	var dir: String = "%s/%s" % [root_dir, career]
	var err: Error = DirAccess.make_dir_recursive_absolute(dir)
	if err != OK:
		return err
	var newest: String = newest_valid_slot(career)
	var seq: int = 0
	if newest != "":
		seq = int((_read_slot(career, newest)["meta"] as Dictionary).get("sequence", 0))
	var target: String = "A" if newest == "B" or newest == "" else "B"
	var m: Dictionary = meta.duplicate()
	m["sequence"] = seq + 1
	m["game_seconds"] = world.clock.game_seconds
	var text: String = codec.encode(world.serialize(), m)
	var f: FileAccess = FileAccess.open_compressed(slot_path(career, target), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.close()
	# Verify what was written before reporting success.
	if not _read_slot(career, target)["ok"]:
		return ERR_FILE_CORRUPT
	saved.emit(career, target)
	return OK


## Loads the newest valid slot; falls back to the other slot if one is corrupt.
func load_world(career: String) -> SimWorld:
	var slot: String = newest_valid_slot(career)
	if slot == "":
		return null
	var r: Dictionary = _read_slot(career, slot)
	loaded.emit(career, slot)
	return SimWorld.deserialize(r["payload"])


func list_careers() -> PackedStringArray:
	var out: PackedStringArray = []
	if not DirAccess.dir_exists_absolute(root_dir):
		return out
	for d: String in DirAccess.get_directories_at(root_dir):
		if newest_valid_slot(d) != "":
			out.append(d)
	return out


func career_meta(career: String) -> Dictionary:
	var slot: String = newest_valid_slot(career)
	if slot == "":
		return {}
	return _read_slot(career, slot)["meta"]


func delete_career(career: String) -> void:
	for s: String in SLOTS:
		var p: String = slot_path(career, s)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	DirAccess.remove_absolute("%s/%s" % [root_dir, career])
