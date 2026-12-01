class_name UiTokens
extends RefCounted
## Design tokens (ui-ux-plan §5.1). Used only by ThemeFactory to generate
## themes; components never hard-code colours or sizes.

enum Variant { DARK, LIGHT, HIGH_CONTRAST }

const SPACE: Dictionary = {&"xs": 4, &"sm": 8, &"md": 12, &"lg": 16, &"xl": 24, &"xxl": 32}
const RADIUS: Dictionary = {&"sm": 4, &"md": 8, &"lg": 12}
const FONT_SIZE: Dictionary = {&"display": 40, &"title": 28, &"heading": 20, &"body": 16, &"caption": 13, &"mono": 15}
const MOTION_FAST: float = 0.12
const MOTION_NORMAL: float = 0.22

## Brand palette: IRC sign green, sign blue, marigold, terracotta.
const BRAND: Dictionary = {
	&"sign_green": Color("1f6b45"), &"sign_blue": Color("1d4f91"),
	&"marigold": Color("f2a516"), &"terracotta": Color("c4623a"),
}


## Colour-blind-safe status colours (GDD §7), from the Okabe–Ito set: ok is
## sky blue, warn yellow, error vermillion, info reddish purple. They stay
## apart for protan, deutan and tritan vision (blue/yellow axis plus
## lightness), and status is still paired with a symbol everywhere.
const COLOUR_BLIND: Dictionary = {
	Variant.DARK: {&"ok": Color("56b4e9"), &"warn": Color("f0e442"), &"error": Color("e3672a"), &"info": Color("cc79a7"),
		&"accent": Color("0f8f86")},
	Variant.LIGHT: {&"ok": Color("0072b2"), &"warn": Color("8a6d00"), &"error": Color("b5480b"), &"info": Color("9a4a7a"),
		&"accent": Color("006e68")},
	Variant.HIGH_CONTRAST: {&"ok": Color("7cd3ff"), &"warn": Color("fff35c"), &"error": Color("ff8a4c"), &"info": Color("f0a3d0")},
}


## Palette for a variant; `colour_blind` swaps in the COLOUR_BLIND status set.
static func palette(v: Variant, colour_blind: bool = false) -> Dictionary:
	var p: Dictionary = _base_palette(v)
	if colour_blind:
		p.merge(COLOUR_BLIND[v], true)
	return p


static func _base_palette(v: Variant) -> Dictionary:
	match v:
		Variant.LIGHT:
			return {
				&"bg": Color("f3f1ec"), &"surface": Color("ffffff"), &"surface_alt": Color("e8e4dc"),
				&"border": Color("c9c2b6"), &"text": Color("1d1b18"), &"text_muted": Color("5c564d"),
				&"accent": BRAND[&"sign_green"], &"accent_text": Color("ffffff"),
				&"ok": Color("2e7d32"), &"warn": Color("a86a00"), &"error": Color("b3261e"), &"info": BRAND[&"sign_blue"],
				&"focus": BRAND[&"sign_blue"], &"disabled": Color("a8a196"),
			}
		Variant.HIGH_CONTRAST:
			return {
				&"bg": Color("000000"), &"surface": Color("000000"), &"surface_alt": Color("1a1a1a"),
				&"border": Color("ffffff"), &"text": Color("ffffff"), &"text_muted": Color("e0e0e0"),
				&"accent": Color("ffd400"), &"accent_text": Color("000000"),
				&"ok": Color("5dff7a"), &"warn": Color("ffd400"), &"error": Color("ff6b6b"), &"info": Color("7cc4ff"),
				&"focus": Color("00e5ff"), &"disabled": Color("8a8a8a"),
			}
	return {
		&"bg": Color("14171b"), &"surface": Color("1e232a"), &"surface_alt": Color("272e37"),
		&"border": Color("3a4450"), &"text": Color("eef1f4"), &"text_muted": Color("a3adb8"),
		&"accent": Color("2f9e63"), &"accent_text": Color("ffffff"),
		&"ok": Color("4caf6e"), &"warn": Color("f2a516"), &"error": Color("e5534b"), &"info": Color("4f8fdc"),
		&"focus": BRAND[&"marigold"], &"disabled": Color("5d6772"),
	}
