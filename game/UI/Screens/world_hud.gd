class_name WorldHud
extends Control
## Open-world HUD (Stage 8 E5, item-e-audit G1, G2): compact time/weather +
## navigation strip with heading-up mini-map (top-left), active freight
## contract & ETA card, contextual Pehla Load tutorial banner, and on-demand
## F1 controls overlay.

const SCENE: String = "res://UI/Screens/world_hud.tscn"
const SEASON_KEY: Dictionary = {&"winter": &"HUD_SEASON_WINTER", &"summer": &"HUD_SEASON_SUMMER",
	&"monsoon": &"HUD_SEASON_MONSOON", &"post_monsoon": &"HUD_SEASON_POST_MONSOON"}
const WEATHER_KEY: Dictionary = {&"clear": &"HUD_WEATHER_CLEAR", &"haze": &"HUD_WEATHER_HAZE", &"cloudy": &"HUD_WEATHER_CLOUDY",
	&"rain": &"HUD_WEATHER_RAIN", &"heavy_rain": &"HUD_WEATHER_HEAVY_RAIN", &"fog": &"HUD_WEATHER_FOG"}

@export var info_panel: PanelContainer
@export var time_row: KeyValueRow
@export var season_row: KeyValueRow
@export var weather_row: KeyValueRow
@export var road_row: KeyValueRow
@export var near_row: KeyValueRow
@export var route_row: KeyValueRow
@export var traffic_row: KeyValueRow
@export var mini_map: HudMiniMap
@export var help_chip: LocLabel
@export var contract_panel: PanelContainer
@export var contract_head: LocLabel
@export var contract_step: LocLabel
@export var contract_eta: LocLabel
@export var tutorial_panel: PanelContainer
@export var tutorial_title: LocLabel
@export var tutorial_body: LocLabel
@export var help_panel: PanelContainer
@export var hint: LocLabel
@export var loading_panel: PanelContainer
@export var loading_label: LocLabel

var help_shown: bool = false


static func create() -> WorldHud:
	return Kit.instantiate(SCENE) as WorldHud


func _ready() -> void:
	if help_chip != null:
		help_chip.set_key(&"HUD_HELP_CHIP", {"key": "F1"})


func set_loading(on: bool, progress_pct: int = 0) -> void:
	loading_panel.visible = on
	info_panel.visible = not on
	if on:
		contract_panel.visible = false
		tutorial_panel.visible = false
		help_panel.visible = false
		loading_label.set_key(&"UI_WORLD_LOADING_PCT", {"pct": progress_pct})
	else:
		help_panel.visible = help_shown


func set_dev_rows(on: bool) -> void:
	traffic_row.visible = on
	season_row.visible = on


func set_help_visible(on: bool) -> void:
	help_shown = on
	if not loading_panel.visible:
		help_panel.visible = on


func toggle_help() -> bool:
	set_help_visible(not help_shown)
	return help_shown


func update_minimap(network: RoadNetwork, pos: Vector2, heading_rad: float, route: RoadRoute) -> void:
	if mini_map != null:
		mini_map.set_map_state(network, pos, heading_rad, route)


## vm keys: game_seconds, season, weather, road_key, near_key, route_key,
## route_km, traffic, help_key, contract (Dictionary), tutorial (Dictionary).
func show_world(vm: Dictionary) -> void:
	time_row.set_value(&"FMT_DAY_TIME", GameTimeFormat.day_time_args(int(vm.get("game_seconds", 0))))
	season_row.set_value(SEASON_KEY.get(StringName(vm.get("season", &"winter")), &"HUD_SEASON_WINTER"))
	weather_row.set_value(WEATHER_KEY.get(StringName(vm.get("weather", &"clear")), &"HUD_WEATHER_CLEAR"))
	var road: StringName = vm.get("road_key", &"")
	road_row.set_value(road if road != &"" else &"HUD_WORLD_OFF_ROAD")
	var near: StringName = vm.get("near_key", &"")
	near_row.set_value(near if near != &"" else &"HUD_WORLD_NOWHERE")
	var route: StringName = vm.get("route_key", &"")
	if route == &"":
		route_row.set_value(&"HUD_WORLD_NO_ROUTE")
	else:
		route_row.set_value(&"HUD_WORLD_ROUTE_WORKSHOP" if bool(vm.get("route_workshop", false)) else &"HUD_WORLD_ROUTE_REMAINING",
			{"place": route, "km": int(vm.get("route_km", 0))})
	traffic_row.set_value(&"HUD_WORLD_TRAFFIC_COUNT", {"count": int(vm.get("traffic", 0))})
	if help_chip != null and vm.has("help_key"):
		help_chip.set_key(&"HUD_HELP_CHIP", {"key": str(vm["help_key"])})

	var con: Dictionary = vm.get("contract", {}) as Dictionary
	if contract_panel != null:
		contract_panel.visible = not loading_panel.visible and not con.is_empty()
		if not con.is_empty():
			contract_head.set_key(&"HUD_CONTRACT_HEAD", {"cargo": con["cargo_key"], "to": con["to_key"]})
			contract_step.set_key(StringName(con["step_key"]), con["step_args"] as Dictionary)
			var hrs: float = float(con.get("hours_left", 0.0))
			if hrs < 0.0:
				contract_eta.set_key(&"HUD_CONTRACT_LATE", {"hours": "%.1f" % absf(hrs)})
				contract_eta.modulate = Color(0.95, 0.34, 0.30, 1.0)
			else:
				contract_eta.set_key(&"HUD_CONTRACT_DEADLINE", {"hours": "%.1f" % hrs})
				contract_eta.modulate = Color(0.96, 0.76, 0.24, 1.0) if hrs < 2.5 else Color(0.68, 0.88, 0.74, 1.0)

	var tut: Dictionary = vm.get("tutorial", {}) as Dictionary
	if tutorial_panel != null:
		tutorial_panel.visible = not loading_panel.visible and not tut.is_empty()
		if not tut.is_empty():
			tutorial_title.set_key(&"HUD_TUT_TITLE")
			tutorial_body.set_key(StringName(tut["key"]), tut["args"] as Dictionary)
