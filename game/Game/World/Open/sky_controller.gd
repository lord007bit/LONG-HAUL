class_name SkyController
extends Node3D
## Time of day and weather presentation for the open world. Reads the Sim
## (clock, WeatherState) and never writes it.
##  * Stage 8 E3 (V8): custom sky shader with sun disc, horizon haze and a
##    scrolling cloud layer tied to weather overcast (clouds animate on screen
##    only, never during AT_CUBEMAP_PASS, avoiding radiance cubemap churn).
##  * Stage 8 E3 (V6): low distant Deccan trap mesa skyline following camera XZ.
##  * Stage 8 E2 (P6): radiance size per tier; sky uniforms update only when
##    hour, overcast or season changes visibly.

const SUNRISE: float = 6.25
const SUNSET: float = 18.5
const DAY_TOP: Color = Color("4f84c4")
const DAY_HORIZON: Color = Color("e5d3b0")
const DUSK_HORIZON: Color = Color("f0995a")
const NIGHT_TOP: Color = Color("060a16")
const NIGHT_HORIZON: Color = Color("1a2236")
const RAIN_TOP: Color = Color("59626e")
const RAIN_HORIZON: Color = Color("8a9099")
const SKYLINE_RADIUS: float = 2900.0
const SKYLINE_SEGMENTS: int = 96

var env: Environment
var sky_res: Sky
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var rain: GPUParticles3D
var skyline: MeshInstance3D
var _skyline_mat: StandardMaterial3D
var camera: Camera3D
var hour_f: float = 12.0
var rain_intensity: float = 0.0
var visibility_m: float = 8000.0
var condition: StringName = &"clear"
var wetness: float = 0.0
var overcast_level: float = 0.0
## Season of the last apply() (photo mode re-lights the sky with it).
var season: StringName = &"winter"
var _last_sky_hour: float = -99.0
var _last_sky_overcast: float = -99.0
var _last_sky_season: StringName = &""


func _ready() -> void:
	name = "Sky"
	var we: WorldEnvironment = WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky_res = Sky.new()
	sky_mat = _make_sky_material()
	sky_res.sky_material = sky_mat
	sky_res.radiance_size = GraphicsProfile.sky_radiance()
	env.sky = sky_res
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_sky_affect = 0.55
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	GraphicsProfile.apply_sun(sun)
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color("9fb4ff")
	moon.shadow_enabled = false
	add_child(moon)
	skyline = _make_skyline()
	add_child(skyline)
	rain = _make_rain()
	add_child(rain)
	_update_visuals(season, true)


func apply_tier() -> void:
	if sun != null:
		GraphicsProfile.apply_sun(sun)
	if sky_res != null:
		sky_res.radiance_size = GraphicsProfile.sky_radiance()


func _process(_delta: float) -> void:
	if camera != null and skyline != null:
		var cp: Vector3 = camera.global_position
		skyline.global_position = Vector3(cp.x, -8.0, cp.z)


static func _make_sky_material() -> ShaderMaterial:
	var sh: Shader = Shader.new()
	sh.code = """shader_type sky;

uniform vec3 sky_top : source_color = vec3(0.31, 0.52, 0.77);
uniform vec3 sky_horizon : source_color = vec3(0.90, 0.83, 0.69);
uniform vec3 ground_bottom : source_color = vec3(0.42, 0.38, 0.32);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.95, 0.85);
uniform float overcast : hint_range(0.0, 1.0) = 0.0;
uniform float day_factor : hint_range(0.0, 1.0) = 1.0;
uniform float dusk_factor : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float cloud_fbm(vec2 p) {
	float v = 0.55 * vnoise(p);
	v += 0.30 * vnoise(p * 2.13 + vec2(17.1, 9.4));
	v += 0.15 * vnoise(p * 4.31 + vec2(3.7, 28.2));
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);
	float horizon_band = pow(1.0 - abs(dir.y), 3.6);
	vec3 col = mix(sky_horizon, sky_top, pow(up, 0.62));
	if (dir.y < 0.0) {
		col = mix(sky_horizon, ground_bottom, clamp(-dir.y * 3.5, 0.0, 1.0));
	}
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_cos = max(dot(dir, sun_dir), 0.0);
	float sun_vis = clamp((sun_dir.y + 0.04) * 8.0, 0.0, 1.0) * (1.0 - overcast * 0.88);
	// Warm Mie horizon haze + solar aureole.
	col += sun_tint * (pow(sun_cos, 7.0) * 0.24 + horizon_band * pow(sun_cos, 2.0) * 0.18) * sun_vis;
	if (!AT_CUBEMAP_PASS && dir.y > 0.01) {
		// Sun disc (crisp core + soft limb), hidden behind thick overcast.
		float disc = smoothstep(0.99945, 0.99978, sun_cos);
		float halo = pow(sun_cos, 96.0) * 0.45;
		col += sun_tint * (disc * 3.2 + halo) * sun_vis;
		// Single scrolling cumulus/stratus layer tied to weather overcast.
		vec2 uv = dir.xz / (dir.y + 0.16) * 1.15 + vec2(TIME * 0.0085, TIME * 0.0032);
		float n = cloud_fbm(uv);
		float thresh = mix(0.60, 0.24, overcast);
		float dens = smoothstep(thresh, thresh + 0.24, n) * smoothstep(0.01, 0.16, dir.y);
		vec3 lit_cloud = mix(vec3(0.14, 0.17, 0.24), mix(vec3(0.98, 0.97, 0.95), vec3(1.0, 0.72, 0.48), dusk_factor), day_factor);
		vec3 dark_cloud = mix(vec3(0.07, 0.09, 0.14), vec3(0.42, 0.45, 0.50), day_factor);
		vec3 cloud_col = mix(lit_cloud, dark_cloud, overcast * 0.72 + (1.0 - n) * 0.25);
		col = mix(col, cloud_col, dens * mix(0.58, 0.92, overcast));
	}
	COLOR = col;
}
"""
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = sh
	return sm


