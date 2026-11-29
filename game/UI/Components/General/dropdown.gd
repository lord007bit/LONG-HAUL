class_name Dropdown
extends OptionButton
## OptionButton whose items are String IDs with stable StringName ids.
## Re-translates all items on language change.

signal value_changed(value_id: StringName)

var _item_keys: Array[StringName] = []
var _item_ids: Array[StringName] = []


func _init() -> void:
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	item_selected.connect(func(i: int) -> void: value_changed.emit(_item_ids[i]))


func set_items(items: Array[Dictionary]) -> void:   # [{id, key}]
	clear()
	_item_keys.clear()
	_item_ids.clear()
	for it: Dictionary in items:
		_item_keys.append(it["key"])
		_item_ids.append(it["id"])
		add_item(LocaleService.text(it["key"]))


func select_id(value_id: StringName) -> bool:
	var i: int = _item_ids.find(value_id)
	if i == -1:
		return false
	select(i)
	return true


func selected_id() -> StringName:
	return _item_ids[selected] if selected >= 0 else &""


func item_ids() -> Array[StringName]:
	return _item_ids.duplicate()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		for i: int in _item_keys.size():
			set_item_text(i, LocaleService.text(_item_keys[i]))
