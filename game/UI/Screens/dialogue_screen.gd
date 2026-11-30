class_name DialogueScreen
extends ScreenBase
## Journal (story-characters §4, ui-ux-plan): the chapter card, the open
## conversation (speaker, line, choices with the reason a choice is locked),
## and tabs for the main story, side stories, the people you have met
## (relationship bands; integrity stays hidden), the phone and the news
## (active world events). After the final choice the ending card replaces
## the chapter card; play continues.
## Scene: dialogue_screen.tscn; choice buttons and list rows are runtime.

const SCENE: String = "res://UI/Screens/dialogue_screen.tscn"
const TABS: Array[StringName] = [&"main", &"side", &"people", &"phone", &"news"]

@export var unread_badge: StatusBadge
@export var chapter_card: PanelContainer
@export var chapter_label: LocLabel
@export var chapter_subtitle: LocLabel
@export var chapter_meter: ProgressMeter
@export var ending_card: PanelContainer
@export var ending_title: LocLabel
@export var ending_body: VBoxContainer
@export var ending_stats: LocLabel
@export var dialogue_card: PanelContainer
@export var speaker_label: LocLabel
@export var line_label: LocLabel
@export var choice_flow: VBoxContainer
@export var continue_button: LocButton
@export var queued_label: LocLabel
@export var idle_label: LocLabel
@export var tabs: TabNav
@export var list: VBoxContainer

var tab: StringName = &"main"
## Line key last sent to VoiceLines (each node's recording plays once).
var _voiced: StringName = &""


static func create() -> DialogueScreen:
	return Kit.instantiate(SCENE) as DialogueScreen


func apply_params(params: Dictionary) -> void:
	var t: StringName = StringName(params.get("tab", ""))
	if TABS.has(t):
		tab = t


func _ready() -> void:
	FleetUi.ensure_career()
	SimHost.sim_event.connect(_on_sim_event)
	SimHost.command_failed.connect(_on_command_failed)
	chapter_meter.label_key = &"STORY_CHAPTER_PROGRESS_LABEL"
	tabs.set_tabs([{"id": &"main", "key": &"STORY_TAB_MAIN"}, {"id": &"side", "key": &"STORY_TAB_SIDE"},
		{"id": &"people", "key": &"STORY_TAB_PEOPLE"}, {"id": &"phone", "key": &"STORY_TAB_PHONE"}, {"id": &"news", "key": &"STORY_TAB_NEWS"}])
	tabs.select(TABS.find(tab))
	if tab == &"phone":
		_read_messages()
	refresh()


func _exit_tree() -> void:
	if _voiced != &"":
		VoiceLines.hush()
	if SimHost.sim_event.is_connected(_on_sim_event):
		SimHost.sim_event.disconnect(_on_sim_event)
	if SimHost.command_failed.is_connected(_on_command_failed):
		SimHost.command_failed.disconnect(_on_command_failed)


func refresh() -> void:
	var w: SimWorld = SimHost.world
	var unread: int = w.story.unread_messages()
	unread_badge.visible = unread > 0
	unread_badge.set_status(StatusBadge.Status.INFO, &"STORY_UNREAD", {"count": unread})
	_show_header(w)
	_show_dialogue(w)
	FleetUi.clear(list)
	match tab:
		&"main", &"side":
			_show_quests(w, String(tab))
		&"people":
			_show_people(w)
		&"phone":
			_show_phone(w)
		&"news":
			_show_news(w)


func _show_header(w: SimWorld) -> void:
	var e: Dictionary = StoryViews.ending_vm(w)
	var ended: bool = bool(e["ended"])
	ending_card.visible = ended
	chapter_card.visible = not ended and w.story.started
	FleetUi.clear(ending_body)
	if ended:
		ending_title.set_key(e["title_key"])
		for k: StringName in e["body_keys"]:
			var lbl: LocLabel = LocLabel.create(k)
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ending_body.add_child(lbl)
		var st: Dictionary = e["stats"]
		ending_stats.set_key(&"STORY_ENDING_STATS", {"level": int(st["level"]), "trucks": int(st["trucks"]), "drivers": int(st["drivers"]),
			"depots": int(st["depots"]), "days": int(st["days"])})
		return
	var c: Dictionary = StoryViews.chapter_vm(w)
	chapter_label.set_key(&"STORY_CHAPTER_LINE", {"chapter": int(c["chapter"]), "title": c["title_key"]})
	chapter_subtitle.set_key(c["subtitle_key"])
	chapter_meter.max_value = maxf(float(c["main_total"]), 1.0)
	chapter_meter.set_value(float(c["main_done"]), &"STORY_CHAPTER_PROGRESS", {"done": int(c["main_done"]), "total": int(c["main_total"])})


