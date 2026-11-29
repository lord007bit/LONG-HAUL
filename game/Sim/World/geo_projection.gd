class_name GeoProjection
extends RefCounted
## Local equirectangular projection of the launch map (world-geography §2.1):
## centred at 19°N 75°E, layout scale 1:20. Game X = east, game Z = south
## (Godot's -Z is north), metres. Heights: real metres x elev_scale.

var origin_lat: float = 19.0
var origin_lon: float = 75.0
var m_per_deg_lat: float = 110574.0
var m_per_deg_lon: float = 105255.0
var layout_scale: float = 20.0
var elev_scale: float = 1.0 / 3.5


static func from_dict(d: Dictionary) -> GeoProjection:
	var p: GeoProjection = GeoProjection.new()
	p.origin_lat = float(d.get("origin_lat", 19.0))
	p.origin_lon = float(d.get("origin_lon", 75.0))
	p.m_per_deg_lat = float(d.get("m_per_deg_lat", 110574.0))
	p.m_per_deg_lon = float(d.get("m_per_deg_lon_at_origin", 105255.0))
	p.layout_scale = float(d.get("layout_scale", 20.0))
	p.elev_scale = float(d.get("elev_scale", 1.0 / 3.5))
	return p


## (lat, lon) degrees -> game (x, z) metres.
func to_game(lat: float, lon: float) -> Vector2:
	return Vector2((lon - origin_lon) * m_per_deg_lon / layout_scale, -(lat - origin_lat) * m_per_deg_lat / layout_scale)


## game (x, z) metres -> (lat, lon) degrees, returned as Vector2(lat, lon).
func to_geo(p: Vector2) -> Vector2:
	return Vector2(origin_lat - p.y * layout_scale / m_per_deg_lat, origin_lon + p.x * layout_scale / m_per_deg_lon)


## Real-world kilometres represented by a game distance at layout scale.
func real_km(game_m: float) -> float:
	return game_m * layout_scale / 1000.0


func game_height(real_m: float) -> float:
	return real_m * elev_scale
