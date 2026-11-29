extends GutTest
## World source data + MacroRelief: the committed macro_relief.bin must equal
## a fresh regeneration from the JSON (D-6/D-10: regenerate + cache).


func test_world_data_loads_without_errors() -> void:
	var d: WorldData = WorldData.load_from(WorldData.DIR)
	assert_eq(d.errors, PackedStringArray(), "world JSON is consistent")
	assert_gt(d.places.size(), 100, "places loaded")
	for r: StringName in WorldData.REGIONS:
		var n: int = 0
		for id: StringName in d.place_order:
			if d.places[id]["region"] == r and d.is_settlement(id):
				n += 1
		assert_gt(n, 2, "region %s has settlements" % r)


func test_projection_roundtrip_and_scale() -> void:
	var p: GeoProjection = WorldData.shared().projection
	var g: Vector2 = p.to_game(18.18, 76.04)
	var back: Vector2 = p.to_geo(g)
	assert_almost_eq(back.x, 18.18, 1e-6)
	assert_almost_eq(back.y, 76.04, 1e-6)
	# Dharashiv -> Solapur is ~62 km great-circle; at 1:20 that is ~3.1 km.
	var a: Vector2 = p.to_game(18.18, 76.04)
	var b: Vector2 = p.to_game(17.66, 75.91)
	assert_almost_eq(a.distance_to(b), 59000.0 / 20.0, 400.0)


func test_committed_relief_matches_regeneration() -> void:
	var fresh: PackedByteArray = MacroRelief.generate(WorldData.load_from(WorldData.DIR)).to_bytes()
	var committed: PackedByteArray = FileAccess.get_file_as_bytes(MacroRelief.BIN_PATH)
	assert_eq(committed.size(), fresh.size(), "same size")
	assert_eq(committed.hex_encode().sha256_text(), fresh.hex_encode().sha256_text(),
		"macro_relief.bin is up to date (run tools/world/build_relief.gd)")


func test_relief_shape() -> void:
	var m: MacroRelief = MacroRelief.shared()
	var d: WorldData = WorldData.shared()
	var mumbai: Vector2 = d.places[&"mumbai"]["pos"]
	var lonavala: Vector2 = d.places[&"lonavala"]["pos"]
	var dharashiv: Vector2 = d.places[&"dharashiv"]["pos"]
	assert_true(m.is_land(dharashiv))
	assert_false(m.is_land(mumbai + Vector2(-2500, 0)), "Arabian Sea west of Mumbai")
	assert_gt(m.height_at(lonavala) - m.height_at(mumbai), 100.0, "Sahyadri escarpment above the Konkan")
	assert_eq(m.region_at(dharashiv), &"marathwada")
	assert_eq(m.region_at(mumbai), &"konkan")
