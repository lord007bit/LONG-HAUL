class_name PauseMenu
extends Control
## In-game pause menu (Stage 7; GDD §7 "pause anywhere"). Esc / Start on the
## road opens it. The OpenWorld pauses the scene tree, so the Sim clock stops
## too. Scene: pause_menu.tscn (dimmer, card, buttons, notes); this script
## only forwards the choices. Esc / Start again resumes.

signal resume_requested
signal save_requested
signal settings_requested
signal exit_requested
signal quit_requested

const SCENE: String = "res://UI/Screens/pause_menu.tscn"

@export var title: LocLabel
@export var resume_button: LocButton
@export var save_button: LocButton
@export var settings_button: LocButton
@export var exit_button: LocButton
@export var quit_button: LocButton
@export var note: LocLabel


static func create() -> PauseMenu:
	return Kit.instantiate(SCENE) as PauseMenu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	resume_button.grab_focus()


## A world that is never saved (developer track, fixtures) has no Save button
## and says so; a career shows how autosave works.
func set_saveable(saveable: bool) -> void:
	save_button.visible = saveable
	note.set_key(&"UI_PAUSE_AUTOSAVE_NOTE" if saveable else &"UI_PAUSE_NOT_SAVED")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause_menu") or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		resume_requested.emit()


func _on_resume_pressed() -> void:
	resume_requested.emit()


func _on_save_pressed() -> void:
	save_requested.emit()


func _on_settings_pressed() -> void:
	settings_requested.emit()


func _on_exit_pressed() -> void:
	exit_requested.emit()


func _on_quit_pressed() -> void:
	quit_requested.emit()
