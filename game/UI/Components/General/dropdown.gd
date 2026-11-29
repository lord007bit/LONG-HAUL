class_name Dropdown
extends OptionButton
## OptionButton whose items are String IDs with stable StringName ids.
## Re-translates all items on language change. Scene: dropdown.tscn.

signal value_changed(value_id: StringName)

const SCENE: String = "res://UI/Components/General/dropdown.tscn"

var _item_keys: Array[StringName] = []
var _item_ids: Array[StringName] = []


static func create() -> Dropdown:
	return Kit.instantiate(SCENE) as Dropdown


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


func _on_item_selected(i: int) -> void:
	value_changed.emit(_item_ids[i])


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		for i: int in _item_keys.size():
			set_item_text(i, LocaleService.text(_item_keys[i]))
