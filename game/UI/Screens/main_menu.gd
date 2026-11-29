class_name MainMenuScreen
extends ScreenBase
## Main menu (ui-ux-plan §5.3): New career, Continue, Load, Settings, Quit,
## plus developer entries in debug builds. Continue/Load use real save slots.

var title: LocLabel
var subtitle: LocLabel
var new_button: LocButton
var continue_button: LocButton
var load_button: LocButton
var settings_button: LocButton
var quit_button: LocButton
var gallery_button: LocButton
var ledger_button: LocButton
var load_dialog: KitDialog
var careers_list: ScrollList


func _init() -> void:
	super()
	var center: CenterContainer = CenterContainer.new()
	set_body(center)
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = &"PanelCard"
	card.custom_minimum_size = Vector2(420, 0)
	center.add_child(card)
	var v: VBoxContainer = Kit.vbox(10)
	card.add_child(v)
	title = LocLabel.new(&"UI_GAME_TITLE", {}, &"LabelTitle")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	subtitle = LocLabel.new(&"UI_GAME_SUBTITLE", {}, &"LabelCaption")
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(subtitle)
	new_button = LocButton.new(&"UI_MAIN_NEW_CAREER", &"ButtonPrimary")
	continue_button = LocButton.new(&"UI_MAIN_CONTINUE", &"ButtonSecondary")
	load_button = LocButton.new(&"UI_MAIN_LOAD", &"ButtonSecondary")
	settings_button = LocButton.new(&"UI_MAIN_SETTINGS", &"ButtonSecondary")
	quit_button = LocButton.new(&"UI_MAIN_QUIT", &"ButtonGhost")
	for b: LocButton in [new_button, continue_button, load_button, settings_button, quit_button]:
		v.add_child(b)
	new_button.pressed.connect(func() -> void: go(&"new_career"))
	continue_button.pressed.connect(_on_continue)
	load_button.pressed.connect(_open_load)
	settings_button.pressed.connect(func() -> void: go(&"settings"))
	quit_button.pressed.connect(func() -> void: go(&"quit"))
	gallery_button = LocButton.new(&"UI_DEV_COMPONENT_GALLERY", &"ButtonGhost")
	ledger_button = LocButton.new(&"UI_DEV_LEDGER_PROTOTYPE", &"ButtonGhost")
	gallery_button.pressed.connect(func() -> void: go(&"gallery"))
	ledger_button.pressed.connect(func() -> void: go(&"ledger"))
	v.add_child(HSeparator.new())
	v.add_child(gallery_button)
	v.add_child(ledger_button)
	load_dialog = KitDialog.new(&"UI_LOAD_TITLE")
	careers_list = ScrollList.new(&"UI_LOAD_EMPTY_TITLE", &"UI_LOAD_EMPTY_BODY")
	careers_list.custom_minimum_size = Vector2(0, 200)
	load_dialog.content.add_child(careers_list)
	load_dialog.add_button(KitDialog.RESULT_CANCEL, &"UI_COMMON_CANCEL")
	center.add_child(load_dialog)


func _ready() -> void:
	refresh()
	new_button.grab_focus()


func refresh() -> void:
	var careers: PackedStringArray = SaveService.list_careers()
	continue_button.disabled = careers.is_empty()
	load_button.disabled = careers.is_empty()


func _on_continue() -> void:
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


func _open_load() -> void:
	careers_list.clear_items()
	for c: String in SaveService.list_careers():
		var meta: Dictionary = SaveService.career_meta(c)
		var b: LocButton = LocButton.new(&"UI_LOAD_CAREER_ENTRY", &"ButtonSecondary",
			{"name": c, "day": int(meta.get("game_seconds", 0)) / SimClock.SECONDS_PER_DAY})
		b.pressed.connect(func() -> void:
			load_dialog.close(&"loaded")
			go(&"load_career", {"career": c}))
		careers_list.add_item(b)
	load_dialog.open()
