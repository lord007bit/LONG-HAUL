class_name TruckControls
extends RefCounted
## Driver inputs for a truck (player, AI or scripted benchmark).

var throttle: float = 0.0
var brake: float = 0.0
var steer: float = 0.0      # -1 left .. +1 right
var handbrake: bool = false
var shift_up_requested: bool = false
var shift_down_requested: bool = false


func read_player_input() -> void:
	throttle = Input.get_action_strength(&"accelerate")
	brake = Input.get_action_strength(&"brake")
	steer = Input.get_action_strength(&"steer_right") - Input.get_action_strength(&"steer_left")
	handbrake = Input.is_action_pressed(&"handbrake")
	shift_up_requested = Input.is_action_just_pressed(&"shift_up")
	shift_down_requested = Input.is_action_just_pressed(&"shift_down")
