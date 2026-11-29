class_name DrivingHud
extends MarginContainer
## Driving HUD for the verification area (kit components only).

var panel: PanelContainer
var speed_row: KeyValueRow
var rpm_row: KeyValueRow
var gear_row: KeyValueRow
var surface_row: KeyValueRow
var brake_row: KeyValueRow
var model_row: KeyValueRow
var hint: LocLabel


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	add_theme_constant_override("margin_left", 16)
	add_theme_constant_override("margin_bottom", 16)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel = PanelContainer.new()
	panel.theme_type_variation = &"PanelHud"
	panel.custom_minimum_size = Vector2(300, 0)
	add_child(panel)
	var v: VBoxContainer = Kit.vbox(2)
	panel.add_child(v)
	speed_row = KeyValueRow.new(&"HUD_SPEED")
	rpm_row = KeyValueRow.new(&"HUD_RPM")
	gear_row = KeyValueRow.new(&"HUD_GEAR")
	surface_row = KeyValueRow.new(&"HUD_SURFACE")
	brake_row = KeyValueRow.new(&"HUD_BRAKE_TEMP")
	model_row = KeyValueRow.new(&"HUD_PHYSICS_MODEL")
	for r: KeyValueRow in [speed_row, rpm_row, gear_row, surface_row, brake_row, model_row]:
		v.add_child(r)
	hint = LocLabel.new(&"HUD_CONTROLS_HINT", {}, &"LabelCaption")
	v.add_child(hint)


func show_telemetry(t: Dictionary, model_key: StringName) -> void:
	speed_row.set_value(&"FMT_KMH_VALUE", {"kmh": int(round(absf(float(t["speed_kmh"]))))})
	rpm_row.set_value(&"UI_COMMON_INT_VALUE", {"value": int(t["rpm"])})
	var g: int = int(t["gear"])
	gear_row.set_value(&"HUD_GEAR_NEUTRAL" if g == 0 else (&"HUD_GEAR_REVERSE" if g < 0 else &"UI_COMMON_INT_VALUE"), {"value": g})
	surface_row.set_value(StringName("HUD_SURFACE_" + String(t["surface"]).to_upper()))
	brake_row.set_value(&"FMT_CELSIUS_VALUE", {"celsius": int(t["brake_temp_c"])})
	model_row.set_value(model_key)
