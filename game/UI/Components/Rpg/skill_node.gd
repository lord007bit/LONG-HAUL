class_name SkillNode
extends Button
## Skill-tree node: locked / available / owned / maxed with rank pips.
## Pressing an available (or owned, not maxed) node emits allocate_requested;
## the screen sends AllocateSkillPoint to the sim.

signal allocate_requested(node_id: StringName)

enum State { LOCKED, AVAILABLE, OWNED, MAXED }

var node_id: StringName
var name_key: StringName
var state: State = State.LOCKED
var rank: int = 0
var max_rank: int = 1


func _init(p_id: StringName = &"", p_name_key: StringName = &"", p_max_rank: int = 1) -> void:
	node_id = p_id
	name_key = p_name_key
	max_rank = p_max_rank
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	custom_minimum_size = Vector2(150, 56)
	focus_mode = Control.FOCUS_ALL
	pressed.connect(_on_pressed)
	_render()


func set_state(p_state: State, p_rank: int = -1) -> void:
	state = p_state
	if p_rank >= 0:
		rank = p_rank
	_render()


func can_allocate() -> bool:
	return state == State.AVAILABLE or (state == State.OWNED and rank < max_rank)


func _on_pressed() -> void:
	if can_allocate():
		allocate_requested.emit(node_id)


func _render() -> void:
	var pips: String = "●".repeat(rank) + "○".repeat(maxi(max_rank - rank, 0))
	text = "%s\n%s" % [LocaleService.text(name_key), pips]
	match state:
		State.LOCKED:
			theme_type_variation = &"ButtonGhost"
			tooltip_text = LocaleService.text(&"RPG_SKILL_STATE_LOCKED")
		State.AVAILABLE:
			theme_type_variation = &"ButtonPrimary"
			tooltip_text = LocaleService.text(&"RPG_SKILL_STATE_AVAILABLE")
		State.OWNED:
			theme_type_variation = &"ButtonSecondary"
			tooltip_text = LocaleService.text(&"RPG_SKILL_STATE_OWNED")
		State.MAXED:
			theme_type_variation = &"ButtonSecondary"
			tooltip_text = LocaleService.text(&"RPG_SKILL_STATE_MAXED")
	disabled = state == State.LOCKED


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_render()
