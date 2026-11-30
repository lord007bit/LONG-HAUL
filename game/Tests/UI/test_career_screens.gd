extends GutTest
## Behaviour of the Stage 4 career screens: job board (accept, compare,
## autopilot delivery -> result card), profile (attribute allocation, rest,
## background), skill trees (detail panel, learn, later-stage note) and the
## story dialogue. Each test drives the screen like a player and checks the
## career through the Sim.

const SEED: int = 4242
var toasts: Array[StringName] = []


func before_each() -> void:
	SimHost.paused = true
	SimHost.new_career(SEED)
	toasts.clear()


func after_all() -> void:
	SimHost.paused = false


func _host(screen: ScreenBase) -> Control:
	var root: Control = Control.new()
	root.theme = ThemeFactory.build(UiTokens.Variant.DARK)
	root.size = Vector2(1600, 900)
	add_child_autofree(root)
	screen.notify.connect(func(key: StringName, _a: Dictionary, _s: StatusBadge.Status) -> void: toasts.append(key))
	root.add_child(screen)
	return root


func _button(box: Node, key: StringName) -> LocButton:
	for c: Node in box.get_children():
		var b: LocButton = c as LocButton
		if b != null and b.key == key:
			return b
	return null


func _first_eligible(place: StringName) -> StringName:
	for vm: Dictionary in ContractViews.board(SimHost.world, place):
		if bool(vm["eligible"]):
			return StringName(vm["id"])
	return &""


func test_job_board_lists_offers_and_accepts() -> void:
	var s: JobBoardScreen = JobBoardScreen.create()
	_host(s)
	await wait_process_frames(2)
	assert_gt(s.offers_flow.get_child_count(), 0, "offer cards on the board")
	var id: StringName = _first_eligible(s.place())
	assert_ne(id, &"", "an offer the starter truck can take")
	s._select(id)
	assert_false(s.accept_button.disabled, "eligible offer can be accepted")
	assert_gt(s.detail_rows.get_child_count(), 8, "detail rows: cargo, customer, money, estimate")
	s.accept_button.pressed.emit()
	await wait_process_frames(2)
	assert_not_null(SimHost.world.contracts.get_active(id), "contract is active")
	assert_true(toasts.has(&"JOB_TOAST_ACCEPTED"), "acceptance toast")
	assert_false(s.active_empty.visible, "active list shows the contract")
	assert_not_null(_button(s.active_list, &"JOB_ACTION_AUTOPILOT"), "skip-the-drive button for it")


func test_compare_needs_two_offers() -> void:
	var s: JobBoardScreen = JobBoardScreen.create()
	_host(s)
	await wait_process_frames(2)
	var cards: Array[Dictionary] = ContractViews.board(SimHost.world, s.place())
	assert_gt(cards.size(), 1, "at least two offers")
	s._select(StringName(cards[0]["id"]))
	s.compare_button.pressed.emit()
	assert_false(s.compare_card.visible, "one offer is not a comparison")
	s._select(StringName(cards[1]["id"]))
	s.compare_button.pressed.emit()
	assert_true(s.compare_card.visible, "two offers side by side")
	assert_eq(s.compare_table._rows.size(), 2, "a row per compared offer")
	s.compare_button.pressed.emit()
	assert_false(s.compare_card.visible, "removing one hides the table")


func test_autopilot_delivery_pays_and_shows_the_result() -> void:
	var w: SimWorld = SimHost.world
	var s: JobBoardScreen = JobBoardScreen.create()
	_host(s)
	await wait_process_frames(2)
	var id: StringName = _first_eligible(s.place())
	s._select(id)
	s.accept_button.pressed.emit()
	await wait_process_frames(1)
	var xp_before: int = w.profile.xp + w.profile.level * 1000000
	var income_before: float = w.profile.stat("income")
	var b: LocButton = _button(s.active_list, &"JOB_ACTION_AUTOPILOT")
	b.pressed.emit()
	await wait_process_frames(2)
	assert_null(w.contracts.get_active(id), "contract settled")
	assert_eq(s.last_result, id, "the result card is for this contract")
	assert_true(s.result_card.visible, "delivery result shown")
	assert_gt(s.result_rows.get_child_count(), 2, "base, payment and XP rows")
	assert_gt(w.profile.stat("income"), income_before, "freight income recorded")
	assert_gt(w.profile.xp + w.profile.level * 1000000, xp_before, "XP earned")
	assert_true(toasts.has(&"JOB_TOAST_DELIVERED"), "delivery toast")
	s._on_dismiss_pressed()
	assert_false(s.result_card.visible, "dismissed")


