class_name CargoLoad
extends RefCounted
## One load on a truck deck or trailer (vehicles-physics §4), by behaviour
## class. Pure and deterministic; the body adapter feeds it the body-frame
## acceleration each tick and applies the returned forces/offsets.
##
## * secured_rigid: a block with a securing rating (g). Acceleration beyond
##   the rating in any horizontal axis shifts the block (the CoG moves toward
##   the side/front) and accumulates damage. Shifted cargo stays shifted.
## * bulk: a fixed heap; overloading raises the CoG. No dynamics.
## * liquid: one equivalent-mechanical pendulum per compartment axis (slosh
##   mass + natural frequency from the fill level); baffles damp the
##   longitudinal mode. Partial fills are worst; near-full tanks barely slosh.
## * fragile: damage from vertical acceleration spikes (speed breakers,
##   potholes) and jerk, above a threshold.
## * reefer: cargo temperature drifts toward the ambient unless the unit runs
##   (it uses fuel); spoilage above the class limit.
## * odc: a block with oversize dimensions (routing rules live elsewhere).
## Values (cal). Frame: x = lateral (+left), z = longitudinal (+forward).

const G: float = 9.81
const SHIFT_RATE_M_PER_G_S: float = 0.6      # shift speed per g of excess
const SHIFT_MAX_LAT_M: float = 0.45
const SHIFT_MAX_LONG_M: float = 0.9
const SHIFT_DAMAGE_PER_M: float = 0.08
const FRAGILE_THRESHOLD_G: float = 0.35      # vertical acceleration deviation
const FRAGILE_DAMAGE_PER_G_S: float = 0.10
const SLOSH_ZETA: float = 0.04
const SLOSH_ZETA_BAFFLED: float = 0.25
const SLOSH_BAFFLE_LONG_MASS: float = 0.45   # baffles cut the longitudinal slosh mass
const REEFER_TAU_S: float = 6.0 * 3600.0     # insulated box, unit off
const REEFER_PULLDOWN_C_PER_S: float = 0.6 / 60.0
const REEFER_FUEL_LPH: float = 2.2
const TANK_WIDTH_M: float = 2.2              # cross-section of a road tanker barrel
const TANK_HEIGHT_M: float = 1.9

var cargo_id: StringName = &""
var cls: StringName = &"secured_rigid"
var mass_kg: float = 0.0
var length_m: float = 4.0                    # deck/tank length occupied
var height_m: float = 1.0                    # block or liquid height above the deck
var securing_g: float = 0.6
var fill: float = 1.0                        # liquid: fill fraction
var compartments: int = 1
var baffles: bool = false
var damage: float = 0.0                      # 0..1 (cargo value lost)
var shift: Vector2 = Vector2.ZERO            # (lateral, longitudinal) m
# liquid pendulum state: lateral and longitudinal displacement (m) / velocity
var slosh_x: Vector2 = Vector2.ZERO          # (pos, vel) lateral
var slosh_z: Vector2 = Vector2.ZERO          # (pos, vel) longitudinal
# reefer
var reefer_target_c: float = 4.0
var reefer_max_c: float = 8.0
var temp_c: float = 4.0
var reefer_on: bool = true
var reefer_fuel_used_l: float = 0.0
var spoiled: bool = false
var heap_m: float = 0.0                      # bulk: heap above the level fill
var cover_required: bool = false
var fragility_g: float = FRAGILE_THRESHOLD_G
var odc_dims: Vector3 = Vector3.ZERO         # width, height, length (m)


