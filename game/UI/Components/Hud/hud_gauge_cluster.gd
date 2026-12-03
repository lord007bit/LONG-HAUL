class_name HudGaugeCluster
extends Control
## Vector instrument cluster for DrivingHud (Stage 8 E5, item-e-audit G2, G6,
## G7): speedometer + RPM dials with eco/redline arcs, centre gear readout
## (showing "4→5" while shifting), fuel / air / fatigue micro-gauges, and
## telltale lamps for turn indicators, hazards, headlights, wipers, cruise
## control, parking brake and vehicle warnings.

const SCENE: String = "res://UI/Components/Hud/hud_gauge_cluster.tscn"
const ARC_START: float = deg_to_rad(135.0)
const ARC_SWEEP: float = deg_to_rad(270.0)
const SPEED_MAX: float = 120.0

@export var left_turn_lamp: Label
@export var hazard_lamp: Label
@export var lights_label: LocLabel
@export var wipers_label: LocLabel
@export var cruise_label: LocLabel
@export var right_turn_lamp: Label
@export var speed_value: LocLabel
@export var speed_unit: LocLabel
@export var gear_value: LocLabel
@export var rpm_value: LocLabel
@export var rpm_unit: LocLabel
@export var fuel_label: LocLabel
@export var air_label: LocLabel
@export var fatigue_label: LocLabel

var speed_kmh: float = 0.0
var rpm: float = 0.0
var redline_rpm: float = 2800.0
var idle_rpm: float = 700.0
var fuel_ratio: float = 1.0
var air_bar: float = 8.0
var fatigue_pct: float = -1.0
var cruise_kmh: float = 0.0
var parking_on: bool = false
var warn_count: int = 0
var _sig: int = -1


static func create() -> HudGaugeCluster:
	return Kit.instantiate(SCENE) as HudGaugeCluster


