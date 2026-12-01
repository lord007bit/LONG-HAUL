extends SceneTree
## Writes a golden save with the CURRENT project's code (Stage 7 S7-C). Run it
## inside an old checkout of the game (tools/save/make_golden_saves.sh does
## this for every save version) so each file is a genuine vN save, written by
## that version's own SimWorld.serialize() and SaveCodec.encode():
##
##   godot --headless --path <old>/game -s <this> -- OUT.lhsave.json
##
## The world is the richest each version can build headless: a busy company
## (Tests/Support FleetFixture, v5+), else the starter career (v3+), else a
## capital-only world; then three game days run. A sidecar OUT.expect.json
## records what migration must preserve (cash, game time, trucks, account
## balances).

const SEED: int = 4242


func _class_path(name: String) -> String:
	for c: Dictionary in ProjectSettings.get_global_class_list():
		if String(c["class"]) == name:
			return String(c["path"])
	return ""


func _build() -> SimWorld:
	var fixture: String = _class_path("FleetFixture")
	if fixture != "":
		var fx: Script = load(fixture)
		if fx.has_method("busy_company"):
			return fx.call("busy_company", 4) as SimWorld
	var w: SimWorld = SimWorld.new(SEED, 6 * 3600)
	var fleet_cmds: String = _class_path("FleetCommands")
	if fleet_cmds != "":
		var fc: Script = load(fleet_cmds)
		_run(w, fc, "SetupStarterCareer", [])
		var story: String = _class_path("StoryCommands")
		if story != "":
			_run(w, load(story) as Script, "StartStory", [])
	else:
		_run(w, load(_class_path("LedgerCommands")) as Script, "InjectCapital", [5_000_000 * 100])
	return w


## Runs an inner command class of `holder` (an old version's command set),
## typed loosely because the classes differ between versions.
func _run(w: SimWorld, holder: Script, name: String, args: Array) -> void:
	var cls: GDScript = holder.get_script_constant_map()[name] as GDScript
	var cmd: Object = cls.callv(&"new", args) as Object
	w.call(&"execute", cmd)


func _truck_count(payload: Dictionary) -> int:
	var fleet: Dictionary = payload.get("fleet", {})
	var trucks: Array = fleet.get("trucks", [])
	return trucks.size()


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("make_golden: pass the output path after --")
		quit(2)
		return
	var w: SimWorld = _build()
	for i: int in 3 * 24:
		w.tick(3600)
	var payload: Dictionary = w.serialize()
	var text: String = SaveCodec.new().encode(payload, {"golden": true, "sequence": 1, "game_seconds": w.clock.game_seconds})
	var f: FileAccess = FileAccess.open(args[0], FileAccess.WRITE)
	f.store_string(text)
	f.close()
	var balances: Dictionary = {}
	var ledger: Dictionary = payload.get("ledger", {})
	for a: Variant in ledger.get("accounts", []):
		if a is Dictionary:
			var ad: Dictionary = a
			var id: String = String(ad.get("id", ""))
			balances[id] = w.ledger.balance(StringName(id))
	var expect: Dictionary = {
		"version": int(payload.get("version", 0)),
		"game_seconds": w.clock.game_seconds,
		"cash": w.ledger.balance(&"cash"),
		"trucks": _truck_count(payload),
		"balances": balances,
		"state_hash": w.state_hash(),
	}
	var e: FileAccess = FileAccess.open(args[0].replace(".lhsave.json", ".expect.json"), FileAccess.WRITE)
	e.store_string(JSON.stringify(expect, "  ", true) + "\n")
	e.close()
	print("make_golden: v%d, %d s, cash %d, %d trucks -> %s" % [expect["version"], expect["game_seconds"], expect["cash"], expect["trucks"], args[0]])
	quit(0)
