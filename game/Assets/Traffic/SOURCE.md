# Road traffic vehicles (Stage 8 E3, audit V4)

Original work of the LONG-HAUL project, built deterministically in headless
Blender by `tools/blender/traffic_vehicles.py` (`export_glb.py --traffic all`).
No third-party meshes or textures are used. Licence: same as the project.

Each vehicle exports as a single `MeshInstance3D` (`<name>_body`, two surfaces:
`M_paint_body` for per-instance MultiMesh tinting and `M_traffic_palette` for
tyres, rims, glazing, trim, liveries, riders and emissive head/amber/tail
lamps) matched to `KitDims.ASSETS` real-world envelopes:

| Asset | Reference class | Size (W x L x H, m) | Triangles |
| --- | --- | --- | --- |
| `traffic_car_hatch` | Maruti Swift class hatchback | 1.735 x 3.845 x 1.530 | 1,368 |
| `traffic_auto_rickshaw` | Bajaj RE three-wheeler | 1.300 x 2.635 x 1.700 | 1,180 |
| `traffic_two_wheeler` | Commuter motorcycle + rider | 0.720 x 2.000 x 1.750 | 1,432 |
| `traffic_bicycle` | 28-inch roadster bicycle + cyclist | 0.600 x 1.780 x 1.700 | 1,092 |
| `traffic_bus_state` | 11 m MSRTC state transport bus | 2.600 x 11.000 x 3.200 | 1,388 |
| `traffic_truck_tenwheel` | 25 t 10-wheeler highway truck | 2.500 x 9.450 x 3.300 | 1,428 |
| `traffic_tractor_trolley` | 45 hp tractor + sugarcane trolley | 2.300 x 8.200 x 3.050 | 1,492 |

Rebuild:

    LD_LIBRARY_PATH=/tmp/bpybuild/x11stubs /tmp/bpybuild/py313/bin/python3.13 tools/blender/export_glb.py --traffic all
