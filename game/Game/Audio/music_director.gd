class_name MusicDirector
extends Node
## Music on the Music bus (Stage 6 E2): the title score on menus and the
## in-cab radio while driving. All music is original (rendered by
## tools/audio/render_music.py); the stations and RJs in
## res://Data/Audio/radio.json are fictional (game-design-document.md:
## "an in-cab radio with fictional stations in regional languages").
##
## Stations are "live": each one runs on its own clock from the moment the
## game starts, so tuning away and back lands later in the programme, as on
## a real radio, instead of restarting the track. A new track on the tuned
## station is introduced by one of the station's RJ lines (announce signal ->
## toast). The tuned station (or "off") is a player preference in
## settings.cfg, not career save data.

signal announce(key: StringName, args: Dictionary)

const DATA_PATH: String = "res://Data/Audio/radio.json"
const OFF: StringName = &"off"
const FADE_S: float = 1.2
const SETTING_SECTION: String = "audio"
const SETTING_KEY: String = "radio_station"

enum Mode { SILENT, SCORE, RADIO }

var data: Dictionary = {}
var mode: Mode = Mode.SILENT
## Tuned station id, or OFF.
var station: StringName = &""
## Seconds since the director started; drives every station's programme.
var clock_s: float = 0.0
var current_track: StringName = &""
## False on a headless run (CI, tools): the state still follows the mode and
## station, but no playback starts. Nothing is heard there anyway, and Godot's
## AudioServer::finish() never frees a playback still in its list at quit,
## so a stream playing on exit is reported as leaked by the smoke test.
var audible: bool = DisplayServer.get_name() != "headless"
var player: AudioStreamPlayer
var _fading: AudioStreamPlayer
var _fade_left: float = 0.0
var _streams: Dictionary = {}
var _rj_turn: int = 0
## Music level under a spoken line (VoiceLines.speaking -> set_duck).
const DUCK_DB: float = -9.0
var _duck_db: float = 0.0
var _active: bool = false


static func load_data(path: String = DATA_PATH) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("MusicDirector: %s missing; no music" % path)
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d as Dictionary if d is Dictionary else {}


func _init() -> void:
	name = &"MusicDirector"
	# The radio keeps playing while the game is paused (photo mode).
	process_mode = Node.PROCESS_MODE_ALWAYS
	data = load_data()
	player = _make_player(&"Music")
	_fading = _make_player(&"Fading")
	player.finished.connect(_on_finished)


func _make_player(n: StringName) -> AudioStreamPlayer:
	var p: AudioStreamPlayer = AudioStreamPlayer.new()
	p.name = n
	p.bus = &"Music" if AudioServer.get_bus_index(&"Music") >= 0 else &"Master"
	add_child(p)
	return p


func station_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for s: Variant in data.get("stations", []):
		out.append(StringName((s as Dictionary)["id"]))
	return out


func station_data(id: StringName) -> Dictionary:
	for s: Variant in data.get("stations", []):
		if StringName((s as Dictionary)["id"]) == id:
			return s as Dictionary
	return {}


func track_data(id: StringName) -> Dictionary:
	return (data.get("tracks", {}) as Dictionary).get(String(id), {}) as Dictionary


func stream_for(track: StringName) -> AudioStream:
	if _streams.has(track):
		return _streams[track] as AudioStream
	var path: String = String(track_data(track).get("file", ""))
	var s: AudioStream = load(path) as AudioStream if path != "" and ResourceLoader.exists(path) else null
	if s == null:
		push_warning("MusicDirector: track %s (%s) did not load" % [track, path])
	_streams[track] = s
	return s


func track_length(track: StringName) -> float:
	var s: AudioStream = stream_for(track)
	return maxf(s.get_length(), 1.0) if s != null else 1.0


## Saved preference (first station by default).
func saved_station() -> StringName:
	var ids: Array[StringName] = station_ids()
	var fallback: StringName = ids[0] if not ids.is_empty() else OFF
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var settings: Node = tree.root.get_node_or_null(^"SettingsService") if tree != null else null
	if settings == null:
		return fallback
	var v: StringName = StringName(str(settings.call(&"get_value", SETTING_SECTION, SETTING_KEY)))
	return v if v == OFF or ids.has(v) else fallback


func _save_station(id: StringName) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var settings: Node = tree.root.get_node_or_null(^"SettingsService") if tree != null else null
	if settings != null:
		settings.call(&"set_value", SETTING_SECTION, SETTING_KEY, String(id))


# --- Modes -------------------------------------------------------------------
## Menus: the title score, looping.
func play_score() -> void:
	var t: StringName = StringName(str((data.get("score", {}) as Dictionary).get("menu", "")))
	if mode == Mode.SCORE and current_track == t and _active:
		return
	mode = Mode.SCORE
	_start(t, 0.0)


