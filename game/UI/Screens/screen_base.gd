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


## Navigation parameters (e.g. {"focus_skill": id}); called before the
## screen enters the tree. Screens that take none ignore them.
func apply_params(_params: Dictionary) -> void:
	pass


func _on_back_pressed() -> void:
	go(&"back")


var _refresh_queued: bool = false


## Rebuilds the screen once after a burst of Sim events (a trip emits many):
## calls the subclass's refresh() deferred, at most once per frame.
func queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_run_queued_refresh.call_deferred()


func _run_queued_refresh() -> void:
	_refresh_queued = false
	if is_inside_tree() and has_method(&"refresh"):
		call(&"refresh")