func update_cluster(t: Dictionary, gear_vm: Dictionary, p_fatigue: float = -1.0) -> void:
	speed_kmh = absf(float(t.get("speed_kmh", 0.0)))
	rpm = maxf(float(t.get("rpm", 0.0)), 0.0)
	redline_rpm = maxf(float(t.get("redline_rpm", 2800.0)), 1200.0)
	idle_rpm = clampf(float(t.get("idle_rpm", 700.0)), 400.0, redline_rpm * 0.6)
	var tank: float = maxf(float(t.get("fuel_tank_l", 100.0)), 1.0)
	fuel_ratio = clampf(float(t.get("fuel_l", tank)) / tank, 0.0, 1.0)
	air_bar = clampf(float(t.get("air_bar", 8.0)), 0.0, 10.0)
	fatigue_pct = p_fatigue
	cruise_kmh = float(t.get("cruise_kmh", 0.0))
	parking_on = bool(t.get("parking", false))
	var warnings: Array = t.get("warnings", []) as Array
	warn_count = warnings.size()

	speed_value.set_key(&"UI_COMMON_INT_VALUE", {"value": int(round(speed_kmh))})
	rpm_value.set_key(&"UI_COMMON_INT_VALUE", {"value": int(round(rpm / 100.0))})
	gear_value.set_key(StringName(gear_vm["key"]), gear_vm["args"] as Dictionary)

	var ind: int = int(t.get("indicator", 0))
	var haz: bool = bool(t.get("hazard", false))
	var lit: bool = bool(t.get("blinker_lit", false))
	left_turn_lamp.modulate = Color(0.25, 0.95, 0.42, 1.0) if ((ind < 0 or haz) and lit) else Color(0.45, 0.5, 0.54, 0.35)
	right_turn_lamp.modulate = Color(0.25, 0.95, 0.42, 1.0) if ((ind > 0 or haz) and lit) else Color(0.45, 0.5, 0.54, 0.35)
	hazard_lamp.modulate = Color(0.98, 0.36, 0.25, 1.0) if (haz and lit) else Color(0.45, 0.5, 0.54, 0.35)

	var hl: StringName = StringName(t.get("headlights", &"auto"))
	var hl_key: StringName = &"HUD_LIGHTS_AUTO"
	var hl_col: Color = Color(0.72, 0.82, 0.92, 0.72)
	if hl == &"on":
		hl_key = &"HUD_LIGHTS_ON"
		hl_col = Color(0.35, 0.92, 0.48, 1.0)
	elif hl == &"high":
		hl_key = &"HUD_LIGHTS_HIGH"
		hl_col = Color(0.32, 0.68, 1.0, 1.0)
	elif hl == &"off":
		hl_key = &"HUD_LIGHTS_OFF"
		hl_col = Color(0.55, 0.58, 0.62, 0.45)
	lights_label.set_key(hl_key)
	lights_label.modulate = hl_col

	var wp: StringName = StringName(t.get("wipers", &"auto"))
	var wp_key: StringName = &"HUD_WIPERS_AUTO"
	var wp_col: Color = Color(0.72, 0.82, 0.92, 0.65)
	if wp == &"on":
		wp_key = &"HUD_WIPERS_ON"
		wp_col = Color(0.38, 0.86, 0.98, 1.0)
	elif wp == &"off":
		wp_key = &"HUD_WIPERS_OFF"
		wp_col = Color(0.55, 0.58, 0.62, 0.45)
	wipers_label.set_key(wp_key)
	wipers_label.modulate = wp_col

	cruise_label.visible = cruise_kmh > 0.0
	if cruise_kmh > 0.0:
		cruise_label.set_key(&"HUD_CRUISE_BADGE", {"kmh": int(round(cruise_kmh))})
		cruise_label.modulate = Color(0.32, 0.95, 0.52, 1.0)

	fatigue_label.visible = fatigue_pct >= 0.0
	var sig: int = int(round(speed_kmh * 2.0)) * 997 + int(round(rpm / 15.0)) * 31 + int(round(fuel_ratio * 100.0)) \
		+ int(round(air_bar * 10.0)) * 7 + int(round(fatigue_pct)) * 13 + (1 if parking_on else 0) + warn_count * 3
	if sig != _sig:
		_sig = sig
		queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var dial_y: float = 68.0
	var r: float = 34.0
	var left_c: Vector2 = Vector2(54.0, dial_y)
	var right_c: Vector2 = Vector2(w - 54.0, dial_y)
	var track_col: Color = Color(0.22, 0.26, 0.30, 0.85)
	var needle_col: Color = Color(0.98, 0.72, 0.24, 1.0)

	# Speedometer dial + cruise marker
	draw_circle(left_c, r + 4.0, Color(0.06, 0.08, 0.10, 0.72))
	draw_arc(left_c, r, ARC_START, ARC_START + ARC_SWEEP, 28, track_col, 4.0, true)
	var sp_frac: float = clampf(speed_kmh / SPEED_MAX, 0.0, 1.0)
	if sp_frac > 0.005:
		draw_arc(left_c, r, ARC_START, ARC_START + ARC_SWEEP * sp_frac, 24, Color(0.36, 0.82, 0.96, 0.95), 4.0, true)
	if cruise_kmh > 0.0:
		var ca: float = ARC_START + ARC_SWEEP * clampf(cruise_kmh / SPEED_MAX, 0.0, 1.0)
		var dir_c: Vector2 = Vector2(cos(ca), sin(ca))
		draw_line(left_c + dir_c * (r - 5.0), left_c + dir_c * (r + 4.0), Color(0.32, 0.95, 0.52, 1.0), 2.5, true)
	_draw_ticks(left_c, r, 6)
	_draw_needle(left_c, r - 4.0, ARC_START + ARC_SWEEP * sp_frac, needle_col)

	# Tachometer dial + eco & redline bands
	var rpm_cap: float = maxf(redline_rpm * 1.12, 2400.0)
	draw_circle(right_c, r + 4.0, Color(0.06, 0.08, 0.10, 0.72))
	draw_arc(right_c, r, ARC_START, ARC_START + ARC_SWEEP, 28, track_col, 4.0, true)
	var eco_lo: float = clampf((idle_rpm + (redline_rpm - idle_rpm) * 0.26) / rpm_cap, 0.0, 1.0)
	var eco_hi: float = clampf((idle_rpm + (redline_rpm - idle_rpm) * 0.62) / rpm_cap, 0.0, 1.0)
	draw_arc(right_c, r, ARC_START + ARC_SWEEP * eco_lo, ARC_START + ARC_SWEEP * eco_hi, 14, Color(0.26, 0.78, 0.44, 0.85), 4.0, true)
	var red_lo: float = clampf((redline_rpm * 0.90) / rpm_cap, 0.0, 1.0)
	draw_arc(right_c, r, ARC_START + ARC_SWEEP * red_lo, ARC_START + ARC_SWEEP, 10, Color(0.92, 0.28, 0.24, 0.92), 4.0, true)
	_draw_ticks(right_c, r, 6)
	_draw_needle(right_c, r - 4.0, ARC_START + ARC_SWEEP * clampf(rpm / rpm_cap, 0.0, 1.0), needle_col)

	# Parking / warning lamp dots flanking centre gear badge
	var mid_x: float = w * 0.5
	var park_col: Color = Color(0.95, 0.24, 0.22, 1.0) if parking_on else Color(0.30, 0.34, 0.38, 0.35)
	draw_circle(Vector2(mid_x - 14.0, 92.0), 4.2, park_col)
	var warn_col: Color = Color(0.98, 0.68, 0.18, 1.0) if warn_count > 0 else Color(0.30, 0.34, 0.38, 0.35)
	draw_circle(Vector2(mid_x + 14.0, 92.0), 4.2, warn_col)

	# Bottom micro-bars: Fuel, Air, Fatigue (if career)
	var bar_y: float = size.y - 7.0
	var cols: int = 3 if fatigue_pct >= 0.0 else 2
	var gap: float = 10.0
	var bw: float = (w - 16.0 - gap * float(cols - 1)) / float(cols)
	var f_col: Color = Color(0.94, 0.58, 0.20, 1.0) if fuel_ratio < 0.15 else Color(0.34, 0.82, 0.50, 0.95)
	_draw_bar(Vector2(8.0, bar_y), bw, fuel_ratio, f_col)
	var a_ratio: float = clampf(air_bar / 8.5, 0.0, 1.0)
	var a_col: Color = Color(0.94, 0.28, 0.24, 1.0) if air_bar < 4.8 else Color(0.42, 0.78, 0.94, 0.95)
	_draw_bar(Vector2(8.0 + bw + gap, bar_y), bw, a_ratio, a_col)
	if fatigue_pct >= 0.0:
		var fat_r: float = clampf(fatigue_pct / 100.0, 0.0, 1.0)
		var fat_c: Color = Color(0.94, 0.28, 0.24, 1.0) if fatigue_pct >= 80.0 else (
			Color(0.95, 0.72, 0.22, 1.0) if fatigue_pct >= 55.0 else Color(0.68, 0.78, 0.88, 0.9))
		_draw_bar(Vector2(8.0 + (bw + gap) * 2.0, bar_y), bw, fat_r, fat_c)


func _draw_ticks(c: Vector2, r: float, steps: int) -> void:
	for i: int in range(steps + 1):
		var a: float = ARC_START + ARC_SWEEP * (float(i) / float(steps))
		var d: Vector2 = Vector2(cos(a), sin(a))
		draw_line(c + d * (r - 5.0), c + d * (r - 1.0), Color(0.75, 0.80, 0.86, 0.55), 1.4, true)


func _draw_needle(c: Vector2, len_px: float, angle: float, col: Color) -> void:
	var d: Vector2 = Vector2(cos(angle), sin(angle))
	draw_line(c - d * 4.0, c + d * len_px, col, 2.2, true)
	draw_circle(c, 3.2, Color(0.88, 0.90, 0.94, 1.0))


func _draw_bar(pos: Vector2, width: float, ratio: float, col: Color) -> void:
	draw_rect(Rect2(pos.x, pos.y, width, 4.5), Color(0.18, 0.22, 0.26, 0.85))
	if ratio > 0.01:
		draw_rect(Rect2(pos.x, pos.y, width * clampf(ratio, 0.0, 1.0), 4.5), col)
