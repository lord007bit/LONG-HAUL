class_name RoadPoi
extends RefCounted
## A roadside point of interest attached to a road segment: toll plaza, dhaba,
## fuel station or a blocked-out Tier-A site (depot plot, dealership,
## workshop, weighbridge, transport nagar, Vishram Ghar, freight site).
## Pure data; Game/World places geometry, the world map places pins.

const KIND_TOLL: StringName = &"toll"
const KIND_DHABA: StringName = &"dhaba"
const KIND_FUEL: StringName = &"fuel"
## Kinds that span the carriageway rather than sitting beside it.
const SPANNING: Array[StringName] = [&"toll", &"weighbridge"]

var id: int = -1
var kind: StringName = &""
## Localization key for the display name (fictional names, never brands).
var name_key: StringName = &""
## Settlement the site belongs to (Tier-A sites) or is nearest to.
var place_id: StringName = &""
var segment: int = -1
## Arc length along the segment (game m).
var s: float = 0.0
## +1 left of the a->b direction, -1 right, 0 spanning the road.
var side: int = 0
## Plot centre in game metres (XZ).
var pos: Vector2 = Vector2.ZERO
var height: float = 0.0
## Economic position along the corridor (real km), for tolls and route lists.
var real_km_mark: float = 0.0
## Toll plazas: real km of tolled road this plaza charges for (its share of
## the corridor's tolled length).
var charge_real_km: float = 0.0
## Road class at the plaza (expressway tariffs differ).
var road_class: StringName = &""


func position3() -> Vector3:
	return Vector3(pos.x, height, pos.y)
