extends GutTest


func test_clock_advance_and_fields() -> void:
	var c: SimClock = SimClock.new()
	c.advance(SimClock.SECONDS_PER_DAY + 5 * SimClock.SECONDS_PER_HOUR + 30 * 60)
	assert_eq(c.day(), 1)
	assert_eq(c.hour_of_day(), 5)
	assert_eq(c.minute_of_hour(), 30)


func test_clock_ignores_negative_advance() -> void:
	var c: SimClock = SimClock.new(100)
	c.advance(-50)
	assert_eq(c.game_seconds, 100)
	assert_push_error("negative step")


func test_clock_serialize_roundtrip() -> void:
	var c: SimClock = SimClock.new(987654)
	assert_eq(SimClock.deserialize(c.serialize()).game_seconds, 987654)


func test_rng_same_seed_same_sequence() -> void:
	var a: SimRng = SimRng.new(&"x", 42)
	var b: SimRng = SimRng.new(&"x", 42)
	for i: int in 100:
		assert_eq(a.next_int(0, 1000000), b.next_int(0, 1000000))


func test_rng_resume_from_serialized_state() -> void:
	var a: SimRng = SimRng.new(&"x", 7)
	for i: int in 10:
		a.next_int(0, 100)
	var b: SimRng = SimRng.deserialize(a.serialize())
	for i: int in 50:
		assert_eq(a.next_int(0, 1 << 30), b.next_int(0, 1 << 30))


func test_rng_streams_are_independent() -> void:
	var s1: SimRngSet = SimRngSet.new(99)
	var s2: SimRngSet = SimRngSet.new(99)
	# Drawing from one stream must not shift another stream.
	for i: int in 25:
		s1.stream(&"weather").next_int(0, 100)
	assert_eq(s1.stream(&"contracts").next_int(0, 1 << 30), s2.stream(&"contracts").next_int(0, 1 << 30))
	assert_ne(SimRngSet.derive_seed(99, &"contracts"), SimRngSet.derive_seed(99, &"weather"))


func test_rng_chance_bp_bounds() -> void:
	var r: SimRng = SimRng.new(&"c", 1)
	for i: int in 200:
		assert_false(r.chance_bp(0))
		assert_true(r.chance_bp(10000))
