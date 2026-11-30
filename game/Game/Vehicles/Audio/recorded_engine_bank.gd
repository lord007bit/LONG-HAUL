class_name RecordedEngineBank
extends RefCounted
## Recorded engine sound slot (Stage 3 decision: "keep a place for recorded
## sound"). A truck may ship real engine recordings as a bank of seamless
## loops captured at steady rpm, on load ("on") and coasting / overrun
## ("off"). When a bank exists TruckAudio plays it and EngineSynth keeps only
## the turbo, air hiss, road rumble and horn layers; with no bank the
## procedural synth plays the engine, unchanged. Since Stage 6 every roster
## truck ships a *rendered* bank (tools/audio/render_engine_banks.py) that a
## field recording can replace file for file.
##
## Bank location (docs/production/recorded-engine-sound-guide.md):
##   trucks.json sound.recorded = "res://.../engine.json"   (explicit), or
##   res://Assets/Audio/Trucks/<truck id>/engine.json        (convention).
## Manifest: {"version": 1, "truck": id, "gain_db": 0,
##   "loops": [{"file": "on_1200.ogg", "rpm": 1200, "layer": "on"}, ...]}
## Files are relative to the manifest. Loops must be imported with loop on.
##
## Mixing (pure, unit-tested in mix()): within each layer the two loops
## whose rpm bracket the engine rpm are equal-power crossfaded and pitched
## by rpm / recorded rpm (clamped 0.5..2.0); the on/off layers are
## equal-power crossfaded by throttle (exhaust brake counts as overrun).

const MANIFEST: String = "engine.json"
const CONVENTION_DIR: String = "res://Assets/Audio/Trucks/%s/"
const PITCH_MIN: float = 0.5
const PITCH_MAX: float = 2.0
const LAYERS: Array[StringName] = [&"on", &"off"]

## [{file, rpm, layer, stream}] sorted by layer then rpm.
var loops: Array[Dictionary] = []
var gain_db: float = 0.0
var source_path: String = ""


## Manifest path for a roster truck ("" when it has no recordings).
static func manifest_path(truck_id: StringName, truck_data: Dictionary = {}) -> String:
	var explicit: String = String((truck_data.get("sound", {}) as Dictionary).get("recorded", ""))
	if explicit != "":
		return explicit if explicit.ends_with(".json") else explicit.path_join(MANIFEST)
	return (CONVENTION_DIR % String(truck_id)) + MANIFEST


## The bank for a truck, or null when there is none or it is unusable (a
## missing / unloadable file is reported once with push_warning and the
## truck falls back to the synth rather than playing half a bank).
static func load_for(truck_id: StringName, truck_data: Dictionary = {}) -> RecordedEngineBank:
	var path: String = manifest_path(truck_id, truck_data)
	if not FileAccess.file_exists(path):
		return null
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (m is Dictionary):
		push_warning("RecordedEngineBank: %s is not a JSON object" % path)
		return null
	var problems: PackedStringArray = validate(m as Dictionary)
	if not problems.is_empty():
		push_warning("RecordedEngineBank: %s: %s" % [path, "; ".join(problems)])
		return null
	var bank: RecordedEngineBank = from_manifest(m as Dictionary, path.get_base_dir())
	if bank != null:
		bank.source_path = path
	return bank


## Manifest problems (empty when valid): needs at least two "on" loops with
## distinct rpm; every loop needs a file, rpm > 0 and a known layer.
static func validate(m: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	if int(m.get("version", 0)) != 1:
		out.append("version must be 1")
	var on_rpms: Dictionary = {}
	for l: Variant in m.get("loops", []):
		var d: Dictionary = l as Dictionary if l is Dictionary else {}
		if String(d.get("file", "")) == "":
			out.append("loop without a file")
		if float(d.get("rpm", 0.0)) <= 0.0:
			out.append("loop %s without rpm" % String(d.get("file", "?")))
		var layer: StringName = StringName(d.get("layer", "on"))
		if not LAYERS.has(layer):
			out.append("loop %s has unknown layer %s" % [String(d.get("file", "?")), layer])
		if layer == &"on":
			on_rpms[roundi(float(d.get("rpm", 0.0)))] = true
	if on_rpms.size() < 2:
		out.append("needs at least two on-load loops at different rpm")
	return out


## Builds the bank and loads its streams (null if any file is missing).
static func from_manifest(m: Dictionary, base_dir: String) -> RecordedEngineBank:
	var bank: RecordedEngineBank = RecordedEngineBank.new()
	bank.gain_db = float(m.get("gain_db", 0.0))
	for l: Variant in m.get("loops", []):
		var d: Dictionary = l
		var file: String = base_dir.path_join(String(d["file"]))
		var stream: AudioStream = null
		if ResourceLoader.exists(file):
			stream = ResourceLoader.load(file) as AudioStream
		if stream == null:
			push_warning("RecordedEngineBank: missing or unreadable loop %s" % file)
			return null
		bank.loops.append({"file": String(d["file"]), "rpm": float(d["rpm"]), "layer": StringName(d.get("layer", "on")), "stream": stream})
	bank.sort_loops()
	return bank


func sort_loops() -> void:
	loops.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["layer"] != b["layer"]:
			return String(a["layer"]) < String(b["layer"])
		return float(a["rpm"]) < float(b["rpm"]))


func has_layer(layer: StringName) -> bool:
	for l: Dictionary in loops:
		if l["layer"] == layer:
			return true
	return false


## Per-loop gain (linear) and pitch for the engine state; same order as
## `loops`. Silent when the engine is off.
func mix(rpm: float, throttle: float, exhaust_brake: float = 0.0, running: bool = true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l: Dictionary in loops:
		out.append({"gain": 0.0, "pitch": clampf(rpm / maxf(float(l["rpm"]), 1.0), PITCH_MIN, PITCH_MAX)})
	if not running or rpm <= 0.0 or loops.is_empty():
		return out
	var on_share: float = clampf(throttle, 0.0, 1.0) * (1.0 - clampf(exhaust_brake, 0.0, 1.0))
	if not has_layer(&"off"):
		on_share = 1.0
	var layer_gain: Dictionary = {&"on": sqrt(on_share), &"off": sqrt(1.0 - on_share)}
	for layer: StringName in LAYERS:
		var idx: Array[int] = []
		for i: int in loops.size():
			if loops[i]["layer"] == layer:
				idx.append(i)
		if idx.is_empty():
			continue
		var g: float = float(layer_gain[layer])
		if rpm <= float(loops[idx[0]]["rpm"]):
			out[idx[0]]["gain"] = g
			continue
		if rpm >= float(loops[idx[idx.size() - 1]]["rpm"]):
			out[idx[idx.size() - 1]]["gain"] = g
			continue
		for k: int in idx.size() - 1:
			var lo: float = float(loops[idx[k]]["rpm"])
			var hi: float = float(loops[idx[k + 1]]["rpm"])
			if rpm >= lo and rpm <= hi:
				var t: float = (rpm - lo) / maxf(hi - lo, 1.0)
				out[idx[k]]["gain"] = g * cos(t * PI * 0.5)
				out[idx[k + 1]]["gain"] = g * sin(t * PI * 0.5)
				break
	return out
