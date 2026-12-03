extends GutTest
## Stage 6 E2: original music and the in-cab radio (MusicDirector,
## Data/Audio/radio.json). Data checks (every track loads, every station
## has text, RJ lines name the track), the live station clock, tuning and
## the "off" position, the RJ announcement per new track, and the
## settings-backed preference.

var _saved: Variant


func before_each() -> void:
	_saved = SettingsService.get_value("audio", "radio_station")


func after_each() -> void:
	SettingsService.set_value("audio", "radio_station", _saved)


func _director() -> MusicDirector:
	var m: MusicDirector = MusicDirector.new()
	add_child_autofree(m)
	return m


func test_radio_data_is_complete_and_original() -> void:
	var d: Dictionary = MusicDirector.load_data()
	assert_eq(int(d.get("version", 0)), 1)
	var tracks: Dictionary = d["tracks"]
	assert_true(tracks.size() >= 7, "a title score and at least two tracks per station")
	for id: String in tracks.keys():
		var t: Dictionary = tracks[id]
		var path: String = String(t["file"])
		assert_true(path.begins_with("res://Assets/Audio/Music/"), "%s: music lives in Assets/Audio/Music" % id)
		var s: AudioStreamOggVorbis = load(path) as AudioStreamOggVorbis
		assert_not_null(s, "%s loads as Ogg Vorbis" % id)
		if s != null:
			assert_false(s.loop, "%s: tracks do not loop on import; the director chains them" % id)
			assert_between(s.get_length(), 45.0, 180.0, "%s: track length" % id)
		assert_ne(tr(StringName(t["title_key"])), String(t["title_key"]), "%s has a title" % id)
	var stations: Array = d["stations"]
	assert_eq(stations.size(), 3, "three fictional stations")
	var langs: Dictionary = {}
	for s: Variant in stations:
		var st: Dictionary = s
		langs[st["language"]] = true
		assert_ne(tr(StringName(st["name_key"])), String(st["name_key"]), "%s has a name" % st["id"])
		assert_true((st["tracks"] as Array).size() >= 2, "%s plays at least two tracks" % st["id"])
		for t: Variant in st["tracks"]:
			assert_true(tracks.has(String(t)), "%s: track %s exists" % [st["id"], t])
		for k: Variant in st["rj_keys"]:
			var line: String = tr(StringName(k))
			assert_ne(line, String(k), "%s has text" % k)
			assert_true(line.contains("{track}"), "%s names the track" % k)
	assert_eq(langs.size(), 3, "stations in three different regional languages")
	assert_true(tracks.has(String((d["score"] as Dictionary)["menu"])), "the menu score exists")


func test_score_plays_on_menus_on_the_music_bus() -> void:
	var m: MusicDirector = _director()
	m.play_score()
	assert_eq(m.mode, MusicDirector.Mode.SCORE)
	assert_eq(m.current_track, &"title_ghat_dawn")
	assert_true(m.is_playing())
	assert_eq(m.player.bus, &"Music")
	m.stop()
	assert_false(m.is_playing())


## Real playback (headless runs keep it logical, see MusicDirector.audible).
func test_audible_director_plays_the_stream() -> void:
	var m: MusicDirector = _director()
	m.audible = true
	m.play_score()
	assert_true(m.player.playing, "the stream plays")
	assert_true(m.player.stream is AudioStreamOggVorbis)
	m.start_radio(&"sur_sangam")
	assert_true(m.player.playing)
	assert_true(m._fading.playing, "the score fades out under the radio")
	m.tune(MusicDirector.OFF, false)
	assert_false(m.player.playing)


func test_stations_are_live_and_out_of_step() -> void:
	var m: MusicDirector = _director()
	var a: Dictionary = m.programme(&"sur_sangam", 0.0)
	assert_eq(a["track"], &"sur_bhupali_raat")
	assert_almost_eq(float(a["offset"]), 0.0, 0.01)
	var first: float = m.track_length(&"sur_bhupali_raat")
	var b: Dictionary = m.programme(&"sur_sangam", first + 10.0)
	assert_eq(b["track"], &"sur_durga_sham", "the programme moves on with the clock")
	assert_almost_eq(float(b["offset"]), 10.0, 0.01)
	var total: float = 0.0
	for t: Variant in m.station_data(&"sur_sangam")["tracks"]:
		total += m.track_length(StringName(t))
	assert_eq(m.programme(&"sur_sangam", total + 5.0)["track"], &"sur_bhupali_raat", "the playlist loops")
	assert_ne(m.programme(&"sahyadri_lok", 0.0)["offset"], 0.0, "stations start at different points")


