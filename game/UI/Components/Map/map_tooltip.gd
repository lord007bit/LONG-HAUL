class_name MapTooltip
extends Tooltip
## Map-specific tooltip: place name + distance/ETA lines from a route VM.


func show_place(name_key: StringName, distance_km: int, eta_minutes: int) -> void:
	set_content(name_key, [
		{"key": &"FMT_KM_VALUE", "args": {"km": distance_km}},
		{"key": &"MAP_ETA", "args": {"hours": eta_minutes / 60, "minutes": eta_minutes % 60}},
	])
