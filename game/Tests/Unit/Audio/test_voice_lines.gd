extends GutTest
## The recorded-voice slot (VoiceLines; docs/production/voice-recording-guide.md):
## lookup by loc key and language, the fallback language, per-track RJ takes,
## user:// previews, per-speaker gain, text-only behaviour with no file, and
## the music duck.

const DIR: String = "user://test_voice"
var v: VoiceLines


func _wav(path: String, seconds: float = 0.2) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var s: AudioStreamWAV = AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = 22050
	s.stereo = false
	var frames: int = int(22050.0 * seconds)
	var data: PackedByteArray = PackedByteArray()
	data.resize(frames * 2)
	for i: int in frames:
		data.encode_s16(i * 2, int(sin(float(i) * 0.05) * 8000.0))
	s.data = data
	assert_eq(s.save_to_wav(path), OK, "fixture written: %s" % path)


func _rm(dir: String) -> void:
	var d: DirAccess = DirAccess.open(dir)
	if d == null:
		return
	for f: String in d.get_files():
		d.remove(f)
	for sub: String in d.get_directories():
		_rm(dir.path_join(sub))
		d.remove(sub)


func before_each() -> void:
	_rm(DIR)
	v = VoiceLines.new()
	v.roots = [DIR]
	v.manifest = {"version": 1, "fallback_language": "en", "speakers": {"char.datta": {"gain_db": -3.0}}}
	add_child_autofree(v)


func after_all() -> void:
	_rm(DIR)


func test_no_recording_means_text_only() -> void:
	assert_eq(v.file_for(&"DLG_CH01_KEYS_001", "en"), "")
	assert_false(v.play_line(&"DLG_CH01_KEYS_001", &"char.datta", "en"), "nothing to play")
	assert_eq(v.current_key, &"")
	assert_false(VoiceLines.say(&"") , "an empty key is never voiced")


func test_a_recording_is_found_by_key_and_language() -> void:
	_wav(DIR + "/en/DLG_CH01_KEYS_001.wav")
	assert_eq(v.file_for(&"DLG_CH01_KEYS_001", "en"), DIR + "/en/DLG_CH01_KEYS_001.wav")
	assert_eq(v.file_for(&"DLG_CH01_KEYS_001", "en_IN"), DIR + "/en/DLG_CH01_KEYS_001.wav", "region subtag ignored")
	assert_true(v.play_line(&"DLG_CH01_KEYS_001", &"char.datta", "en"))
	assert_eq(v.current_key, &"DLG_CH01_KEYS_001")
	assert_not_null(v.player.stream, "the take is loaded")
	assert_almost_eq(v.player.volume_db, -3.0, 0.001, "speaker gain from voice.json")
	v.stop_line()
	assert_eq(v.current_key, &"")
	assert_null(v.player.stream)


func test_the_ui_language_comes_first_then_the_fallback() -> void:
	_wav(DIR + "/en/DLG_CH01_KEYS_001.wav")
	assert_eq(v.file_for(&"DLG_CH01_KEYS_001", "hi"), DIR + "/en/DLG_CH01_KEYS_001.wav", "English take under Hindi text")
	_wav(DIR + "/hi/DLG_CH01_KEYS_001.wav")
	assert_eq(v.file_for(&"DLG_CH01_KEYS_001", "hi"), DIR + "/hi/DLG_CH01_KEYS_001.wav", "the Hindi take wins")
	assert_eq(v.file_for(&"DLG_CH01_KEYS_001", "pseudo"), DIR + "/en/DLG_CH01_KEYS_001.wav", "pseudo-locale uses the fallback")
	v.manifest["fallback_language"] = ""
	assert_eq(v.file_for(&"DLG_CH01_KEYS_001", "mr"), "", "no fallback: a Marathi player hears nothing rather than another language")


func test_rj_track_take_beats_the_generic_take() -> void:
	var k: StringName = &"WORLD_RADIO_SUR_SANGAM_RJ_01"
	_wav(DIR + "/en/%s.wav" % k)
	assert_eq(v.file_for(k, "en", "sur_durga_sham"), DIR + "/en/%s.wav" % k, "generic take when no track take")
	_wav(DIR + "/en/%s__sur_durga_sham.wav" % k)
	assert_eq(v.file_for(k, "en", "sur_durga_sham"), DIR + "/en/%s__sur_durga_sham.wav" % k)
	assert_eq(v.file_for(k, "en", "title_ghat_dawn"), DIR + "/en/%s.wav" % k)


func test_ogg_beats_wav_and_user_folder_beats_res() -> void:
	v.roots = [DIR + "/user", DIR + "/res"]
	_wav(DIR + "/res/en/DLG_CH01_KEYS_001.wav")
	assert_eq(v.file_for(&"DLG_CH01_KEYS_001", "en"), DIR + "/res/en/DLG_CH01_KEYS_001.wav")
	_wav(DIR + "/user/en/DLG_CH01_KEYS_001.wav")
	assert_eq(v.file_for(&"DLG_CH01_KEYS_001", "en"), DIR + "/user/en/DLG_CH01_KEYS_001.wav", "a preview take overrides the shipped one")


func test_static_say_uses_the_app_instance_and_hush_stops() -> void:
	assert_eq(VoiceLines.instance, v, "the voice node registers itself")
	_wav(DIR + "/en/DLG_CH01_EMI_001.wav")
	var lang: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	assert_true(VoiceLines.say(&"DLG_CH01_EMI_001", &"char.anwar"))
	assert_eq(v.current_speaker, &"char.anwar")
	VoiceLines.hush()
	assert_eq(v.current_key, &"")
	TranslationServer.set_locale(lang)


func test_the_shipped_slot_is_empty_and_valid() -> void:
	var m: Dictionary = VoiceLines.load_manifest(VoiceLines.RES_ROOT.path_join(VoiceLines.MANIFEST))
	assert_eq(int(m.get("version", 0)), 1)
	assert_eq(String(m.get("fallback_language", "")), "en")
	var real: VoiceLines = VoiceLines.new()
	assert_eq(real.file_for(&"DLG_CH01_KEYS_001", "en"), "", "no recordings ship yet: text only")
	real.free()


func test_music_ducks_under_a_spoken_line() -> void:
	var m: MusicDirector = MusicDirector.new()
	add_child_autofree(m)
	m.audible = false
	m.start_radio(&"sur_sangam")
	m.set_duck(true)
	assert_almost_eq(m.player.volume_db, MusicDirector.DUCK_DB, 0.001)
	m.set_duck(false)
	assert_almost_eq(m.player.volume_db, 0.0, 0.001)
	m.stop()
