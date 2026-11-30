class_name YardRules
extends RefCounted
## Stage 6 C: drive-in yards beside roadside service and freight sites (pure
## geometry over the road network, game metres, no scene). A yard is the
## concrete apron between the road edge and the building of a workshop,
## dealer, depot plot, freight site or transport nagar, with one painted bay against the
## building front: a service bay, or the loading dock at a freight site.
##
## Yard frame: `across` runs along the road (tangent), `depth` runs away from
## the road (0 = the POI point, which RoadsidePlanner sets SETBACK_M beyond
## the road edge). The building stands at depth BUILDING_DEPTH (WorldTile
## places the kit at 18 m x 1.2 setback) with its front at BAY_BACK.

## POI kind -> yard role (what pressing the garage key opens there).
## Transport nagars are freight docks too (the tn_* industries load there).
const ROLES: Dictionary = {&"workshop": &"workshop", &"dealership": &"dealer", &"depot_plot": &"depot", &"freight_site": &"dock",
	&"transport_nagar": &"dock"}
## Apron: from the road edge (a driveway flush with the carriageway) to the
## building front, 32 m wide.
const APRON_NEAR: float = -(RoadsidePlanner.SETBACK_M - 0.1)
const BUILDING_DEPTH: float = 21.6
const BAY_BACK: float = 16.5
const APRON_HALF_W: float = 16.0
## Bay (dock): 3.6 m wide (a 2.6 m legal-width truck with 0.5 m each side),
## 16 m long from the building front towards the road.
const BAY_HALF_W: float = 1.8
const BAY_LEN: float = 16.0
## Docked: reversed in square to the dock, the tail within DOCK_BACK_TOL of
## the dock face and the centreline within DOCK_LATERAL_TOL of the bay's.
const DOCK_LATERAL_TOL: float = 0.6
const DOCK_BACK_TOL: float = 1.5
const DOCK_ANGLE_DEG: float = 8.0
## Search radius for the yard the truck is in (cheap prefilter).
const NEAR_M: float = 60.0


## The yard of one POI, or {} when the kind has none (or it spans the road):
## {poi, role, place, name_key, origin, along, out} (origin = POI point,
## along = road tangent, out = away from the road).
static func yard(net: RoadNetwork, poi: RoadPoi) -> Dictionary:
	if not ROLES.has(poi.kind) or poi.side == 0:
		return {}
	var s: RoadSegment = net.segments[poi.segment]
	var along: Vector2 = s.tangent_at(poi.s).normalized()
	var out: Vector2 = (s.left_at(poi.s) * float(poi.side)).normalized()
	return {"poi": poi.id, "role": ROLES[poi.kind], "kind": poi.kind, "place": poi.place_id, "name_key": poi.name_key,
		"origin": poi.pos, "along": along, "out": out}


## Every yard on the network, in POI order.
static func yards(net: RoadNetwork) -> Array[Dictionary]:
	var outv: Array[Dictionary] = []
	for poi: RoadPoi in net.pois:
		var y: Dictionary = yard(net, poi)
		if not y.is_empty():
			outv.append(y)
	return outv


## Game point -> yard frame (x = across, y = depth).
static func to_yard(y: Dictionary, g2: Vector2) -> Vector2:
	var d: Vector2 = g2 - (y["origin"] as Vector2)
	return Vector2(d.dot(y["along"] as Vector2), d.dot(y["out"] as Vector2))


## Yard frame -> game point.
static func from_yard(y: Dictionary, local: Vector2) -> Vector2:
	return (y["origin"] as Vector2) + (y["along"] as Vector2) * local.x + (y["out"] as Vector2) * local.y


static func in_apron(y: Dictionary, g2: Vector2) -> bool:
	var l: Vector2 = to_yard(y, g2)
	return absf(l.x) <= APRON_HALF_W and l.y >= APRON_NEAR and l.y <= BAY_BACK


## Apron and bay outlines in game metres (counter-clockwise corners).
static func apron_corners(y: Dictionary) -> PackedVector2Array:
	return _rect(y, -APRON_HALF_W, APRON_HALF_W, APRON_NEAR, BAY_BACK)


static func bay_corners(y: Dictionary) -> PackedVector2Array:
	return _rect(y, -BAY_HALF_W, BAY_HALF_W, BAY_BACK - BAY_LEN, BAY_BACK)


static func _rect(y: Dictionary, x0: float, x1: float, d0: float, d1: float) -> PackedVector2Array:
	return PackedVector2Array([from_yard(y, Vector2(x0, d0)), from_yard(y, Vector2(x1, d0)), from_yard(y, Vector2(x1, d1)), from_yard(y, Vector2(x0, d1))])


## Where a truck stands in a yard: `center` and `forward` (unit, nose
## direction) in game metres, `half_len` = half its length (tail = centre -
## forward x half_len). in_yard: the centre is on the apron. docked:
## reversed into the bay square to the dock (nose towards the road), tail
## at the dock face, centred in the bay.
static func stand(y: Dictionary, center: Vector2, forward: Vector2, half_len: float) -> Dictionary:
	var fwd: Vector2 = forward.normalized()
	var tail: Vector2 = to_yard(y, center - fwd * half_len)
	var c: Vector2 = to_yard(y, center)
	var nose_out: float = fwd.dot(y["out"] as Vector2)   # -1 = nose to the road
	var square: bool = nose_out <= -cos(deg_to_rad(DOCK_ANGLE_DEG))
	var centred: bool = absf(c.x) <= DOCK_LATERAL_TOL and absf(tail.x) <= DOCK_LATERAL_TOL
	var at_face: bool = tail.y <= BAY_BACK + 0.3 and tail.y >= BAY_BACK - DOCK_BACK_TOL
	var in_bay: bool = absf(c.x) <= BAY_HALF_W and c.y >= BAY_BACK - BAY_LEN and c.y <= BAY_BACK
	return {"in_yard": in_apron(y, center), "in_bay": in_bay, "square": square, "docked": square and centred and at_face,
		"tail_gap_m": snappedf(BAY_BACK - tail.y, 0.01), "offset_m": snappedf(c.x, 0.01)}


## The yard whose apron holds `g2` ({} when none), from a prefiltered list.
static func yard_at(list: Array[Dictionary], g2: Vector2) -> Dictionary:
	for y: Dictionary in list:
		if (y["origin"] as Vector2).distance_to(g2) <= NEAR_M + RoadsidePlanner.SETBACK_M and in_apron(y, g2):
			return y
	return {}


## The freight-site dock of an industry ({} when it has none): the yard of
## the freight_site POI with the industry's map name in the industry's town.
static func dock_for(list: Array[Dictionary], industry: Dictionary) -> Dictionary:
	var key: StringName = StringName(str(industry.get("name_key", "")))
	var place: StringName = StringName(str(industry.get("place", "")))
	if key == &"":
		return {}
	for y: Dictionary in list:
		if y["role"] == &"dock" and y["name_key"] == key and (place == &"" or y["place"] == place):
			return y
	return {}
