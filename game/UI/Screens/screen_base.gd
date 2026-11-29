class_name ScreenBase
extends MarginContainer
## Common base for full screens: navigation and notification signals.
## Every screen is a scene whose root is a MarginContainer with this script's
## subclass, theme_type_variation = ScreenMargin (safe margins from UiTokens)
## and the full-rect anchor preset. Overflow rule (ui-ux-plan §6): screen
## content sits in a vertical-only ScrollContainer named BodyScroll (horizontal
## scrolling disabled on purpose: content must wrap to the width), unless the
## screen has its own scroll areas (ComponentGallery).

signal navigate(screen_id: StringName, params: Dictionary)
signal notify(key: StringName, args: Dictionary, severity: StatusBadge.Status)


func go(screen_id: StringName, params: Dictionary = {}) -> void:
	navigate.emit(screen_id, params)


func _on_back_pressed() -> void:
	go(&"back")
