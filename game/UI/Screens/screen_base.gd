class_name ScreenBase
extends MarginContainer
## Common base for full screens: navigation signal + safe margins, and the
## overflow rule (ui-ux-plan §6): screen content scrolls vertically and must
## never clip horizontally, so longer locales and large UI scales wrap or scroll.
## Screens put their root control in with set_body().

signal navigate(screen_id: StringName, params: Dictionary)
signal notify(key: StringName, args: Dictionary, severity: StatusBadge.Status)


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		add_theme_constant_override("margin_" + side, UiTokens.SPACE[&"xl"])


## Places the screen's root control. With scroll = true (default) it sits in a
## vertical-only ScrollContainer that fills the screen when there is room and
## scrolls when the content is taller (horizontal scrolling is disabled on
## purpose: content must wrap to the width). Screens with their own scroll
## areas pass scroll = false.
func set_body(body: Control, scroll: bool = true) -> void:
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not scroll:
		add_child(body)
		return
	var sc: ScrollContainer = ScrollContainer.new()
	sc.name = "BodyScroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(sc)
	sc.add_child(body)


func go(screen_id: StringName, params: Dictionary = {}) -> void:
	navigate.emit(screen_id, params)
