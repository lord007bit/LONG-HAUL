extends GutTest
## "No dead controls" crawler (ui-ux-plan §5.4): every visible, enabled
## interactive control on every Stage 1 screen must be wired to behaviour;
## every label must render translated text (never a raw String ID); no key
## may be missing. Also runs once under the pseudo-locale.

const KEY_RE: String = "^[A-Z][A-Z0-9]*(_[A-Z0-9]+)+$"
var _key_re: RegEx = RegEx.create_from_string(KEY_RE)


func _host() -> Control:
	var root: Control = Control.new()
	root.theme = ThemeFactory.build(UiTokens.Variant.DARK)
	root.size = Vector2(1600, 900)
	add_child_autofree(root)
	return root


func _connections(o: Object, sig: StringName) -> int:
	return o.get_signal_connection_list(sig).size() if o.has_signal(sig) else 0


func _crawl(node: Node, problems: PackedStringArray, counts: Dictionary) -> void:
	for c: Node in node.get_children():
		_crawl(c, problems, counts)
	var ctl: Control = node as Control
	if ctl == null or not ctl.is_visible_in_tree():
		return
	var scr: Script = ctl.get_script() as Script
	var path: String = str(ctl.get_path()).get_file() + " (" + ctl.get_class() + "/" + (String(scr.get_global_name()) if scr != null else "") + ")"
	if ctl is BaseButton and not (ctl as BaseButton).disabled:
		counts["buttons"] = int(counts.get("buttons", 0)) + 1
		var n: int = _connections(ctl, &"pressed") + _connections(ctl, &"toggled") + _connections(ctl, &"item_selected")
		if n == 0:
			problems.append("dead button: " + path)
	elif ctl is Range and not (ctl is ScrollBar) and not (ctl is ProgressBar):
		counts["ranges"] = int(counts.get("ranges", 0)) + 1
		if _connections(ctl, &"value_changed") == 0:
			problems.append("dead range: " + path)
	elif ctl is LineEdit and (ctl as LineEdit).editable:
		counts["inputs"] = int(counts.get("inputs", 0)) + 1
		if _connections(ctl, &"text_changed") + _connections(ctl, &"text_submitted") == 0:
			problems.append("dead input: " + path)
	if ctl is Label:
		var t: String = (ctl as Label).text
		if _key_re.search(t) != null:
			problems.append("untranslated key shown: %s in %s" % [t, path])
	if ctl is Button:
		var bt: String = (ctl as Button).text
		if _key_re.search(bt) != null:
			problems.append("untranslated key shown: %s in %s" % [bt, path])


func _check_screen(make: Callable, name: String) -> void:
	LocaleService.missing_keys.clear()
	var host: Control = _host()
	var s: Control = make.call()
	host.add_child(s)
	await wait_process_frames(3)
	var problems: PackedStringArray = PackedStringArray()
	var counts: Dictionary = {}
	_crawl(s, problems, counts)
	gut.p("%s: %s" % [name, counts])
	assert_eq(problems.size(), 0, "%s problems:\n%s" % [name, "\n".join(problems)])
	assert_eq(LocaleService.missing_keys.size(), 0, "%s missing keys: %s" % [name, LocaleService.missing_keys.keys()])
	assert_gt(int(counts.get("buttons", 0)), 0, "%s has interactive controls" % name)


func test_main_menu() -> void:
	await _check_screen(func() -> Control: return MainMenuScreen.create(), "MainMenu")


func test_settings() -> void:
	await _check_screen(func() -> Control: return SettingsScreen.create(), "Settings")


## Stage 7: every Settings tab, Accessibility included (hidden pages are
## skipped by the crawl).
func test_settings_tabs() -> void:
	for t: Dictionary in SettingsScreen.TABS:
		var id: StringName = t["id"]
		await _check_screen(func() -> Control:
			var s: SettingsScreen = SettingsScreen.create()
			s.apply_params({"tab": id})
			return s, "Settings_" + String(id))


func test_credits() -> void:
	await _check_screen(func() -> Control: return CreditsScreen.create(), "Credits")


func test_pause_menu() -> void:
	await _check_screen(func() -> Control: return PauseMenu.create(), "PauseMenu")


func test_component_gallery() -> void:
	await _check_screen(func() -> Control: return ComponentGallery.create(), "ComponentGallery")


func test_ledger_prototype() -> void:
	await _check_screen(func() -> Control: return LedgerScreen.create(), "LedgerPrototype")


func test_garage() -> void:
	await _check_screen(func() -> Control: return GarageScreen.create(), "Garage")


func test_dealer() -> void:
	await _check_screen(func() -> Control: return DealerScreen.create(), "Dealer")


func test_workshop() -> void:
	await _check_screen(func() -> Control: return WorkshopScreen.create(), "Workshop")


func test_job_board() -> void:
	await _check_screen(func() -> Control: return JobBoardScreen.create(), "JobBoard")


func test_profile() -> void:
	await _check_screen(func() -> Control: return ProfileScreen.create(), "Profile")


func test_skill_tree() -> void:
	await _check_screen(func() -> Control: return SkillTreeScreen.create(), "SkillTree")


func test_dialogue() -> void:
	await _check_screen(func() -> Control: return DialogueScreen.create(), "Dialogue")


