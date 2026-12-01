extends GutTest
## Overflow detector (ui-ux-plan §6): every Stage 1 screen at the logical sizes
## the window can produce, in English, Hindi (Stage L, with the Devanagari line
## spacing), pseudo (+40 %) and 2x-length pseudo.
##
## Logical sizes: project base 1600x900, stretch canvas_items + aspect expand.
## Any 16:9 window (1280x720 ... 3840x2160) gives 1600x900; 3440x1440 (21:9)
## gives about 2150x900; UI scale s divides the logical size (1.25 -> 1280x720,
## 2.0 = SettingsService.UI_SCALE_MAX -> 800x450).
## Rule: no visible control may extend outside the screen. Vertical growth is
## allowed only inside a ScrollContainer (ScreenBase.set_body); horizontal
## scrolling is disabled, so too-wide content surfaces as an offender.

const SIZES: Array[Vector2] = [Vector2(1600, 900), Vector2(2150, 900), Vector2(1280, 720), Vector2(800, 450)]
const HINDI: float = -1.0
const TEXT: Array[float] = [0.0, HINDI, 0.4, 1.0]   # 0 = English, HINDI = hi; otherwise pseudo expansion


func after_all() -> void:
	SettingsService.set_language("en")


static func offenders(host: Control) -> PackedStringArray:
	var out: PackedStringArray = []
	_walk(host, host.get_global_rect(), out)
	return out


static func _walk(n: Node, hr: Rect2, out: PackedStringArray) -> void:
	for c: Node in n.get_children():
		var ctl: Control = c as Control
		if ctl == null or not ctl.is_visible_in_tree():
			continue
		var r: Rect2 = ctl.get_global_rect()
		if r.position.x < hr.position.x - 1.0 or r.end.x > hr.end.x + 1.0 or r.end.y > hr.end.y + 1.0:
			out.append("%s '%s' rect=%s" % [ctl.get_class(), str(ctl.get_path()).get_file(), r])
			continue   # report the outermost offender only
		if ctl is ScrollContainer:
			continue   # contents scroll; its own rect was checked above
		_walk(ctl, hr, out)


func _set_text(expansion: float) -> void:
	if expansion == HINDI:
		LocaleService.set_language("hi")
	elif expansion <= 0.0:
		LocaleService.set_language("en")
	else:
		LocaleService.set_language("pseudo")
		LocaleService.enable_pseudo_locale(expansion)


func _check(make: Callable, name: String) -> void:
	for expansion: float in TEXT:
		_set_text(expansion)
		for sz: Vector2 in SIZES:
			var host: Control = Control.new()
			host.theme = ThemeFactory.build(UiTokens.Variant.DARK)
			LocaleService.apply_script_metrics(LocaleService.current_language(), host.theme)
			host.size = sz
			add_child_autofree(host)
			var s: Control = make.call()
			host.add_child(s)
			await wait_process_frames(3)
			var o: PackedStringArray = offenders(host)
			var mode: String = "hi" if expansion == HINDI else "x%.1f" % (1.0 + expansion)
			assert_eq(o.size(), 0, "%s at %s, text %s overflows: %s" % [name, sz, mode, " | ".join(o)])
			host.queue_free()
	LocaleService.set_language("en")


func test_main_menu_fits() -> void:
	await _check(func() -> Control: return MainMenuScreen.create(), "MainMenu")


func test_settings_fits() -> void:
	await _check(func() -> Control: return SettingsScreen.create(), "Settings")


## Stage 7: every Settings tab (the crawler only sees the visible one).
func test_settings_tabs_fit() -> void:
	for t: Dictionary in SettingsScreen.TABS:
		var id: StringName = t["id"]
		await _check(func() -> Control:
			var s: SettingsScreen = SettingsScreen.create()
			s.apply_params({"tab": id})
			return s, "Settings_" + String(id))


func test_ledger_fits() -> void:
	await _check(func() -> Control: return LedgerScreen.create(), "Ledger")


func test_garage_fits() -> void:
	await _check(func() -> Control: return GarageScreen.create(), "Garage")


func test_dealer_fits() -> void:
	await _check(func() -> Control: return DealerScreen.create(), "Dealer")


func test_workshop_fits() -> void:
	await _check(func() -> Control: return WorkshopScreen.create(), "Workshop")


func test_job_board_fits() -> void:
	await _check(func() -> Control: return JobBoardScreen.create(), "JobBoard")


func test_profile_fits() -> void:
	await _check(func() -> Control: return ProfileScreen.create(), "Profile")


func test_skill_tree_fits() -> void:
	await _check(func() -> Control: return SkillTreeScreen.create(), "SkillTree")


func test_dialogue_fits() -> void:
	await _check(func() -> Control: return DialogueScreen.create(), "Dialogue")


func test_business_fits() -> void:
	await _check(func() -> Control: return BusinessScreen.create(), "Business")


func test_business_company_tabs_fit() -> void:
	# A registered company with trucks, trips and drivers on every tab.
	SimHost.replace_world(FleetFixture.busy_company(8))
	for id: StringName in [&"fleet", &"drivers", &"dispatch", &"depots", &"finance"]:
		await _check(func() -> Control:
			var b: BusinessScreen = BusinessScreen.create()
			b.tab = id
			return b, "Business_" + String(id))


## Stage 6: the journal on every tab with a running campaign (quests,
## people, phone messages, news), and the ending card.
func test_journal_tabs_and_ending_fit() -> void:
	var w: SimWorld = SimHost.new_career(20261129)
	SimHost.paused = true
	w.execute(StoryCommands.StartStory.new())
	for id: StringName in DialogueScreen.TABS:
		await _check(func() -> Control:
			var d: DialogueScreen = DialogueScreen.create()
			d.apply_params({"tab": id})
			return d, "Journal_" + String(id))
	w.story.ending = "independent"
	await _check(func() -> Control: return DialogueScreen.create(), "Journal_ending")


## Stage 6 F: the photo mode panel (top right, over the paused world).
func test_photo_mode_panel_fits() -> void:
	await _check(func() -> Control:
		var p: PhotoModePanel = PhotoModePanel.create()
		p.show_settings({"fov": 70.0, "roll": 0.0, "hour": 12.0, "exposure": 1.0, "blur": 0.0, "filter": &"film"})
		return p, "PhotoModePanel")


## Stage 7: the pause menu (over the paused road) and the credits screen.
func test_pause_menu_fits() -> void:
	await _check(func() -> Control: return PauseMenu.create(), "PauseMenu")


func test_credits_fits() -> void:
	await _check(func() -> Control: return CreditsScreen.create(), "Credits")


func test_gallery_fits() -> void:
	await _check(func() -> Control: return ComponentGallery.create(), "ComponentGallery")


## The detector itself must fire on a layout that cannot fit.
func test_detector_catches_overflow() -> void:
	var host: Control = Control.new()
	host.size = Vector2(800, 450)
	add_child_autofree(host)
	var row: HBoxContainer = HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(row)
	var wide: Control = Control.new()
	wide.custom_minimum_size = Vector2(1200, 10)
	row.add_child(wide)
	await wait_process_frames(2)
	assert_gt(offenders(host).size(), 0, "a 1200 px row in an 800 px screen is reported")
