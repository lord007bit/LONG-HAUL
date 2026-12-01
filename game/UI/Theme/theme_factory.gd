class_name ThemeFactory
extends RefCounted
## Builds the single LONG HAUL Theme with type variations (ui-ux-plan §5.1).
## tools/godot/gen_theme.gd saves the dark variant to long_haul_theme.tres,
## which project.godot uses as gui/theme/custom; light and high-contrast are
## built at runtime from the same tokens.

const THEME_PATH: String = "res://UI/Theme/long_haul_theme.tres"
const FONT_LATIN: String = "res://Assets/Fonts/NotoSans-Variable.ttf"
const FONT_DEVANAGARI: String = "res://Assets/Fonts/NotoSansDevanagari-Variable.ttf"
## Arrows (U+2190-21FF) subset of Noto Sans Math: "{from} → {to}" and before /
## after values; neither Noto Sans nor Noto Sans Devanagari has them (Stage L
## glyph coverage, test_locale_settings).
const FONT_SYMBOLS: String = "res://Assets/Fonts/NotoSansMath-Arrows.ttf"

const VARIATIONS: PackedStringArray = [
	"PanelCard", "PanelInset", "PanelHud", "ButtonPrimary", "ButtonSecondary", "ButtonGhost", "ButtonDanger",
	"LabelTitle", "LabelHeading", "LabelCaption", "LabelMoney", "LabelMoneyNegative",
	"BadgeOk", "BadgeWarn", "BadgeError", "BadgeInfo", "InputField", "ScreenMargin",
]


static var _world_font: Font = null


## Font for diegetic world text (sign Label3Ds, decision D-13): the same Noto
## Sans + Noto Sans Devanagari fallback chain as the UI, so Hindi (Stage L)
## and other Devanagari text shapes correctly (HarfBuzz via TextServer
## Advanced) without per-sign font setup. Shared, built once.
static func world_text_font() -> Font:
	if _world_font == null:
		_world_font = build_font()
	return _world_font


static func build_font() -> Font:
	var latin: FontFile = load(FONT_LATIN)
	var deva: FontFile = load(FONT_DEVANAGARI)
	if latin == null:
		return ThemeDB.fallback_font
	var fv: FontVariation = FontVariation.new()
	fv.base_font = latin
	var fb: Array[Font] = []
	for path: String in [FONT_DEVANAGARI, FONT_SYMBOLS]:
		var f: FontFile = deva if path == FONT_DEVANAGARI else load(path)
		if f != null:
			fb.append(f)
	fv.fallbacks = fb
	return fv


static func _box(bg: Color, border: Color, radius: int, border_w: int = 1, pad: int = 8) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.6
	sb.content_margin_bottom = pad * 0.6
	return sb


