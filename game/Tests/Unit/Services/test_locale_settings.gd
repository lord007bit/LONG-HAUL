extends GutTest
## Localization service, pseudo-locale, live language switch, persistence.

var _settings_path: String


func before_each() -> void:
	_settings_path = SettingsService.path
	SettingsService.path = "user://test_settings_%d.cfg" % Time.get_ticks_usec()
	SettingsService.set_language("en")


func after_each() -> void:
	DirAccess.remove_absolute(SettingsService.path)
	SettingsService.path = _settings_path
	SettingsService.set_language("en")


func test_master_translation_is_registered() -> void:
	assert_eq(TranslationServer.get_locale(), "en")
	assert_eq(LocaleService.text(&"UI_MAIN_NEW_CAREER"), "New Career")
	assert_eq(LocaleService.text(&"WORLD_TRUCK_ART_HORN_OK_PLEASE"), "Horn OK Please", "world-text table registered")


func test_named_and_nested_placeholders() -> void:
	assert_eq(LocaleService.text(&"CON_ROUTE_FROM_TO", {"from": &"MAP_CITY_DHARASHIV", "to": &"MAP_CITY_PUNE"}), "Dharashiv → Pune")
	assert_eq(LocaleService.text(&"FMT_MONEY_VALUE", {"amount": {"money": Money.rupees(125000)}}), "₹1,25,000")
	assert_eq(LocaleService.text(&"FMT_MONEY_VALUE", {"amount": {"money_compact": Money.rupees(380000)}}), "₹3.80 lakh")
	assert_eq(LocaleService.text(&"FMT_DURATION_HM", {"minutes": 35, "hours": 6}), "6 h 35 min", "argument order independent")


func test_missing_key_is_recorded() -> void:
	LocaleService.missing_keys.clear()
	assert_eq(LocaleService.text(&"UI_DOES_NOT_EXIST_XYZ"), "UI_DOES_NOT_EXIST_XYZ")
	assert_true(LocaleService.missing_keys.has(&"UI_DOES_NOT_EXIST_XYZ"))
	LocaleService.missing_keys.clear()


func test_pseudo_text_protects_tokens() -> void:
	var src: String = "Pay {amount} to [b]{name}[/b]\nnow"
	var p: String = LocaleService.pseudo_text(src, 0.4)
	assert_true(p.begins_with("⟦") and p.ends_with("⟧"))
	for token: String in ["{amount}", "{name}", "[b]", "[/b]", "\n"]:
		assert_true(p.contains(token), "keeps %s" % token.c_escape())
	assert_false(p.contains("Pay"), "letters accented")
	# Padding = ceil(40% of the translatable (non-token) characters).
	var plain: String = "Pay  to now"
	assert_eq(p.count("~"), int(ceil(plain.length() * 0.4)))


func test_pseudo_locale_switch_live_and_back() -> void:
	var label: LocLabel = LocLabel.create(&"UI_MAIN_NEW_CAREER")
	add_child_autofree(label)
	assert_eq(label.text, "New Career")
	assert_true(SettingsService.set_language("pseudo"))
	await wait_process_frames(2)
	assert_true(LocaleService.is_pseudo_active())
	assert_true(label.text.begins_with("⟦"), "label re-rendered without restart: %s" % label.text)
	assert_true(SettingsService.set_language("en"))
	await wait_process_frames(2)
	assert_eq(label.text, "New Career")


func test_unknown_language_rejected() -> void:
	assert_false(SettingsService.set_language("xx"))
	assert_eq(TranslationServer.get_locale(), "en")


func test_language_persisted_and_restored() -> void:
	SettingsService.set_value("general", "language", "en")
	SettingsService.set_ui_scale(1.25)   # persists immediately
	var on_disk: ConfigFile = ConfigFile.new()
	assert_eq(on_disk.load(SettingsService.path), OK)
	assert_almost_eq(float(on_disk.get_value("general", "ui_scale")), 1.25, 0.0001)
	SettingsService._cfg.set_value("general", "ui_scale", 1.0)   # in-memory only
	SettingsService.load_settings()
	assert_almost_eq(float(SettingsService.get_value("general", "ui_scale")), 1.25, 0.0001)
	assert_eq(String(SettingsService.get_value("general", "language")), "en")


func test_pseudo_is_never_persisted() -> void:
	SettingsService.set_language("pseudo")
	assert_eq(String(SettingsService.get_value("general", "language")), "en")


func test_graphics_tier_validation() -> void:
	assert_false(SettingsService.set_graphics_tier("potato"))
	assert_true(SettingsService.set_graphics_tier("low"))
	assert_eq(String(SettingsService.get_value("graphics", "tier")), "low")
	SettingsService.set_graphics_tier("high")


