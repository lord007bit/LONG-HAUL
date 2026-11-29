class_name Kit
extends RefCounted
## Helpers shared by kit components. Layouts are scenes (.tscn); these helpers
## only cover runtime work: instantiating a component scene and rendering
## data values.


## Instantiates a kit scene (components and screens call this from their
## static create()).
static func instantiate(path: String) -> Node:
	return (load(path) as PackedScene).instantiate()


## Renders a money value on a label; the colour variation follows the sign.
static func set_money(l: LocLabel, paise: int, compact: bool = false, keep_variation: bool = false) -> void:
	# Rendered through a key so compact suffixes (lakh/crore) re-translate live.
	var arg: Dictionary = {"money_compact": paise} if compact else {"money": paise}
	l.set_key(&"FMT_MONEY_VALUE", {"amount": arg})
	if not keep_variation:
		l.theme_type_variation = &"LabelMoneyNegative" if paise < 0 else &"LabelMoney"
