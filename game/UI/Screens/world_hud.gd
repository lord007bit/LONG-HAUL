class_name WorldHud
extends Control
## Open-world HUD (top left): game time, season, weather, current road,
## nearest place, active route and traffic count, plus the loading panel
## shown while the first tiles stream in. Scene: world_hud.tscn (layout and
## captions); this script only writes values from view-model dictionaries.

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
@export var hint: LocLabel
@export var loading_panel: PanelContainer
@export var loading_label: LocLabel


static func create() -> WorldHud:
	return Kit.instantiate(SCENE) as WorldHud


func set_loading(on: bool, progress_pct: int = 0) -> void:
	loading_panel.visible = on
	info_panel.visible = not on
	if on:
		loading_label.set_key(&"UI_WORLD_LOADING_PCT", {"pct": progress_pct})


## vm keys: game_seconds, season (StringName), weather (StringName),
## road_key, near_key, route_key (or &""), route_km, traffic.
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
