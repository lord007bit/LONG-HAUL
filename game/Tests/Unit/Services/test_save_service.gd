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
