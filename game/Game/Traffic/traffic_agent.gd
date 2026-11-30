class_name TrafficAgent
extends RefCounted
## One kinematic traffic vehicle on the road graph (Traffic AI v1). Lives in
## road coordinates (segment, direction, progress, lateral offset), so it is
## independent of the floating origin and of rendering.
## Lateral offset `x` is metres LEFT of the direction of travel from the
## centreline: positive = own carriageway (left-hand traffic), negative =
## the opposing lane (only used while overtaking on undivided roads).

## Per class (TrafficMacro.Kind order): desired km/h, max
## accel, comfortable decel, time headway, jam gap, MOBIL politeness.
const PARAMS: Array[Dictionary] = [
	{"kmh": 55.0, "a": 2.0, "b": 3.0, "T": 0.9, "s0": 1.2, "p": 0.1},   # two-wheeler
	{"kmh": 85.0, "a": 1.8, "b": 3.0, "T": 1.3, "s0": 2.0, "p": 0.2},   # car
	{"kmh": 40.0, "a": 1.2, "b": 2.5, "T": 1.1, "s0": 1.5, "p": 0.1},   # auto
	{"kmh": 70.0, "a": 0.9, "b": 2.5, "T": 1.6, "s0": 3.0, "p": 0.3},  # bus
	{"kmh": 60.0, "a": 0.6, "b": 2.0, "T": 1.8, "s0": 3.0, "p": 0.4},   # truck
	{"kmh": 25.0, "a": 0.6, "b": 2.0, "T": 1.6, "s0": 2.5, "p": 0.5},   # tractor
	{"kmh": 14.0, "a": 0.8, "b": 2.0, "T": 1.0, "s0": 1.0, "p": 0.2},   # cycle
]

var id: int = 0
var cls: int = TrafficMacro.Kind.CAR
var seg: int = -1
var dir: int = 1
## Distance travelled along the segment in the direction of travel.
var p: float = 0.0
var lane: int = 0
var x: float = 0.0
var x_target: float = 0.0
var v: float = 0.0
var v0: float = 20.0
var acc: float = 0.0
var next_seg: int = -1
var next_dir: int = 1
var color: Color = Color.WHITE
## External obstacle (the player's truck); never stepped by TrafficSim.
var external: bool = false
var overtaking: bool = false
var lane_change_cooldown: float = 0.0
var driver_factor: float = 1.0
var context: StringName = &"nh_rural"
## Physical promotion: the company truck this agent stands for (&"" for
## ordinary traffic). Fleet agents follow `path` ([segment, dir] pairs) and
## are only added/removed by TrafficSim.sync_fleet, never by mix rules.
var fleet_truck: StringName = &""
var path: Array = []
## Drawn as the real model in the company livery (TrafficSystem, FleetLivery).
var fleet_model: StringName = &""
var fleet_body: StringName = &""
var driver_name: String = ""


## Real-world vehicle envelope of the class (KitDims), so following gaps,
## overtaking clearances and physics boxes match the drawn kit meshes.
func length() -> float:
	return KitDims.traffic_dims(cls).z


func width() -> float:
	return KitDims.traffic_dims(cls).x


func param(key: String) -> float:
	return float(PARAMS[cls][key])


## Arc length along the segment (a -> b) of the agent's centre.
func s_on(segment: RoadSegment) -> float:
	return p if dir > 0 else segment.length - p


## Game-space transform (origin at the vehicle's ground point, +Z forward).
func game_transform(segment: RoadSegment) -> Transform3D:
	var s: float = s_on(segment)
	var fwd2: Vector2 = segment.tangent_at(s) * float(dir)
	var left: Vector2 = Vector2(fwd2.y, -fwd2.x)
	var q: Vector2 = segment.point_at(s) + left * x
	var h: float = segment.height_at_s(s)
	var ahead: float = segment.height_at_s(clampf(s + 2.0 * float(dir), 0.0, segment.length))
	var behind: float = segment.height_at_s(clampf(s - 2.0 * float(dir), 0.0, segment.length))
	var fwd: Vector3 = Vector3(fwd2.x, (ahead - behind) / 4.0, fwd2.y).normalized()
	var basis: Basis = Basis.looking_at(-fwd, Vector3.UP)
	return Transform3D(basis, Vector3(q.x, h, q.y))
