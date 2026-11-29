class_name ProfileScreen
extends ScreenBase
## Driver profile (ui-ux-plan §2 "Profile"): level and XP, unspent points,
## professional reputation, background (changeable until the first
## contract), attributes with pending allocation, fatigue and rest options,
## specialisations, career stats and achievements.
## Scene: profile_screen.tscn; rows and cards are runtime content.

const SCENE: String = "res://UI/Screens/profile_screen.tscn"
const RESTS: Array[StringName] = [&"tea", &"meal", &"sleep_cab", &"sleep_bed"]
const FATIGUE_STATUS: Dictionary = {&"ok": StatusBadge.Status.OK, &"warn": StatusBadge.Status.WARN,
	&"severe": StatusBadge.Status.ERROR, &"microsleep": StatusBadge.Status.ERROR}

@export var xp_bar: XpBar
@export var points_label: LocLabel
@export var summary_rows: VBoxContainer
@export var fatigue_badge: StatusBadge
@export var rest_flow: HFlowContainer
@export var background_card: PanelContainer
@export var background_flow: HFlowContainer
@export var attr_list: VBoxContainer
@export var attr_commit: LocButton
@export var stats_rows: VBoxContainer
@export var spec_list: VBoxContainer
@export var achievement_flow: HFlowContainer
var pending: Dictionary = {}     # attribute id -> points to place


static func create() -> ProfileScreen:
	return Kit.instantiate(SCENE) as ProfileScreen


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
	var vm: Dictionary = RpgViews.profile_vm(w)
	xp_bar.bind(vm["xp"])
	points_label.set_key(&"PRF_POINTS", {"skill": int(vm["skill_points"]), "attr": int(vm["attr_points"])})
	FleetUi.clear(summary_rows)
	FleetUi.add_rows(summary_rows, [
		{"label_key": &"PRF_BACKGROUND", "value_key": vm["background_key"], "args": {}},
		{"label_key": &"PRF_PROFESSIONAL", "value_key": &"PRF_VALUE_REPUTATION",
			"args": {"value": int(vm["professional"]), "tier": {"key": vm["professional_tier_key"]}}},
		{"label_key": &"PRF_CONTRACT_TIER", "value_key": &"UI_COMMON_INT_VALUE", "args": {"value": int(vm["contract_tier"])}},
	] as Array[Dictionary])
	var perk: LocLabel = LocLabel.create(&"PRF_PERK_LINE", {"perk": vm["background_perk_key"]}, &"LabelCaption")
	perk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_rows.add_child(perk)
	var lvl: StringName = vm["fatigue_level"]
	fatigue_badge.set_status(FATIGUE_STATUS.get(lvl, StatusBadge.Status.INFO), StringName("PRF_FATIGUE_" + String(lvl).to_upper()),
		{"value": int(vm["fatigue"])})
	_refresh_rests()
	_refresh_backgrounds(bool(vm["background_locked"]))
	_refresh_attributes(vm["attributes"], int(vm["attr_points"]))
	FleetUi.clear(stats_rows)
	FleetUi.add_rows(stats_rows, vm["stats"])
	_refresh_specs()
	FleetUi.clear(achievement_flow)
	for a: Dictionary in RpgViews.achievements_vm(w):
		var card: AchievementCard = AchievementCard.create(a)
		card.custom_minimum_size = Vector2(260, 0)
		achievement_flow.add_child(card)


func _refresh_rests() -> void:
	FleetUi.clear(rest_flow)
	var rests: Dictionary = CareerData.shared().progression["fatigue"]["rests"]
	for kind: StringName in RESTS:
		var r: Dictionary = rests.get(String(kind), {})
		var b: LocButton = LocButton.create(&"PRF_REST_OPTION", &"ButtonSecondary", {"rest": {"key": StringName("RPG_REST_" + String(kind).to_upper())},
			"minutes": int(r.get("minutes", 0)), "amount": {"money": int(r.get("cost_inr", 0)) * 100}})
		b.pressed.connect(func() -> void: _rest(kind))
		rest_flow.add_child(b)