func test_tuning_cycles_stations_then_off_and_remembers() -> void:
	var m: MusicDirector = _director()
	var heard: Array = []
	m.announce.connect(func(key: StringName, args: Dictionary) -> void: heard.append([key, args]))
	m.start_radio(&"sur_sangam")
	assert_eq(m.station, &"sur_sangam")
	assert_true(m.is_playing(), "radio plays")
	assert_eq(heard.size(), 1, "starting the radio only introduces the track")
	assert_eq(heard[0][0], &"WORLD_RADIO_SUR_SANGAM_RJ_01")
	assert_eq((heard[0][1] as Dictionary)["track"], StringName(m.track_data(m.current_track)["title_key"]))
	heard.clear()
	assert_eq(m.next_station(), &"sahyadri_lok")
	assert_eq(heard[0][0], &"HUD_RADIO_TUNED")
	assert_eq((heard[0][1] as Dictionary)["station"], &"WORLD_RADIO_STATION_SAHYADRI_LOK")
	assert_eq(StringName(heard[1][0]).left(23), &"WORLD_RADIO_SAHYADRI_LO")
	assert_true((m.station_data(&"sahyadri_lok")["tracks"] as Array).has(String(m.current_track)))
	assert_eq(StringName(str(SettingsService.get_value("audio", "radio_station"))), &"sahyadri_lok", "the choice is a setting")
	assert_eq(m.next_station(), &"dakkhan_express")
	heard.clear()
	assert_eq(m.next_station(), MusicDirector.OFF)
	assert_eq(heard, [[&"HUD_RADIO_OFF", {}]])
	assert_false(m.is_playing(), "off is silent")
	assert_eq(m.saved_station(), MusicDirector.OFF)
	assert_eq(m.next_station(), &"sur_sangam", "and round again")


func test_new_radio_starts_on_the_saved_station() -> void:
	SettingsService.set_value("audio", "radio_station", "dakkhan_express")
	var m: MusicDirector = _director()
	m.start_radio()
	assert_eq(m.station, &"dakkhan_express")
	SettingsService.set_value("audio", "radio_station", "off")
	var m2: MusicDirector = _director()
	m2.start_radio()
	assert_eq(m2.station, MusicDirector.OFF)
	assert_false(m2.is_playing())
	SettingsService.set_value("audio", "radio_station", "no_such_station")
	assert_eq(_director().saved_station(), &"sur_sangam", "an unknown station falls back to the first")


func test_next_track_follows_with_an_rj_line_and_score_loops() -> void:
	var m: MusicDirector = _director()
	m.start_radio(&"dakkhan_express")
	var heard: Array = []
	m.announce.connect(func(key: StringName, _a: Dictionary) -> void: heard.append(key))
	var tracks: Array = m.station_data(&"dakkhan_express")["tracks"]
	var before: StringName = m.current_track
	m._on_finished()
	assert_eq(String(m.current_track), String(tracks[(tracks.find(String(before)) + 1) % tracks.size()]))
	assert_eq(heard.size(), 1, "the RJ introduces the next track")
	m.play_score()
	m._on_finished()
	assert_eq(m.current_track, &"title_ghat_dawn", "the menu score repeats")
	assert_true(m.is_playing())


func test_radio_key_is_bound_and_named() -> void:
	assert_true(InputMap.has_action(&"radio_next"))
	assert_ne(tr(&"SET_ACTION_RADIO_NEXT"), "SET_ACTION_RADIO_NEXT")


func test_radio_speaker_eq_and_engine_load_ducking() -> void:
	var m: MusicDirector = _director()
	m.play_score()
	assert_false(m.is_radio_eq_active(), "menu score plays full-range without cab speaker EQ")
	m.set_engine_load(1.0, 1.0)
	m._process(0.5)
	assert_almost_eq(m.player.volume_db, 0.0, 0.001, "menu score ignores engine load")
	m.start_radio(&"sur_sangam")
	assert_true(m.is_radio_eq_active(), "cab radio enables dashboard speaker EQ on Music bus")
	m.set_engine_load(1.0, 1.0)
	m._process(0.5)
	assert_lt(m.player.volume_db, -3.0, "heavy engine load ducks the cab radio")
	m.set_engine_load(0.0, 0.3)
	m._process(1.0)
	assert_almost_eq(m.player.volume_db, 0.0, 0.01, "coasting restores cab radio level")
	m.tune(MusicDirector.OFF, false)
	assert_false(m.is_radio_eq_active(), "radio off bypasses cab speaker EQ")

