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


static func palette(v: Variant) -> Dictionary:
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
