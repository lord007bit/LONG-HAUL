extends GutTest
## Money arithmetic (integer paise) and Indian formatting (lakh/crore).


func test_rupees_to_paise() -> void:
	assert_eq(Money.rupees(1), 100)
	assert_eq(Money.rupees(380000), 38000000)


func test_mul_ratio_rounds_half_away_from_zero() -> void:
	assert_eq(Money.mul_ratio(5, 1, 2), 3, "2.5 -> 3")
	assert_eq(Money.mul_ratio(-5, 1, 2), -3, "-2.5 -> -3")
	assert_eq(Money.mul_ratio(4, 1, 3), 1, "1.33 -> 1")
	assert_eq(Money.mul_ratio(5, -1, 2), -3, "negative denominator sign")
	# ₹97.83/L × 47 L = ₹4,598.01
	assert_eq(Money.mul_ratio(Money.rupees(47), 9783, 100), 459801)


func test_apply_bp() -> void:
	assert_eq(Money.apply_bp(Money.rupees(1000), 1800), Money.rupees(180), "18% GST-style rate")
	assert_eq(Money.apply_bp(333, 5000), 167)


func test_split_sums_exactly() -> void:
	for case: Array in [[1000, 3], [-1000, 3], [1, 7], [Money.rupees(380000), 36], [0, 4]]:
		var parts: Array[int] = Money.split(case[0], case[1])
		var total: int = 0
		for p: int in parts:
			total += p
		assert_eq(total, case[0], "split %s/%s" % case)
		assert_eq(parts.size(), case[1])
		assert_lte(parts.max() - parts.min(), 1, "parts differ by at most one paisa")


func test_group_indian() -> void:
	assert_eq(InrFormat.group_indian("0"), "0")
	assert_eq(InrFormat.group_indian("999"), "999")
	assert_eq(InrFormat.group_indian("1000"), "1,000")
	assert_eq(InrFormat.group_indian("100000"), "1,00,000")
	assert_eq(InrFormat.group_indian("12345678"), "1,23,45,678")
	assert_eq(InrFormat.group_indian("1234567890"), "1,23,45,67,890")


func test_full_format() -> void:
	assert_eq(InrFormat.full(Money.rupees(125000)), "₹1,25,000")
	assert_eq(InrFormat.full(-Money.rupees(9783)), "-₹9,783")
	assert_eq(InrFormat.full(123456789, true), "₹12,34,567.89")
	assert_eq(InrFormat.full(50), "₹1", "50 paise rounds up")
	assert_eq(InrFormat.full(49), "₹0")
	assert_eq(InrFormat.full(0), "₹0")


func test_compact_format() -> void:
	assert_eq(InrFormat.compact(Money.rupees(99999), "lakh", "crore"), "₹99,999", "below one lakh: full")
	assert_eq(InrFormat.compact(Money.rupees(100000), "lakh", "crore"), "₹1.00 lakh")
	assert_eq(InrFormat.compact(Money.rupees(380000), "lakh", "crore"), "₹3.80 lakh")
	assert_eq(InrFormat.compact(Money.rupees(425000), "lakh", "crore"), "₹4.25 lakh")
	assert_eq(InrFormat.compact(Money.rupees(13000000), "lakh", "crore"), "₹1.30 crore")
	assert_eq(InrFormat.compact(-Money.rupees(250000), "lakh", "crore"), "-₹2.50 lakh")
	assert_eq(InrFormat.compact(Money.rupees(9999999), "lakh", "crore"), "₹1.00 crore", "99.99999 lakh rounds into crore")
	assert_eq(InrFormat.compact(Money.rupees(1500000000), "lakh", "crore"), "₹150.00 crore")


func test_formatting_does_not_change_amount() -> void:
	var p: int = 12345678
	InrFormat.full(p)
	InrFormat.compact(p, "L", "Cr")
	assert_eq(p, 12345678)


# --- Game date/time formatting (GameTimeFormat; ui-ux-plan §6) ---------------
func test_day_time_args() -> void:
	assert_eq(GameTimeFormat.day_time_args(0), {"day": 1, "time": "00:00"})
	var t: int = 2 * SimClock.SECONDS_PER_DAY + 6 * SimClock.SECONDS_PER_HOUR + 5 * 60 + 59
	assert_eq(GameTimeFormat.day_time_args(t), {"day": 3, "time": "06:05"}, "seconds truncate, day is 1-based")
	assert_eq(GameTimeFormat.day_time_args(SimClock.SECONDS_PER_DAY - 1), {"day": 1, "time": "23:59"})
	assert_eq(GameTimeFormat.day_time_args(-50), {"day": 1, "time": "00:00"}, "negative clamps")


func test_duration_args() -> void:
	assert_eq(GameTimeFormat.duration_args(0), {"hours": 0, "minutes": 0})
	assert_eq(GameTimeFormat.duration_args(200), {"hours": 3, "minutes": 20})
	assert_eq(GameTimeFormat.duration_args(30 * 60 + 1), {"hours": 30, "minutes": 1}, "hours not wrapped")
	assert_eq(GameTimeFormat.duration_args(-5), {"hours": 0, "minutes": 0})


func test_day_time_renders_through_string_id() -> void:
	var text: String = LocaleService.text(&"FMT_DAY_TIME", GameTimeFormat.day_time_args(4 * SimClock.SECONDS_PER_HOUR + 30 * 60))
	assert_eq(text, "Day 1, 04:30")
