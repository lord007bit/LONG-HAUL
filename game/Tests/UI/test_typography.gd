extends GutTest
## Stage L typography QA (localization-architecture §8, §11 step 12), in the
## engine: the Devanagari stress strings of Tests/Fixtures/Typography (never
## shipped) are shaped by the running TextServer through the theme font and
## laid out as wrapped labels at the four logical sizes with the Hindi line
## spacing. tools/loc/hindi_shaping.py does the same HarfBuzz check on every
## Hindi string outside the engine.

const FIXTURE: String = "res://Tests/Fixtures/Typography/devanagari_samples.txt"
const SIZES: Array[Vector2] = [Vector2(1600, 900), Vector2(2150, 900), Vector2(1280, 720), Vector2(800, 450)]
const FONT_SIZE: int = 18


func after_all() -> void:
	LocaleService.set_language("en")


func _samples() -> PackedStringArray:
	var out: PackedStringArray = []
	for line: String in FileAccess.get_file_as_string(FIXTURE).split("\n"):
		if line.strip_edges() != "" and not line.begins_with("#"):
			out.append(line)
	return out


func test_fixture_present() -> void:
	assert_gt(_samples().size(), 8, "stress strings loaded")


func test_advanced_text_server_with_line_breaking() -> void:
	var ts: TextServer = TextServerManager.get_primary_interface()
	assert_true(ts.has_feature(TextServer.FEATURE_SHAPING), "HarfBuzz shaping (%s)" % ts.get_name())
	assert_true(ts.has_feature(TextServer.FEATURE_BIDI_LAYOUT), "TextServerAdvanced, not the fallback server")
	assert_true(ts.has_feature(TextServer.FEATURE_BREAK_ITERATORS), "ICU line breaking (include_text_server_data ships it in exports)")
	assert_true(bool(ProjectSettings.get_setting("internationalization/locale/include_text_server_data", false)), "exports carry the ICU data")


func test_every_sample_shapes_without_notdef() -> void:
	var ts: TextServer = TextServerManager.get_primary_interface()
	var font: Font = ThemeFactory.build_font()
	for s: String in _samples():
		var rid: RID = ts.create_shaped_text()
		ts.shaped_text_add_string(rid, s, font.get_rids(), FONT_SIZE, {}, "hi")
		assert_true(ts.shaped_text_shape(rid), "shaped: %s" % s)
		var bad: PackedStringArray = []
		for g: Dictionary in ts.shaped_text_get_glyphs(rid):
			var ch: String = s.substr(int(g["start"]), maxi(int(g["end"]) - int(g["start"]), 1))
			if int(g["index"]) == 0 and ch.strip_edges() != "":
				bad.append(ch)
		assert_eq(bad, PackedStringArray(), "no .notdef glyph in: %s" % s)
		assert_gt(ts.shaped_text_get_size(rid).x, 0.0)
		ts.free_rid(rid)


func test_wrapped_hindi_is_never_clipped() -> void:
	LocaleService.set_language("hi")
	for sz: Vector2 in SIZES:
		var host: Control = Control.new()
		host.theme = ThemeFactory.build(UiTokens.Variant.DARK)
		LocaleService.apply_script_metrics("hi", host.theme)
		host.size = sz
		add_child_autofree(host)
		var box: VBoxContainer = VBoxContainer.new()
		box.position = Vector2.ZERO
		box.size = Vector2(sz.x * 0.4, 0)   # a narrow card column
		host.add_child(box)
		var labels: Array[Label] = []
		for s: String in _samples():
			var l: Label = Label.new()
			l.text = s
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_font_size_override(&"font_size", FONT_SIZE)
			l.custom_minimum_size.x = sz.x * 0.4
			box.add_child(l)
			labels.append(l)
		await wait_process_frames(3)
		var font: Font = host.theme.default_font
		for l: Label in labels:
			var lines: int = l.get_line_count()
			assert_eq(l.get_visible_line_count(), lines, "every line visible at %s: %s" % [sz, l.text])
			assert_gte(l.size.y + 0.5, lines * font.get_height(FONT_SIZE), "glyph height fits each line at %s: %s" % [sz, l.text])
			assert_lte(l.size.x, sz.x * 0.4 + 1.0, "wraps inside its column at %s: %s" % [sz, l.text])
		assert_eq(l_line_spacing(host.theme), LocaleService.LINE_SPACING_BASE + LocaleService.DEVANAGARI_EXTRA_LINE_SPACING)
		host.queue_free()


func l_line_spacing(t: Theme) -> int:
	return t.get_constant(&"line_spacing", &"Label")
