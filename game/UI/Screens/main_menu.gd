class_name MainMenuScreen
extends ScreenBase
## Main menu (ui-ux-plan §5.3): New career, Continue, Load, Settings, Credits, Quit,
## plus developer entries in debug builds. Continue/Load use real save slots.
## Scene: main_menu.tscn (layout, captions and button wiring); the saved
## careers in the load dialog are runtime content.

const SCENE: String = "res://UI/Screens/main_menu.tscn"

@export var title: LocLabel
@export var subtitle: LocLabel
@export var new_button: LocButton
@export var continue_button: LocButton
@export var load_button: LocButton
@export var settings_button: LocButton
@export var credits_button: LocButton
@export var quit_button: LocButton
@export var gallery_button: LocButton
@export var ledger_button: LocButton
@export var garage_button: LocButton
@export var verification_button: LocButton
@export var dev_separator: HSeparator
@export var load_dialog: KitDialog
@export var careers_list: ScrollList


static func create() -> MainMenuScreen:
	return Kit.instantiate(SCENE) as MainMenuScreen


func _ready() -> void:
	refresh()
	new_button.grab_focus()


func refresh() -> void:
	var careers: PackedStringArray = SaveService.list_careers()
	continue_button.disabled = careers.is_empty()
	load_button.disabled = careers.is_empty()
	# Developer entries (component gallery, raw ledger, physics track) are
	# debug-build only (Stage 7: release builds ship no dev controls).
	var dev: bool = show_dev_entries()
	for c: Control in [dev_separator, gallery_button, ledger_button, verification_button]:
		c.visible = dev
	# Release: the garage needs a career (it would otherwise make a throwaway
	# starter career); debug builds keep the quick look-around.
	garage_button.disabled = not dev and not SimHost.has_world()


## True in debug builds (editor, debug exports), false in release exports.
static func show_dev_entries() -> bool:
	return OS.is_debug_build()


## "Career 3" for the save folder career-3 (other folder names as they are).
static func career_label(career: String) -> String:
	var n: int = SaveService.career_number(career)
	return LocaleService.text(&"UI_CAREER_NAME", {"n": n}) if n > 0 else career


func _on_new_pressed() -> void:
	go(&"new_career")


func _on_settings_pressed() -> void:
	go(&"settings")


func _on_credits_pressed() -> void:
	go(&"credits")


func _on_quit_pressed() -> void:
	go(&"quit")


func _on_gallery_pressed() -> void:
	go(&"gallery")


func _on_ledger_pressed() -> void:
	go(&"ledger")


## Garage of the active career (or a seeded starter career to look around).
func _on_garage_pressed() -> void:
	go(&"garage")


func _on_verification_pressed() -> void:
	go(&"verification_area")


func _on_continue_pressed() -> void:
	var best: String = SaveService.latest_career()
	if best != "":
		go(&"load_career", {"career": best})


func _on_load_pressed() -> void:
	careers_list.clear_items()
	var careers: Array = Array(SaveService.list_careers())
	careers.sort_custom(func(a: String, b: String) -> bool: return SaveService.career_number(a) > SaveService.career_number(b))
	for c: String in careers:
		var meta: Dictionary = SaveService.career_meta(c)
		var b: LocButton = LocButton.create(&"UI_LOAD_CAREER_ENTRY", &"ButtonSecondary",
			{"name": career_label(c), "day": int(meta.get("game_seconds", 0)) / SimClock.SECONDS_PER_DAY})
		b.pressed.connect(func() -> void:
			load_dialog.close(&"loaded")
			go(&"load_career", {"career": c}))
		careers_list.add_item(b)
	load_dialog.open()
