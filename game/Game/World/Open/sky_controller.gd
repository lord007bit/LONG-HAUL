class_name SkyController
extends Node3D
## Time of day and weather presentation for the open world. Reads the Sim
## (clock, WeatherState) and never writes it.
##  * Sun/moon arc, sky and ambient colours by game hour (sunrise ~06:15,
##    sunset ~18:30 — the Deccan latitude barely changes through the year).
##  * Fog density from WeatherState.visibility_m, haze tint in summer.
##  * Rain particles around the camera scaled by rain intensity.
##  * Road wetness → streamer (collider surface tags) and road materials.

const SUNRISE: float = 6.25
const SUNSET: float = 18.5
const DAY_TOP: Color = Color("5f93cf")
const DAY_HORIZON: Color = Color("e5d3b0")
const DUSK_HORIZON: Color = Color("f0995a")
const NIGHT_TOP: Color = Color("060a16")
const NIGHT_HORIZON: Color = Color("1a2236")
const RAIN_TOP: Color = Color("59626e")
const RAIN_HORIZON: Color = Color("8a9099")

var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var rain: GPUParticles3D
var camera: Camera3D
var hour_f: float = 12.0
var rain_intensity: float = 0.0
var visibility_m: float = 8000.0
var condition: StringName = &"clear"
var wetness: float = 0.0
## Season of the last apply() (photo mode re-lights the sky with it).
var season: StringName = &"winter"


func _ready() -> void:
	name = "Sky"
	var we: WorldEnvironment = WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_sky_affect = 0.6
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	GraphicsProfile.apply_sun(sun)   # Stage 8 E2: per tier; Ultra = 250 m, 4 splits
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color("9fb4ff")
	moon.shadow_enabled = false
	add_child(moon)
	rain = _make_rain()
	add_child(rain)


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
	_update_visuals(season)


## Daylight factor 0 (night) .. 1 (full day) with smooth twilight.
static func daylight(hour: float) -> float:
	var up: float = smoothstep(SUNRISE - 0.6, SUNRISE + 0.8, hour)
	var down: float = 1.0 - smoothstep(SUNSET - 0.8, SUNSET + 0.6, hour)
	return clampf(minf(up, down), 0.0, 1.0)


static func is_night(hour: float) -> bool:
	return daylight(hour) < 0.15


func _update_visuals(p_season: StringName) -> void:
	var day: float = daylight(hour_f)
	# Sun elevation: 0 at sunrise/sunset, ~80 deg at solar noon, from the
	# east (+X) to the west, slightly south (+Z) of the zenith.
	var t: float = clampf((hour_f - SUNRISE) / (SUNSET - SUNRISE), -0.2, 1.2)
	var elev: float = sin(t * PI) * deg_to_rad(78.0)
	var azim: float = lerpf(deg_to_rad(90.0), deg_to_rad(-90.0), t)
	var dir: Vector3 = Vector3(cos(elev) * sin(azim), sin(elev), cos(elev) * cos(azim) * 0.35 + 0.2).normalized()
	sun.look_at_from_position(Vector3.ZERO, -dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
	var overcast: float = clampf(rain_intensity * 1.2 + (0.4 if condition == &"cloudy" else 0.0), 0.0, 1.0)
	var dusk: float = clampf(1.0 - absf(elev) / deg_to_rad(18.0), 0.0, 1.0) * day
	sun.light_energy = day * lerpf(1.1, 0.35, overcast)
	sun.light_color = Color("fff1d8").lerp(Color("ffb070"), dusk)
	sun.visible = day > 0.02
	moon.light_energy = (1.0 - day) * 0.12
	moon.visible = day < 0.5
	moon.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(-30.0), 0)
	var top: Color = NIGHT_TOP.lerp(DAY_TOP, day).lerp(RAIN_TOP * maxf(day, 0.15), overcast)
	var horizon: Color = NIGHT_HORIZON.lerp(DAY_HORIZON.lerp(DUSK_HORIZON, dusk), day).lerp(RAIN_HORIZON * maxf(day, 0.15), overcast)
	if p_season == &"summer":
		horizon = horizon.lerp(Color("d9c39a") * maxf(day, 0.15), 0.3)  # dusty pre-monsoon haze
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = horizon
	sky_mat.ground_horizon_color = horizon
	sky_mat.ground_bottom_color = horizon.darkened(0.5)
	sky_mat.sun_angle_max = 30.0
	env.ambient_light_energy = lerpf(0.25, 1.0, day)
	env.fog_light_color = horizon
	# Exponential fog reaching ~95 % opacity at the visibility distance.
	env.fog_density = clampf(3.0 / maxf(visibility_m, 50.0), 0.0002, 0.03)
	rain.emitting = rain_intensity > 0.05
	rain.amount_ratio = clampf(rain_intensity, 0.05, 1.0)
	if camera != null:
		rain.global_position = camera.global_position + Vector3(0, 12, 0)
