class_name ReportChart
extends Control
## Bar or line chart drawn in _draw (ui-ux-plan §5.2). Values are integers
## (e.g. paise per day); labels are String IDs or raw short labels.

signal point_hovered(index: int, value: int)

enum Mode { BAR, LINE }

const SCENE: String = "res://UI/Components/Business/report_chart.tscn"

@export var mode: Mode = Mode.BAR:
	set(v):
		mode = v
		queue_redraw()
var values: PackedInt64Array = PackedInt64Array()
var labels: PackedStringArray = PackedStringArray()
var hovered: int = -1
var padding: float = 24.0


## Scene: report_chart.tscn (draw-only root).
static func create(p_mode: Mode = Mode.BAR) -> ReportChart:
	var c: ReportChart = Kit.instantiate(SCENE) as ReportChart
	c.mode = p_mode
	return c


func set_series(p_values: PackedInt64Array, p_labels: PackedStringArray = PackedStringArray()) -> void:
	values = p_values
	labels = p_labels
	hovered = -1
	queue_redraw()


func value_range() -> Vector2i:
	if values.is_empty():
		return Vector2i.ZERO
	var lo: int = mini(0, values[0])
	var hi: int = maxi(0, values[0])
	for v: int in values:
		lo = mini(lo, v)
		hi = maxi(hi, v)
	return Vector2i(lo, hi)


## Index of the bar/point under a local x position, or -1.
func index_at(x: float) -> int:
	if values.is_empty():
		return -1
	var w: float = size.x - padding * 2.0
	if w <= 0.0 or x < padding or x > size.x - padding:
		return -1
	return clampi(int((x - padding) / (w / values.size())), 0, values.size() - 1)


func _gui_input(event: InputEvent) -> void:
	var mm: InputEventMouseMotion = event as InputEventMouseMotion
	if mm != null:
		var i: int = index_at(mm.position.x)
		if i != hovered:
			hovered = i
			queue_redraw()
			if i >= 0:
				point_hovered.emit(i, values[i])


func _draw() -> void:
	if values.is_empty():
		return
	var r: Vector2i = value_range()
	var span: float = maxf(float(r.y - r.x), 1.0)
	var w: float = size.x - padding * 2.0
	var h: float = size.y - padding * 2.0
	var zero_y: float = padding + h * (float(r.y) / span)
	var axis_c: Color = ThemeFactory.color(self, &"border")
	draw_line(Vector2(padding, zero_y), Vector2(size.x - padding, zero_y), axis_c, 1.0)
	var step: float = w / values.size()
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in values.size():
		var vy: float = padding + h * (float(r.y - values[i]) / span)
		var cx: float = padding + step * (i + 0.5)
		var col: Color = ThemeFactory.color(self, &"ok" if values[i] >= 0 else &"error")
		if i == hovered:
			col = col.lightened(0.25)
		if mode == Mode.BAR:
			var top: float = minf(vy, zero_y)
			draw_rect(Rect2(cx - step * 0.35, top, step * 0.7, absf(zero_y - vy)), col)
		else:
			pts.append(Vector2(cx, vy))
			draw_circle(Vector2(cx, vy), 3.0 if i != hovered else 5.0, col)
	if mode == Mode.LINE and pts.size() > 1:
		draw_polyline(pts, ThemeFactory.color(self, &"accent"), 2.0, true)