## Stage 6 screens, also under the pseudo-locale: the journal (every tab of
## a running campaign) and the photo mode panel.
func test_stage6_screens_in_english_and_pseudo() -> void:
	var w: SimWorld = SimHost.new_career(20261129)
	SimHost.paused = true
	w.execute(StoryCommands.StartStory.new())
	for pseudo: bool in [false, true]:
		if pseudo:
			LocaleService.set_language("pseudo")
			LocaleService.enable_pseudo_locale(0.4)
		for id: StringName in DialogueScreen.TABS:
			await _check_screen(func() -> Control:
				var d: DialogueScreen = DialogueScreen.create()
				d.apply_params({"tab": id})
				return d, "Journal_%s%s" % [id, "[pseudo]" if pseudo else ""])
		await _check_screen(func() -> Control:
			var p: PhotoModePanel = PhotoModePanel.create()
			p.changed.connect(func(_k: StringName, _v: Variant) -> void: pass)
			return p, "PhotoModePanel%s" % ("[pseudo]" if pseudo else ""))
	LocaleService.set_language("en")


func test_gallery_under_pseudo_locale() -> void:
	SettingsService.set_language("pseudo")
	await _check_screen(func() -> Control: return ComponentGallery.create(), "ComponentGallery[pseudo]")
	SettingsService.set_language("en")


func test_gallery_contains_every_component() -> void:
	var host: Control = _host()
	var g: ComponentGallery = ComponentGallery.create()
	host.add_child(g)
	var required: PackedStringArray = ["DataTable", "SortableHeader", "TransactionRow", "InfoCard", "StatCard", "FinancialSummaryCard",
		"StatusBadge", "ProgressMeter", "KeyValueRow", "LedgerCard", "RevenueExpenseSummary", "FleetVehicleCard", "DriverCard",
		"DepotCard", "ContractCard", "ReportChart", "AttributeRow", "XpBar", "SkillTreeCanvas", "SkillNode", "SkillLink",
		"UnlockIndicator", "AchievementCard", "ReputationMeter", "MapPin", "LocationMarker", "MapTooltip", "RoutePanel",
		"ConfirmPanel", "KitDialog", "TabNav", "Dropdown", "FilterBar", "SearchField", "NotificationStack", "Toast", "Tooltip",
		"ScrollList", "EmptyState"]
	for r: String in required:
		assert_true(g.components.has(r), "gallery shows %s" % r)


func test_gallery_interaction_produces_feedback() -> void:
	var host: Control = _host()
	var g: ComponentGallery = ComponentGallery.create()
	host.add_child(g)
	await wait_process_frames(2)
	(g.components["ContractCard"] as ContractCard).accept_button.pressed.emit()
	assert_gt(g.stack.visible_count(), 0, "accept shows a toast")


## Stage L: every screen (every journal and business tab, with a busy company
## and a running story) in Hindi: no dead controls, no raw keys, no missing
## keys, no English left on screen (HindiCheck) and Hindi actually shown.
func test_every_screen_in_hindi() -> void:
	var w: SimWorld = FleetFixture.busy_company(8)
	w.execute(StoryCommands.StartStory.new())
	SimHost.replace_world(w)
	SimHost.paused = true
	LocaleService.set_language("hi")
	var screens: Array = [
		["MainMenu", func() -> Control: return MainMenuScreen.create()],
		["Settings", func() -> Control: return SettingsScreen.create()],
		["Ledger", func() -> Control: return LedgerScreen.create()],
		["Garage", func() -> Control: return GarageScreen.create()],
		["Dealer", func() -> Control: return DealerScreen.create()],
		["Workshop", func() -> Control: return WorkshopScreen.create()],
		["JobBoard", func() -> Control: return JobBoardScreen.create()],
		["Profile", func() -> Control: return ProfileScreen.create()],
		["SkillTree", func() -> Control: return SkillTreeScreen.create()],
		["Credits", func() -> Control: return CreditsScreen.create()],
		["PauseMenu", func() -> Control: return PauseMenu.create()],
		["ComponentGallery", func() -> Control: return ComponentGallery.create()],
	]
	for id: StringName in DialogueScreen.TABS:
		screens.append(["Journal_" + String(id), func() -> Control:
			var d: DialogueScreen = DialogueScreen.create()
			d.apply_params({"tab": id})
			return d])
	for tab: Dictionary in BusinessScreen.TABS:
		var id: StringName = StringName(tab["id"])
		screens.append(["Business_" + String(id), func() -> Control:
			var b: BusinessScreen = BusinessScreen.create()
			b.tab = id
			return b])
	screens.append(["PhotoModePanel", func() -> Control:
		var p: PhotoModePanel = PhotoModePanel.create()
		p.changed.connect(func(_k: StringName, _v: Variant) -> void: pass)
		return p])
	for entry: Array in screens:
		var name: String = String(entry[0]) + "[hi]"
		await _check_screen(entry[1], name)
		var host: Control = _host()
		var s: Control = (entry[1] as Callable).call()
		host.add_child(s)
		await wait_process_frames(3)
		var res: Dictionary = HindiCheck.scan(s)
		assert_eq((res["problems"] as PackedStringArray).size(), 0, "%s English on screen:\n%s" % [name, "\n".join(res["problems"])])
		assert_gt(int(res["devanagari"]), 0, "%s shows Hindi (%d texts)" % [name, int(res["texts"])])
		host.queue_free()
	LocaleService.set_language("en")