func test_rebind_and_reset() -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = KEY_UP
	ev.keycode = KEY_UP
	assert_true(SettingsService.rebind(&"accelerate", ev))
	assert_eq(InputSetup.key_for(&"accelerate"), KEY_UP)
	SettingsService.reset_bindings()
	assert_eq(InputSetup.key_for(&"accelerate"), KEY_W)


func test_rebinding_is_persisted_and_restored() -> void:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = KEY_I
	assert_true(SettingsService.rebind(&"accelerate", ev))
	var on_disk: ConfigFile = ConfigFile.new()
	assert_eq(on_disk.load(SettingsService.path), OK)
	assert_eq(int(on_disk.get_value("input", "accelerate", 0)), int(KEY_I), "binding written to disk")
	InputSetup.register_defaults()   # simulate a fresh start
	assert_eq(InputSetup.key_for(&"accelerate"), KEY_W)
	SettingsService.load_settings()
	SettingsService.apply_all()
	assert_eq(InputSetup.key_for(&"accelerate"), KEY_I, "binding restored from disk")
	SettingsService.reset_bindings()
	assert_eq(InputSetup.key_for(&"accelerate"), KEY_W)


# --- Stage L: Hindi ----------------------------------------------------------------

var _placeholder_re: RegEx = RegEx.create_from_string(HindiCheck.PLACEHOLDER_RE)


func _messages(locale: String) -> Dictionary:
	var out: Dictionary = {}
	for t: Translation in TranslationServer.find_translations(locale, true):
		for k: StringName in t.get_message_list():
			out[k] = t.get_message(k)
	return out


func test_hindi_is_offered_and_complete() -> void:
	assert_true(LocaleService.available_languages.has("hi"))
	var en: Dictionary = _messages("en")
	var hi: Dictionary = _messages("hi")
	assert_gt(en.size(), 2000, "both tables loaded in English")
	var missing: Array[StringName] = []
	var same: Array[StringName] = []
	for k: StringName in en.keys():
		if not hi.has(k) or String(hi[k]).strip_edges() == "":
			missing.append(k)
		elif k != &"UI_GAME_TITLE" and not String(k).begins_with("SET_LANGUAGE_NAME_"):
			# English left in the Hindi (placeholders and BBCode aside).
			var plain: String = _placeholder_re.sub(String(hi[k]), "", true)
			if not HindiCheck.problems(plain).is_empty():
				same.append(k)
	assert_eq(missing, [] as Array[StringName], "every English key has Hindi (MasterText + WorldText)")
	assert_eq(same, [] as Array[StringName], "no English copied into the Hindi column")


func test_switch_to_hindi_live_and_back() -> void:
	var label: LocLabel = LocLabel.create(&"UI_MAIN_NEW_CAREER")
	add_child_autofree(label)
	assert_eq(label.text, "New Career")
	assert_true(SettingsService.set_language("hi"))
	await wait_process_frames(2)
	assert_eq(TranslationServer.get_locale(), "hi")
	assert_ne(label.text, "New Career", "label re-rendered in Hindi without restart")
	assert_true(HindiCheck.has_devanagari(label.text), "Devanagari: %s" % label.text)
	assert_true(HindiCheck.has_devanagari(LocaleService.text(&"WORLD_TRUCK_ART_HORN_OK_PLEASE")), "world-text table in Hindi")
	assert_true(SettingsService.set_language("en"))
	await wait_process_frames(2)
	assert_eq(label.text, "New Career")


func test_hindi_placeholders_and_nested_keys() -> void:
	LocaleService.set_language("hi")
	LocaleService.missing_keys.clear()
	var route: String = LocaleService.text(&"CON_ROUTE_FROM_TO", {"from": &"MAP_CITY_DHARASHIV", "to": &"MAP_CITY_PUNE"})
	assert_true(route.contains(tr(&"MAP_CITY_DHARASHIV")) and route.contains(tr(&"MAP_CITY_PUNE")), route)
	assert_true(HindiCheck.problems(route).is_empty(), "no English or raw placeholder: %s" % route)
	# Western digits and the Indian grouping stay in Hindi (style guide §5).
	var cash: String = LocaleService.text(&"FMT_MONEY_VALUE", {"amount": {"money": Money.rupees(125000)}})
	assert_true(cash.contains("1,25,000"), cash)
	var compact: String = LocaleService.text(&"FMT_MONEY_VALUE", {"amount": {"money_compact": Money.rupees(380000)}})
	assert_true(compact.contains("3.80") and HindiCheck.has_devanagari(compact), "lakh suffix in Hindi: %s" % compact)
	var dur: String = LocaleService.text(&"FMT_DURATION_HM", {"minutes": 35, "hours": 6})
	assert_true(dur.contains("6") and dur.contains("35") and HindiCheck.problems(dur).is_empty(), dur)
	assert_eq(LocaleService.missing_keys.size(), 0)
	LocaleService.set_language("en")


