class_name AchievementCard
extends PanelContainer
## VM: {id, title_key, desc_key, progress:int, target:int, unlocked_day:int (-1 = locked)}

var title_label: LocLabel
var desc_label: LocLabel
var progress: ProgressMeter
var state_badge: StatusBadge


func _init(vm: Dictionary = {}) -> void:
	theme_type_variation = &"PanelCard"
	var v: VBoxContainer = Kit.vbox()
	add_child(v)
	var head: HBoxContainer = Kit.hbox()
	v.add_child(head)
	title_label = LocLabel.new(&"", {}, &"LabelHeading")
	Kit.expand(title_label)
	head.add_child(title_label)
	state_badge = StatusBadge.new()
	head.add_child(state_badge)
	desc_label = LocLabel.new(&"", {}, &"LabelCaption")
	v.add_child(desc_label)
	progress = ProgressMeter.new(&"RPG_ACHIEVEMENT_PROGRESS")
	v.add_child(progress)
	if not vm.is_empty():
		bind(vm)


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
