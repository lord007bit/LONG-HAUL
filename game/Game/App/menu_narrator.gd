class_name MenuNarrator
extends Node
## Menu narration (GDD §7 "menu TTS", Stage 7 S7-E): with the accessibility
## option on, the focused control's text and every toast are spoken through
## the operating system's text-to-speech (DisplayServer.tts_*), in a voice for
## the current language (Hindi or English). Without a system voice for the
## language it stays silent. Project setting audio/general/text_to_speech is on.

static var enabled: bool = false

## The last spoken text (tests; also avoids repeating a line on refocus).
var last_text: String = ""


func _ready() -> void:
	get_viewport().gui_focus_changed.connect(_on_focus_changed)


## Voice for `lang` ("hi", "en"), or "" when the system has none.
static func voice_for(lang: String) -> String:
	var voices: PackedStringArray = DisplayServer.tts_get_voices_for_language(lang)
	return voices[0] if not voices.is_empty() else ""


## What a control is read as: its row caption (a settings line's label),
## its own text or value, and the state of a switch ("Reduce camera motion:
## On"; "Music: 80 %").
static func text_of(c: Control) -> String:
	var own: String = _own_text(c)
	if c is CheckButton or c is CheckBox:
		var state: String = LocaleService.text(&"UI_COMMON_ON" if (c as BaseButton).button_pressed else &"UI_COMMON_OFF")
		own = state if own == "" else own + ", " + state
	var caption: String = caption_of(c)
	if caption == "" or caption == own:
		return own
	return caption if own == "" else caption + ": " + own


## The caption Label of the line a control sits on: the first child of its
## HBoxContainer row, or the Label above it in a two-item VBoxContainer.
static func caption_of(c: Control) -> String:
	if c is Label:
		return ""
	var p: Node = c.get_parent()
	var first: Label = (p.get_child(0) as Label) if p != null and p.get_child_count() > 0 else null
	if first == null or first == c:
		return ""
	if p is HBoxContainer or (p is VBoxContainer and p.get_child_count() == 2):
		return first.text
	return ""


static func _own_text(c: Control) -> String:
	if c is OptionButton:
		var ob: OptionButton = c as OptionButton
		return ob.get_item_text(ob.selected) if ob.selected >= 0 else ""
	if c is Button:
		return (c as Button).text
	if c is Label:
		return (c as Label).text
	if c is Range:
		var r: Range = c as Range
		return LocaleService.text(&"UI_COMMON_PERCENT_VALUE", {"value": int(round(r.ratio * 100.0))})
	return ""


func speak(text: String) -> bool:
	var t: String = text.strip_edges()
	if not enabled or t == "":
		return false
	last_text = t
	var voice: String = voice_for(LocaleService.current_language())
	if voice == "":
		return false
	DisplayServer.tts_speak(t, voice, 70, 1.0, 1.0, 0, true)
	return true


func _on_focus_changed(c: Control) -> void:
	if c != null:
		speak(text_of(c))
