class_name AchievementCard
extends PanelContainer
## VM: {id, title_key, desc_key, progress:int, target:int, unlocked_day:int (-1 = locked)}
## Scene: achievement_card.tscn.

const SCENE: String = "res://UI/Components/Rpg/achievement_card.tscn"

@export var title_label: LocLabel
@export var desc_label: LocLabel
@export var progress: ProgressMeter
@export var state_badge: StatusBadge


static func create(vm: Dictionary = {}) -> AchievementCard:
	var c: AchievementCard = Kit.instantiate(SCENE) as AchievementCard
	if not vm.is_empty():
		c.bind(vm)
	return c


func bind(vm: Dictionary) -> void:
	title_label.set_key(StringName(vm.get("title_key", &"")))
	desc_label.set_key(StringName(vm.get("desc_key", &"")))
	var target: int = maxi(int(vm.get("target", 1)), 1)
	var p: int = clampi(int(vm.get("progress", 0)), 0, target)
	progress.set_value(float(p) * 100.0 / target, &"RPG_ACHIEVEMENT_PROGRESS_VALUE", {"progress": p, "target": target})
	var day: int = int(vm.get("unlocked_day", -1))
	if day >= 0:
		state_badge.set_status(StatusBadge.Status.OK, &"RPG_ACHIEVEMENT_UNLOCKED_DAY", {"day": day})
	else:
		state_badge.set_status(StatusBadge.Status.INFO, &"RPG_ACHIEVEMENT_LOCKED")
