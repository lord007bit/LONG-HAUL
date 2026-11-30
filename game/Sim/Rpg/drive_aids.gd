class_name DriveAids
extends RefCounted
## Driving aids unlocked by skills (rpg-progression section 6). Pure: given
## the profile, the truck telemetry and a context, returns one HUD readout
## per owned aid. The driving HUD shows exactly these rows, so an aid's
## effect is observable (and unit-tested) without the 3D world.
##
## telemetry: TruckBody.telemetry() keys (speed_kmh, rpm, gear, brake_temp_c,
##   fade_start_c, surface, diff_lock, articulation_deg, coupled, steer_deg,
##   lateral_g, long_g).
## ctx: {weather: StringName, visibility_m, cargo_class, tractor: bool,
##   eco_rpm: Vector2, odc_dims: Vector3 (w, h, l m)}.
## Readout: {id, key, args, warn: bool}.

## Display order on the HUD.
const ORDER: Array[String] = ["aid_brake_gauge", "aid_eco_band", "aid_rollover", "aid_offtrack", "aid_hazard_cues",
	"aid_reverse_path", "aid_coupling", "aid_diff_lock", "aid_slosh", "aid_route_envelope", "aid_smoothness"]
## Lateral acceleration (g) at which a loaded rigid truck nears rollover (cal).
const ROLLOVER_G: float = 0.35
## Articulation (deg) beyond which trailer off-tracking cuts kerbs (cal).
const OFFTRACK_DEG: float = 25.0
## Longitudinal acceleration (g) that starts tanker slosh surges (cal).
const SLOSH_G: float = 0.2
## Smoothness: longitudinal jerk proxy (g) that fragile cargo notices (cal).
const SMOOTH_G: float = 0.25
const LOW_MU_SURFACES: Array[StringName] = [&"gravel", &"earth_dry", &"mud", &"oil"]
## Brake-gauge warning as a fraction of the fade start (Ghat Ustad warns earlier).
const BRAKE_WARN_FRAC: float = 0.85
const BRAKE_WARN_FRAC_EARLY: float = 0.7


static func owned(p: RpgProfile) -> Array[String]:
	var out: Array[String] = []
	for id: String in ORDER:
		if RpgRules.has_flag(p, id):
			out.append(id)
	return out


