class_name SkillTreeScreen
extends ScreenBase
## Skill trees (ui-ux-plan §2 "Skill trees"): one tab per tree, the
## pannable/zoomable canvas, and a detail panel for the hovered or clicked
## node (rank, lock reason, effect now / at the next rank, and a note when
## an effect's system arrives in a later stage). Points are spent only with
## the Learn button, never by a stray click on the canvas.
## Scene: skill_tree_screen.tscn; tabs, nodes and effect lines are runtime.

const SCENE: String = "res://UI/Screens/skill_tree_screen.tscn"
const STATE_KEY: Dictionary = {SkillNode.State.LOCKED: &"RPG_SKILL_STATE_LOCKED", SkillNode.State.AVAILABLE: &"RPG_SKILL_STATE_AVAILABLE",
	SkillNode.State.OWNED: &"RPG_SKILL_STATE_OWNED", SkillNode.State.MAXED: &"RPG_SKILL_STATE_MAXED"}
const STATE_STATUS: Dictionary = {SkillNode.State.LOCKED: StatusBadge.Status.WARN, SkillNode.State.AVAILABLE: StatusBadge.Status.INFO,
	SkillNode.State.OWNED: StatusBadge.Status.OK, SkillNode.State.MAXED: StatusBadge.Status.OK}

@export var points_label: LocLabel
@export var tab_flow: HFlowContainer
@export var canvas: SkillTreeCanvas
@export var tree_points_label: LocLabel
@export var detail_name: LocLabel
@export var detail_desc: LocLabel
@export var detail_rank: LocLabel
@export var detail_state: StatusBadge
@export var detail_reason: StatusBadge
@export var effect_list: VBoxContainer
@export var learn_button: LocButton
var tree: StringName = &""
var selected: StringName = &""
var _tab_group: ButtonGroup = ButtonGroup.new()
## Skill to open on (navigation param "focus_skill"), e.g. Roadside Rescue
## after a breakdown the player could not fix.
var focus_skill: StringName = &""


func apply_params(params: Dictionary) -> void:
	focus_skill = StringName(params.get("focus_skill", ""))


static func create() -> SkillTreeScreen:
	return Kit.instantiate(SCENE) as SkillTreeScreen


func _ready() -> void:
	FleetUi.ensure_career()
	SimHost.sim_event.connect(_on_sim_event)
	SimHost.command_failed.connect(_on_command_failed)
	canvas.allocate_requested.connect(_select)
	# Tree tabs wrap (a TabNav strip cannot at 2x text on narrow windows).
	for id: StringName in CareerData.shared().tree_ids():
		var b: LocButton = LocButton.create_toggle(StringName("RPG_TREE_" + String(id).to_upper()), &"ButtonGhost")
		b.button_group = _tab_group
		b.pressed.connect(_on_tab_changed.bind(id))
		tab_flow.add_child(b)
	if tab_flow.get_child_count() > 0:
		var ids: Array[StringName] = CareerData.shared().tree_ids()
		var start: int = 0
		if focus_skill != &"" and not CareerData.shared().node(focus_skill).is_empty():
			start = maxi(ids.find(StringName(CareerData.shared().node(focus_skill)["tree"])), 0)
		(tab_flow.get_child(start) as LocButton).set_pressed_no_signal(true)
		_on_tab_changed(ids[start])
		if focus_skill != &"" and canvas.nodes.has(focus_skill):
			selected = focus_skill
			_refresh_detail()
			(canvas.nodes[focus_skill] as SkillNode).grab_focus.call_deferred()


func _exit_tree() -> void:
	if SimHost.sim_event.is_connected(_on_sim_event):
		SimHost.sim_event.disconnect(_on_sim_event)
	if SimHost.command_failed.is_connected(_on_command_failed):
		SimHost.command_failed.disconnect(_on_command_failed)


func refresh() -> void:
	if tree == &"":
		return
	var w: SimWorld = SimHost.world
	points_label.set_key(&"SKL_POINTS", {"value": w.profile.skill_points})
	var vm: Dictionary = RpgViews.tree_vm(w, tree)
	canvas.set_tree(vm)
	for id: StringName in canvas.nodes:
		var n: SkillNode = canvas.nodes[id]
		n.mouse_entered.connect(_select.bind(id))
		n.focus_entered.connect(_select.bind(id))
	tree_points_label.set_key(&"SKL_TREE_POINTS", {"value": int(vm["points"])})
	if selected == &"" or not canvas.nodes.has(selected):
		selected = StringName(vm["nodes"][0]["id"]) if not (vm["nodes"] as Array).is_empty() else &""
	_refresh_detail()


func _refresh_detail() -> void:
	FleetUi.clear(effect_list)
	var d: Dictionary = RpgViews.node_detail(SimHost.world, selected) if selected != &"" else {}
	learn_button.disabled = d.is_empty() or not bool(d["can_allocate"])
	detail_reason.visible = false
	if d.is_empty():
		detail_name.set_key(&"SKL_NO_SELECTION")
		detail_desc.set_key(&"SKL_HINT")
		detail_rank.visible = false
		detail_state.visible = false
		return
	detail_rank.visible = true
	detail_state.visible = true
	detail_name.set_key(d["name_key"])
	detail_desc.set_key(d["desc_key"])
	detail_rank.set_key(&"SKL_RANK", {"rank": int(d["rank"]), "max": int(d["max_rank"])})
	var st: int = int(d["state"])
	detail_state.set_status(STATE_STATUS.get(st, StatusBadge.Status.INFO), STATE_KEY.get(st, &"RPG_SKILL_STATE_LOCKED"))
	if StringName(d["reason_key"]) != &"":
		detail_reason.visible = true
		detail_reason.set_status(StatusBadge.Status.WARN, StringName(d["reason_key"]), d["reason_args"])
	for line: Dictionary in d["effects"]:
		for which: String in ["now", "next"]:
			var arg: Variant = line[which]
			if which == "now" and int(d["rank"]) == 0:
				continue
			if which == "next" and int(d["rank"]) >= int(d["max_rank"]):
				continue
			var lbl: LocLabel = LocLabel.create(&"SKL_EFFECT_NOW" if which == "now" else &"SKL_EFFECT_NEXT",
				{"effect": {"key": line["key"], "args": arg}}, &"LabelCaption")
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			effect_list.add_child(lbl)
		if int(line["later_stage"]) > 0:
			effect_list.add_child(StatusBadge.create(StatusBadge.Status.INFO, &"RPG_EFFECT_LATER_STAGE",
				{"stage": {"int": int(line["later_stage"])}}))


func _select(id: StringName) -> void:
	if id == selected:
		return
	selected = id
	_refresh_detail()


func _on_tab_changed(tab_id: StringName) -> void:
	if tab_id == tree:
		return
	tree = tab_id
	selected = &""
	refresh()


func _on_learn_pressed() -> void:
	if selected != &"":
		SimHost.execute(RpgCommands.AllocateSkill.new(selected))


func _on_profile_pressed() -> void:
	go(&"profile")


func _on_jobs_pressed() -> void:
	go(&"job_board")


func _on_sim_event(e: SimEvent) -> void:
	if e.type == &"skill_learned":
		notify.emit(&"SKL_TOAST_LEARNED", {"skill": {"key": StringName(CareerData.shared().node(StringName(e.payload.get("skill", ""))).get("name_key", ""))},
			"rank": int(e.payload.get("rank", 1))}, StatusBadge.Status.OK)
	queue_refresh()


func _on_command_failed(key: StringName, args: Dictionary) -> void:
	notify.emit(key, args, StatusBadge.Status.ERROR)
