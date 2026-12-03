class_name DrivingHud
extends MarginContainer
## Driving HUD (Stage 8 E5, item-e-audit G2, G6, G7): speedometer + RPM dial
## cluster, fuel / air / fatigue gauges, cab telltale lamps, and "4→5" gear
## transition display. Keeps the telemetry rows inside `dev_box` for the F3
## developer overlay and the verification area.

const SCENE: String = "res://UI/Screens/driving_hud.tscn"

@export var panel: PanelContainer
@export var cluster: HudGaugeCluster
@export var dev_box: VBoxContainer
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


static func _gear_token(g: int) -> String:
	if g == 0:
		return TranslationServer.translate(&"HUD_GEAR_NEUTRAL")
	if g < 0:
		return TranslationServer.translate(&"HUD_GEAR_REVERSE")
	return str(g)


## Stage 8 E5 (G7): while a shift is in progress, show "4→5" (from -> target)
## instead of "N".
static func gear_view_model(t: Dictionary) -> Dictionary:
	var g: int = int(t.get("gear", 0))
	var tgt: int = int(t.get("target_gear", g))
	var shifting: bool = bool(t.get("shifting", false)) or (g == 0 and tgt != 0)
	if shifting and tgt != 0:
		var from_g: int = int(t.get("shift_from", 0))
		if from_g == tgt:
			from_g = 0
		return {"key": &"HUD_GEAR_SHIFT", "args": {"from": _gear_token(from_g), "to": _gear_token(tgt)}}
	if g == 0:
		return {"key": &"HUD_GEAR_NEUTRAL", "args": {}}
	if g < 0:
		return {"key": &"HUD_GEAR_REVERSE", "args": {}}
	return {"key": &"UI_COMMON_INT_VALUE", "args": {"value": g}}


func show_telemetry(t: Dictionary, model_key: StringName, fatigue_pct: float = -1.0) -> void:
	speed_row.set_value(&"FMT_KMH_VALUE", {"kmh": int(round(absf(float(t.get("speed_kmh", 0.0)))))})
	rpm_row.set_value(&"UI_COMMON_INT_VALUE", {"value": int(t.get("rpm", 0.0))})
	var gvm: Dictionary = gear_view_model(t)
	gear_row.set_value(StringName(gvm["key"]), gvm["args"] as Dictionary)
	surface_row.set_value(StringName("HUD_SURFACE_" + String(t.get("surface", &"asphalt_dry")).to_upper()))
	brake_row.set_value(&"FMT_CELSIUS_VALUE", {"celsius": int(t.get("brake_temp_c", 20.0))})
	model_row.set_value(model_key)
	if cluster != null:
		cluster.update_cluster(t, gvm, fatigue_pct)


## Developer readouts (physics model, surface, raw table): the open world shows
## them only together with the F3 overlay (Stage 8 E1/E5, item-e-audit G2).
func set_dev_rows(on: bool) -> void:
	model_row.visible = on
	surface_row.visible = on
	if dev_box != null:
		dev_box.visible = on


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