static func readouts(p: RpgProfile, t: Dictionary, ctx: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in owned(p):
		var r: Dictionary = readout(p, id, t, ctx)
		if not r.is_empty():
			out.append(r)
	return out


static func readout(p: RpgProfile, id: String, t: Dictionary, ctx: Dictionary) -> Dictionary:
	match id:
		"aid_brake_gauge":
			var temp: float = float(t.get("brake_temp_c", 0.0))
			var fade: float = float(t.get("fade_start_c", 400.0))
			var frac: float = BRAKE_WARN_FRAC_EARLY if RpgRules.has_flag(p, "aid_fade_early") else BRAKE_WARN_FRAC
			return _r(id, &"HUD_AID_BRAKE", {"celsius": roundi(temp), "fade": roundi(fade)}, temp >= fade * frac)
		"aid_eco_band":
			var band: Vector2 = ctx.get("eco_rpm", Vector2(1100.0, 1700.0))
			var rpm: float = float(t.get("rpm", 0.0))
			if int(t.get("gear", 0)) == 0:
				return {}
			var key: StringName = &"HUD_AID_ECO_IN"
			if rpm < band.x:
				key = &"HUD_AID_ECO_LOW"
			elif rpm > band.y:
				key = &"HUD_AID_ECO_HIGH"
			return _r(id, key, {"lo": roundi(band.x), "hi": roundi(band.y)}, key != &"HUD_AID_ECO_IN")
		"aid_rollover":
			var pct: int = roundi(absf(float(t.get("lateral_g", 0.0))) / ROLLOVER_G * 100.0)
			return _r(id, &"HUD_AID_ROLLOVER", {"percent": pct}, pct >= 70)
		"aid_offtrack":
			if not bool(t.get("coupled", false)):
				return {}
			var deg: float = absf(float(t.get("articulation_deg", 0.0)))
			return _r(id, &"HUD_AID_OFFTRACK", {"deg": roundi(deg)}, deg >= OFFTRACK_DEG)
		"aid_hazard_cues":
			var w: StringName = StringName(ctx.get("weather", &"clear"))
			var vis: float = float(ctx.get("visibility_m", 8000.0))
			if w == &"fog" or vis < 500.0:
				return _r(id, &"HUD_AID_HAZARD_FOG", {"metres": roundi(vis)}, true)
			if w == &"rain" or w == &"heavy_rain":
				return _r(id, &"HUD_AID_HAZARD_WET", {}, true)
			var night: bool = bool(ctx.get("night", false))
			return _r(id, &"HUD_AID_HAZARD_NIGHT" if night else &"HUD_AID_HAZARD_CLEAR", {}, night)
		"aid_reverse_path":
			if int(t.get("gear", 0)) >= 0:
				return {}
			var steer: float = float(t.get("steer_deg", 0.0))
			# Reversing, the rear swings opposite to the steering.
			var side: StringName = &"HUD_AID_SIDE_STRAIGHT"
			if steer > 2.0:
				side = &"HUD_AID_SIDE_LEFT"
			elif steer < -2.0:
				side = &"HUD_AID_SIDE_RIGHT"
			return _r(id, &"HUD_AID_REVERSE", {"side": {"key": side}, "deg": roundi(absf(steer))}, false)
		"aid_coupling":
			if not bool(ctx.get("tractor", false)):
				return {}
			return _r(id, &"HUD_AID_COUPLED" if bool(t.get("coupled", false)) else &"HUD_AID_UNCOUPLED", {},
				not bool(t.get("coupled", false)))
		"aid_diff_lock":
			var low_mu: bool = LOW_MU_SURFACES.has(StringName(t.get("surface", &"asphalt_dry")))
			if bool(t.get("diff_lock", false)):
				return _r(id, &"HUD_AID_DIFF_ON", {}, not low_mu)
			return _r(id, &"HUD_AID_DIFF_ADVISE" if low_mu else &"HUD_AID_DIFF_OK", {}, low_mu)
		"aid_slosh":
			if StringName(ctx.get("cargo_class", &"")) != &"liquid":
				return {}
			var sp: int = roundi(absf(float(t.get("long_g", 0.0))) / SLOSH_G * 100.0)
			return _r(id, &"HUD_AID_SLOSH", {"percent": sp}, sp >= 70)
		"aid_route_envelope":
			var dims: Vector3 = ctx.get("odc_dims", Vector3.ZERO)
			if dims == Vector3.ZERO:
				return {}
			return _r(id, &"HUD_AID_ENVELOPE", {"width": "%.1f" % dims.x, "height": "%.1f" % dims.y}, dims.x > 3.0 or dims.y > 4.0)
		"aid_smoothness":
			var cls: StringName = StringName(ctx.get("cargo_class", &""))
			if cls != &"fragile" and cls != &"reefer":
				return {}
			var g: float = maxf(absf(float(t.get("long_g", 0.0))), absf(float(t.get("lateral_g", 0.0))))
			var s: int = clampi(100 - roundi(g / SMOOTH_G * 100.0), 0, 100)
			return _r(id, &"HUD_AID_SMOOTH", {"percent": s}, s < 40)
	return {}


static func _r(id: String, key: StringName, args: Dictionary, warn: bool) -> Dictionary:
	return {"id": id, "key": key, "args": args, "warn": warn}


## Economy band (rpm) around the BSFC sweet spot (EngineModel.bsfc_g_kwh
## puts it at 45 % of the idle-redline span).
static func eco_band(idle_rpm: float, redline_rpm: float) -> Vector2:
	var span: float = maxf(redline_rpm - idle_rpm, 1.0)
	return Vector2(idle_rpm + span * 0.32, idle_rpm + span * 0.58)


## Route-planner modes offered (Route Planning 1 adds the shortest route to
## the default fastest one, rank 2 the cheapest; contract detail lists each).
static func planner_modes(p: RpgProfile) -> Array[StringName]:
	var v: float = RpgRules.effect(p, "aid_planner_modes")
	if v >= 2.0:
		return [&"fastest", &"shortest", &"cheapest"]
	if v > 0.0:
		return [&"fastest", &"shortest"]
	return [&"fastest"]


## Brake Master 2: the exhaust brake blends in with the service brake.
static func exhaust_blend(p: RpgProfile) -> bool:
	return RpgRules.has_flag(p, "option_exhaust_blend")
