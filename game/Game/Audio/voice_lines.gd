class_name VoiceLines
extends Node
## Recorded voice slot for spoken text (Stage 6 follow-up: "dialogue and radio
## host lines must be swappable for real recordings later, like the engine
## sounds"). Today no line is voiced and every line is text; the moment a
## recording is dropped in, it plays with the text shown as its subtitle.
##
## A recording is keyed by the line's localization key and language:
##   user://voice/<lang>/<KEY>.<ext>             (preview / mod folder, first)
##   res://Assets/Audio/Voice/<lang>/<KEY>.<ext>  (shipped recordings)
## <ext> is ogg (preferred), wav or mp3. Radio host lines may also have a
## per-track take <KEY>__<track id> (see file_for()). The current UI language is tried
## first, then voice.json "fallback_language" (default "en"; "" disables the
## fallback so a Hindi player never hears English). No file = text only.
##
## Optional manifest res://Assets/Audio/Voice/voice.json:
##   {"version": 1, "fallback_language": "en",
##    "speakers": {"char.datta": {"gain_db": -1.5}, "rj.sur_sangam": {"gain_db": 0}}}
## The speaker id is the line's _speaker (char.<id>) for dialogue and
## rj.<station id> for radio hosts; it only sets loudness, never the path.
##
## Plays on the "Voice" bus; while a line plays, the music/radio is ducked
## (speaking signal -> MusicDirector.set_duck). One line at a time: a new
## line replaces the one playing. Guide: docs/production/voice-recording-guide.md.

signal speaking(on: bool)

const RES_ROOT: String = "res://Assets/Audio/Voice"
const USER_ROOT: String = "user://voice"
const MANIFEST: String = "voice.json"
const EXTENSIONS: PackedStringArray = ["ogg", "wav", "mp3"]
const BUS: StringName = &"Voice"
const VARIANT_SEP: String = "__"

## The app's voice player (AppRoot); say()/stop() are no-ops without one.
static var instance: VoiceLines = null

## Folders searched in order (tests point these at fixtures).
var roots: PackedStringArray = [USER_ROOT, RES_ROOT]
var manifest: Dictionary = {}
## Key and speaker of the line playing (or last asked for on a headless run).
var current_key: StringName = &""
var current_speaker: StringName = &""
var current_path: String = ""
## Headless runs (CI, tools) resolve lines but never start playback (as
## MusicDirector: a stream playing at quit is reported as leaked).
var audible: bool = DisplayServer.get_name() != "headless"
var player: AudioStreamPlayer


func _init() -> void:
	name = &"VoiceLines"
	process_mode = Node.PROCESS_MODE_ALWAYS
	manifest = load_manifest(RES_ROOT.path_join(MANIFEST))
	player = AudioStreamPlayer.new()
	player.name = &"Voice"
	player.bus = BUS if AudioServer.get_bus_index(BUS) >= 0 else &"Master"
	player.finished.connect(_on_finished)
	add_child(player)


static func load_manifest(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (m is Dictionary):
		push_warning("VoiceLines: %s is not a JSON object; ignored" % path)
		return {}
	return m as Dictionary


## Languages tried for a line, in order.
func languages(lang: String) -> PackedStringArray:
	var base: String = lang.get_slice("_", 0).get_slice("-", 0).to_lower()
	var out: PackedStringArray = []
	if base != "" and base != "pseudo":
		out.append(base)
	var fb: String = String(manifest.get("fallback_language", "en"))
	if fb != "" and not out.has(fb):
		out.append(fb)
	return out


## Path of the recording for `key` in `lang` (or its fallback), "" if none.
## A `variant` (the radio passes the track id) is tried first as
## <KEY>__<variant>.<ext>, so an RJ can name the song in a take of its own;
## the plain <KEY> take is the generic one.
func file_for(key: StringName, lang: String, variant: String = "") -> String:
	if key == &"":
		return ""
	var names: PackedStringArray = [String(key)]
	if variant != "":
		names.insert(0, "%s%s%s" % [key, VARIANT_SEP, variant])
	for l: String in languages(lang):
		for n: String in names:
			for root: String in roots:
				for ext: String in EXTENSIONS:
					var p: String = root.path_join(l).path_join("%s.%s" % [n, ext])
					if _exists(p):
						return p
	return ""


func has_voice(key: StringName, lang: String = "") -> bool:
	return file_for(key, lang if lang != "" else TranslationServer.get_locale()) != ""


static func _exists(p: String) -> bool:
	if p.begins_with("res://"):
		return ResourceLoader.exists(p) or FileAccess.file_exists(p)
	return FileAccess.file_exists(p)


## Loads a recording: imported resources from res://, raw files elsewhere
## (user:// lets a voice actor or modder preview a take without re-importing).
static func load_stream(p: String) -> AudioStream:
	if p == "":
		return null
	if p.begins_with("res://") and ResourceLoader.exists(p):
		return load(p) as AudioStream
	match p.get_extension().to_lower():
		"ogg":
			return AudioStreamOggVorbis.load_from_file(p)
		"wav":
			return AudioStreamWAV.load_from_file(p)
		"mp3":
			return AudioStreamMP3.load_from_file(p)
	return null


func speaker_gain_db(speaker: StringName) -> float:
	var s: Dictionary = (manifest.get("speakers", {}) as Dictionary).get(String(speaker), {})
	return float(s.get("gain_db", 0.0))


## Speaks `key` if a recording exists. Returns true when one was found (the
## caller shows the text either way: it is the subtitle).
func play_line(key: StringName, speaker: StringName = &"", lang: String = "", variant: String = "") -> bool:
	var p: String = file_for(key, lang if lang != "" else TranslationServer.get_locale(), variant)
	if p == "":
		return false
	var s: AudioStream = load_stream(p)
	if s == null:
		push_warning("VoiceLines: %s could not be loaded; text only" % p)
		return false
	stop_line()
	current_key = key
	current_speaker = speaker
	current_path = p
	player.stream = s
	player.volume_db = speaker_gain_db(speaker)
	if audible:
		player.play()
		speaking.emit(true)
	return true


func stop_line() -> void:
	var was: bool = player.playing
	player.stop()
	player.stream = null
	current_key = &""
	current_speaker = &""
	current_path = ""
	if was:
		speaking.emit(false)


func is_speaking() -> bool:
	return player.playing


func _on_finished() -> void:
	player.stream = null
	current_key = &""
	speaking.emit(false)


func _enter_tree() -> void:
	if instance == null:
		instance = self


func _exit_tree() -> void:
	player.stop()
	player.stream = null
	if instance == self:
		instance = null


## Static entry points for screens and the radio.
static func say(key: StringName, speaker: StringName = &"", variant: String = "") -> bool:
	return instance != null and instance.play_line(key, speaker, "", variant)


static func hush() -> void:
	if instance != null:
		instance.stop_line()
