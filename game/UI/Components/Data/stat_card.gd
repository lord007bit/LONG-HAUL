class_name StatCard
extends PanelContainer
## KPI card: caption, big value, and a trend badge. Scene: stat_card.tscn.

const SCENE: String = "res://UI/Components/Data/stat_card.tscn"

@export var caption: LocLabel
@export var value_label: LocLabel
@export var trend: StatusBadge
@export var caption_key: StringName = &"":
	set(v):
		caption_key = v
		if caption != null:
			caption.key = v


static func create(p_caption_key: StringName = &"") -> StatCard:
	var c: StatCard = Kit.instantiate(SCENE) as StatCard
	c.caption_key = p_caption_key
	return c


## value_key + args render the value (e.g. FMT_MONEY_VALUE / UI_COMMON_INT_VALUE).
## trend_bp: change in basis points; positive_is_good decides colour.
func set_stat(value_key: StringName, value_args: Dictionary, trend_bp: int = 0, positive_is_good: bool = true, show_trend: bool = true) -> void:
	value_label.set_key(value_key, value_args)
	trend.visible = show_trend
	if show_trend:
		var good: bool = (trend_bp >= 0) == positive_is_good
		var st: StatusBadge.Status = StatusBadge.Status.OK if good else StatusBadge.Status.ERROR
		if trend_bp == 0:
			st = StatusBadge.Status.INFO
		var key: StringName = &"UI_COMMON_TREND_UP" if trend_bp > 0 else (&"UI_COMMON_TREND_DOWN" if trend_bp < 0 else &"UI_COMMON_TREND_FLAT")
		trend.set_status(st, key, {"percent": "%.1f" % (absf(trend_bp) / 100.0)})


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		caption_key = caption_key
