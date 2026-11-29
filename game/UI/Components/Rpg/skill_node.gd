class_name SkillNode
extends Button
## Skill-tree node: locked / available / owned / maxed with rank pips.
## Pressing an available (or owned, not maxed) node emits allocate_requested;
## the screen sends AllocateSkillPoint to the sim.

signal allocate_requested(node_id: StringName)

enum State { LOCKED, AVAILABLE, OWNED, MAXED }

const SCENE: String = "res://UI/Components/Rpg/skill_node.tscn"

@export var node_id: StringName
@export var name_key: StringName:
	set(v):
		name_key = v
		_render()
@export_range(1, 10) var max_rank: int = 1:
	set(v):
		max_rank = v
		_render()
var state: State = State.LOCKED
var rank: int = 0


## Scene: skill_node.tscn (pressed wired there).
static func create(p_id: StringName = &"", p_name_key: StringName = &"", p_max_rank: int = 1) -> SkillNode:
	var n: SkillNode = Kit.instantiate(SCENE) as SkillNode
	n.node_id = p_id
	n.max_rank = p_max_rank
	n.name_key = p_name_key
	return n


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
	if name_key == &"":
		return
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
