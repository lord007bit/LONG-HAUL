class_name PhotoModePanel
extends PanelContainer
## Photo mode controls (Stage 6 F; ui-ux-plan: "free camera, time-of-day,
## filters"). Scene: photo_mode_panel.tscn holds the sliders, the filter
## dropdown and the buttons; this script fills the filter list (data), the
## key hint (current bindings) and forwards every change to PhotoMode.

signal changed(param: StringName, value: Variant)
signal capture_requested
signal reset_requested
signal exit_requested

const SCENE: String = "res://UI/Screens/photo_mode_panel.tscn"

@export var title: LocLabel
@export var fov_slider: HSlider
@export var roll_slider: HSlider
@export var hour_slider: HSlider
@export var exposure_slider: HSlider
@export var blur_slider: HSlider
@export var filter_dropdown: Dropdown
@export var capture_button: LocButton
@export var reset_button: LocButton
@export var exit_button: LocButton
@export var hint: LocLabel


static func create() -> PhotoModePanel:
	return Kit.instantiate(SCENE) as PhotoModePanel


func _ready() -> void:
	# The keyboard flies the camera and Enter takes the photo, so no control
	# keeps keyboard focus: a focused button would eat Enter (ui_accept) and a
	# focused slider the arrow keys. The mouse still works on all of them.
	for c: Control in [fov_slider, roll_slider, hour_slider, exposure_slider, blur_slider, filter_dropdown,
			capture_button, reset_button, exit_button]:
		c.focus_mode = Control.FOCUS_NONE
	var items: Array[Dictionary] = []
	for f: StringName in PhotoMode.FILTERS.keys():
		items.append({"id": f, "key": StringName("PHOTO_FILTER_" + String(f).to_upper())})
	filter_dropdown.set_items(items)
	hint.set_key(&"PHOTO_HINT", {
		"move": "%s %s %s %s" % [_key(&"accelerate"), _key(&"steer_left"), _key(&"brake"), _key(&"steer_right")],
		"up": _key(&"shift_up"), "down": _key(&"shift_down"), "fast": _key(&"clutch"),
		"photo": _key(&"photo_capture"), "exit": _key(&"photo_mode")})


static func _key(action: StringName) -> String:
	return OS.get_keycode_string(InputSetup.key_for(action))


## Shows the current settings without firing change signals.
func show_settings(s: Dictionary) -> void:
	fov_slider.set_value_no_signal(float(s["fov"]))
	roll_slider.set_value_no_signal(float(s["roll"]))
	hour_slider.set_value_no_signal(float(s["hour"]))
	exposure_slider.set_value_no_signal(float(s["exposure"]))
	blur_slider.set_value_no_signal(float(s["blur"]))
	filter_dropdown.select_id(StringName(s["filter"]))


func _on_fov_changed(v: float) -> void:
	changed.emit(&"fov", v)


func _on_roll_changed(v: float) -> void:
	changed.emit(&"roll", v)


func _on_hour_changed(v: float) -> void:
	changed.emit(&"hour", v)


func _on_exposure_changed(v: float) -> void:
	changed.emit(&"exposure", v)


func _on_blur_changed(v: float) -> void:
	changed.emit(&"blur", v)


func _on_filter_changed(id: StringName) -> void:
	changed.emit(&"filter", id)


func _on_capture_pressed() -> void:
	capture_requested.emit()


func _on_reset_pressed() -> void:
	reset_requested.emit()


func _on_exit_pressed() -> void:
	exit_requested.emit()
