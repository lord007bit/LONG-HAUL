class_name WorldMapPanel
extends PanelContainer
## World map overlay (M in the open world): WorldMapView + RoutePanel.
## Scene: world_map_panel.tscn (layout, captions, wiring). The owner supplies
## a `quote_provider` Callable(place_id) -> {route: RoadRoute, vm: Dictionary}
## so the panel never routes or prices anything itself.

signal closed
signal route_chosen(place_id: StringName, route: RoadRoute)
signal route_cleared

const SCENE: String = "res://UI/Screens/world_map_panel.tscn"

@export var map_view: WorldMapView
@export var route_panel: RoutePanel
@export var close_button: LocButton
@export var clear_button: LocButton
var quote_provider: Callable
var _pending_place: StringName = &""
var _pending_route: RoadRoute = null


static func create() -> WorldMapPanel:
	return Kit.instantiate(SCENE) as WorldMapPanel


func setup(network: RoadNetwork, data: WorldData, provider: Callable) -> void:
	quote_provider = provider
	map_view.setup(network, data)


func open_at(player_game: Vector2, heading_rad: float, active_route: PackedInt32Array) -> void:
	map_view.set_player(player_game, heading_rad)
	map_view.focus_on(player_game)
	map_view.set_route(active_route)
	route_panel.visible = false
	visible = true
	close_button.grab_focus()


func _on_place_selected(place_id: StringName) -> void:
	if not quote_provider.is_valid():
		return
	var q: Dictionary = quote_provider.call(place_id)
	var route: RoadRoute = q.get("route", null)
	if route == null or not route.found:
		route_panel.visible = false
		return
	_pending_place = place_id
	_pending_route = route
	route_panel.bind(q["vm"])
	route_panel.visible = true
	map_view.set_route(route.segments)


func _on_route_confirmed() -> void:
	if _pending_route != null:
		route_chosen.emit(_pending_place, _pending_route)
	route_panel.visible = false


func _on_route_cancelled() -> void:
	route_panel.visible = false
	_pending_route = null
	map_view.set_route(PackedInt32Array())


func _on_clear_pressed() -> void:
	_pending_route = null
	route_panel.visible = false
	map_view.set_route(PackedInt32Array())
	route_cleared.emit()


func _on_close_pressed() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"open_map")):
		get_viewport().set_input_as_handled()
		_on_close_pressed()
