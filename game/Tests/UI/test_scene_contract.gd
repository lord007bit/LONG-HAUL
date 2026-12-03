extends GutTest
## Hybrid UI contract (ui-ux-plan §5.2): layouts, static elements and widgets
## are .tscn scenes; scripts get their children through exported node refs
## and create dynamic content at runtime. tools/lint/ui_scene_lint.py checks
## the static rules. These tests check the runtime side on the real scenes.

const SCAN_DIRS: Array[String] = ["res://UI", "res://Game/App"]


func _files(dir: String, ext: String, out: Array[String]) -> void:
	var d: DirAccess = DirAccess.open(dir)
	assert_not_null(d, "open %s" % dir)
	if d == null:
		return
	for f: String in d.get_files():
		if f.get_extension() == ext:
			out.append(dir.path_join(f))
	for sub: String in d.get_directories():
		_files(dir.path_join(sub), ext, out)


func _all(ext: String) -> Array[String]:
	var out: Array[String] = []
	for d: String in SCAN_DIRS:
		_files(d, ext, out)
	out.sort()
	return out


func _theme_root() -> Control:
	var root: Control = Control.new()
	root.theme = ThemeFactory.build(UiTokens.Variant.DARK)
	root.size = Vector2(1600, 900)
	add_child_autofree(root)
	return root


## Exported Node references (`@export var x: SomeNode`) of a node's script.
func _node_refs(n: Node) -> Array[String]:
	var out: Array[String] = []
	for p: Dictionary in n.get_property_list():
		var usage: int = int(p["usage"])
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_STORAGE \
				and int(p["type"]) == TYPE_OBJECT and int(p["hint"]) == PROPERTY_HINT_NODE_TYPE:
			out.append(String(p["name"]))
	return out


func _check_refs(owner_node: Node, n: Node, scene: String) -> int:
	var checked: int = 0
	for prop: String in _node_refs(n):
		var v: Object = n.get(prop)
		assert_not_null(v, "%s: %s.%s is wired in the scene" % [scene, n.name, prop])
		if v is Node:
			assert_true(n.is_ancestor_of(v) or (v as Node) == n,
				"%s: %s.%s points inside its own subtree" % [scene, n.name, prop])
		checked += 1
	for c: Node in n.get_children():
		checked += _check_refs(owner_node, c, scene)
	return checked


func _check_texts(n: Node, scene: String) -> void:
	var key: Variant = n.get(&"key") if (n is LocLabel or n is LocButton) else null
	if key != null and StringName(key) != &"":
		var shown: String = (n as Label).text if n is Label else (n as Button).text
		assert_ne(shown, "", "%s: %s renders its key" % [scene, n.name])
		assert_ne(shown, String(key), "%s: %s shows text, not the raw key %s" % [scene, n.name, key])
	for c: Node in n.get_children():
		_check_texts(c, scene)


func test_every_ui_scene_instantiates_with_all_refs_wired() -> void:
	var scenes: Array[String] = _all("tscn")
	assert_gt(scenes.size(), 45, "UI is built from scenes (found %d)" % scenes.size())
	var refs: int = 0
	for path: String in scenes:
		var ps: PackedScene = load(path) as PackedScene
		assert_not_null(ps, "%s loads" % path)
		if ps == null:
			continue
		var inst: Node = ps.instantiate()
		assert_not_null(inst, "%s instantiates" % path)
		if inst == null:
			continue
		refs += _check_refs(inst, inst, path)
		_check_texts(inst, path)
		inst.free()
	assert_gt(refs, 150, "exported node refs checked across scenes: %d" % refs)


func test_create_returns_the_class_scene() -> void:
	var checked: int = 0
	var host: Control = _theme_root()
	for path: String in _all("gd"):
		var src: String = FileAccess.get_file_as_string(path)
		var m: RegExMatch = RegEx.create_from_string("(?m)^const SCENE: String = \"(res://[^\"]+)\"").search(src)
		if m == null or not src.contains("static func create("):
			continue
		var script: GDScript = load(path) as GDScript
		var takes_required_args: bool = false
		for meth: Dictionary in script.get_script_method_list():
			if meth["name"] == "create" and (meth["args"] as Array).size() > (meth["default_args"] as Array).size():
				takes_required_args = true
		if takes_required_args:
			continue
		var inst: Node = script.call(&"create") as Node
		assert_not_null(inst, "%s.create()" % path)
		if inst == null:
			continue
		assert_eq(inst.get_script(), script, "%s.create() returns its own class" % path)
		assert_eq(inst.scene_file_path, m.get_string(1), "%s.create() instantiates %s" % [path, m.get_string(1)])
		host.add_child(inst)
		checked += 1
	assert_gt(checked, 40, "kit classes created through their scenes: %d" % checked)


func test_inherited_scenes_keep_base_refs() -> void:
	var c: ConfirmPanel = ConfirmPanel.create(&"UI_DEV_CONFIRM_TITLE", &"UI_DEV_CONFIRM_BODY", &"UI_COMMON_CONFIRM", true)
	add_child_autofree(c)
	assert_not_null(c.title_label, "base dialog ref survives the script override")
	assert_eq(c.title_label.text, LocaleService.text(&"UI_DEV_CONFIRM_TITLE"))
	assert_eq(c.confirm_button.theme_type_variation, &"ButtonDanger")
	assert_not_null(c.get_button(KitDialog.RESULT_CANCEL), "scene Cancel button auto-registered via metadata")
	assert_eq(c.get_button(ConfirmPanel.RESULT_CONFIRM), c.confirm_button)
	var t: MapTooltip = MapTooltip.create()
	add_child_autofree(t)
	t.show_place(&"MAP_CITY_SOLAPUR", 67, 95)
	assert_eq(t.line_count(), 2)


