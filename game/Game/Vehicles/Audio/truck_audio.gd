class_name TruckAudio
extends Node
## Plays the player truck's procedural sound (EngineSynth) through an
## AudioStreamGenerator on the SFX bus. Reads only presentation state
## (telemetry + controls): engine rpm/load/boost, exhaust brake, air-brake
## release hiss, road speed, horn. Interior vs exterior is a filter on the
## SFX bus left for the audio pass (Stage 7); the cab view is the default mix.

const MIX_RATE: float = 22050.0
const BUFFER_S: float = 0.12

var truck: TruckBody
var synth: EngineSynth
var player: AudioStreamPlayer
var horn_pressed: bool = false
var _last_air_bar: float = -1.0
var _hiss: float = 0.0


static func attach(p_truck: TruckBody) -> TruckAudio:
	var a: TruckAudio = TruckAudio.new()
	a.name = &"TruckAudio"
	a.truck = p_truck
	a.synth = EngineSynth.for_truck(TruckCatalog.shared().truck_data(p_truck.spec.id), MIX_RATE)
	p_truck.add_child(a)
	return a


func _ready() -> void:
	var gen: AudioStreamGenerator = AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = BUFFER_S
	player = AudioStreamPlayer.new()
	player.name = &"Player"
	player.stream = gen
	player.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	add_child(player)
	player.play()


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
	if frames > 0:
		pb.push_buffer(synth.fill(frames, params(delta)))
