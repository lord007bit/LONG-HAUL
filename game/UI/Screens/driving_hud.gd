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
## Skill-unlocked driving aids (DriveAids readouts), one badge per aid.
@export var aids_box: VBoxContainer
var _aid_ids: Array[String] = []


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


## Developer readouts (physics model, surface): the open world shows them
## only together with the F3 overlay (Stage 8 E1, item-e-audit G2).
func set_dev_rows(on: bool) -> void:
	model_row.visible = on
	surface_row.visible = on


## Shows DriveAids.readouts(): rebuilds the badges only when the set of
## aids changes, otherwise updates them in place (called every frame).
func show_aids(readouts: Array[Dictionary]) -> void:
	var ids: Array[String] = []
	for r: Dictionary in readouts:
		ids.append(String(r["id"]))
	if ids != _aid_ids:
		_aid_ids = ids
		FleetUi.clear(aids_box)
		for r: Dictionary in readouts:
			aids_box.add_child(StatusBadge.create())
	aids_box.visible = not readouts.is_empty()
	for i: int in readouts.size():
		var r: Dictionary = readouts[i]
		(aids_box.get_child(i) as StatusBadge).set_status(StatusBadge.Status.WARN if bool(r["warn"]) else StatusBadge.Status.OK,
			StringName(r["key"]), r["args"])