static func from_data(c: Dictionary, p_mass_kg: float, deck_length_m: float, deck_width_m: float, body: Dictionary = {}) -> CargoLoad:
	var l: CargoLoad = CargoLoad.new()
	l.cargo_id = StringName(c.get("id", ""))
	l.cls = StringName(c.get("class", "secured_rigid"))
	l.mass_kg = p_mass_kg
	l.securing_g = float(c.get("securing_g", 0.6))
	var density: float = maxf(float(c.get("density", 1000.0)), 1.0)
	var volume: float = p_mass_kg / density
	l.length_m = deck_length_m
	match l.cls:
		&"liquid":
			l.compartments = int(body.get("compartments", 1))
			l.baffles = bool(body.get("baffles", false))
			var tank_vol: float = deck_length_m * TANK_WIDTH_M * TANK_HEIGHT_M * 0.78
			l.fill = clampf(volume / maxf(tank_vol, 0.1), 0.05, 0.98)
			l.height_m = TANK_HEIGHT_M * l.fill
		&"secured_rigid", &"odc", &"fragile":
			l.height_m = float(c.get("block_h", clampf(volume / maxf(deck_length_m * deck_width_m * 0.6, 0.1), 0.3, 2.4)))
		_:
			l.height_m = clampf(volume / maxf(deck_length_m * deck_width_m, 0.1), 0.2, 2.6)
	if l.cls == &"bulk":
		l.heap_m = float(c.get("heap", 0.0))
		l.cover_required = bool(c.get("cover_required", false))
	if l.cls == &"fragile":
		l.fragility_g = float(c.get("fragility_g", FRAGILE_THRESHOLD_G))
	if l.cls == &"reefer":
		l.reefer_target_c = (float(c.get("temp_min_c", 2.0)) + float(c.get("temp_max_c", 8.0))) * 0.5
		l.reefer_max_c = float(c.get("temp_max_c", 8.0))
		l.temp_c = l.reefer_target_c
	if l.cls == &"odc":
		var dims: Array = c.get("dims", [2.5, 2.5, deck_length_m])
		l.odc_dims = Vector3(float(dims[0]), float(dims[1]), float(dims[2]))
		l.height_m = l.odc_dims.y
	return l


## Height of the load CoG above the deck (m), including heap and shift.
func cog_above_deck() -> float:
	if cls == &"bulk":
		return height_m * 0.5 + heap_m / 3.0       # a cone heap's centroid
	return height_m * 0.5


## Fraction of the liquid mass that sloshes (equivalent pendulum, Housner
## open-tank result with a closed-tank free-surface correction): about 0.47
## at half fill and about 0.05 at 95 %.
func slosh_mass_fraction() -> float:
	if cls != &"liquid":
		return 0.0
	var ratio: float = (TANK_HEIGHT_M * fill) / TANK_WIDTH_M
	var open_tank: float = 8.0 * tanh_f(PI * ratio) / (pow(PI, 3.0) * maxf(ratio, 0.05))
	var free_surface: float = clampf((1.0 - fill) / 0.25, 0.0, 1.0)
	return clampf(open_tank, 0.0, 1.0) * free_surface


func slosh_mass_kg() -> float:
	return mass_kg * slosh_mass_fraction()


## First lateral slosh mode (rad/s) for the barrel width and fill height.
func slosh_omega(span_m: float) -> float:
	var h: float = maxf(TANK_HEIGHT_M * fill, 0.05)
	return sqrt(PI * G / span_m * tanh_f(PI * h / span_m))


static func tanh_f(x: float) -> float:
	var e2: float = exp(2.0 * clampf(x, -20.0, 20.0))
	return (e2 - 1.0) / (e2 + 1.0)


## Advances the load. `accel` is the body-frame acceleration of the deck
## (x lateral, y vertical deviation from 1 g, z longitudinal, m/s²).
## Returns the extra body-frame force (N) the sloshing liquid applies to the
## tank (x lateral, z longitudinal); zero for other classes. The pendulum
## mass must be excluded from the rigid body's mass by the caller.
func step(accel: Vector3, dt: float, ambient_c: float = 30.0) -> Vector2:
	match cls:
		&"secured_rigid", &"odc":
			_shift_step(accel, dt)
		&"fragile":
			_shift_step(accel, dt)
			var vg: float = absf(accel.y) / G
			if vg > fragility_g:
				damage = minf(damage + (vg - fragility_g) * FRAGILE_DAMAGE_PER_G_S * dt * 60.0, 1.0)
		&"liquid":
			return _slosh_step(accel, dt)
		&"reefer":
			_shift_step(accel, dt)
			reefer_step(dt, ambient_c)
	return Vector2.ZERO