func _show_dialogue(w: SimWorld) -> void:
	var d: Dictionary = StoryViews.dialogue_vm(w)
	var open: bool = bool(d["open"])
	dialogue_card.visible = open
	idle_label.visible = not open
	FleetUi.clear(choice_flow)
	if not open:
		if _voiced != &"":
			VoiceLines.hush()
			_voiced = &""
		return
	speaker_label.set_key(d["speaker_key"])
	line_label.set_key(d["line_key"])
	# A recorded line plays once per node; the label is its subtitle.
	if StringName(d["line_key"]) != _voiced:
		_voiced = StringName(d["line_key"])
		VoiceLines.say(_voiced, StringName(d.get("speaker", "")))
	var choices: Array = d["choices"]
	continue_button.visible = choices.is_empty()
	continue_button.set_key(&"STY_ACTION_END" if bool(d["ends"]) else &"STY_ACTION_CONTINUE")
	for ch: Variant in choices:
		var cd: Dictionary = ch
		var idx: int = int(cd["index"])
		var b: LocButton = LocButton.create(StringName(cd["key"]), &"ButtonPrimary")
		b.disabled = not bool(cd["enabled"])
		b.pressed.connect(func() -> void: SimHost.execute(StoryCommands.AdvanceDialogue.new(idx)))
		choice_flow.add_child(b)
		if not bool(cd["enabled"]):
			choice_flow.add_child(LocLabel.create(&"STORY_CHOICE_LOCKED", {"reason": {"key": cd["reason_key"], "args": cd["reason_args"]}}, &"LabelCaption"))
	queued_label.visible = int(d["queued"]) > 0
	queued_label.set_key(&"STY_QUEUED", {"count": int(d["queued"])})


func _show_quests(w: SimWorld, kind: String) -> void:
	var quests: Array[Dictionary] = StoryViews.quests_vm(w, kind)
	if quests.is_empty():
		list.add_child(LocLabel.create(&"STY_NO_QUESTS" if kind == "main" else &"STORY_NO_SIDE", {}, &"LabelCaption"))
	for q: Dictionary in quests:
		var st: StringName = StringName(q["state"])
		if kind == "main":
			list.add_child(LocLabel.create(&"STY_QUEST_LINE", {"chapter": int(q["chapter"]), "title": q["title_key"]}, &"LabelHeading"))
		else:
			list.add_child(LocLabel.create(q["title_key"], {}, &"LabelHeading"))
		match st:
			&"completed":
				list.add_child(StatusBadge.create(StatusBadge.Status.OK, &"STY_QUEST_DONE", {"xp": int(q["xp"])}))
			&"available":
				list.add_child(StatusBadge.create(StatusBadge.Status.WARN, &"STORY_QUEST_LEAD", {"place": q["place_key"]}))
			_:
				list.add_child(StatusBadge.create(StatusBadge.Status.INFO, &"STY_QUEST_ACTIVE", {"xp": int(q["xp"])}))
		var desc: LocLabel = LocLabel.create(q["desc_key"], {}, &"LabelCaption")
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(desc)
		if st == &"available":
			continue
		for o: Dictionary in q["objectives"]:
			var lbl: LocLabel = LocLabel.create(&"STY_OBJECTIVE", {"objective": o["key"], "progress": int(o["progress"]), "count": int(o["count"])})
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			list.add_child(lbl)
		if StringName(q["target_key"]) != &"" and st == &"active":
			list.add_child(LocLabel.create(&"STORY_QUEST_PICKUP", {"place": q["target_key"]}, &"LabelCaption"))


func _show_people(w: SimWorld) -> void:
	var people: Array[Dictionary] = StoryViews.relationships_vm(w)
	if people.is_empty():
		list.add_child(LocLabel.create(&"STORY_NO_PEOPLE", {}, &"LabelCaption"))
	for p: Dictionary in people:
		list.add_child(LocLabel.create(p["name_key"], {}, &"LabelHeading"))
		var v: int = int(p["value"])
		var status: StatusBadge.Status = StatusBadge.Status.OK if v >= 15 else (StatusBadge.Status.ERROR if v <= -15 else StatusBadge.Status.INFO)
		list.add_child(StatusBadge.create(status, p["band_key"]))


func _show_phone(w: SimWorld) -> void:
	var msgs: Array[Dictionary] = StoryViews.messages_vm(w)
	if msgs.is_empty():
		list.add_child(LocLabel.create(&"STORY_NO_MESSAGES", {}, &"LabelCaption"))
	for m: Dictionary in msgs:
		list.add_child(LocLabel.create(&"STORY_MSG_HEADER", {"from": m["from_key"], "day": int(m["day"]) + 1}, &"LabelHeading"))
		var lbl: LocLabel = LocLabel.create(m["text_key"])
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(lbl)


func _show_news(w: SimWorld) -> void:
	var evs: Array[Dictionary] = StoryViews.world_events_vm(w)
	if evs.is_empty():
		list.add_child(LocLabel.create(&"STORY_NO_EVENTS", {}, &"LabelCaption"))
	for e: Dictionary in evs:
		list.add_child(LocLabel.create(e["title_key"], {}, &"LabelHeading"))
		list.add_child(StatusBadge.create(StatusBadge.Status.WARN, &"STORY_EVENT_DAYS", {"days": int(e["days_left"])}))
		var lbl: LocLabel = LocLabel.create(e["desc_key"], {}, &"LabelCaption")
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(lbl)


func _read_messages() -> void:
	if SimHost.world.story.unread_messages() > 0:
		SimHost.execute(StoryCommands.ReadMessages.new())


func _on_tab_changed(_index: int, tab_id: StringName) -> void:
	tab = tab_id
	if not is_inside_tree():
		return
	if tab == &"phone":
		_read_messages()
	refresh()


func _on_continue_pressed() -> void:
	SimHost.execute(StoryCommands.AdvanceDialogue.new(-1))


func _on_jobs_pressed() -> void:
	go(&"job_board")


func _on_sim_event(e: SimEvent) -> void:
	for t: Array in StoryViews.toasts(e):
		notify.emit(StringName(t[0]), t[1] as Dictionary, StatusBadge.Status.INFO)
	queue_refresh()


func _on_command_failed(key: StringName, args: Dictionary) -> void:
	notify.emit(key, args, StatusBadge.Status.ERROR)
