class_name MapPin
extends Button
## Map point of interest. Type decides glyph + colour (always both, for
## colour-blind safety). Hover/focus shows a Tooltip; press emits pin_selected.

signal pin_selected(pin_id: StringName, pin_type: PinType)

enum PinType { CITY, CONTRACT, DEPOT, FUEL, DHABA, WORKSHOP, TOLL }

const GLYPH: Dictionary = {
	PinType.CITY: "●", PinType.CONTRACT: "◆", PinType.DEPOT: "■", PinType.FUEL: "▲",
	PinType.DHABA: "♦", PinType.WORKSHOP: "▼", PinType.TOLL: "▬",
}
const TYPE_KEY: Dictionary = {
	PinType.CITY: &"MAP_PIN_CITY", PinType.CONTRACT: &"MAP_PIN_CONTRACT", PinType.DEPOT: &"MAP_PIN_DEPOT",
	PinType.FUEL: &"MAP_PIN_FUEL", PinType.DHABA: &"MAP_PIN_DHABA", PinType.WORKSHOP: &"MAP_PIN_WORKSHOP",
	PinType.TOLL: &"MAP_PIN_TOLL",
}
const COLOR_NAME: Dictionary = {
	PinType.CITY: &"text", PinType.CONTRACT: &"accent", PinType.DEPOT: &"info", PinType.FUEL: &"warn",
	PinType.DHABA: &"ok", PinType.WORKSHOP: &"text_muted", PinType.TOLL: &"error",
}

const SCENE: String = "res://UI/Components/Map/map_pin.tscn"

@export var pin_id: StringName
@export var pin_type: PinType = PinType.CITY:
	set(v):
		pin_type = v
		text = GLYPH[pin_type]
		add_theme_color_override("font_color", ThemeFactory.color(self, COLOR_NAME[pin_type]))
@export var name_key: StringName
var detail_lines: Array[Dictionary] = []
var tooltip_panel: Tooltip


## Scene: map_pin.tscn (press, hover and focus signals wired there).
static func create(p_id: StringName = &"", p_type: PinType = PinType.CITY, p_name_key: StringName = &"") -> MapPin:
	var p: MapPin = Kit.instantiate(SCENE) as MapPin
	p.configure(p_id, p_type, p_name_key)
	return p


## Reused by the map's pin pool: reconfigure instead of re-instantiating.
func configure(p_id: StringName, p_type: PinType, p_name_key: StringName, lines: Array[Dictionary] = []) -> void:
	pin_id = p_id
	pin_type = p_type
	name_key = p_name_key
	detail_lines = lines


func show_tooltip() -> void:
	if tooltip_panel == null:
		tooltip_panel = Tooltip.create()
		tooltip_panel.position = Vector2(size.x + 4, 0)
		tooltip_panel.z_index = 10
		add_child(tooltip_panel)
	var lines: Array[Dictionary] = [{"key": TYPE_KEY[pin_type]}]
	lines.append_array(detail_lines)
	tooltip_panel.set_content(name_key, lines)
	tooltip_panel.visible = true


func hide_tooltip() -> void:
	if tooltip_panel != null:
		tooltip_panel.visible = false


func is_tooltip_visible() -> bool:
	return tooltip_panel != null and tooltip_panel.visible


func _on_pressed() -> void:
	pin_selected.emit(pin_id, pin_type)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		pin_type = pin_type
