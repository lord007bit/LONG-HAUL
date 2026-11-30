extends Node
## Autoload "LocaleService" (localization-architecture §4). The only place that
## turns String IDs + typed args into display text. Also owns language
## switching and the developer pseudo-locale.

signal language_changed(code: String)

const SOURCE_LOCALE: String = "en"
## Locale code used for the runtime pseudo-locale (dev only; never shipped as a
## player option). Esperanto: a real, left-to-right code we will never ship, so
## pseudo text exercises LTR layout exactly like English and Hindi.
const PSEUDO_LOCALE: String = "eo"
const KEY_PATTERN: String = "^[A-Z][A-Z0-9]*(_[A-Z0-9]+)+$"

## Hindi (Stage L): Devanagari needs more room between lines than Latin
## (matras above the headline, conjuncts below the baseline), so Label and
## RichTextLabel line spacing grows by this many pixels while Hindi is active.
const DEVANAGARI_EXTRA_LINE_SPACING: int = 3
const LINE_SPACING_BASE: int = 3

## Locales with a complete column (loc_lint enforces 100 % coverage, no stale
## or broken Hindi). The order is the order in Settings > Language.
var available_languages: PackedStringArray = PackedStringArray(["en", "hi"])
var missing_keys: Dictionary = {}
var _key_regex: RegEx = RegEx.new()
var _pseudo: Translation = null
var _pseudo_expansion: float = 0.4


func _ready() -> void:
	_key_regex.compile(KEY_PATTERN)
	TranslationServer.set_locale(SOURCE_LOCALE)


func is_key(value: String) -> bool:
	return _key_regex.search(value) != null


## tr() + typed-argument resolution + named placeholder formatting.
## args values may be: int/String (inserted as-is), StringName (nested key),
## or a Dictionary {"money": paise} / {"money_compact": paise} / {"int": n} /
## {"decimal": x, "places": n} (fixed decimals; default 1) /
## {"key": StringName, "args": {...}} (a nested key with its own arguments) /
## {"person": "Santosh Patil"} (a stored Latin name, shown via person_name()).
func text(key: StringName, args: Dictionary = {}) -> String:
	var raw: String = TranslationServer.translate(key)
	if raw == String(key):
		missing_keys[key] = true
		if OS.is_debug_build():
			push_warning("LocaleService: missing key %s" % key)
	if args.is_empty():
		return raw
	var resolved: Dictionary = {}
	for k: Variant in args.keys():
		resolved[k] = resolve_arg(args[k])
	var out: String = raw.format(resolved)
	if OS.is_debug_build() and out.find("{") != -1:
		var unresolved: RegEx = RegEx.create_from_string("\\{[a-z_][a-z0-9_]*\\}")
		if unresolved.search(out) != null:
			push_warning("LocaleService: unresolved placeholder in %s" % key)
	return out


func resolve_arg(v: Variant) -> String:
	match typeof(v):
		TYPE_STRING_NAME:
			return TranslationServer.translate(v)
		TYPE_DICTIONARY:
			var d: Dictionary = v
			if d.has("money"):
				return money(int(d["money"]))
			if d.has("money_compact"):
				return money_compact(int(d["money_compact"]))
			if d.has("int"):
				return str(int(d["int"]))
			if d.has("decimal"):
				return String.num(float(d["decimal"]), int(d.get("places", 1))).pad_decimals(int(d.get("places", 1)))
			if d.has("key"):
				return text(StringName(d["key"]), d.get("args", {}))
			if d.has("person"):
				return person_name(String(d["person"]))
	return str(v)


## A person's stored (Latin) name in the current language: each space-separated
## part is looked up as NAME_<PART> (generated-driver pools and story drivers;
## loc_lint keeps the family complete). Parts without a row, such as a name the
## player typed, are shown as written and are not reported as missing keys.
func person_name(latin: String) -> String:
	var parts: PackedStringArray = latin.split(" ", false)
	for i: int in parts.size():
		var key: StringName = StringName("NAME_" + parts[i].to_upper())
		var shown: String = TranslationServer.translate(key)
		if shown != String(key):
			parts[i] = shown
	return " ".join(parts)


func money(paise: int, show_paise: bool = false) -> String:
	return InrFormat.full(paise, show_paise)