func _refresh_backgrounds(locked: bool) -> void:
	background_card.visible = not locked
	FleetUi.clear(background_flow)
	if locked:
		return
	for bg: Variant in CareerData.shared().progression["backgrounds"]:
		var bd: Dictionary = bg
		var id: StringName = StringName(bd["id"])
		var b: LocButton = LocButton.create(StringName(bd["name_key"]),
			&"ButtonPrimary" if id == SimHost.world.profile.background else &"ButtonSecondary")
		b.tooltip_text = LocaleService.text(StringName(bd["perk_key"]))
		b.pressed.connect(func() -> void: SimHost.execute(RpgCommands.ChooseBackground.new(id)))
		background_flow.add_child(b)


func _refresh_attributes(attrs: Array, points: int) -> void:
	FleetUi.clear(attr_list)
	pending.clear()
	for a: Variant in attrs:
		var ad: Dictionary = a
		var row: AttributeRow = AttributeRow.create(ad["id"], ad["name_key"])
		row.tooltip_text = LocaleService.text(ad["desc_key"])
		row.setup(int(ad["value"]), int(ad["max"]), points)
		row.allocation_changed.connect(_on_allocation_changed)
		attr_list.add_child(row)
	_update_commit(points)


func _on_allocation_changed(id: StringName, p: int) -> void:
	pending[id] = p
	var points: int = SimHost.world.profile.attr_points
	var used: int = 0
	for v: int in pending.values():
		used += v
	# Every row may spend only what the others have left.
	for c: Node in attr_list.get_children():
		var row: AttributeRow = c as AttributeRow
		if row != null:
			row.available_points = points - used + int(pending.get(row.attribute_id, 0))
	_update_commit(points)


func _update_commit(points: int) -> void:
	var used: int = 0
	for v: int in pending.values():
		used += v
	attr_commit.disabled = used == 0 or points == 0
	attr_commit.set_key(&"PRF_ACTION_COMMIT", {"count": used})


func _refresh_specs() -> void:
	FleetUi.clear(spec_list)
	for s: Dictionary in RpgViews.specialisations_vm(SimHost.world):
		spec_list.add_child(LocLabel.create(&"PRF_SPEC_LINE", {"name": {"key": s["name_key"]}, "tree": {"key": s["tree_key"]}}, &"LabelHeading"))
		var desc: LocLabel = LocLabel.create(s["desc_key"], {}, &"LabelCaption")
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		spec_list.add_child(desc)
		if bool(s["chosen"]):
			spec_list.add_child(StatusBadge.create(StatusBadge.Status.OK, &"PRF_SPEC_CHOSEN"))
		elif bool(s["available"]):
			var id: StringName = s["id"]
			var b: LocButton = LocButton.create(&"PRF_ACTION_SPECIALISE", &"ButtonPrimary")
			b.pressed.connect(func() -> void: SimHost.execute(RpgCommands.ChooseSpecialisation.new(id)))
			spec_list.add_child(b)
		else:
			var why: Dictionary = s["reason"]
			spec_list.add_child(StatusBadge.create(StatusBadge.Status.WARN, StringName(why.get("key", &"RPG_SKILL_STATE_LOCKED")), why.get("args", {})))


func _rest(kind: StringName) -> void:
	var t: FleetTruck = SimHost.world.fleet.active()
	var region: StringName = ContractRoutes.region_of(t.location) if t != null else &""
	SimHost.execute_timed(RpgCommands.Rest.new(kind, region))


func _on_commit_pressed() -> void:
	var ids: Array = pending.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
	for id: Variant in ids:
		for i: int in int(pending[id]):
			if not SimHost.execute(RpgCommands.AllocateAttribute.new(StringName(id))).ok:
				break
	refresh()


func _on_skills_pressed() -> void:
	go(&"skills")


func _on_jobs_pressed() -> void:
	go(&"job_board")


func _on_sim_event(e: SimEvent) -> void:
	match e.type:
		&"rested":
			notify.emit(&"PRF_TOAST_RESTED", {"value": roundi(float(e.payload.get("after", 0.0)))}, StatusBadge.Status.OK)
		&"specialisation_chosen":
			notify.emit(&"PRF_TOAST_SPECIALISED", {}, StatusBadge.Status.OK)
	queue_refresh()


func _on_command_failed(key: StringName, args: Dictionary) -> void:
	notify.emit(key, args, StatusBadge.Status.ERROR)
