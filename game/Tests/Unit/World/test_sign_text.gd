extends GutTest
## Unicode/Devanagari-ready sign text (user requirement, 2026-11-29; Hindi
## arrives at Stage L, decision D-5). Every world sign label carries the
## shared world-text font whose fallback chain covers Devanagari, and the text
## server shapes conjuncts and matras with real glyphs (no tofu).

const SAMPLES: PackedStringArray = [
	"नाशिक 12 कि.मी.",            # Nashik 12 km (Hindi/Marathi place name + abbreviation)
	"धाराशिव",                     # Dharashiv
	"छत्रपती संभाजीनगर",             # Chhatrapati Sambhajinagar (conjunct त्र, anusvara)
	"क्षेत्र – ट्रक मार्ग",             # conjuncts क्ष, त्र, ट्र, र्ग (reph)
	"राष्ट्रीय राजमार्ग 52",          # National Highway 52 (ष्ट्र three-consonant cluster)
]


func _label(text: String) -> Label3D:
	var l: Label3D = WorldTile.make_sign_label(text, Vector3.ZERO)
	add_child_autofree(l)
	return l


func test_sign_labels_use_the_devanagari_capable_font() -> void:
	var l: Label3D = _label(SAMPLES[0])
	assert_not_null(l.font, "sign label has an explicit font (not the engine default)")
	assert_eq(l.font, ThemeFactory.world_text_font(), "shared world-text font")
	var fv: FontVariation = l.font as FontVariation
	assert_not_null(fv)
	if fv == null:
		return
	var has_deva: bool = false
	for fb: Font in fv.fallbacks:
		if fb is FontFile and (fb as FontFile).resource_path.ends_with("NotoSansDevanagari-Variable.ttf"):
			has_deva = true
	assert_true(has_deva, "Noto Sans Devanagari in the fallback chain")
	assert_true(FileAccess.file_exists("res://Assets/Fonts/OFL-NotoSansDevanagari.txt"), "font licence (SIL OFL 1.1) ships with it")


func test_every_devanagari_codepoint_is_covered() -> void:
	var font: Font = ThemeFactory.world_text_font()
	for text: String in SAMPLES:
		for i: int in text.length():
			var cp: int = text.unicode_at(i)
			if cp == 0x20:
				continue
			assert_true(font.has_char(cp), "U+%04X in '%s' is covered by the font chain" % [cp, text])


func test_text_server_shapes_devanagari_without_tofu() -> void:
	var ts: TextServer = TextServerManager.get_primary_interface()
	assert_true(ts.has_feature(TextServer.FEATURE_SHAPING), "complex-script shaping available (%s)" % ts.get_name())
	var font: Font = ThemeFactory.world_text_font()
	for text: String in SAMPLES:
		var rid: RID = ts.create_shaped_text()
		ts.shaped_text_add_string(rid, text, font.get_rids(), 64)
		ts.shaped_text_shape(rid)
		var glyphs: Array[Dictionary] = ts.shaped_text_get_glyphs(rid)
		var missing: int = 0
		for g: Dictionary in glyphs:
			if not (g["font_rid"] as RID).is_valid() and int(g["count"]) > 0:
				missing += 1
		assert_eq(missing, 0, "'%s': every glyph comes from a real font" % text)
		assert_gt(ts.shaped_text_get_size(rid).x, 0.0, "'%s' has width" % text)
		ts.free_rid(rid)


func test_conjunct_forms_a_ligature() -> void:
	# क्ष is three code points (क + virama + ष); HarfBuzz with Noto Sans
	# Devanagari renders it as one conjunct glyph cluster, proving real shaping
	# rather than a code point per glyph.
	var ts: TextServer = TextServerManager.get_primary_interface()
	var rid: RID = ts.create_shaped_text()
	ts.shaped_text_add_string(rid, "क्ष", ThemeFactory.world_text_font().get_rids(), 64)
	ts.shaped_text_shape(rid)
	var glyphs: Array[Dictionary] = ts.shaped_text_get_glyphs(rid)
	assert_lt(glyphs.size(), 3, "क्ष shapes to fewer glyphs than code points (%d)" % glyphs.size())
	ts.free_rid(rid)


func test_label_renders_devanagari_text_unchanged() -> void:
	for text: String in SAMPLES:
		var l: Label3D = _label(text)
		assert_eq(l.text, text, "label keeps the Unicode string as authored")
		assert_gt(l.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x, 0.0)


## Stage L: a sign built in English reads Hindi as soon as the player switches
## language (no tile rebuild), and back.
func test_signs_follow_a_live_language_switch() -> void:
	var board: Label3D = WorldTile.make_sign_label("", Vector3.ZERO, 64, 600.0,
		func() -> String: return WorldTile.sign_text({"place_key": &"MAP_CITY_PUNE", "km": 12, "nh": "NH65"}))
	var warn: Label3D = WorldTile.make_sign_label("", Vector3.ZERO, 40, 300.0, WorldTile.translator(&"WORLD_SIGN_GHAT_SECTION_AHEAD"))
	add_child_autofree(board)
	add_child_autofree(warn)
	var en_board: String = board.text
	var en_warn: String = warn.text
	assert_true(en_board.contains("Pune") and en_board.contains("12"), en_board)
	LocaleService.set_language("hi")
	await wait_process_frames(1)
	assert_true(board.text.contains(tr(&"MAP_CITY_PUNE")) and board.text.contains("12"), "board re-resolved: %s" % board.text)
	assert_true(HindiCheck.has_devanagari(board.text) and HindiCheck.has_devanagari(warn.text), "%s / %s" % [board.text, warn.text])
	LocaleService.set_language("en")
	await wait_process_frames(1)
	assert_eq(board.text, en_board)
	assert_eq(warn.text, en_warn)


func test_painted_driver_name_follows_the_language() -> void:
	var v: TruckVisual = FleetLivery.build(&"signa_3523", &"container", Color("1e4f9a"), "Santosh Patil")
	add_child_autofree(v)
	var tag: Label3D = v.get_node(NodePath("NameTag_L"))
	assert_eq(tag.text, "Santosh Patil")
	LocaleService.set_language("hi")
	await wait_process_frames(1)
	assert_eq(tag.text, "संतोष पाटिल")
	LocaleService.set_language("en")
	await wait_process_frames(1)
	assert_eq(tag.text, "Santosh Patil")
