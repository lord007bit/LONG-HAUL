class_name JobBoardScreen
extends ScreenBase
## Job board (ui-ux-plan §2 "Job board / Contract compare / Delivery
## result"): offers at the active truck's town, the selected offer's detail
## (estimate, route, why it is locked), up to three offers side by side,
## active contracts with their next step, and the delivery result after a
## trip. Offers can be driven in the open world or handed to the autopilot
## ("skip the drive"). Scene: job_board_screen.tscn; cards and rows are runtime.

const SCENE: String = "res://UI/Screens/job_board_screen.tscn"
const MAX_COMPARE: int = 3
const COMPARE_COLUMNS: Array[Dictionary] = [
	{"id": &"cargo_key", "title_key": &"CON_DETAIL_CARGO", "kind": &"key", "ratio": 1.2},
	{"id": &"to_key", "title_key": &"JOB_COL_TO", "kind": &"key", "ratio": 1.0},
	{"id": &"reward", "title_key": &"CON_DETAIL_REWARD", "kind": &"money", "ratio": 1.0},
	{"id": &"km", "title_key": &"CON_DISTANCE", "kind": &"int", "ratio": 0.7},
	{"id": &"profit", "title_key": &"CON_DETAIL_PROFIT", "kind": &"money", "ratio": 1.0},
	{"id": &"deadline_h", "title_key": &"CON_DEADLINE", "kind": &"int", "ratio": 0.7},
]

@export var place_label: LocLabel
@export var cash_label: LocLabel
@export var story_badge: StatusBadge
@export var talk_button: LocButton
@export var active_list: VBoxContainer
@export var active_empty: LocLabel
@export var result_card: PanelContainer
@export var result_title: LocLabel
@export var result_rows: VBoxContainer
@export var result_bonus: LocLabel
@export var offers_flow: HFlowContainer
@export var offers_empty: LocLabel
@export var detail_title: LocLabel
@export var detail_rows: VBoxContainer
@export var detail_reason: StatusBadge
@export var accept_button: LocButton
@export var negotiate_button: LocButton
@export var compare_button: LocButton
@export var compare_card: PanelContainer
@export var compare_table: DataTable
var selected: StringName = &""
var compare_ids: Array[StringName] = []
var last_result: StringName = &""


static func create() -> JobBoardScreen:
	return Kit.instantiate(SCENE) as JobBoardScreen


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		compare_table.set_columns(COMPARE_COLUMNS)


func _ready() -> void:
	FleetUi.ensure_career()
	SimHost.sim_event.connect(_on_sim_event)
	SimHost.command_failed.connect(_on_command_failed)
	SimHost.execute(ContractCommands.OpenJobBoard.new(place()))
	refresh()


func _exit_tree() -> void:
	if SimHost.sim_event.is_connected(_on_sim_event):
		SimHost.sim_event.disconnect(_on_sim_event)
	if SimHost.command_failed.is_connected(_on_command_failed):
		SimHost.command_failed.disconnect(_on_command_failed)


## The board shown: the active truck's town.
func place() -> StringName:
	var t: FleetTruck = SimHost.world.fleet.active()
	return t.location if t != null else &"dharashiv"


func refresh() -> void:
	var w: SimWorld = SimHost.world
	place_label.set_key(&"JOB_AT_PLACE", {"place": ContractViews.place_key(place())})
	cash_label.set_key(&"GAR_CASH", {"amount": {"money": FleetUi.cash(w)}})
	var talking: bool = not w.story.current_node().is_empty()
	story_badge.visible = talking
	talk_button.visible = talking
	if talking:
		story_badge.set_status(StatusBadge.Status.INFO, &"JOB_STORY_WAITING")
	_refresh_active()
	_refresh_offers()
	_refresh_detail()
	_refresh_compare()
	_refresh_result()


func _refresh_active() -> void:
	FleetUi.clear(active_list)
	var rows: Array[Dictionary] = ContractViews.active(SimHost.world)
	active_empty.visible = rows.is_empty()
	for r: Dictionary in rows:
		var card: Dictionary = r["card"]
		active_list.add_child(LocLabel.create(&"CON_ROUTE_FROM_TO", {"from": card["from_key"], "to": card["to_key"]}, &"LabelHeading"))
		active_list.add_child(KeyValueRow.create(&"JOB_NEXT_STEP", r["step_key"], r["step_args"]))
		var line: LocLabel = LocLabel.create(&"JOB_ACTIVE_LEFT" if not bool(r["late"]) else &"JOB_ACTIVE_LATE",
			{"cargo": card["cargo_key"], "hours": "%.1f" % absf(float(r["hours_left"]))}, &"LabelCaption")
		active_list.add_child(line)
		var id: StringName = r["id"]
		var drive: LocButton = LocButton.create(&"JOB_ACTION_AUTOPILOT", &"ButtonPrimary")
		drive.pressed.connect(func() -> void: _on_autopilot(id))
		active_list.add_child(drive)
		if bool(r["can_cancel"]):
			var cancel: LocButton = LocButton.create(&"JOB_ACTION_CANCEL", &"ButtonSecondary")
			cancel.pressed.connect(func() -> void: SimHost.execute(ContractCommands.CancelContract.new(id)))
			active_list.add_child(cancel)


func _refresh_offers() -> void:
	FleetUi.clear(offers_flow)
	var cards: Array[Dictionary] = ContractViews.board(SimHost.world, place())
	offers_empty.visible = cards.is_empty()
	for vm: Dictionary in cards:
		var c: ContractCard = ContractCard.create(vm)
		c.custom_minimum_size = Vector2(300, 0)
		c.accept_requested.connect(_accept)
		c.details_requested.connect(_select)
		offers_flow.add_child(c)
	if selected != &"" and SimHost.world.contracts.find_offer(selected) == null:
		selected = &""
	if selected == &"" and not cards.is_empty():
		selected = StringName(cards[0]["id"])


