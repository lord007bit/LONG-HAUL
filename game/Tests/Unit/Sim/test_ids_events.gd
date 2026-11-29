extends GutTest
## Ids (definition slugs + deterministic instance allocation) and the SimWorld
## event log.


func test_slug_validation() -> void:
	assert_true(Ids.is_valid_slug(&"veh.sahyadri.lp1109"))
	assert_true(Ids.is_valid_slug(&"contract.000042"))
	for bad: StringName in [&"", &"veh", &"Veh.x", &"veh..x", &"veh.x-y", &"1veh.x", &"veh.x."]:
		assert_false(Ids.is_valid_slug(bad), "rejects '%s'" % bad)


func test_allocation_is_sequential_per_kind() -> void:
	var ids: Ids = Ids.new()
	assert_eq(ids.allocate(&"contract"), &"contract.000001")
	assert_eq(ids.allocate(&"contract"), &"contract.000002")
	assert_eq(ids.allocate(&"driver"), &"driver.000001")
	assert_eq(ids.peek_next(&"contract"), 3)
	assert_eq(Ids.kind_of(&"contract.000002"), &"contract")
	assert_eq(ids.allocate(&"Bad Kind"), &"", "invalid kind rejected")


func test_allocator_survives_world_save_load() -> void:
	var w: SimWorld = SimWorld.new(7)
	w.ids.allocate(&"contract")
	w.ids.allocate(&"contract")
	var restored: SimWorld = SimWorld.deserialize(JSON.parse_string(JSON.stringify(w.serialize())) as Dictionary)
	assert_eq(restored.ids.allocate(&"contract"), &"contract.000003", "no ID reuse after load")
	assert_eq(w.state_hash(), SimWorld.deserialize(w.serialize()).state_hash())


func test_old_saves_without_ids_load() -> void:
	var data: Dictionary = SimWorld.new(1).serialize()
	data.erase("ids")
	var w: SimWorld = SimWorld.deserialize(data)
	assert_eq(w.ids.allocate(&"contract"), &"contract.000001")


func test_event_log_records_and_is_bounded() -> void:
	var w: SimWorld = SimWorld.new(1, 0)
	var produced: Array[SimEvent] = w.tick(SimClock.SECONDS_PER_DAY)
	assert_eq(produced.size(), 1)
	assert_eq(produced[0].type, &"day_changed")
	assert_eq(w.event_log.back(), produced[0])
	assert_true(produced[0].payload.is_read_only(), "events are immutable")
	for i: int in 600:
		w.tick(SimClock.SECONDS_PER_DAY)
	assert_eq(w.event_log.size(), 500, "bounded")
