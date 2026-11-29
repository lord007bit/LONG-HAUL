class_name Money
extends RefCounted
## Integer money arithmetic in paise (1 rupee = 100 paise). No floats ever touch
## a ledger amount. Rounding is explicit: half away from zero.

const PAISE_PER_RUPEE: int = 100


static func rupees(amount_rupees: int) -> int:
	return amount_rupees * PAISE_PER_RUPEE


## Multiplies an amount by a rational factor numerator/denominator with
## half-away-from-zero rounding, e.g. a rate of 3.78 paise-per-unit is (378, 100).
static func mul_ratio(paise: int, numerator: int, denominator: int) -> int:
	assert(denominator != 0)
	var product: int = paise * numerator
	var negative: bool = (product < 0) != (denominator < 0)
	var a: int = absi(product)
	var d: int = absi(denominator)
	var q: int = (a + d / 2) / d
	return -q if negative else q


## Applies a percentage expressed in basis points (10,000 = 100%).
static func apply_bp(paise: int, basis_points: int) -> int:
	return mul_ratio(paise, basis_points, 10000)


## Splits an amount into n parts that sum exactly to the original (remainder
## paise go to the first parts), used for EMIs and shared costs.
static func split(paise: int, parts: int) -> Array[int]:
	assert(parts > 0)
	var out: Array[int] = []
	var base: int = paise / parts
	var rem: int = paise - base * parts
	for i: int in parts:
		var extra: int = 0
		if rem > 0 and i < rem:
			extra = 1
		elif rem < 0 and i < -rem:
			extra = -1
		out.append(base + extra)
	return out
