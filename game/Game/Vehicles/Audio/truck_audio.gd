class_name TruckAudio
extends Node
## Plays the player truck's sound on the SFX bus: the procedural EngineSynth
## through an AudioStreamGenerator, and, when the truck has a recorded engine
## bank (RecordedEngineBank; every roster truck has a rendered one since Stage 6), looped audio for the engine
## itself with the synth's engine tone muted. Reads only presentation state
## (telemetry + controls): engine rpm/load/boost, exhaust brake, air-brake
## release hiss, road speed, horn. Interior vs exterior is a filter on the
## SFX bus left for the audio pass (Stage 7); the cab view is the default mix.

const MIX_RATE: float = 22050.0
const BUFFER_S: float = 0.12
## Wall-clock time the audio thread gets to drop a stopped playback before
## the generator streams are released at quit (settle_before_quit).
const RETIRE_SETTLE_MS: int = 250

## Generator streams of TruckAudio nodes that have left the tree, reused by
## the next ones and released only at quit. Godot's
## AudioStreamGeneratorPlayback keeps a raw pointer to its
## AudioStreamGenerator, and the audio thread reads it while a stopped
## playback fades out. Freeing the stream together with the player let the mixer
## read freed memory (Stage 7 S7-W1: an intermittent access violation when
## leaving the road). A generator holds only settings, so one is safely shared
## by a fading playback and a new one.
static var _retired: Array[AudioStreamGenerator] = []
static var _last_retired_ms: int = -1

var truck: TruckBody
var synth: EngineSynth
var player: AudioStreamPlayer
## Recorded engine loops (null = procedural engine).
var bank: RecordedEngineBank = null
var loop_players: Array[AudioStreamPlayer] = []
var horn_pressed: bool = false
var _last_air_bar: float = -1.0
var _hiss: float = 0.0


static func attach(p_truck: TruckBody) -> TruckAudio:
	var a: TruckAudio = TruckAudio.new()
	a.name = &"TruckAudio"
	a.truck = p_truck
	var data: Dictionary = TruckCatalog.shared().truck_data(p_truck.spec.id)
	a.synth = EngineSynth.for_truck(data, MIX_RATE)
	a.bank = RecordedEngineBank.load_for(p_truck.spec.id, data)
	if a.bank != null:
		a.synth.engine_gain = 0.0
	p_truck.add_child(a)
	return a


func _ready() -> void:
	var gen: AudioStreamGenerator = _retired.pop_back() if not _retired.is_empty() else AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = BUFFER_S
	player = AudioStreamPlayer.new()
	player.name = &"Player"
	player.stream = gen
	player.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	add_child(player)
	player.play()
	if bank != null:
		for l: Dictionary in bank.loops:
			var lp: AudioStreamPlayer = AudioStreamPlayer.new()
			lp.name = StringName("Loop_%s_%d" % [l["layer"], roundi(float(l["rpm"]))])
			lp.stream = l["stream"]
			lp.bus = player.bus
			lp.volume_db = -80.0
			add_child(lp)
			lp.play()
			loop_players.append(lp)


func _exit_tree() -> void:
	if player == null:
		return
	var gen: AudioStreamGenerator = player.stream as AudioStreamGenerator
	player.stop()
	if gen != null and not _retired.has(gen):
		_retired.append(gen)
		_last_retired_ms = Time.get_ticks_msec()


## Called by AppRoot right before quitting. It waits (blocking, at most
## RETIRE_SETTLE_MS of wall-clock time) until the audio thread has dropped the last
## stopped playback, then releases the retired generator streams. The engine
## frees script statics before it stops the audio thread, so they must not
## outlive this call.
static func settle_before_quit() -> void:
	if _last_retired_ms >= 0:
		var wait_ms: int = RETIRE_SETTLE_MS - (Time.get_ticks_msec() - _last_retired_ms)
		if wait_ms > 0:
			OS.delay_msec(wait_ms)
	_retired.clear()
	_last_retired_ms = -1


static func retired_count() -> int:
	return _retired.size()


## Synth parameters from the truck state (separate for tests).
func params(delta: float) -> Dictionary:
	var t: Dictionary = truck.telemetry()
	var air: float = float(t.get("air_bar", 0.0))
	# Air dumped from the brake chambers on release: a short hiss whose
	# loudness follows the pressure drop.
	if _last_air_bar >= 0.0 and air < _last_air_bar - 0.02:
		_hiss = minf(1.0, _hiss + (_last_air_bar - air) * 4.0)
	_last_air_bar = air
	_hiss = maxf(0.0, _hiss - delta * 2.5)
	var exb: float = 0.0
	if int(t.get("retarder_stage", 0)) > 0 and truck.controls.throttle < 0.05:
		exb = float(int(t.get("retarder_stage", 0))) / float(maxi(int(t.get("retarder_max", 1)), 1))
	return {"rpm": float(t.get("rpm", 0.0)), "load": truck.controls.throttle, "running": bool(t.get("engine_running", true)),
		"boost": float(t.get("boost", 0.0)), "exhaust_brake": exb, "hiss": _hiss,
		"speed_ms": float(t.get("speed_kmh", 0.0)) / 3.6, "horn": horn_pressed}


func _process(delta: float) -> void:
	if truck == null or player == null:
		return
	horn_pressed = truck.player_controlled and InputMap.has_action(&"horn") and Input.is_action_pressed(&"horn")
	var pb: AudioStreamGeneratorPlayback = player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var frames: int = pb.get_frames_available()
	var p: Dictionary = params(delta)
	if frames > 0:
		pb.push_buffer(synth.fill(frames, p))
	if bank != null:
		apply_bank_mix(p)


## Recorded loops: gain and pitch per loop from the engine state.
func apply_bank_mix(p: Dictionary) -> void:
	var m: Array[Dictionary] = bank.mix(float(p["rpm"]), float(p["load"]), float(p["exhaust_brake"]), bool(p["running"]))
	for i: int in mini(m.size(), loop_players.size()):
		var g: float = float(m[i]["gain"])
		loop_players[i].volume_db = (linear_to_db(g) + bank.gain_db) if g > 0.0001 else -80.0
		loop_players[i].pitch_scale = float(m[i]["pitch"])