func test_perf_hud_scene_rows_match_monitors() -> void:
	var p: PerfHud = PerfHud.create()
	add_child_autofree(p)
	assert_eq(p.rows.size(), PerfHud.ROWS.size(), "one scene row per entry")
	for k: StringName in PerfHud.ROWS:
		assert_true(p.rows.has(k), "row for %s" % k)
	p.visible = true
	p._process(0.016)
	var fps_row: KeyValueRow = p.rows[&"PERF_FPS"]
	assert_ne(fps_row.value_label.text, "", "values written at runtime")
	# Streaming / traffic rows appear only once the open world feeds them.
	assert_false((p.rows[&"PERF_STREAM_MS"] as KeyValueRow).visible, "no world parts yet")
	p.feed_parts({"stream_us": 2500, "traffic_us": 700})
	p._process(0.016)
	assert_true((p.rows[&"PERF_STREAM_MS"] as KeyValueRow).visible, "world parts shown")
	# Static memory exists only in debug builds (0 in release).
	assert_eq((p.rows[&"PERF_STATIC_MEM_MB"] as KeyValueRow).visible, OS.is_debug_build())


## Stage 8 E1 (item-e-audit P7): frame times come from a one-second window
## of real deltas (average and worst), not from TIME_PROCESS.
func test_perf_hud_frame_window() -> void:
	var p: PerfHud = PerfHud.create()
	add_child_autofree(p)
	for i: int in 9:
		p.add_frame(0.02)
	p.add_frame(0.82)   # one 820 ms hitch closes the 1 s window
	p.feed_parts({"stream_us": 1000, "traffic_us": 0})
	var s: Dictionary = p.sample()
	assert_almost_eq(float(s[&"PERF_FRAME_WORST_MS"]), 820.0, 0.01)
	assert_almost_eq(float(s[&"PERF_FRAME_AVG_MS"]), 100.0, 0.01)
	assert_true(float(s[&"PERF_PHYSICS_STEPS"]) <= float(Engine.max_physics_steps_per_frame) + 0.001, "counted steps never exceed the cap")


## Script defaults never run property setters, so a component instantiated
## with no overrides relies on the re-apply in NOTIFICATION_SCENE_INSTANTIATED
## to push its defaults (e.g. EmptyState's title/body keys) into child nodes.
func test_script_defaults_reach_child_nodes() -> void:
	var es: EmptyState = (load(EmptyState.SCENE) as PackedScene).instantiate() as EmptyState
	add_child_autofree(es)
	assert_eq(es.title_label.text, LocaleService.text(&"UI_COMMON_EMPTY_TITLE"), "default title_key reaches the label")
	assert_eq(es.body_label.text, LocaleService.text(&"UI_COMMON_EMPTY_BODY"), "default body_key reaches the label")
	assert_false(es.action_button.visible, "no default action")
	var sl: ScrollList = (load(ScrollList.SCENE) as PackedScene).instantiate() as ScrollList
	add_child_autofree(sl)
	assert_eq(sl.empty_state.title_key, &"UI_COMMON_EMPTY_TITLE", "ScrollList pushes its default empty keys")


## Values typed into the Inspector on an *instanced* component (gallery scene)
## reach the component's child nodes (overrides are applied after the
## instance's own node refs, so the setters forward them directly).
func test_inspector_values_reach_child_nodes() -> void:
	var g: ComponentGallery = ComponentGallery.create()
	add_child_autofree(g)
	var info: InfoCard = g.components["InfoCard"]
	assert_eq(info.title_label.text, LocaleService.text(&"UI_DEV_INFO_TITLE"), "InfoCard.title_key from the gallery scene")
	var rep: ReputationMeter = g.components["ReputationMeter"]
	assert_eq(int(rep.bar.value), 57, "ReputationMeter.value from the scene")
	assert_eq(rep.tier_label.text, LocaleService.text(ReputationMeter.tier_key(57)))
	var es: EmptyState = g.components["EmptyState"]
	assert_true(es.action_button.visible, "EmptyState.action_key from the scene shows the button")
	assert_eq(es.action_button.text, LocaleService.text(&"UI_DEV_EMPTY_ACTION"))
	var meter: ProgressMeter = g.components["ProgressMeter"]
	assert_eq(meter.label.text, LocaleService.text(&"BIZ_VEHICLE_FUEL"))
	assert_eq(meter.level, StatusBadge.Status.WARN, "warn_below 25 / error_below 10 from the scene; value 18 -> WARN")
	var unlock: UnlockIndicator = g.components["UnlockIndicator"]
	assert_eq(unlock.label.text, LocaleService.text(&"RPG_UNLOCKS_AT_LEVEL", {"level": 15}))
	var pins: Control = g.components["MapPin"]
	assert_eq((pins.get_child(3) as MapPin).pin_type, MapPin.PinType.FUEL, "pin_type from the scene")
	assert_eq((pins.get_child(3) as MapPin).text, MapPin.GLYPH[MapPin.PinType.FUEL])