func test_profile_allocates_attribute_points() -> void:
	var p: RpgProfile = SimHost.world.profile
	p.attr_points = 2
	var s: ProfileScreen = ProfileScreen.create()
	_host(s)
	await wait_process_frames(2)
	assert_eq(s.attr_list.get_child_count(), CareerData.shared().attribute_ids().size(), "a row per attribute")
	assert_true(s.attr_commit.disabled, "nothing pending yet")
	var row: AttributeRow = s.attr_list.get_child(0) as AttributeRow
	var attr_id: StringName = row.attribute_id
	var before: int = p.attr(attr_id)
	assert_true(row.change(1), "first point pending")
	assert_true(row.change(1), "second point pending")
	assert_false(row.change(1), "no third point")
	assert_false(s.attr_commit.disabled, "commit enabled")
	s.attr_commit.pressed.emit()
	await wait_process_frames(1)
	assert_eq(p.attr(attr_id), before + 2, "both points placed")
	assert_eq(s.attr_list.get_child_count(), CareerData.shared().attribute_ids().size(), "rows rebuilt")
	assert_eq(p.attr_points, 0, "points spent")


func test_profile_rest_recovers_fatigue_and_passes_time() -> void:
	var w: SimWorld = SimHost.world
	w.profile.fatigue = 70.0
	var s: ProfileScreen = ProfileScreen.create()
	_host(s)
	await wait_process_frames(2)
	assert_eq(s.rest_flow.get_child_count(), ProfileScreen.RESTS.size(), "a button per rest option")
	var t0: int = w.clock.game_seconds
	(s.rest_flow.get_child(0) as LocButton).pressed.emit()   # tea
	await wait_process_frames(1)
	assert_lt(w.profile.fatigue, 70.0, "fatigue recovered")
	assert_gt(w.clock.game_seconds, t0, "the rest took time")
	assert_true(toasts.has(&"PRF_TOAST_RESTED"), "rest toast")


func test_profile_background_choice_until_first_contract() -> void:
	var s: ProfileScreen = ProfileScreen.create()
	_host(s)
	await wait_process_frames(2)
	assert_true(s.background_card.visible, "background open before the first contract")
	var target: StringName = &"shetkari" if SimHost.world.profile.background != &"shetkari" else &"khalasi"
	var idx: int = 0
	for bg: Variant in CareerData.shared().progression["backgrounds"]:
		if StringName((bg as Dictionary)["id"]) == target:
			break
		idx += 1
	(s.background_flow.get_child(idx) as LocButton).pressed.emit()
	await wait_process_frames(1)
	assert_eq(SimHost.world.profile.background, target, "background switched")


func test_skill_tree_detail_and_learn() -> void:
	var p: RpgProfile = SimHost.world.profile
	p.skill_points = 1
	var s: SkillTreeScreen = SkillTreeScreen.create()
	_host(s)
	await wait_process_frames(2)
	assert_eq(s.tab_flow.get_child_count(), CareerData.shared().tree_ids().size(), "a tab per tree")
	assert_gt(s.canvas.nodes.size(), 0, "tree nodes on the canvas")
	var avail: StringName = &""
	for id: StringName in s.canvas.nodes:
		if (s.canvas.nodes[id] as SkillNode).state == SkillNode.State.AVAILABLE:
			avail = id
			break
	assert_ne(avail, &"", "a tier-1 node is available")
	s._select(avail)
	assert_false(s.learn_button.disabled, "learnable")
	assert_gt(s.effect_list.get_child_count(), 0, "effect lines at the next rank")
	s.learn_button.pressed.emit()
	await wait_process_frames(2)
	assert_eq(p.rank(avail), 1, "rank 1 learned")
	assert_eq(p.skill_points, 0, "point spent")
	assert_true(toasts.has(&"SKL_TOAST_LEARNED"), "learned toast")
	assert_eq((s.canvas.nodes[avail] as SkillNode).rank, 1, "canvas node shows the rank")


## Stage 6 (A5): after a breakdown without the skill, the open world opens
## the skill tree on Roadside Rescue (navigation param focus_skill).
func test_skill_tree_opens_on_a_focused_skill() -> void:
	var s: SkillTreeScreen = SkillTreeScreen.create()
	s.apply_params({"focus_skill": &"roadside_rescue"})
	_host(s)
	await wait_process_frames(2)
	assert_eq(s.tree, &"mechanic", "the Mechanic tree tab")
	assert_true((s.tab_flow.get_child(CareerData.shared().tree_ids().find(&"mechanic")) as LocButton).button_pressed)
	assert_eq(s.selected, &"roadside_rescue", "Roadside Rescue selected")
	assert_eq(s.detail_name.key, &"RPG_SKILL_ROADSIDE_RESCUE", "its detail shown")
	assert_true((s.canvas.nodes[&"roadside_rescue"] as SkillNode).has_focus(), "and focused")


