class_name KitDims
extends RefCounted
## Real-world dimensions of every placeholder world asset (user requirement,
## 2026-11-29: placeholder buildings, trees and traffic vehicles must be at
## accurate real-world scale, so truck turning clearance and collisions can be
## tested). Single source of truth for:
##   * the Blender kit builders (tools/blender/export_glb.py builds to these),
##   * traffic agent lengths/widths and their physics boxes (TrafficAgent,
##     TrafficSystem),
##   * building / tree / forecourt colliders (TileBuilder, WorldTile),
##   * the scale test (Tests/Unit/Assets/test_stage2_kit.gd: every GLB's
##     visual AABB must match its row here within TOLERANCE).
## Axes are Godot local: x = width, y = height, z = length (front = +Z).
## Sources: manufacturer brochures for the reference vehicle of each class,
## CMVR rule 93 / IRC 3:2021 legal limits (width <= 2.6 m, height <= 3.8 m,
## rigid length <= 12 m), IRC 67 sign sizes. See docs/stage-3/stage-3-report.md.

const TOLERANCE: float = 0.05        # ±5 % per axis
const TOLERANCE_MIN_M: float = 0.06  # small parts: never tighter than 6 cm

## Legal envelope of a goods vehicle (CMVR rule 93): the clearance design value.
const LEGAL_WIDTH_M: float = 2.6
const LEGAL_HEIGHT_M: float = 3.8
## IRC SP:84 toll plaza: island width and the minimum clear toll lane.
const TOLL_ISLAND_W: float = 1.9
const TOLL_LANE_MIN_CLEAR_M: float = 3.5

## l = length (z), w = width (x), h = height (y), metres.
const ASSETS: Dictionary = {
	# Traffic (reference vehicle per class).
	&"two_wheeler": {"w": 0.72, "h": 1.75, "l": 2.0, "src": "Hero Splendor+ 2000 x 720 x 1052 mm, plus seated rider and helmet"},
	&"bicycle": {"w": 0.60, "h": 1.70, "l": 1.78, "src": "28-inch roadster bicycle (~1.78 m, 0.6 m bar), plus seated rider"},
	&"car": {"w": 1.735, "h": 1.53, "l": 3.845, "src": "Maruti Swift 3845 x 1735 x 1530 mm"},
	&"auto": {"w": 1.30, "h": 1.70, "l": 2.635, "src": "Bajaj RE three-wheeler 2635 x 1300 x 1700 mm"},
	&"bus": {"w": 2.6, "h": 3.2, "l": 11.0, "src": "State transport 11 m bus; CMVR width limit 2.6 m"},
	&"truck": {"w": 2.5, "h": 3.3, "l": 9.45, "src": "10-wheeler 25 t GVW, 5.2 m wheelbase class, with tarpaulin"},
	&"tractor": {"w": 2.3, "h": 3.05, "l": 8.2, "src": "45 hp tractor (3.5 m) plus 2-wheel cane trolley with drawbar (4.7 m)"},
	# Buildings and props.
	&"house": {"w": 9.2, "h": 4.6, "l": 10.2, "src": "Marathwada single-storey house 8 x 10 m, 3.2 m storey, parapet, external stair"},
	&"shop": {"w": 12.2, "h": 7.1, "l": 9.3, "src": "Two-storey shop row 12 x 8 m with awnings (3.0 m clear)"},
	&"dhaba": {"w": 14.0, "h": 3.7, "l": 9.1, "src": "Open tin shed 14 x 9 m on posts"},
	&"fuel_canopy": {"w": 14.05, "h": 6.0, "l": 9.05, "src": "Forecourt canopy 14 x 9 m, 5.2 m clear underside"},
	&"toll_booth": {"w": 4.95, "h": 6.5, "l": 9.0, "src": "IRC SP:84 toll island 1.9 m with booth and canopy slice"},
	&"sign_board": {"w": 3.0, "h": 4.0, "l": 0.16, "src": "IRC 67 direction sign 3.0 x 1.8 m board on posts"},
	&"sign_warning": {"w": 0.9, "h": 2.9, "l": 0.1, "src": "IRC 67 cautionary triangle, 900 mm side"},
	&"barrier": {"w": 0.24, "h": 0.9, "l": 4.0, "src": "IRC W-beam crash barrier, 4 m module"},
	# Vegetation (scale 1.0; placement varies 0.7-1.3).
	&"neem": {"w": 10.0, "h": 12.0, "l": 10.0, "src": "Mature neem: 12 m tall, ~10 m crown, 0.7 m trunk"},
	&"babul": {"w": 2.8, "h": 2.2, "l": 2.2, "src": "Prosopis / babul field-edge scrub"},
}