func test_person_names_follow_the_language() -> void:
	assert_eq(LocaleService.person_name("Santosh Patil"), "Santosh Patil")
	LocaleService.set_language("hi")
	assert_eq(LocaleService.person_name("Santosh Patil"), "संतोष पाटिल")
	assert_eq(LocaleService.text(&"BIZ_ALERT_DRIVER_QUIT", {"name": {"person": "Sandeep Waghmare"}}).left(13), "संदीप वाघमारे")
	LocaleService.missing_keys.clear()
	assert_eq(LocaleService.person_name("Zorawar Patil"), "Zorawar पाटिल", "a part without a row is kept as written")
	assert_eq(LocaleService.missing_keys.size(), 0, "typed names are not missing keys")
	LocaleService.set_language("en")


func test_every_generated_name_part_has_hindi() -> void:
	var names: Dictionary = BusinessData.shared().section("names")
	LocaleService.set_language("hi")
	var bad: Array[String] = []
	for pool: String in ["given_m", "given_f", "family"]:
		for part: Variant in names[pool]:
			if not HindiCheck.has_devanagari(LocaleService.person_name(String(part))):
				bad.append(String(part))
	assert_eq(bad, [] as Array[String])
	LocaleService.set_language("en")


func test_hindi_persisted_and_restored() -> void:
	assert_true(SettingsService.set_language("hi"))
	var on_disk: ConfigFile = ConfigFile.new()
	assert_eq(on_disk.load(SettingsService.path), OK)
	assert_eq(String(on_disk.get_value("general", "language")), "hi", "written to disk")
	TranslationServer.set_locale("en")   # simulate a fresh start
	SettingsService.load_settings()
	SettingsService.apply_all()
	assert_eq(TranslationServer.get_locale(), "hi", "restored from disk")
	assert_true(SettingsService.set_language("en"))
	assert_eq(String(SettingsService.get_value("general", "language")), "en")


func test_default_language_follows_the_os() -> void:
	assert_eq(LocaleService.default_language_for("hi"), "hi")
	assert_eq(LocaleService.default_language_for("en"), "en")
	assert_eq(LocaleService.default_language_for("mr"), "en", "Marathi players get English until a Marathi column exists")
	assert_eq(LocaleService.default_language_for(""), "en")
	assert_true(LocaleService.available_languages.has(LocaleService.default_language()))


func test_devanagari_line_spacing_on_the_shared_theme() -> void:
	var theme: Theme = ThemeDB.get_project_theme()
	assert_not_null(theme, "project theme set (gui/theme/custom)")
	assert_same(theme, load("res://UI/Theme/long_haul_theme.tres"), "main.tscn's screen host uses the same instance")
	LocaleService.set_language("hi")
	assert_eq(theme.get_constant(&"line_spacing", &"Label"), LocaleService.LINE_SPACING_BASE + LocaleService.DEVANAGARI_EXTRA_LINE_SPACING)
	assert_eq(theme.get_constant(&"line_separation", &"RichTextLabel"), LocaleService.DEVANAGARI_EXTRA_LINE_SPACING)
	LocaleService.set_language("en")
	assert_eq(theme.get_constant(&"line_spacing", &"Label"), LocaleService.LINE_SPACING_BASE)
	assert_eq(theme.get_constant(&"line_separation", &"RichTextLabel"), 0)


func test_font_covers_every_character_in_both_languages() -> void:
	var font: Font = ThemeFactory.build_font()
	var all: Dictionary = {}
	for loc: String in ["en", "hi"]:
		var m: Dictionary = _messages(loc)
		for k: StringName in m.keys():
			all[loc + ":" + String(k)] = m[k]
	var missing: Dictionary = {}
	for k: String in all.keys():
		var s: String = String(all[k])
		for i: int in s.length():
			var c: int = s.unicode_at(i)
			if c > 32 and not missing.has(c) and not font.has_char(c):
				missing["U+%04X %s" % [c, String.chr(c)]] = k
	assert_eq(missing.size(), 0, "glyphs missing from Noto Sans + Devanagari fallback: %s" % [missing])


func test_english_detector_fires() -> void:
	assert_eq(HindiCheck.problems("बेड़ा MH 25 AB 1234 · ₹1,000 · LONG HAUL · F3 · W/S · Esc"), PackedStringArray(), "allowed Latin")
	assert_eq(HindiCheck.problems("बेड़ा Fleet {amount}"), PackedStringArray(["unresolved {amount}", "English 'Fleet'"]))
	assert_eq(HindiCheck.problems("[b]ट्रक[/b] [color=#fff]लोड[/color]"), PackedStringArray(), "BBCode ignored")