static func build(variant: UiTokens.Variant = UiTokens.Variant.DARK, colour_blind: bool = false) -> Theme:
	var c: Dictionary = UiTokens.palette(variant, colour_blind)
	var t: Theme = Theme.new()
	t.default_font = build_font()
	t.default_font_size = UiTokens.FONT_SIZE[&"body"]
	var r: int = UiTokens.RADIUS[&"md"]
	var focus_w: int = 3 if variant == UiTokens.Variant.HIGH_CONTRAST else 2

	# Base panels
	t.set_stylebox("panel", "Panel", _box(c[&"surface"], c[&"border"], r))
	t.set_stylebox("panel", "PanelContainer", _box(c[&"surface"], c[&"border"], r))
	t.set_type_variation("PanelCard", "PanelContainer")
	t.set_stylebox("panel", "PanelCard", _box(c[&"surface"], c[&"border"], UiTokens.RADIUS[&"lg"], 1, UiTokens.SPACE[&"lg"]))
	t.set_type_variation("PanelInset", "PanelContainer")
	t.set_stylebox("panel", "PanelInset", _box(c[&"surface_alt"], c[&"border"], r, 0, UiTokens.SPACE[&"md"]))
	t.set_type_variation("PanelHud", "PanelContainer")
	var hud_bg: Color = c[&"bg"]
	hud_bg.a = 0.78
	t.set_stylebox("panel", "PanelHud", _box(hud_bg, c[&"border"], r, 0, UiTokens.SPACE[&"md"]))

	# Labels
	t.set_color("font_color", "Label", c[&"text"])
	for v: String in ["LabelTitle", "LabelHeading", "LabelCaption", "LabelMoney", "LabelMoneyNegative"]:
		t.set_type_variation(v, "Label")
	t.set_font_size("font_size", "LabelTitle", UiTokens.FONT_SIZE[&"title"])
	t.set_font_size("font_size", "LabelHeading", UiTokens.FONT_SIZE[&"heading"])
	t.set_font_size("font_size", "LabelCaption", UiTokens.FONT_SIZE[&"caption"])
	t.set_color("font_color", "LabelCaption", c[&"text_muted"])
	t.set_color("font_color", "LabelMoney", c[&"ok"])
	t.set_color("font_color", "LabelMoneyNegative", c[&"error"])

	# Buttons: one stylebox per state + visible focus ring
	var btn_states: Dictionary = {
		"Button": [c[&"surface_alt"], c[&"text"]],
		"ButtonPrimary": [c[&"accent"], c[&"accent_text"]],
		"ButtonSecondary": [c[&"surface_alt"], c[&"text"]],
		"ButtonGhost": [Color(0, 0, 0, 0), c[&"text"]],
		"ButtonDanger": [c[&"error"], c[&"accent_text"]],
	}
	for type_name: String in btn_states.keys():
		if type_name != "Button":
			t.set_type_variation(type_name, "Button")
		var base: Color = btn_states[type_name][0]
		var fg: Color = btn_states[type_name][1]
		t.set_stylebox("normal", type_name, _box(base, c[&"border"], r, 1, UiTokens.SPACE[&"md"]))
		t.set_stylebox("hover", type_name, _box(base.lightened(0.12), c[&"border"], r, 1, UiTokens.SPACE[&"md"]))
		t.set_stylebox("pressed", type_name, _box(base.darkened(0.15), c[&"border"], r, 1, UiTokens.SPACE[&"md"]))
		t.set_stylebox("disabled", type_name, _box(base.darkened(0.3), c[&"disabled"], r, 1, UiTokens.SPACE[&"md"]))
		var focus: StyleBoxFlat = _box(Color(0, 0, 0, 0), c[&"focus"], r, focus_w, UiTokens.SPACE[&"md"])
		focus.draw_center = false
		t.set_stylebox("focus", type_name, focus)
		t.set_color("font_color", type_name, fg)
		t.set_color("font_hover_color", type_name, fg)
		t.set_color("font_pressed_color", type_name, fg)
		t.set_color("font_focus_color", type_name, fg)
		t.set_color("font_disabled_color", type_name, c[&"disabled"])

	# Badges (PanelContainer variations; shape glyph is added by StatusBadge)
	for pair: Array in [["BadgeOk", c[&"ok"]], ["BadgeWarn", c[&"warn"]], ["BadgeError", c[&"error"]], ["BadgeInfo", c[&"info"]]]:
		t.set_type_variation(pair[0], "PanelContainer")
		var col: Color = pair[1]
		var bg: Color = col
		bg.a = 0.22
		t.set_stylebox("panel", pair[0], _box(bg, col, UiTokens.RADIUS[&"sm"], 1, UiTokens.SPACE[&"sm"]))

	# Inputs
	t.set_type_variation("InputField", "LineEdit")
	for type_name: String in ["LineEdit", "InputField"]:
		t.set_stylebox("normal", type_name, _box(c[&"surface_alt"], c[&"border"], r))
		var f: StyleBoxFlat = _box(c[&"surface_alt"], c[&"focus"], r, focus_w)
		t.set_stylebox("focus", type_name, f)
		t.set_color("font_color", type_name, c[&"text"])
		t.set_color("font_placeholder_color", type_name, c[&"text_muted"])

	# Progress bars
	t.set_stylebox("background", "ProgressBar", _box(c[&"surface_alt"], c[&"border"], UiTokens.RADIUS[&"sm"], 0, 0))
	t.set_stylebox("fill", "ProgressBar", _box(c[&"accent"], c[&"accent"], UiTokens.RADIUS[&"sm"], 0, 0))
	t.set_color("font_color", "ProgressBar", c[&"text"])

	# Dropdowns, tabs, scroll, tooltip
	t.set_stylebox("normal", "OptionButton", _box(c[&"surface_alt"], c[&"border"], r, 1, UiTokens.SPACE[&"md"]))
	t.set_stylebox("focus", "OptionButton", _box(Color(0, 0, 0, 0), c[&"focus"], r, focus_w))
	t.set_color("font_color", "OptionButton", c[&"text"])
	t.set_stylebox("panel", "TooltipPanel", _box(c[&"surface_alt"], c[&"border"], UiTokens.RADIUS[&"sm"]))
	t.set_color("font_color", "TooltipLabel", c[&"text"])
	t.set_stylebox("panel", "PopupMenu", _box(c[&"surface"], c[&"border"], r))
	t.set_color("font_color", "PopupMenu", c[&"text"])

	# Screen safe margins (screen scenes set theme_type_variation = ScreenMargin)
	t.set_type_variation("ScreenMargin", "MarginContainer")
	for side: String in ["left", "right", "top", "bottom"]:
		t.set_constant("margin_" + side, "ScreenMargin", UiTokens.SPACE[&"xl"])

	# Palette also exposed as theme colours so _draw() components stay themed.
	for k: StringName in c.keys():
		t.set_color(String(k), "LongHaul", c[k])
	return t


## Looks up a palette colour from the theme in effect for `control`.
static func color(control: Control, name: StringName) -> Color:
	if control.has_theme_color(String(name), "LongHaul"):
		return control.get_theme_color(String(name), "LongHaul")
	return UiTokens.palette(UiTokens.Variant.DARK).get(name, Color.MAGENTA)
