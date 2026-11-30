class_name LocLabel3D
extends Label3D
## World text (signs, painted names) that follows a live language switch
## (Stage L): `text_source` returns the display text and runs again on every
## NOTIFICATION_TRANSLATION_CHANGED, so a sign built in English reads Hindi as
## soon as the player switches, without waiting for its tile to stream again.
## Label3D's own auto-translation is off: the text is already resolved.

var text_source: Callable = Callable()


func _init() -> void:
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and text_source.is_valid():
		text = String(text_source.call())
