class_name HindiCheck
extends RefCounted
## Stage L test helper: finds English (or raw placeholders) left on a screen
## while Hindi is active. Allowed Latin matches the Hindi lint (loc_lint
## HI_LATIN_ALLOW + glossary): the brand words, the "English" autonym in the
## language list, keyboard keys / gear letters (single letters, F-keys, Esc),
## and registration plates (Latin by law: "MH 25 AB 1234").

const ALLOWED: PackedStringArray = ["LONG", "HAUL", "English", "Esc"]
const PLATE_RE: String = "\\b[A-Z]{2} ?\\d{1,2} ?[A-Z]{1,3} ?\\d{1,4}\\b"
const BBCODE_RE: String = "\\[/?[a-z_]+[^\\]]*\\]"
const WORD_RE: String = "[A-Za-z][A-Za-z']+"
const PLACEHOLDER_RE: String = "\\{[a-z_][a-z0-9_]*\\}"
const DEVANAGARI_RE: String = "[\\x{0900}-\\x{097F}]"

static var _plate: RegEx = RegEx.create_from_string(PLATE_RE)
static var _bbcode: RegEx = RegEx.create_from_string(BBCODE_RE)
static var _word: RegEx = RegEx.create_from_string(WORD_RE)
static var _placeholder: RegEx = RegEx.create_from_string(PLACEHOLDER_RE)
static var _deva: RegEx = RegEx.create_from_string(DEVANAGARI_RE)


## Latin words in `text` that should have been Hindi, plus any unresolved
## {placeholder}. Empty when the text is clean.
static func problems(text: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for m: RegExMatch in _placeholder.search_all(text):
		out.append("unresolved %s" % m.get_string())
	var plain: String = _plate.sub(_placeholder.sub(_bbcode.sub(text, " ", true), " ", true), " ", true)
	for m: RegExMatch in _word.search_all(plain):
		var w: String = m.get_string()
		if not ALLOWED.has(w) and not (w.length() <= 3 and w.begins_with("F") and w.substr(1).is_valid_int()):
			out.append("English '%s'" % w)
	return out


static func has_devanagari(text: String) -> bool:
	return _deva.search(text) != null


## The visible text of a control (Label, Button, RichTextLabel, LineEdit
## placeholder, OptionButton items), or "" for controls without text.
static func control_text(ctl: Control) -> String:
	if ctl is Label:
		return (ctl as Label).text
	if ctl is RichTextLabel:
		return (ctl as RichTextLabel).get_parsed_text()
	if ctl is OptionButton:
		var ob: OptionButton = ctl as OptionButton
		var items: PackedStringArray = []
		for i: int in ob.item_count:
			items.append(ob.get_item_text(i))
		return "\n".join(items)
	if ctl is Button:
		return (ctl as Button).text
	if ctl is LineEdit:
		return (ctl as LineEdit).placeholder_text
	return ""


## Walks the visible controls under `root`. Returns {problems: PackedStringArray,
## devanagari: int (controls showing Hindi), texts: int (controls with text)}.
static func scan(root: Node) -> Dictionary:
	var res: Dictionary = {"problems": PackedStringArray(), "devanagari": 0, "texts": 0}
	_walk(root, res)
	return res


static func _walk(n: Node, res: Dictionary) -> void:
	for c: Node in n.get_children():
		_walk(c, res)
	var ctl: Control = n as Control
	if ctl == null or not ctl.is_visible_in_tree():
		return
	# Legal text that must stay in its original language (licence texts and
	# component names on the credits screen) is marked in its scene.
	if ctl.has_meta(&"loc_exempt"):
		return
	var t: String = control_text(ctl)
	if t.strip_edges() == "":
		return
	res["texts"] = int(res["texts"]) + 1
	if has_devanagari(t):
		res["devanagari"] = int(res["devanagari"]) + 1
	for p: String in problems(t):
		(res["problems"] as PackedStringArray).append("%s in %s: %s" % [p, str(ctl.get_path()).get_file(), t.left(80).replace("\n", " / ")])
