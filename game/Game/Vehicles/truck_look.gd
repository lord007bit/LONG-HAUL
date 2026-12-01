class_name TruckLook
extends RefCounted
## What a truck's model shows beyond its spec and paint (Stage 8 C): the
## truck-art decal set, the fitted accessories and whether the cab has air
## conditioning. TruckVisual shows the matching parts of the models
## (`_decal_<decal>`, `_acc_<item>`, `_ac_unit` or `_dash_fan`).

## Decal id from upgrades.json cosmetics.decals ("none": only the base
## markings: conspicuity tape, plate, permit).
var decal: StringName = &"none"
var accessories: Array[StringName] = []
## Factory AC (CMVR: N2/N3 cabs from October 2025): models of a year from
## the spec's ac_from_year carry the roof AC unit, older ones the dash fan.
var ac: bool = false


static func from_fleet(ft: FleetTruck, spec: TruckSpec) -> TruckLook:
	var l: TruckLook = TruckLook.new()
	if ft == null:
		return l
	l.decal = ft.decal
	l.accessories = ft.accessories.duplicate()
	l.ac = spec != null and ft.model_year >= spec.ac_from_year
	return l


func has(item: StringName) -> bool:
	return accessories.has(item)
