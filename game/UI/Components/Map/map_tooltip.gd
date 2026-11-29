class_name MapTooltip
extends Tooltip
## Map-specific tooltip: place name + distance/ETA lines from a route VM.
## Scene: map_tooltip.tscn (inherits tooltip.tscn).

const MAP_SCENE: String = "res://UI/Components/Map/map_tooltip.tscn"


static func create(p_title_key: StringName = &"", lines: Array[Dictionary] = []) -> MapTooltip:
	var t: MapTooltip = Kit.instantiate(MAP_SCENE) as MapTooltip
	t.title_key = p_title_key
	t.set_lines(lines)
	return t


func show_place(name_key: StringName, distance_km: int, eta_minutes: int) -> void:
	set_content(name_key, [
		{"key": &"FMT_KM_VALUE", "args": {"km": distance_km}},
		{"key": &"MAP_ETA", "args": {"hours": eta_minutes / 60, "minutes": eta_minutes % 60}},
	])
