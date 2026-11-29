class_name TruckControls
extends RefCounted
## Driver inputs for a truck (player, AI or scripted benchmark). Analogue
## inputs are levels; the *_requested flags are one-shot edges consumed by
## TruckBody on the next physics tick.

var throttle: float = 0.0
var brake: float = 0.0
var steer: float = 0.0      # -1 left .. +1 right
var clutch: float = 0.0     # 0 released (engaged) .. 1 pedal down; used when the auto-clutch is off
var handbrake: bool = false
var shift_up_requested: bool = false
var shift_down_requested: bool = false
var parking_toggle_requested: bool = false
var retarder_delta: int = 0
var diff_lock_toggle_requested: bool = false
var lift_axle_toggle_requested: bool = false
var couple_toggle_requested: bool = false
var engine_toggle_requested: bool = false


func read_player_input() -> void:
	throttle = Input.get_action_strength(&"accelerate")
	brake = Input.get_action_strength(&"brake")
	steer = Input.get_action_strength(&"steer_right") - Input.get_action_strength(&"steer_left")
	clutch = Input.get_action_strength(&"clutch")
	handbrake = Input.is_action_pressed(&"handbrake")
	shift_up_requested = shift_up_requested or Input.is_action_just_pressed(&"shift_up")
	shift_down_requested = shift_down_requested or Input.is_action_just_pressed(&"shift_down")
	parking_toggle_requested = parking_toggle_requested or Input.is_action_just_pressed(&"parking_brake")
	if Input.is_action_just_pressed(&"retarder_up"):
		retarder_delta += 1
	if Input.is_action_just_pressed(&"retarder_down"):
		retarder_delta -= 1
	diff_lock_toggle_requested = diff_lock_toggle_requested or Input.is_action_just_pressed(&"diff_lock")
	lift_axle_toggle_requested = lift_axle_toggle_requested or Input.is_action_just_pressed(&"lift_axle")
	couple_toggle_requested = couple_toggle_requested or Input.is_action_just_pressed(&"trailer_couple")
	engine_toggle_requested = engine_toggle_requested or Input.is_action_just_pressed(&"engine_toggle")
