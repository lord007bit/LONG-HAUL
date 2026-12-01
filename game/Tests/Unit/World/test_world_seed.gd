extends GutTest
## Fixed-seed world generation (user requirement, 2026-11-29): regenerating
## the world from the same sources and the same seed gives identical output
## every time, the seed is really wired into every generator, and nothing in
## world generation reads the clock, the global RNG or the career seed.

const GEN_SOURCES: PackedStringArray = [
	"res://Sim/World/world_data.gd", "res://Sim/World/macro_relief.gd", "res://Sim/World/geo_projection.gd",
	"res://Sim/Roads/road_network_builder.gd", "res://Sim/Roads/roadside_planner.gd", "res://Sim/Roads/road_network.gd",
	"res://Game/World/Open/tile_builder.gd", "res://Game/World/Open/kit_dims.gd",
]
const BANNED: PackedStringArray = ["randf(", "randi(", "randf_range(", "randi_range(", "randomize(", "Time.", "OS.get_unix_time",
	"RandomNumberGenerator", "SimHost", "rng.stream"]

var _home: Vector2i


func before_all() -> void:
	_home = TileBuilder.tile_of(WorldData.shared().places[&"dharashiv"]["pos"])


static func _fresh_data(seed_value: int = -1) -> WorldData:
	var d: WorldData = WorldData.load_from(WorldData.DIR)
	if seed_value >= 0:
		d.world["gen_seed"] = seed_value
	return d


static func _tile_hash(r: Dictionary) -> String:
	var keep: Dictionary = {
		"terrain": r["terrain"]["heights"], "asphalt": r["roads"]["asphalt"]["verts"],
		"trees": r["vegetation"]["trees"], "shrubs": r["vegetation"]["shrubs"],
		"houses": r["buildings"]["houses"], "shops": r["buildings"]["shops"], "boxes": r["buildings"]["boxes"],
		"signs": r["signs"], "pois": r["pois"],
	}
	return var_to_bytes(keep).hex_encode().sha256_text()


func test_world_json_declares_the_shipped_seed() -> void:
	var d: WorldData = WorldData.shared()
	assert_true(d.world.has("gen_seed"), "world.json declares gen_seed")
	assert_eq(d.gen_seed(), WorldData.SHIPPED_GEN_SEED)
	assert_eq(WorldData.seed_salt(WorldData.SHIPPED_GEN_SEED), 0, "the shipped seed reproduces the Stage 2 world")


func test_road_network_regenerates_identically() -> void:
	var a: RoadNetwork = RoadNetworkBuilder.new(_fresh_data(), MacroRelief.shared()).build()
	var b: RoadNetwork = RoadNetworkBuilder.new(_fresh_data(), MacroRelief.shared()).build()
	assert_eq(a.fingerprint(), b.fingerprint(), "two regenerations, same network")
	assert_eq(a.fingerprint(), RoadNetwork.shared().fingerprint(), "same as the running game's network")
	assert_eq(a.pois.size(), b.pois.size())


func test_seed_is_wired_into_the_road_builder() -> void:
	var other: RoadNetwork = RoadNetworkBuilder.new(_fresh_data(WorldData.SHIPPED_GEN_SEED + 1), MacroRelief.shared()).build()
	assert_ne(other.fingerprint(), RoadNetwork.shared().fingerprint(), "a different seed gives a different world")
	var again: RoadNetwork = RoadNetworkBuilder.new(_fresh_data(WorldData.SHIPPED_GEN_SEED + 1), MacroRelief.shared()).build()
	assert_eq(other.fingerprint(), again.fingerprint(), "and that world is itself reproducible")


func test_tiles_regenerate_identically() -> void:
	for t: Vector2i in [_home, _home + Vector2i(3, -2), _home + Vector2i(-5, 4)]:
		var a: Dictionary = TileBuilder.new(RoadNetwork.shared(), MacroRelief.shared(), _fresh_data(), t).build()
		var b: Dictionary = TileBuilder.new(RoadNetwork.shared(), MacroRelief.shared(), _fresh_data(), t).build()
		assert_eq(_tile_hash(a), _tile_hash(b), "tile %s regenerates byte-identically" % t)