## Kit GLB per ASSETS row (scale test).
const GLB: Dictionary = {
	&"two_wheeler": "res://Assets/Traffic/traffic_two_wheeler/traffic_two_wheeler.glb",
	&"bicycle": "res://Assets/Traffic/traffic_bicycle/traffic_bicycle.glb",
	&"car": "res://Assets/Traffic/traffic_car_hatch/traffic_car_hatch.glb",
	&"auto": "res://Assets/Traffic/traffic_auto_rickshaw/traffic_auto_rickshaw.glb",
	&"bus": "res://Assets/Traffic/traffic_bus_state/traffic_bus_state.glb",
	&"truck": "res://Assets/Traffic/traffic_truck_tenwheel/traffic_truck_tenwheel.glb",
	&"tractor": "res://Assets/Traffic/traffic_tractor_trolley/traffic_tractor_trolley.glb",
	&"house": "res://Assets/Buildings/bld_house_flat/bld_house_flat.glb",
	&"shop": "res://Assets/Buildings/bld_shop_row/bld_shop_row.glb",
	&"dhaba": "res://Assets/Buildings/bld_dhaba/bld_dhaba.glb",
	&"fuel_canopy": "res://Assets/Props/prop_fuel_canopy/prop_fuel_canopy.glb",
	&"toll_booth": "res://Assets/Props/prop_toll_booth/prop_toll_booth.glb",
	&"sign_board": "res://Assets/Props/prop_sign_board/prop_sign_board.glb",
	&"sign_warning": "res://Assets/Props/prop_sign_warning/prop_sign_warning.glb",
	&"barrier": "res://Assets/Props/prop_crash_barrier/prop_crash_barrier.glb",
	&"neem": "res://Assets/Vegetation/veg_neem_tree/veg_neem_tree.glb",
	&"babul": "res://Assets/Vegetation/veg_babul_shrub/veg_babul_shrub.glb",
}

## Traffic class (TrafficMacro.Kind order) -> ASSETS row.
const TRAFFIC_CLASS: Array[StringName] = [&"two_wheeler", &"car", &"auto", &"bus", &"truck", &"tractor", &"bicycle"]

## Collision volumes of the MultiMesh buildings (TileBuilder places them; GLB
## hulls are not used for MultiMesh instances). [centre, size] in the
## building's local frame. The first entry is the main mass (also the
## occluder); the rest are details a truck can still hit.
const BUILDING_COLLIDERS: Dictionary = {
	&"house": [[Vector3(0.0, 2.1, 0.0), Vector3(8.2, 4.2, 10.2)],      # walls + slab + parapet
		[Vector3(4.6, 1.5, -1.5), Vector3(1.0, 3.0, 3.6)]],              # external stair
	&"shop": [[Vector3(0.0, 3.55, 0.0), Vector3(12.2, 7.1, 8.2)],      # two storeys + parapet
		[Vector3(0.0, 3.3, 4.6), Vector3(11.6, 0.7, 1.2)]],              # awnings and balconies
}

## Neem trunk collider at scale 1 (radius, height); scaled with the instance.
const NEEM_TRUNK_RADIUS: float = 0.35
const NEEM_TRUNK_HEIGHT: float = 4.0


static func dims(id: StringName) -> Vector3:
	var d: Dictionary = ASSETS[id]
	return Vector3(float(d["w"]), float(d["h"]), float(d["l"]))


static func traffic_dims(cls: int) -> Vector3:
	return dims(TRAFFIC_CLASS[cls])


## True if `measured` matches the reference within tolerance on every axis.
static func matches(id: StringName, measured: Vector3) -> bool:
	var ref: Vector3 = dims(id)
	for i: int in 3:
		if absf(measured[i] - ref[i]) > maxf(ref[i] * TOLERANCE, TOLERANCE_MIN_M):
			return false
	return true
