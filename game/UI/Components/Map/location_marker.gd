class_name LocationMarker
extends Control
## Player / destination marker with heading, drawn in _draw().

enum Kind { PLAYER, DESTINATION, FLEET_TRUCK }

const SCENE: String = "res://UI/Components/Map/location_marker.tscn"

@export var kind: Kind = Kind.PLAYER:
	set(v):
		kind = v
		queue_redraw()
@export var heading_rad: float = 0.0:
	set(v):
		heading_rad = wrapf(v, -PI, PI)
		queue_redraw()
var radius: float = 9.0


## Scene: location_marker.tscn (draw-only root).
static func create(p_kind: Kind = Kind.PLAYER) -> LocationMarker:
	var m: LocationMarker = Kit.instantiate(SCENE) as LocationMarker
	m.kind = p_kind
	return m


func set_heading(rad: float) -> void:
	heading_rad = rad


func arrow_points() -> PackedVector2Array:
	var c: Vector2 = size * 0.5
	var fwd: Vector2 = Vector2.UP.rotated(heading_rad)
	var right: Vector2 = fwd.orthogonal()
	return PackedVector2Array([c + fwd * radius, c - fwd * radius * 0.6 + right * radius * 0.7, c - fwd * radius * 0.3, c - fwd * radius * 0.6 - right * radius * 0.7])


func _draw() -> void:
	var col_name: StringName = &"accent"
	if kind == Kind.DESTINATION:
		col_name = &"warn"
	elif kind == Kind.FLEET_TRUCK:
		col_name = &"info"
	var col: Color = ThemeFactory.color(self, col_name)
	if kind == Kind.DESTINATION:
		draw_circle(size * 0.5, radius, col)
		draw_circle(size * 0.5, radius * 0.45, ThemeFactory.color(self, &"bg"))
	else:
		draw_colored_polygon(arrow_points(), col)