func test_seed_is_wired_into_the_tile_builder() -> void:
	var a: Dictionary = TileBuilder.new(RoadNetwork.shared(), MacroRelief.shared(), _fresh_data(), _home).build()
	var b: Dictionary = TileBuilder.new(RoadNetwork.shared(), MacroRelief.shared(), _fresh_data(WorldData.SHIPPED_GEN_SEED + 1), _home).build()
	assert_ne(var_to_bytes(a["vegetation"]["trees"]), var_to_bytes(b["vegetation"]["trees"]), "vegetation scatter follows the seed")
	assert_ne(a["terrain"]["heights"], b["terrain"]["heights"], "detail terrain noise follows the seed")


func test_macro_relief_has_no_randomness() -> void:
	var a: PackedByteArray = MacroRelief.generate(_fresh_data()).to_bytes()
	var b: PackedByteArray = MacroRelief.generate(_fresh_data(WorldData.SHIPPED_GEN_SEED + 3)).to_bytes()
	assert_eq(a.size(), b.size())
	assert_true(a == b, "relief depends on authored data only")
	assert_true(a == FileAccess.get_file_as_bytes(MacroRelief.BIN_PATH), "committed macro_relief.bin is the regenerated file")


func test_traffic_population_is_seeded() -> void:
	var sig: Array[String] = []
	for run: int in 2:
		var sim: TrafficSim = TrafficSim.new(RoadNetwork.shared(), TrafficMacro.new(WorldData.shared()), MacroRelief.shared(), 1234)
		sim.focus = WorldData.shared().places[&"dharashiv"]["pos"]
		for _i: int in 40:
			sim.step(0.05)
		var parts: PackedStringArray = []
		for ag: TrafficAgent in sim.agents:
			parts.append("%d:%d:%d:%.4f" % [ag.id, ag.cls, ag.seg, ag.p])
		sig.append("|".join(parts))
	assert_gt(sig[0].length(), 0, "agents spawned")
	assert_eq(sig[0], sig[1], "same seed, same traffic")


func test_world_generation_sources_use_no_unseeded_randomness() -> void:
	for path: String in GEN_SOURCES:
		var src: String = FileAccess.get_file_as_string(path)
		assert_gt(src.length(), 0, path)
		for line: String in src.split("\n"):
			var code: String = line.split("#")[0]
			for banned: String in BANNED:
				assert_false(code.contains(banned), "%s uses %s: %s" % [path, banned, line.strip_edges()])


## Golden pins for the shipped world (seed 7, salt 0). Any change to world
## data or generators that moves these is a deliberate world change: update
## the pins in the same commit and say so in the stage report.
const PINNED_RELIEF_SHA256: String = "82ae6f324e29142ed4be328767348ebd7ef4204e7b05bf1c5675eb33055f943e"
## Stage 6 A3 added six Vidarbha/Khandesh freight sites (sites.json), which
## add site spurs to the network: deliberate world change.
## Stage 8 D appended two "landmark" sites (Sahyadri Dhaba at Mohol, Datta's
## stall at Dharashiv): 198 -> 200 POIs; the 510 segments are byte-identical
## (deliberate world change, stage-8-report.md).
const PINNED_NETWORK_FINGERPRINT: String = "c0496747e62fa7e007effbdabc55d4a9c8b2f4a34d9f5e0c5d8042a7dcff5bbe"


func test_shipped_world_matches_golden_pins() -> void:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(MacroRelief.BIN_PATH)
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	assert_eq(ctx.finish().hex_encode(), PINNED_RELIEF_SHA256, "macro_relief.bin (raw file sha256)")
	assert_eq(RoadNetwork.shared().fingerprint(), PINNED_NETWORK_FINGERPRINT, "road network fingerprint")
	assert_eq(WorldData.SHIPPED_GEN_SEED, 7)
