class_name SettingRow
extends HBoxContainer
## One settings line: caption + control. Scenes: volume_row.tscn (HSlider)
## and binding_row.tscn (key-binding LocButton). Rows whose number depends on
## data (audio buses, input actions) are instantiated by SettingsScreen.

const VOLUME_SCENE: String = "res://UI/Screens/Settings/volume_row.tscn"
const BINDING_SCENE: String = "res://UI/Screens/Settings/binding_row.tscn"
const TOGGLE_SCENE: String = "res://UI/Screens/Settings/toggle_row.tscn"

@export var label: LocLabel
@export var control: Control


static func create(scene_path: String, label_key: StringName) -> SettingRow:
	var r: SettingRow = Kit.instantiate(scene_path) as SettingRow
	r.label.key = label_key
	return r