func _make_skyline() -> MeshInstance3D:
	# Deterministic Deccan trap flat-topped mesa silhouette ring at ~2.9 km.
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(SKYLINE_SEGMENTS + 1)
	for i: int in SKYLINE_SEGMENTS:
		var a: float = TAU * float(i) / float(SKYLINE_SEGMENTS)
		var ridge: float = 0.55 * sin(a * 3.0 + 0.7) + 0.30 * sin(a * 7.0 + 2.1) + 0.22 * cos(a * 13.0 - 1.2)
		# Clamp tops flat to evoke characteristic Sahyadri / Balaghat basalt mesas.
		var mesa: float = clampf(ridge, -0.25, 0.48)
		heights[i] = 52.0 + 115.0 * clampf(mesa + 0.35, 0.0, 1.0)
	heights[SKYLINE_SEGMENTS] = heights[0]
	for i: int in SKYLINE_SEGMENTS:
		var a0: float = TAU * float(i) / float(SKYLINE_SEGMENTS)
		var a1: float = TAU * float(i + 1) / float(SKYLINE_SEGMENTS)
		var p0_lo: Vector3 = Vector3(cos(a0) * SKYLINE_RADIUS, -35.0, sin(a0) * SKYLINE_RADIUS)
		var p1_lo: Vector3 = Vector3(cos(a1) * SKYLINE_RADIUS, -35.0, sin(a1) * SKYLINE_RADIUS)
		var p0_hi: Vector3 = Vector3(cos(a0) * SKYLINE_RADIUS, heights[i], sin(a0) * SKYLINE_RADIUS)
		var p1_hi: Vector3 = Vector3(cos(a1) * SKYLINE_RADIUS, heights[i + 1], sin(a1) * SKYLINE_RADIUS)
		var nrm: Vector3 = -Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		st.set_normal(nrm)
		st.add_vertex(p0_lo)
		st.add_vertex(p1_lo)
		st.add_vertex(p1_hi)
		st.add_vertex(p0_lo)
		st.add_vertex(p1_hi)
		st.add_vertex(p0_hi)
	_skyline_mat = StandardMaterial3D.new()
	_skyline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_skyline_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_skyline_mat.albedo_color = Color("9aa3ad")
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "HorizonHills"
	mi.mesh = st.commit()
	mi.material_override = _skyline_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _make_rain() -> GPUParticles3D:
	var p: GPUParticles3D = GPUParticles3D.new()
	p.name = "Rain"
	p.amount = 3000
	p.lifetime = 1.2
	p.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60))
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(25, 1, 25)
	pm.direction = Vector3(0.1, -1, 0)
	pm.spread = 3.0
	pm.initial_velocity_min = 16.0
	pm.initial_velocity_max = 20.0
	pm.gravity = Vector3(0, -9.8, 0)
	p.process_material = pm
	var streak: QuadMesh = QuadMesh.new()
	streak.size = Vector2(0.02, 0.5)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.75, 0.8, 0.88, 0.35)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	streak.material = m
	p.draw_pass_1 = streak
	p.emitting = false
	return p