## Driving: the radio on the saved station (or silent when it is off).
func start_radio(id: StringName = &"") -> void:
	mode = Mode.RADIO
	tune(id if id != &"" else saved_station(), false)


## True while a track is (logically) on: the score, or a tuned station.
func is_playing() -> bool:
	return _active


func stop() -> void:
	mode = Mode.SILENT
	current_track = &""
	_start(&"", 0.0)


## Next station in the list, then off, then the first again. Returns the
## new station id and announces it.
func next_station() -> StringName:
	var ids: Array[StringName] = station_ids()
	var i: int = ids.find(station)
	var next: StringName = OFF if i == ids.size() - 1 else ids[i + 1] if i >= 0 else (ids[0] if not ids.is_empty() else OFF)
	tune(next, true)
	return next


func tune(id: StringName, remember: bool = true) -> void:
	station = id
	if remember:
		_save_station(id)
	if id == OFF or station_data(id).is_empty():
		station = OFF
		current_track = &""
		_start(&"", 0.0)
		if remember:
			announce.emit(&"HUD_RADIO_OFF", {})
		return
	if remember:
		announce.emit(&"HUD_RADIO_TUNED", {"station": StringName(station_data(id)["name_key"])})
	var on_air: Dictionary = programme(id, clock_s)
	_start(StringName(on_air["track"]), float(on_air["offset"]))
	_introduce()


## What a station is playing at a given clock time: {"track", "offset"}.
## Each station's playlist loops end to end from its own start offset, so
## the stations are out of step with each other.
func programme(id: StringName, at_s: float) -> Dictionary:
	var tracks: Array = station_data(id).get("tracks", [])
	if tracks.is_empty():
		return {"track": &"", "offset": 0.0}
	var total: float = 0.0
	for t: Variant in tracks:
		total += track_length(StringName(t))
	var ids: Array[StringName] = station_ids()
	var pos: float = fposmod(at_s + total * float(ids.find(id)) / maxf(ids.size(), 1.0), total)
	for t: Variant in tracks:
		var l: float = track_length(StringName(t))
		if pos < l:
			return {"track": StringName(t), "offset": pos}
		pos -= l
	return {"track": StringName(tracks[0]), "offset": 0.0}


func _introduce() -> void:
	if mode != Mode.RADIO or station == OFF or current_track == &"":
		return
	var rj: Array = station_data(station).get("rj_keys", [])
	if rj.is_empty():
		return
	var key: StringName = StringName(rj[_rj_turn % rj.size()])
	_rj_turn += 1
	announce.emit(key, {"track": StringName(track_data(current_track).get("title_key", ""))})
	# The RJ is heard too once a recording exists (VoiceLines; text otherwise).
	VoiceLines.say(key, StringName("rj." + String(station)), String(current_track))


## Lowers the music while a recorded line plays.
func set_duck(on: bool) -> void:
	_duck_db = DUCK_DB if on else 0.0
	if _active:
		player.volume_db = _duck_db


func _start(track: StringName, offset: float) -> void:
	# Crossfade: the playing track fades out on the second player.
	_active = false
	if player.playing:
		_fading.stream = player.stream
		_fading.volume_db = player.volume_db
		_fading.play(player.get_playback_position())
		_fade_left = FADE_S
	player.stop()
	current_track = track
	var s: AudioStream = stream_for(track) if track != &"" else null
	player.stream = s
	if s == null:
		return
	player.volume_db = _duck_db
	_active = true
	if audible:
		player.play(clampf(offset, 0.0, maxf(track_length(track) - 0.5, 0.0)))


func _on_finished() -> void:
	match mode:
		Mode.SCORE:
			if audible:
				player.play(0.0)
		Mode.RADIO:
			if station == OFF:
				return
			var tracks: Array = station_data(station).get("tracks", [])
			var i: int = tracks.find(String(current_track))
			_start(StringName(tracks[(i + 1) % tracks.size()]), 0.0)
			_introduce()


func _process(delta: float) -> void:
	clock_s += delta
	if _fade_left > 0.0:
		_fade_left -= delta
		_fading.volume_db = linear_to_db(maxf(_fade_left / FADE_S, 0.0001))
		if _fade_left <= 0.0:
			_fading.stop()


## Stop playback before the players go: a stream still playing at quit is
## held by the AudioServer and reported as leaked.
func _exit_tree() -> void:
	player.stop()
	_fading.stop()
	player.stream = null
	_fading.stream = null
	_streams.clear()


func _unhandled_input(event: InputEvent) -> void:
	if mode == Mode.RADIO and event.is_action_pressed(&"radio_next"):
		next_station()
		get_viewport().set_input_as_handled()
