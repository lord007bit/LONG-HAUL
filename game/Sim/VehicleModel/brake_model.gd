class_name BrakeModel
extends RefCounted
## Drum brake with a lumped thermal model and fade (vehicles-physics §3.6).
## Temperatures in °C; energy in J. Parameters are (cal).

var max_torque_nm: float = 9000.0
var thermal_mass_j_per_c: float = 18000.0
var ambient_c: float = 30.0
var cooling_w_per_c_at_rest: float = 25.0
var cooling_speed_gain: float = 4.0       # extra W/°C per m/s of airflow
var fade_start_c: float = 250.0         # (cal) calibrated to §9 fade test, Stage 1
var fade_full_c: float = 450.0          # (cal) calibrated to §9 fade test, Stage 1
var fade_min_factor: float = 0.45
var temperature_c: float = 30.0


func fade_factor() -> float:
	if temperature_c <= fade_start_c:
		return 1.0
	var t: float = clampf((temperature_c - fade_start_c) / (fade_full_c - fade_start_c), 0.0, 1.0)
	return lerpf(1.0, fade_min_factor, t)


## Brake torque available for a pedal input 0..1.
func torque(pedal: float) -> float:
	return max_torque_nm * clampf(pedal, 0.0, 1.0) * fade_factor()


## Integrates temperature: absorbed power heats, airflow cools.
func step(absorbed_power_w: float, speed_ms: float, dt: float) -> void:
	var cooling: float = (cooling_w_per_c_at_rest + cooling_speed_gain * absf(speed_ms)) * (temperature_c - ambient_c)
	temperature_c += (maxf(absorbed_power_w, 0.0) - cooling) * dt / thermal_mass_j_per_c
	temperature_c = maxf(temperature_c, ambient_c)
