class_name EngineSynth
extends RefCounted
## Procedural truck sound (Stage 3 "vehicle audio", no licensed samples):
## a 4-stroke diesel built from its firing frequency, plus turbo whistle,
## exhaust-brake rasp, air-brake hiss, tyre/road rumble and the two-tone
## air horn ("Horn OK Please"). Pure and deterministic: the same parameters
## and the same sequence of fill() calls produce the same samples, so it is
## unit-tested without an audio device. TruckAudio feeds it to an
## AudioStreamGenerator.
##
## Parameters (fill's `p`): rpm, load 0..1, running (bool), boost 0..1,
## exhaust_brake 0..1, hiss 0..1, speed_ms, horn (bool).

const HORN_HZ: Array[float] = [420.0, 525.0]   # major third, typical Indian twin-tone air horn
const HARMONICS: Array[float] = [1.0, 0.66, 0.44, 0.24, 0.14, 0.08]

var mix_rate: float
var cylinders: int
var growl: float = 0.6                  # trucks.json sound.growl: rasp / clatter character 0..1
var turbo: bool = true                  # trucks.json sound.turbo: whistle on boost
## Level of the synthesised engine tone (firing harmonics + clatter). 0 when
## a recorded engine bank plays the engine (RecordedEngineBank); the turbo,
## hiss, road rumble and horn layers stay procedural.
var engine_gain: float = 1.0
var _phase: float = 0.0                 # firing-cycle phase (0..1)
var _crank_phase: float = 0.0           # half-order crank cadence
var _turbo_phase: float = 0.0
var _horn_phase: Array[float] = [0.0, 0.0]
var _noise_state: int = 0x2545F491
var _knock_lp: float = 0.0
var _hiss_lp: float = 0.0
var _rumble_lp: float = 0.0
var _rumble_lp2: float = 0.0
var _rpm: float = 0.0                   # smoothed, so gear changes glide


func _init(p_mix_rate: float = 22050.0, p_cylinders: int = 6, p_growl: float = 0.6, p_turbo: bool = true) -> void:
	mix_rate = p_mix_rate
	cylinders = maxi(p_cylinders, 1)
	growl = clampf(p_growl, 0.0, 1.0)
	turbo = p_turbo


## Synth for a roster truck from its trucks.json `sound` block.
static func for_truck(data: Dictionary, rate: float = 22050.0) -> EngineSynth:
	var snd: Dictionary = data.get("sound", {})
	var cyl: int = int(snd.get("cyl", (data.get("engine", {}) as Dictionary).get("cyl", 6)))
	return EngineSynth.new(rate, cyl, float(snd.get("growl", 0.6)), bool(snd.get("turbo", true)))


## Firing frequency of a 4-stroke engine: each cylinder fires every 2 revs.
func firing_hz(rpm: float) -> float:
	return rpm / 60.0 * float(cylinders) * 0.5


## Deterministic white noise in [-1, 1] (xorshift32; no global RNG).
func _noise() -> float:
	var x: int = _noise_state
	x ^= (x << 13) & 0xFFFFFFFF
	x ^= x >> 17
	x ^= (x << 5) & 0xFFFFFFFF
	_noise_state = x & 0xFFFFFFFF
	return float(_noise_state) / 2147483648.0 - 1.0


func fill(frames: int, p: Dictionary) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(frames)
	var running: bool = bool(p.get("running", true))
	var target_rpm: float = float(p.get("rpm", 0.0)) if running else 0.0
	var load: float = clampf(float(p.get("load", 0.0)), 0.0, 1.0)
	var boost: float = clampf(float(p.get("boost", 0.0)), 0.0, 1.0)
	var exb: float = clampf(float(p.get("exhaust_brake", 0.0)), 0.0, 1.0)
	var hiss: float = clampf(float(p.get("hiss", 0.0)), 0.0, 1.0)
	var speed: float = absf(float(p.get("speed_ms", 0.0)))
	var horn: bool = bool(p.get("horn", false))
	var dt: float = 1.0 / mix_rate
	var engine_amp: float = (0.18 + 0.22 * load + 0.12 * exb) if running else 0.0
	var rumble_amp: float = clampf(speed / 25.0, 0.0, 1.0) * 0.12
	# Brighter under load / exhaust brake: weight the upper harmonics.
	var bright: float = 0.3 + 0.6 * growl + 0.8 * load + 0.9 * exb
	for i: int in frames:
		_rpm = lerpf(_rpm, target_rpm, 0.0015)
		var s: float = 0.0
		if engine_amp > 0.0 and _rpm > 50.0:
			var f: float = firing_hz(_rpm)
			_phase = fmod(_phase + f * dt, 1.0)
			_crank_phase = fmod(_crank_phase + 0.5 * f * dt, 1.0)
			var h_sum: float = 0.14 * sin(TAU * _crank_phase)
			for h: int in HARMONICS.size():
				var w: float = HARMONICS[h] * (1.0 if h == 0 else pow(bright, float(h) * 0.5))
				h_sum += w * sin(TAU * _phase * float(h + 1))
			# Diesel "clatter": low-passed DI burst right after each firing so
			# procedural fallback has mechanical weight rather than nasal buzz.
			_knock_lp += (_noise() - _knock_lp) * 0.34
			var knock: float = _knock_lp * maxf(0.0, 1.0 - _phase * 5.2) * (0.09 + 0.28 * growl + 0.34 * load)
			s += engine_amp * engine_gain * (h_sum * 0.38 + knock)
			# Turbo whistle rises with boost.
			if turbo and boost > 0.02:
				_turbo_phase = fmod(_turbo_phase + (2200.0 + 3800.0 * boost) * dt, 1.0)
				s += 0.032 * boost * sin(TAU * _turbo_phase)
		if hiss > 0.0:
			_hiss_lp += (_noise() - _hiss_lp) * 0.6
			s += 0.22 * hiss * _hiss_lp
		if rumble_amp > 0.0:
			# Two one-pole low-passes: a dull tyre roar under 200 Hz.
			_rumble_lp += (_noise() - _rumble_lp) * 0.05
			_rumble_lp2 += (_rumble_lp - _rumble_lp2) * 0.05
			s += rumble_amp * _rumble_lp2 * 4.0
		if horn:
			var hs: float = 0.0
			for k: int in 2:
				_horn_phase[k] = fmod(_horn_phase[k] + HORN_HZ[k] * dt, 1.0)
				# Square-ish (odd harmonics) like a reed air horn.
				hs += sin(TAU * _horn_phase[k]) + 0.33 * sin(3.0 * TAU * _horn_phase[k])
			s += 0.16 * hs
		# Soft clip keeps peaks bounded without harsh digital clipping.
		var y: float = s / (1.0 + absf(s))
		out[i] = Vector2(y, y)
	return out


## Magnitude of frequency `hz` in a mono buffer (single-bin DFT, for tests
## and the debug overlay).
static func magnitude_at(buf: PackedVector2Array, hz: float, rate: float) -> float:
	var re: float = 0.0
	var im: float = 0.0
	for i: int in buf.size():
		var a: float = TAU * hz * float(i) / rate
		re += buf[i].x * cos(a)
		im -= buf[i].x * sin(a)
	return sqrt(re * re + im * im) / maxf(float(buf.size()), 1.0)


static func rms(buf: PackedVector2Array) -> float:
	var s: float = 0.0
	for v: Vector2 in buf:
		s += v.x * v.x
	return sqrt(s / maxf(float(buf.size()), 1.0))