func money_compact(paise: int) -> String:
	return InrFormat.compact(paise, TranslationServer.translate(&"FMT_LAKH_SUFFIX"), TranslationServer.translate(&"FMT_CRORE_SUFFIX"))


func current_language() -> String:
	return TranslationServer.get_locale()


## Switches language live (no restart). Returns false for unknown codes.
## SettingsService persists the choice.
func set_language(code: String) -> bool:
	if code == "pseudo":
		enable_pseudo_locale()
		return true
	if not available_languages.has(code):
		return false
	TranslationServer.set_locale(code)
	apply_script_metrics(code)
	language_changed.emit(code)
	return true


## Line spacing for the script of `code` on the project theme (every screen
## uses it; see localization-architecture section 8).
## `theme` defaults to the project theme (long_haul_theme.tres, which main.tscn's
## screen host also uses, so it is the same cached instance).
func apply_script_metrics(code: String, theme: Theme = null) -> void:
	if theme == null:
		theme = ThemeDB.get_project_theme()
	if theme == null:
		return
	var extra: int = DEVANAGARI_EXTRA_LINE_SPACING if code == "hi" else 0
	theme.set_constant(&"line_spacing", &"Label", LINE_SPACING_BASE + extra)
	theme.set_constant(&"line_separation", &"RichTextLabel", extra)


## The language for a first launch: Hindi when the operating system's language
## is Hindi, English otherwise.
func default_language() -> String:
	return default_language_for(OS.get_locale_language())


## default_language() for a given OS language code ("hi", "mr", "en", "").
func default_language_for(os_lang: String) -> String:
	return os_lang if available_languages.has(os_lang) else SOURCE_LOCALE


## Builds the pseudo-locale in memory from the English translation, protecting
## {placeholders}, BBCode tags and \n (localization-architecture §7).
func enable_pseudo_locale(expansion: float = 0.4) -> void:
	_pseudo_expansion = expansion
	var sources: Array[Translation] = TranslationServer.find_translations(SOURCE_LOCALE, true)
	if sources.is_empty():
		push_error("LocaleService: no English translation loaded")
		return
	if _pseudo != null:
		TranslationServer.remove_translation(_pseudo)
	_pseudo = Translation.new()
	_pseudo.locale = PSEUDO_LOCALE
	apply_script_metrics(SOURCE_LOCALE)
	# Merge every English table (MasterText + WorldText) into one pseudo table.
	for source: Translation in sources:
		for msg: StringName in source.get_message_list():
			_pseudo.add_message(msg, pseudo_text(String(source.get_message(msg)), expansion))
	TranslationServer.add_translation(_pseudo)
	TranslationServer.set_locale(PSEUDO_LOCALE)
	language_changed.emit("pseudo")


func is_pseudo_active() -> bool:
	return _pseudo != null and TranslationServer.get_locale() == TranslationServer.standardize_locale(PSEUDO_LOCALE)


const _ACCENTS: Dictionary = {
	"a": "á", "e": "é", "i": "í", "o": "ó", "u": "ú", "c": "ç", "n": "ñ", "y": "ý",
	"A": "Á", "E": "É", "I": "Í", "O": "Ó", "U": "Ú", "C": "Ç", "N": "Ñ", "Y": "Ý",
}


## Accents letters, pads by `expansion`, wraps in ⟦ ⟧, and leaves protected
## tokens ({name}, [tags], \n) byte-identical.
static func pseudo_text(source: String, expansion: float = 0.4) -> String:
	var token_re: RegEx = RegEx.create_from_string("(\\{[a-zA-Z_][a-zA-Z0-9_:]*\\}|\\[/?[a-z_]+(=[^\\]]*)?\\]|\\n)")
	var out: String = ""
	var pos: int = 0
	var letters: int = 0
	for m: RegExMatch in token_re.search_all(source):
		var chunk: String = source.substr(pos, m.get_start() - pos)
		out += _accent(chunk)
		letters += chunk.length()
		out += m.get_string()
		pos = m.get_end()
	var tail: String = source.substr(pos)
	out += _accent(tail)
	letters += tail.length()
	var pad: int = int(ceil(letters * expansion))
	return "⟦" + out + " " + "~".repeat(pad) + "⟧"


static func _accent(s: String) -> String:
	var r: String = ""
	for ch: String in s:
		r += _ACCENTS.get(ch, ch)
	return r
