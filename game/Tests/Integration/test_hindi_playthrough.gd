extends GutTest
## Stage L acceptance: the campaign played in Hindi. A CampaignBot plays each
## ending with the game language set to Hindi; everything the player would
## read along the way is rendered and checked with HindiCheck (no English left,
## no raw {placeholder}, no missing key):
##   * every dialogue node answered: speaker, line, choices, unmet reasons;
##   * every toast the run produced (story, fleet, bank notices);
##   * the read-only screens (journal quest / people / news tabs, company
##     dashboard) every few modelled hours; the phone tab and the job board
##     (which mark messages read / generate offers, and so would steer the
##     bot) and the ending card at the end.
## Also: the language never reaches the simulation (same seed, same hash in
## English and Hindi).

const MAX_REAL_H: float = 140.0
const CHECK_EVERY_H: float = 12.0

var _problems: PackedStringArray = []
var _lines: Dictionary = {}
var _checked: int = 0


func before_all() -> void:
	LocaleService.set_language("hi")


func after_all() -> void:
	LocaleService.set_language("en")
	SimHost.paused = false


func _text_ok(where: String, s: String) -> void:
	_checked += 1
	if s.strip_edges() == "":
		_problems.append("%s: empty text" % where)
		return
	for p: String in HindiCheck.problems(s):
		_problems.append("%s: %s in '%s'" % [where, p, s.left(90)])


func _on_node(d: Dictionary) -> void:
	var line: StringName = StringName(d.get("line_key", ""))
	_lines[line] = true
	if StringName(d.get("speaker_key", "")) != &"":
		_text_ok(String(line) + " speaker", LocaleService.text(StringName(d["speaker_key"])))
	_text_ok(String(line), LocaleService.text(line))
	for ch: Variant in d.get("choices", []):
		var c: Dictionary = ch
		_text_ok(String(c["key"]), LocaleService.text(StringName(c["key"])))
		if StringName(c.get("reason_key", "")) != &"":
			_text_ok(String(c["reason_key"]), LocaleService.text(StringName(c["reason_key"]), c.get("reason_args", {})))


func _scan_screen(name: String, make: Callable) -> void:
	var host: Control = Control.new()
	host.theme = ThemeFactory.build(UiTokens.Variant.DARK)
	host.size = Vector2(1600, 900)
	add_child_autofree(host)
	host.add_child(make.call())
	await wait_process_frames(2)
	var res: Dictionary = HindiCheck.scan(host)
	for p: String in res["problems"]:
		_problems.append("%s: %s" % [name, p])
	if int(res["devanagari"]) == 0:
		_problems.append("%s: no Hindi on screen" % name)
	host.queue_free()


func _scan_journal(tag: String, tabs: Array) -> void:
	for id: StringName in tabs:
		await _scan_screen("Journal_%s@%s" % [id, tag], func() -> Control:
			var d: DialogueScreen = DialogueScreen.create()
			d.apply_params({"tab": id})
			return d)


func _scan_screens(tag: String) -> void:
	await _scan_journal(tag, DialogueScreen.TABS.filter(func(id: StringName) -> bool: return id != &"phone"))
	await _scan_screen("Business@" + tag, func() -> Control: return BusinessScreen.create())


func _toasts_for(w: SimWorld, e: SimEvent) -> Array[Array]:
	var out: Array[Array] = StoryViews.toasts(e)
	out.append_array(FinanceNotices.toasts(w, e))
	var f: Array = FleetUi.toast_for(e)
	if not f.is_empty():
		out.append(f)
	return out


func _play(seed_value: int, ending: StringName) -> CampaignBot:
	_problems.clear()
	_lines.clear()
	_checked = 0
	LocaleService.missing_keys.clear()
	var b: CampaignBot = CampaignBot.new_campaign(seed_value, ending)
	b.world._event_log_limit = 1 << 30   # keep every event for the toast pass
	b.on_dialogue_node = _on_node
	SimHost.replace_world(b.world)
	SimHost.paused = true
	var next_check: float = 0.0
	while not b.finished() and b.real_s < MAX_REAL_H * 3600.0:
		b.play_campaign(b.real_s / 3600.0 + 4.0)
		if b.real_s / 3600.0 >= next_check:
			await _scan_screens("%.0fh" % (b.real_s / 3600.0))
			next_check += CHECK_EVERY_H
	var toasts: int = 0
	for e: SimEvent in b.world.event_log:
		for t: Array in _toasts_for(b.world, e):
			toasts += 1
			_text_ok("toast %s" % e.type, LocaleService.text(StringName(t[0]), t[1]))
	await _scan_journal("end", [&"phone"])
	await _scan_screen("JobBoard@end", func() -> Control: return JobBoardScreen.create())
	await _scan_screen("Ending", func() -> Control: return DialogueScreen.create())
	gut.p("hindi %s seed %d: ending '%s' at %.1f real h; %d dialogue lines, %d toasts, %d texts checked, %d problems" % [
		ending, seed_value, b.world.story.ending, b.real_s / 3600.0, _lines.size(), toasts, _checked, _problems.size()])
	assert_eq(b.world.story.ending, String(ending), "the campaign finishes in Hindi")
	assert_gt(_lines.size(), 60, "conversations were played")
	assert_gt(toasts, 50, "toasts were produced")
	assert_eq(_problems.size(), 0, "Hindi problems:\n" + "\n".join(_problems.slice(0, 40)))
	assert_eq(LocaleService.missing_keys.size(), 0, "missing keys: %s" % [LocaleService.missing_keys.keys()])
	return b


func test_merger_ending_in_hindi() -> void:
	await _play(4242, &"merge")


func test_cooperative_ending_in_hindi() -> void:
	await _play(4343, &"independent")


func test_patil_ending_in_hindi() -> void:
	await _play(4444, &"patil")


func _bot_hash(language: String, seed_value: int, ending: StringName, hours: float) -> String:
	LocaleService.set_language(language)
	var b: CampaignBot = CampaignBot.new_campaign(seed_value, ending)
	b.on_dialogue_node = func(d: Dictionary) -> void: LocaleService.text(StringName(d.get("line_key", "")))
	b.play_campaign(hours)
	return b.world.state_hash()


func test_language_never_reaches_the_simulation() -> void:
	var en: String = _bot_hash("en", 4343, &"independent", 30.0)
	var hi: String = _bot_hash("hi", 4343, &"independent", 30.0)
	assert_eq(hi, en, "same seed and choices: same world in English and Hindi")
	LocaleService.set_language("hi")