## Stage 5 made every Entrepreneur effect live (RpgRules.LATER_STAGE_EFFECTS
## is empty), so the detail panel must no longer flag fleet_empty_km_mul.
func test_skill_detail_has_no_later_stage_effects_any_more() -> void:
	var s: SkillTreeScreen = SkillTreeScreen.create()
	_host(s)
	await wait_process_frames(2)
	s._on_tab_changed(&"logistics")
	s._select(&"logistics_optimization")
	var found: bool = false
	for c: Node in s.effect_list.get_children():
		var b: StatusBadge = c as StatusBadge
		if b != null and b.text_key == &"RPG_EFFECT_LATER_STAGE":
			found = true
	assert_true(RpgRules.LATER_STAGE_EFFECTS.is_empty(), "all effects live in Stage 5")
	assert_false(found, "fleet_empty_km_mul is live: no later-stage badge")
	assert_gt(s.effect_list.get_child_count(), 0, "its effect lines are still listed")
	assert_true(s.learn_button.disabled, "tier-gated node cannot be learned at level 1")


func test_dialogue_advances_and_lists_quests() -> void:
	var w: SimWorld = SimHost.world
	var s: DialogueScreen = DialogueScreen.create()
	_host(s)
	await wait_process_frames(2)
	assert_gt(s.list.get_child_count(), 0, "chapter 1 quests listed")
	var guard: int = 0
	while bool(StoryViews.dialogue_vm(w)["open"]) and guard < 20:
		assert_true(s.dialogue_card.visible, "dialogue card shown while a dialogue is open")
		if s.continue_button.visible:
			s.continue_button.pressed.emit()
		else:
			(s.choice_flow.get_child(0) as LocButton).pressed.emit()
		await wait_process_frames(1)
		guard += 1
	assert_lt(guard, 20, "dialogue reaches its end")
	assert_false(s.dialogue_card.visible, "card hidden when nothing is open")
	assert_true(s.idle_label.visible, "idle note")


func test_journal_tabs_show_people_phone_and_news() -> void:
	var w: SimWorld = SimHost.world
	w.story._effect(w, {"rel": {"datta": 5}})
	w.story._effect(w, {"message": "ch3_client"})
	w.story._effect(w, {"world_event": "diwali_rush"})
	var s: DialogueScreen = DialogueScreen.create()
	s.apply_params({"tab": &"people"})
	_host(s)
	await wait_process_frames(2)
	assert_true(s.chapter_card.visible, "chapter card")
	assert_gt(s.list.get_child_count(), 0, "people listed")
	assert_true(s.unread_badge.visible, "unread messages badge")
	s.tabs.select(3)
	s._on_tab_changed(3, &"phone")
	await wait_process_frames(2)
	assert_eq(w.story.unread_messages(), 0, "opening the phone reads messages")
	assert_false(s.unread_badge.visible)
	assert_gt(s.list.get_child_count(), 0, "messages listed")
	s._on_tab_changed(4, &"news")
	await wait_process_frames(2)
	assert_gt(s.list.get_child_count(), 0, "world event listed")
	w.story._effect(w, {"ending": "merge"})
	s.refresh()
	assert_true(s.ending_card.visible, "ending card after the final choice")
	assert_false(s.chapter_card.visible)
	assert_gt(s.ending_body.get_child_count(), 0, "epilogue")


## Stage 6 follow-up: a dialogue line with a recording is spoken once, with
## the speaker's id, while its text stays on screen as the subtitle.
func test_dialogue_speaks_a_recorded_line_once() -> void:
	var w: SimWorld = SimHost.world
	var d: Dictionary = StoryViews.dialogue_vm(w)
	assert_true(bool(d["open"]), "chapter 1 opens with a conversation")
	var key: StringName = d["line_key"]
	assert_true(String(d["speaker"]).begins_with("char."), "the view names the speaker id")
	var dir: String = "user://test_voice_dialogue"
	DirAccess.make_dir_recursive_absolute(dir + "/en")
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.mix_rate = 22050
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	var data: PackedByteArray = PackedByteArray()
	data.resize(4410)
	wav.data = data
	assert_eq(wav.save_to_wav(dir + "/en/%s.wav" % key), OK)
	var v: VoiceLines = VoiceLines.new()
	v.roots = [dir]
	add_child_autofree(v)
	var lang: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var s: DialogueScreen = DialogueScreen.create()
	_host(s)
	await wait_process_frames(2)
	assert_eq(v.current_key, key, "the recording was played")
	assert_eq(v.current_speaker, StringName(d["speaker"]))
	assert_eq(s.line_label.key, key, "the text is the subtitle")
	TranslationServer.set_locale(lang)
	DirAccess.remove_absolute(dir + "/en/%s.wav" % key)