func _refresh_detail() -> void:
	FleetUi.clear(detail_rows)
	var c: Contract = SimHost.world.contracts.find_offer(selected) if selected != &"" else null
	accept_button.disabled = c == null
	negotiate_button.disabled = true
	compare_button.disabled = c == null
	detail_reason.visible = false
	if c == null:
		detail_title.set_key(&"JOB_NO_SELECTION")
		return
	var d: Dictionary = ContractViews.detail(SimHost.world, c)
	detail_title.set_key(&"CON_ROUTE_FROM_TO", {"from": d["card"]["from_key"], "to": d["card"]["to_key"]})
	FleetUi.add_rows(detail_rows, d["rows"])
	for tag: StringName in d["card"]["tags"]:
		detail_rows.add_child(StatusBadge.create(StatusBadge.Status.INFO, tag))
	accept_button.disabled = not bool(d["eligible"])
	negotiate_button.disabled = not bool(d["can_negotiate"])
	compare_button.set_key(&"JOB_ACTION_UNCOMPARE" if compare_ids.has(selected) else &"JOB_ACTION_COMPARE")
	if not bool(d["eligible"]):
		var why: Dictionary = d["reason"]
		detail_reason.visible = true
		detail_reason.set_status(StatusBadge.Status.WARN, StringName(why["key"]), why.get("args", {}))


func _refresh_compare() -> void:
	var keep: Array[StringName] = []
	for id: StringName in compare_ids:
		if SimHost.world.contracts.find_offer(id) != null:
			keep.append(id)
	compare_ids = keep
	compare_card.visible = compare_ids.size() >= 2
	compare_table.set_rows(ContractViews.compare(SimHost.world, compare_ids) if compare_ids.size() >= 2 else ([] as Array[Dictionary]))


func _refresh_result() -> void:
	FleetUi.clear(result_rows)
	var c: Contract = SimHost.world.contracts.find_archived(last_result) if last_result != &"" else null
	result_card.visible = c != null
	if c == null:
		return
	var r: Dictionary = ContractViews.result(c)
	result_title.set_key(&"RES_ON_TIME" if bool(r["on_time"]) else &"RES_LATE_TITLE", {"cargo": r["cargo_key"], "to": r["to_key"]})
	FleetUi.add_rows(result_rows, r["rows"])
	var names: PackedStringArray = []
	for k: StringName in r["bonus_keys"]:
		names.append(LocaleService.text(k))
	result_bonus.visible = not names.is_empty()
	result_bonus.set_key(&"RES_BONUSES", {"list": ", ".join(names)})


func _select(id: StringName) -> void:
	selected = id
	_refresh_detail()


func _accept(id: StringName) -> void:
	SimHost.execute(ContractCommands.AcceptContract.new(id))


func _on_autopilot(id: StringName) -> void:
	var s: Dictionary = SimHost.autopilot(id)
	if bool(s.get("ok", false)):
		last_result = id
	refresh()


func _on_accept_pressed() -> void:
	if selected != &"":
		_accept(selected)


func _on_negotiate_pressed() -> void:
	if selected != &"":
		# Ask for half of the safe window (always accepted inside it).
		var ask_bp: int = roundi(ContractCommands.negotiation_window(SimHost.world.profile) * 10000.0 * 0.5)
		SimHost.execute(ContractCommands.NegotiateContract.new(selected, ask_bp))


func _on_compare_pressed() -> void:
	if selected == &"":
		return
	if compare_ids.has(selected):
		compare_ids.erase(selected)
	elif compare_ids.size() < MAX_COMPARE:
		compare_ids.append(selected)
	else:
		notify.emit(&"JOB_COMPARE_FULL", {"count": MAX_COMPARE}, StatusBadge.Status.WARN)
	_refresh_detail()
	_refresh_compare()


func _on_dismiss_pressed() -> void:
	last_result = &""
	_refresh_result()


func _on_talk_pressed() -> void:
	go(&"dialogue")


func _on_profile_pressed() -> void:
	go(&"profile")


func _on_skills_pressed() -> void:
	go(&"skills")


func _on_drive_pressed() -> void:
	go(&"drive")


func _on_sim_event(e: SimEvent) -> void:
	match e.type:
		&"contract_accepted":
			notify.emit(&"JOB_TOAST_ACCEPTED", {"amount": {"money": int(e.payload.get("reward", 0))}}, StatusBadge.Status.OK)
		&"contract_completed":
			notify.emit(&"JOB_TOAST_DELIVERED", {"amount": {"money": int(e.payload.get("payment", 0))}, "xp": int(e.payload.get("xp", 0))},
				StatusBadge.Status.OK)
		&"level_up":
			notify.emit(&"RPG_TOAST_LEVEL_UP", {"level": int(e.payload.get("level", 1))}, StatusBadge.Status.OK)
		&"negotiation_succeeded":
			notify.emit(&"JOB_TOAST_NEGOTIATED", {"amount": {"money": int(e.payload.get("after", 0))}}, StatusBadge.Status.OK)
		&"negotiation_failed":
			notify.emit(&"JOB_TOAST_NEGOTIATION_FAILED", {}, StatusBadge.Status.WARN)
	queue_refresh()


func _on_command_failed(key: StringName, args: Dictionary) -> void:
	notify.emit(key, args, StatusBadge.Status.ERROR)
