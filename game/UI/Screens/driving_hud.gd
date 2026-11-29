class_name DrivingHud
extends MarginContainer
## Driving HUD for the verification area. Scene: driving_hud.tscn (layout and
## row captions); this script only writes telemetry values.

const SCENE: String = "res://UI/Screens/driving_hud.tscn"

@export var panel: PanelContainer
@export var speed_row: KeyValueRow
@export var rpm_row: KeyValueRow
@export var gear_row: KeyValueRow
@export var surface_row: KeyValueRow
@export var brake_row: KeyValueRow
@export var model_row: KeyValueRow
@export var hint: LocLabel


static func create() -> DrivingHud:
	return Kit.instantiate(SCENE) as DrivingHud


func show_telemetry(t: Dictionary, model_key: StringName) -> void:
	speed_row.set_value(&"FMT_KMH_VALUE", {"kmh": int(round(absf(float(t["speed_kmh"]))))})
	rpm_row.set_value(&"UI_COMMON_INT_VALUE", {"value": int(t["rpm"])})
	var g: int = int(t["gear"])
	gear_row.set_value(&"HUD_GEAR_NEUTRAL" if g == 0 else (&"HUD_GEAR_REVERSE" if g < 0 else &"UI_COMMON_INT_VALUE"), {"value": g})
	surface_row.set_value(StringName("HUD_SURFACE_" + String(t["surface"]).to_upper()))
	brake_row.set_value(&"FMT_CELSIUS_VALUE", {"celsius": int(t["brake_temp_c"])})
	model_row.set_value(model_key)
