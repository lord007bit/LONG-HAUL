class_name Kit
extends RefCounted
## Small construction helpers shared by kit components.


static func hbox(sep: int = 8) -> HBoxContainer:
	var b: HBoxContainer = HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b


static func vbox(sep: int = 6) -> VBoxContainer:
	var b: VBoxContainer = VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b


## Wrapping row: children flow onto the next line instead of widening the
## screen when text grows (pseudo/Hindi) or the UI scale is large.
static func flow(sep: int = 8) -> HFlowContainer:
	var b: HFlowContainer = HFlowContainer.new()
	b.add_theme_constant_override("h_separation", sep)
	b.add_theme_constant_override("v_separation", sep)
	return b


static func expand(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


## Formats a money value for display; colour variation follows the sign.
static func money_label(paise: int, compact: bool = false) -> LocLabel:
	var l: LocLabel = LocLabel.new()
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	set_money(l, paise, compact)
	return l


static func set_money(l: LocLabel, paise: int, compact: bool = false) -> void:
	# Rendered through a key so compact suffixes (lakh/crore) re-translate live.
	var arg: Dictionary = {"money_compact": paise} if compact else {"money": paise}
	l.set_key(&"FMT_MONEY_VALUE", {"amount": arg})
	l.theme_type_variation = &"LabelMoneyNegative" if paise < 0 else &"LabelMoney"
