class_name MainMenuScreen
extends ScreenBase
## Main menu (ui-ux-plan §5.3): New career, Continue, Load, Settings, Quit,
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
@export var quit_button: LocButton
@export var gallery_button: LocButton
@export var ledger_button: LocButton
@export var garage_button: LocButton
@export var verification_button: LocButton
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


func _on_new_pressed() -> void:
	go(&"new_career")


func _on_settings_pressed() -> void:
	go(&"settings")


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
	var careers: PackedStringArray = SaveService.list_careers()
	if careers.is_empty():
		return
	# Most recently saved career = highest game time is not the right metric;
	# use the slot sequence written by SaveService (monotonic per career) and
	# the file modification time across careers.
	var best: String = careers[0]
	var best_time: int = -1
	for c: String in careers:
		var t: int = FileAccess.get_modified_time(SaveService.slot_path(c, SaveService.newest_valid_slot(c)))
		if t > best_time:
			best_time = t
			best = c
	go(&"load_career", {"career": best})


func _on_load_pressed() -> void:
	careers_list.clear_items()
	for c: String in SaveService.list_careers():
		var meta: Dictionary = SaveService.career_meta(c)
		var b: LocButton = LocButton.create(&"UI_LOAD_CAREER_ENTRY", &"ButtonSecondary",
			{"name": c, "day": int(meta.get("game_seconds", 0)) / SimClock.SECONDS_PER_DAY})
		b.pressed.connect(func() -> void:
			load_dialog.close(&"loaded")
			go(&"load_career", {"career": c}))
		careers_list.add_item(b)
	load_dialog.open()