func _shift_step(accel: Vector3, dt: float) -> void:
	var gx: float = absf(accel.x) / G
	var gz: float = absf(accel.z) / G
	# Inertia pushes the load opposite to the acceleration.
	if gx > securing_g:
		var d: float = -signf(accel.x) * (gx - securing_g) * SHIFT_RATE_M_PER_G_S * dt
		var nx: float = clampf(shift.x + d, -SHIFT_MAX_LAT_M, SHIFT_MAX_LAT_M)
		damage = minf(damage + absf(nx - shift.x) * SHIFT_DAMAGE_PER_M, 1.0)
		shift.x = nx
	if gz > securing_g:
		var d: float = -signf(accel.z) * (gz - securing_g) * SHIFT_RATE_M_PER_G_S * dt
		var nz: float = clampf(shift.y + d, -SHIFT_MAX_LONG_M, SHIFT_MAX_LONG_M)
		damage = minf(damage + absf(nz - shift.y) * SHIFT_DAMAGE_PER_M, 1.0)
		shift.y = nz


func _slosh_step(accel: Vector3, dt: float) -> Vector2:
	var m: float = slosh_mass_kg()
	if m <= 0.0:
		slosh_x = Vector2.ZERO
		slosh_z = Vector2.ZERO
		return Vector2.ZERO
	var wx: float = slosh_omega(TANK_WIDTH_M)
	var wz: float = slosh_omega(maxf(length_m / float(maxi(compartments, 1)), TANK_WIDTH_M))
	var zx: float = SLOSH_ZETA
	var zz: float = SLOSH_ZETA_BAFFLED if baffles else SLOSH_ZETA
	var mz: float = m * (SLOSH_BAFFLE_LONG_MASS if baffles else 1.0)
	# Relative pendulum: x'' = -w² x - 2 z w x' - a_body (semi-implicit).
	slosh_x.y += (-wx * wx * slosh_x.x - 2.0 * zx * wx * slosh_x.y - accel.x) * dt
	slosh_x.x += slosh_x.y * dt
	slosh_z.y += (-wz * wz * slosh_z.x - 2.0 * zz * wz * slosh_z.y - accel.z) * dt
	slosh_z.x += slosh_z.y * dt
	var lim: float = TANK_WIDTH_M * 0.4
	slosh_x.x = clampf(slosh_x.x, -lim, lim)
	slosh_z.x = clampf(slosh_z.x, -lim * 2.0, lim * 2.0)
	# Force the moving mass applies to the tank walls (spring + damper).
	var fx: float = m * (wx * wx * slosh_x.x + 2.0 * zx * wx * slosh_x.y)
	var fz: float = mz * (wz * wz * slosh_z.x + 2.0 * zz * wz * slosh_z.y)
	return Vector2(fx, fz)


func reefer_step(dt: float, ambient_c: float) -> void:
	if reefer_on:
		temp_c = move_toward(temp_c, reefer_target_c, REEFER_PULLDOWN_C_PER_S * dt)
		reefer_fuel_used_l += REEFER_FUEL_LPH * dt / 3600.0
	else:
		temp_c = lerpf(temp_c, ambient_c, 1.0 - exp(-dt / REEFER_TAU_S))
	if temp_c > reefer_max_c:
		spoiled = true
		damage = minf(damage + (temp_c - reefer_max_c) * 0.02 * dt / 60.0, 1.0)


## Lateral CoG offset of the whole load (m), from shift and slosh.
func cog_offset() -> Vector2:
	if cls == &"liquid":
		var f: float = slosh_mass_fraction()
		return Vector2(slosh_x.x * f, slosh_z.x * f)
	return shift


func serialize() -> Dictionary:
	return {"cargo_id": String(cargo_id), "class": String(cls), "mass_kg": mass_kg, "damage": damage,
		"shift": [shift.x, shift.y], "temp_c": temp_c, "fill": fill}
