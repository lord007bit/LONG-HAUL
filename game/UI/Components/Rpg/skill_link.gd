class_name SkillLink
extends Control
## Curved prerequisite link between two skill nodes, drawn in _draw().
## Scene: skill_link.tscn (draw-only root).

const SCENE: String = "res://UI/Components/Rpg/skill_link.tscn"

var from_point: Vector2
var to_point: Vector2
var active: bool = false


static func create(p_from: Vector2 = Vector2.ZERO, p_to: Vector2 = Vector2.ZERO) -> SkillLink:
	var l: SkillLink = Kit.instantiate(SCENE) as SkillLink
	l.set_points(p_from, p_to)
	return l


func set_points(p_from: Vector2, p_to: Vector2) -> void:
	from_point = p_from
	to_point = p_to
	queue_redraw()


func set_active(v: bool) -> void:
	active = v
	queue_redraw()


## Cubic Bézier sample points (also used by tests).
func curve_points(segments: int = 16) -> PackedVector2Array:
	var c1: Vector2 = from_point + Vector2((to_point.x - from_point.x) * 0.5, 0)
	var c2: Vector2 = to_point - Vector2((to_point.x - from_point.x) * 0.5, 0)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in segments + 1:
		var t: float = float(i) / segments
		pts.append(from_point.bezier_interpolate(c1, c2, to_point, t))
	return pts


func _draw() -> void:
	var col: Color = ThemeFactory.color(self, &"accent" if active else &"border")
	draw_polyline(curve_points(), col, 3.0 if active else 2.0, true)
