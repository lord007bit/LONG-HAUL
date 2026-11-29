class_name StatCard
extends PanelContainer
## KPI card: caption, big value, and a trend badge.

var caption: LocLabel
var value_label: LocLabel
var trend: StatusBadge


func _init(caption_key: StringName = &"") -> void:
	theme_type_variation = &"PanelCard"
	var v: VBoxContainer = Kit.vbox(4)
	add_child(v)
	caption = LocLabel.new(caption_key, {}, &"LabelCaption")
	v.add_child(caption)
	value_label = LocLabel.new(&"", {}, &"LabelTitle")
	value_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(value_label)
	trend = StatusBadge.new()
	trend.visible = false
	v.add_child(trend)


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
