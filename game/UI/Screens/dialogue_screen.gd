class_name DialogueScreen
extends ScreenBase
## Story dialogue and quest log (story-characters §4; quest-engine core).
## Shows the open dialogue node (speaker, line, choices or Continue) and the
## chapter's active and completed quests with objective progress.
## Scene: dialogue_screen.tscn; choice buttons and quest rows are runtime.

const SCENE: String = "res://UI/Screens/dialogue_screen.tscn"

@export var dialogue_card: PanelContainer
@export var speaker_label: LocLabel
@export var line_label: LocLabel
@export var choice_flow: HFlowContainer
@export var continue_button: LocButton
@export var queued_label: LocLabel
@export var idle_label: LocLabel
@export var quest_list: VBoxContainer


static func create() -> DialogueScreen:
	return Kit.instantiate(SCENE) as DialogueScreen


func _ready() -> void:
	FleetUi.ensure_career()
	SimHost.sim_event.connect(_on_sim_event)
	SimHost.command_failed.connect(_on_command_failed)
	refresh()


func _exit_tree() -> void:
	if SimHost.sim_event.is_connected(_on_sim_event):
		SimHost.sim_event.disconnect(_on_sim_event)
	if SimHost.command_failed.is_connected(_on_command_failed):
		SimHost.command_failed.disconnect(_on_command_failed)


func refresh() -> void:
	var w: SimWorld = SimHost.world
	var d: Dictionary = StoryViews.dialogue_vm(w)
	var open: bool = bool(d["open"])
	dialogue_card.visible = open
	idle_label.visible = not open
	FleetUi.clear(choice_flow)
	if open:
		speaker_label.set_key(d["speaker_key"])
		line_label.set_key(d["line_key"])
		var choices: Array = d["choices"]
		continue_button.visible = choices.is_empty()
		continue_button.set_key(&"STY_ACTION_END" if bool(d["ends"]) else &"STY_ACTION_CONTINUE")
		for ch: Variant in choices:
			var cd: Dictionary = ch
			var idx: int = int(cd["index"])
			var b: LocButton = LocButton.create(StringName(cd["key"]), &"ButtonPrimary")
			b.pressed.connect(func() -> void: SimHost.execute(StoryCommands.AdvanceDialogue.new(idx)))
			choice_flow.add_child(b)
	queued_label.visible = int(d["queued"]) > 0
	queued_label.set_key(&"STY_QUEUED", {"count": int(d["queued"])})
	FleetUi.clear(quest_list)
	var quests: Array[Dictionary] = StoryViews.quests_vm(w)
	if quests.is_empty():
		quest_list.add_child(LocLabel.create(&"STY_NO_QUESTS", {}, &"LabelCaption"))
	for q: Dictionary in quests:
		var done: bool = StringName(q["state"]) == &"completed"
		quest_list.add_child(LocLabel.create(&"STY_QUEST_LINE", {"chapter": int(q["chapter"]), "title": q["title_key"]}, &"LabelHeading"))
		quest_list.add_child(StatusBadge.create(StatusBadge.Status.OK if done else StatusBadge.Status.INFO,
			&"STY_QUEST_DONE" if done else &"STY_QUEST_ACTIVE", {"xp": int(q["xp"])}))
		for o: Dictionary in q["objectives"]:
			var lbl: LocLabel = LocLabel.create(&"STY_OBJECTIVE", {"objective": o["key"], "progress": int(o["progress"]), "count": int(o["count"])},
				&"LabelCaption")
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			quest_list.add_child(lbl)


func _on_continue_pressed() -> void:
	SimHost.execute(StoryCommands.AdvanceDialogue.new(-1))


func _on_jobs_pressed() -> void:
	go(&"job_board")


func _on_sim_event(e: SimEvent) -> void:
	match e.type:
		&"quest_completed":
			notify.emit(&"STY_TOAST_QUEST_DONE", {"title": StringName(CareerData.shared().quest(StringName(e.payload.get("quest", ""))).get("title_key", ""))},
				StatusBadge.Status.OK)
		&"story_contract_offered":
			notify.emit(&"STY_TOAST_STORY_CONTRACT", {}, StatusBadge.Status.INFO)
	queue_refresh()


func _on_command_failed(key: StringName, args: Dictionary) -> void:
	notify.emit(key, args, StatusBadge.Status.ERROR)