## Updates from the sim state for the region the player is in.
func apply(world: SimWorld, region: StringName) -> void:
	if world == null:
		return
	hour_f = float(world.clock.game_seconds % SimClock.SECONDS_PER_DAY) / float(SimClock.SECONDS_PER_HOUR)
	rain_intensity = world.weather.rain_intensity(region)
	visibility_m = world.weather.visibility_m(region)
	condition = world.weather.condition_id(region)
	wetness = world.weather.wetness_at(region)
	season = world.clock.season()
	_update_visuals(season)


## Photo mode (Stage 6 F): lights the sky for another hour without touching
## the Sim clock; the next apply() puts the real hour back.
func preview_hour(hour: float) -> void:
	hour_f = fposmod(hour, 24.0)
	_update_visuals(season, true)


## Daylight factor 0 (night) .. 1 (full day) with smooth twilight.
static func daylight(hour: float) -> float:
	var up: float = smoothstep(SUNRISE - 0.6, SUNRISE + 0.8, hour)
	var down: float = 1.0 - smoothstep(SUNSET - 0.8, SUNSET + 0.6, hour)
	return clampf(minf(up, down), 0.0, 1.0)


static func is_night(hour: float) -> bool:
	return daylight(hour) < 0.15


func _update_visuals(p_season: StringName, force_sky: bool = false) -> void:
	var day: float = daylight(hour_f)
	var t: float = clampf((hour_f - SUNRISE) / (SUNSET - SUNRISE), -0.2, 1.2)
	var elev: float = sin(t * PI) * deg_to_rad(78.0)
	var azim: float = lerpf(deg_to_rad(90.0), deg_to_rad(-90.0), t)
	var dir: Vector3 = Vector3(cos(elev) * sin(azim), sin(elev), cos(elev) * cos(azim) * 0.35 + 0.2).normalized()
	sun.look_at_from_position(Vector3.ZERO, -dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
	var overcast: float = clampf(rain_intensity * 1.2 + (0.45 if condition == &"cloudy" else 0.0), 0.0, 1.0)
	overcast_level = overcast
	var dusk: float = clampf(1.0 - absf(elev) / deg_to_rad(18.0), 0.0, 1.0) * day
	var sun_col: Color = Color("fff1d8").lerp(Color("ffb070"), dusk)
	sun.light_energy = day * lerpf(1.1, 0.35, overcast)
	sun.light_color = sun_col
	sun.visible = day > 0.02
	moon.light_energy = (1.0 - day) * 0.12
	moon.visible = day < 0.5
	moon.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(-30.0), 0)
	var top: Color = NIGHT_TOP.lerp(DAY_TOP, day).lerp(RAIN_TOP * maxf(day, 0.15), overcast)
	var horizon: Color = NIGHT_HORIZON.lerp(DAY_HORIZON.lerp(DUSK_HORIZON, dusk), day).lerp(RAIN_HORIZON * maxf(day, 0.15), overcast)
	if p_season == &"summer":
		horizon = horizon.lerp(Color("d9c39a") * maxf(day, 0.15), 0.3)
	# Stage 8 E2 (P6): update sky shader uniforms (and thus the radiance
	# cubemap) only when the sky has visibly changed.
	var hour_diff: float = absf(hour_f - _last_sky_hour)
	hour_diff = minf(hour_diff, 24.0 - hour_diff)
	if force_sky or hour_diff >= 0.025 or absf(overcast - _last_sky_overcast) >= 0.02 or p_season != _last_sky_season:
		_last_sky_hour = hour_f
		_last_sky_overcast = overcast
		_last_sky_season = p_season
		sky_mat.set_shader_parameter("sky_top", top)
		sky_mat.set_shader_parameter("sky_horizon", horizon)
		sky_mat.set_shader_parameter("ground_bottom", horizon.darkened(0.5))
		sky_mat.set_shader_parameter("sun_tint", sun_col)
		sky_mat.set_shader_parameter("overcast", overcast)
		sky_mat.set_shader_parameter("day_factor", day)
		sky_mat.set_shader_parameter("dusk_factor", dusk)
	if _skyline_mat != null:
		var hill_base: Color = Color("101522").lerp(Color("66707c"), day)
		_skyline_mat.albedo_color = hill_base.lerp(horizon, 0.62)
	env.ambient_light_energy = lerpf(0.25, 1.0, day)
	env.fog_light_color = horizon
	env.fog_density = clampf(3.0 / maxf(visibility_m, 50.0), 0.0002, 0.03)
	rain.emitting = rain_intensity > 0.05
	rain.amount_ratio = clampf(rain_intensity, 0.05, 1.0)
	if camera != null:
		rain.global_position = camera.global_position + Vector3(0, 12, 0)
		skyline.global_position = Vector3(camera.global_position.x, -8.0, camera.global_position.z)
