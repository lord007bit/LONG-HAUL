extends GutTest
## SaveService A/B slots: flip, sequence, corrupt-slot fallback, listing.

var _root: String


func before_each() -> void:
	_root = "user://test_saves_%d" % Time.get_ticks_usec()
	SaveService.root_dir = _root


func after_each() -> void:
	for c: String in SaveService.list_careers():
		SaveService.delete_career(c)
	DirAccess.remove_absolute(_root)
	SaveService.root_dir = SaveService.ROOT


func _world(days: int) -> SimWorld:
	var w: SimWorld = SimWorld.new(11)
	LedgerFixture.populate(w, days)
	return w


func test_alternates_slots_and_loads_newest() -> void:
	assert_eq(SaveService.save_world("c1", _world(1)), OK)
	assert_eq(SaveService.newest_valid_slot("c1"), "A")
	var w2: SimWorld = _world(3)
	assert_eq(SaveService.save_world("c1", w2), OK)
	assert_eq(SaveService.newest_valid_slot("c1"), "B")
	assert_eq(SaveService.load_world("c1").state_hash(), w2.state_hash())
	assert_eq(SaveService.save_world("c1", _world(4)), OK)
	assert_eq(SaveService.newest_valid_slot("c1"), "A", "third save flips back to A")
	assert_eq(int(SaveService.career_meta("c1")["sequence"]), 3)


func test_corrupt_newest_falls_back_to_previous() -> void:
	var w1: SimWorld = _world(2)
	SaveService.save_world("c2", w1)
	SaveService.save_world("c2", _world(5))
	# Corrupt slot B (newest) by overwriting it with garbage.
	var f: FileAccess = FileAccess.open(SaveService.slot_path("c2", "B"), FileAccess.WRITE)
	f.store_string("garbage")
	f.close()
	assert_eq(SaveService.newest_valid_slot("c2"), "A")
	assert_eq(SaveService.load_world("c2").state_hash(), w1.state_hash())
	# The next save must overwrite the corrupt slot, not the good one.
	SaveService.save_world("c2", _world(6))
	assert_eq(SaveService.newest_valid_slot("c2"), "B")


func test_list_and_missing() -> void:
	assert_eq(SaveService.list_careers().size(), 0)
	assert_null(SaveService.load_world("nobody"))
	SaveService.save_world("alpha", _world(1))
	SaveService.save_world("beta", _world(1))
	var list: PackedStringArray = SaveService.list_careers()
	assert_has(list, "alpha")
	assert_has(list, "beta")


func test_career_ids_count_up_and_skip_used_folders() -> void:
	assert_eq(SaveService.next_career_id(), "career-1")
	SaveService.save_world("career-1", _world(1))
	assert_eq(SaveService.next_career_id(), "career-2")
	SaveService.save_world("career-2", _world(1))
	SaveService.delete_career("career-1")
	assert_eq(SaveService.next_career_id(), "career-1", "a deleted career's number is free again")
	assert_eq(SaveService.career_number("career-12"), 12)
	assert_eq(SaveService.career_number("c1"), 0)
	assert_eq(SaveService.career_number("career-x"), 0)


func test_save_active_needs_a_career() -> void:
	var keep_world: SimWorld = SimHost.world
	var keep_id: String = SimHost.career_id
	SimHost.world = _world(2)
	SimHost.career_id = ""
	assert_eq(SaveService.save_active(), ERR_UNAVAILABLE, "a world without a career id is never saved")
	SimHost.career_id = "career-7"
	assert_eq(SaveService.save_active(&"timer"), OK)
	var meta: Dictionary = SaveService.career_meta("career-7")
	assert_eq(String(meta["reason"]), "timer")
	assert_gt(int(meta["saved_unix"]), 0)
	assert_eq(SaveService.load_world("career-7").state_hash(), SimHost.world.state_hash())
	SimHost.world = keep_world
	SimHost.career_id = keep_id


func test_latest_career_is_the_newest_save() -> void:
	assert_eq(SaveService.latest_career(), "", "none yet")
	SaveService.save_world("career-1", _world(1), {"saved_unix": 2000})
	SaveService.save_world("career-2", _world(1), {"saved_unix": 1000})
	assert_eq(SaveService.latest_career(), "career-1", "newest save time wins")
	SaveService.save_world("career-2", _world(2), {"saved_unix": 3000})
	assert_eq(SaveService.latest_career(), "career-2")
