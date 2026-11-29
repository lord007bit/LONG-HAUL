class_name InrFormat
extends RefCounted
## Indian-rupee display formatting, deliberately separate from all money
## calculation (directive: formatting must not live in calculation code).
## Pure: suffix words are passed in by the caller (LocaleService supplies the
## translated FMT_LAKH_SUFFIX / FMT_CRORE_SUFFIX), so Sim/ never calls tr().

const RUPEE: String = "₹"
const MINUS: String = "-"
const LAKH_PAISE: int = 100000 * 100
const CRORE_PAISE: int = 10000000 * 100


## Groups an unsigned digit string the Indian way: last 3 digits, then pairs.
static func group_indian(digits: String) -> String:
	if digits.length() <= 3:
		return digits
	var out: String = digits.substr(digits.length() - 3)
	var rest: String = digits.substr(0, digits.length() - 3)
	while rest.length() > 2:
		out = rest.substr(rest.length() - 2) + "," + out
		rest = rest.substr(0, rest.length() - 2)
	if not rest.is_empty():
		out = rest + "," + out
	return out


## Full amount: 123456700 paise -> "₹12,34,567"; with show_paise -> "₹12,34,567.00".
## Without show_paise, paise are rounded half away from zero to whole rupees.
static func full(paise: int, show_paise: bool = false) -> String:
	var negative: bool = paise < 0
	var a: int = absi(paise)
	var text: String
	if show_paise:
		text = group_indian(str(a / 100)) + "." + ("%02d" % (a % 100))
	else:
		text = group_indian(str((a + 50) / 100))
	return (MINUS if negative else "") + RUPEE + text


## Compact amount for cards and HUD: "₹4.25 lakh", "₹1.30 crore"; amounts below
## one lakh fall back to full(). Two decimals, rounded half away from zero.
static func compact(paise: int, lakh_suffix: String, crore_suffix: String) -> String:
	var negative: bool = paise < 0
	var a: int = absi(paise)
	var unit: int
	var suffix: String
	if a >= CRORE_PAISE:
		unit = CRORE_PAISE
		suffix = crore_suffix
	elif a >= LAKH_PAISE:
		unit = LAKH_PAISE
		suffix = lakh_suffix
	else:
		return full(paise)
	var hundredths: int = (a * 100 + unit / 2) / unit
	# Rounding can carry a lakh value up to 100.00 lakh; show it as crore instead.
	if unit == LAKH_PAISE and hundredths >= 10000:
		return "%s%s1.00 %s" % [MINUS if negative else "", RUPEE, crore_suffix]
	var whole: int = hundredths / 100
	var frac: int = hundredths % 100
	return "%s%s%s.%02d %s" % [MINUS if negative else "", RUPEE, group_indian(str(whole)), frac, suffix]
