class_name RoadNode
extends RefCounted
## A junction or end point of the road graph: a place (city, interchange,
## yard, waypoint), a village attachment or an at-grade crossing.

var id: int = -1
## Stable key: place id, "x<n>" for crossings, "v<n>" for village links.
var key: StringName = &""
var pos: Vector2 = Vector2.ZERO
var height: float = 0.0
var kind: StringName = &"waypoint"
var place_id: StringName = &""
var segments: PackedInt32Array = []
## Crossing of an expressway with another road: traffic goes straight only
## (visual at-grade crossing until the Stage 6 grade-separation pass).
var no_turn: bool = false


func position3() -> Vector3:
	return Vector3(pos.x, height, pos.y)
