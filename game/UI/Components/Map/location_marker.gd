class_name LocationMarker
extends Control
## Player / destination marker with heading, drawn in _draw().

enum Kind { PLAYER, DESTINATION, FLEET_TRUCK }

var kind: Kind = Kind.PLAYER
var heading_rad: float = 0.0
var radius: float = 9.0


func _init(p_kind: Kind = Kind.PLAYER) -> void:
	kind = p_kind
	custom_minimum_size = Vector2(radius * 2.5, radius * 2.5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_heading(rad: float) -> void:
	heading_rad = wrapf(rad, -PI, PI)
	queue_redraw()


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
