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
