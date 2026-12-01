class_name CreditsScreen
extends ScreenBase
## Credits and licences (Stage 7 S7-B). The Godot Engine MIT licence, the
## licences of the engine's own third-party components (from the engine,
## so they always match the build) and the fonts' OFL texts. Legal texts stay
## in their original language (marked loc_exempt in the scene). Scene:
## credits_screen.tscn (layout, captions); the picker items and the licence
## text are runtime content.

const SCENE: String = "res://UI/Screens/credits_screen.tscn"
## Fonts shipped with the game: (name, licence text file).
const FONTS: Array = [
	["Noto Sans", "res://Assets/Fonts/OFL-NotoSans.txt"],
	["Noto Sans Devanagari", "res://Assets/Fonts/OFL-NotoSansDevanagari.txt"],
	["Noto Sans Math", "res://Assets/Fonts/OFL-NotoSansMath.txt"],
]

@export var picker: OptionButton
@export var licence_text: Label

## Picker entries: [{name, text}], built once.
var entries: Array[Dictionary] = []


static func create() -> CreditsScreen:
	return Kit.instantiate(SCENE) as CreditsScreen


func _ready() -> void:
	entries = build_entries()
	picker.clear()
	for e: Dictionary in entries:
		picker.add_item(String(e["name"]))
	picker.item_selected.connect(show_entry)
	picker.select(0)
	show_entry(0)


func show_entry(i: int) -> void:
	if i >= 0 and i < entries.size():
		licence_text.text = String(entries[i]["text"])


## Godot first, then the fonts, then every engine component that carries
## its own licence.
static func build_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append({"name": "Godot Engine (MIT)", "text": Engine.get_license_text()})
	for f: Array in FONTS:
		out.append({"name": "%s (OFL-1.1)" % f[0], "text": FileAccess.get_file_as_string(String(f[1]))})
	var licences: Dictionary = Engine.get_license_info()
	for info: Dictionary in Engine.get_copyright_info():
		var name: String = String(info.get("name", ""))
		if name == "" or name == "Godot Engine":
			continue
		var lines: PackedStringArray = []
		var used: PackedStringArray = []
		for part: Dictionary in info.get("parts", []):
			for c: Variant in part.get("copyright", []):
				lines.append("Copyright %s" % String(c))
			var lic: String = String(part.get("license", ""))
			if lic != "":
				lines.append("License: %s" % lic)
				for id: String in lic.replace("(", " ").replace(")", " ").split(" ", false):
					if licences.has(id) and not used.has(id):
						used.append(id)
		for id: String in used:
			lines.append("")
			lines.append(String(licences[id]))
		out.append({"name": name, "text": "\n".join(lines)})
	return out
