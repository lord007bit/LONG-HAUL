extends SceneTree
## Monte-Carlo balance v1 (Stage 4). Plays N seeded careers with CareerBot
## and compares the medians with the design pacing table:
##   rpg-progression.md §5.2 (level by play time) and
##   business-economy.md §10 (Ch1 net income per game day).
## Pass = every median within +/-25 % of the target (the stage-0 acceptance
## rule). Writes a JSON report and exits non-zero on a miss.
##
##   godot --headless --path game -s /abs/path/tools/balance/balance_runner.gd \
##         -- [--careers=N] [--hours=H] [--out=path.json]

## Level -> target real hours (single values use the midpoint of a range).
const LEVEL_TARGETS: Dictionary = {2: 0.25, 5: 2.0, 10: 9.0}
## Ch1 (0-5 h) net income per game day, paise: ₹3,000-8,000 -> the band
## widened by 25 % on each side.
const CH1_INCOME_LO: float = 300000.0 * 0.75
const CH1_INCOME_HI: float = 800000.0 * 1.25
const TOLERANCE: float = 0.25


func _initialize() -> void:
	var careers: int = 24
	var hours: float = 11.0
	var out_path: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--careers="):
			careers = int(a.get_slice("=", 1))
		elif a.begins_with("--hours="):
			hours = float(a.get_slice("=", 1))
		elif a.begins_with("--out="):
			out_path = a.get_slice("=", 1)
	var t0: int = Time.get_ticks_msec()
	var level_times: Dictionary = {}
	var incomes: Array[float] = []
	var fails: Array[float] = []
	var per_career: Array[Dictionary] = []
	for i: int in careers:
		var bot: CareerBot = CareerBot.new_career(1000 + i * 7919)
		bot.play(hours)
		for l: int in LEVEL_TARGETS:
			if bot.level_at_s.has(l):
				if not level_times.has(l):
					level_times[l] = []
				(level_times[l] as Array).append(float(bot.level_at_s[l]) / 3600.0)
		var inc: float = bot.net_per_game_day(0.0, 5.0)
		incomes.append(inc)
		var total: int = bot.deliveries + bot.failed
		fails.append(float(bot.failed) / maxf(float(total), 1.0))
		per_career.append({"seed": 1000 + i * 7919, "level": bot.world.profile.level, "deliveries": bot.deliveries,
			"failed": bot.failed, "deadheads": bot.deadheads, "cash": bot.world.ledger.balance(&"cash"),
			"ch1_net_per_day": roundi(inc), "game_days": bot.world.clock.day(), "xp_total": bot.world.profile.xp_total,
			"xp_sources": bot.xp_sources, "km": roundi(bot.km),
			"xp_by_hour": [bot.xp_at(0.25), bot.xp_at(0.5), bot.xp_at(1.0), bot.xp_at(2.0), bot.xp_at(4.0), bot.xp_at(6.0), bot.xp_at(9.0), bot.xp_at(12.0)]})
	var rows: Array[Dictionary] = []
	var ok: bool = true
	for l: int in LEVEL_TARGETS:
		var arr: Array = level_times.get(l, [])
		var target: float = float(LEVEL_TARGETS[l])
		var reached: float = float(arr.size()) / float(careers)
		var med: float = _median(arr) if arr.size() * 2 > careers else INF
		var dev: float = (med - target) / target
		var pass_: bool = absf(dev) <= TOLERANCE
		ok = ok and pass_
		rows.append({"metric": "level_%d_real_h" % l, "target": target, "median": snappedf(med, 0.01),
			"deviation": snappedf(dev, 0.001), "reached_frac": reached, "pass": pass_})
	var inc_med: float = _median(incomes)
	var inc_pass: bool = inc_med >= CH1_INCOME_LO and inc_med <= CH1_INCOME_HI
	ok = ok and inc_pass
	rows.append({"metric": "ch1_net_income_paise_per_game_day", "target": "300000-800000", "median": roundi(inc_med),
		"deviation": 0.0, "pass": inc_pass})
	var fail_med: float = _median(fails)
	rows.append({"metric": "failed_delivery_frac", "target": "<= 0.10", "median": snappedf(fail_med, 0.001), "pass": fail_med <= 0.10})
	ok = ok and fail_med <= 0.10
	print("balance v1: %d careers x %.1f real h (%.1f s)" % [careers, hours, float(Time.get_ticks_msec() - t0) / 1000.0])
	for r: Dictionary in rows:
		print("  %-36s target %-14s median %-12s %s" % [r["metric"], str(r["target"]), str(r["median"]), "PASS" if bool(r["pass"]) else "MISS"])
	if out_path != "":
		var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string(JSON.stringify({"careers": careers, "hours": hours, "tolerance": TOLERANCE, "rows": rows, "per_career": per_career}, "  ", false))
		f.close()
	print("balance v1: ", "PASS" if ok else "MISS")
	quit(0 if ok else 1)


static func _median(a: Array) -> float:
	if a.is_empty():
		return INF
	var b: Array = a.duplicate()
	b.sort()
	var n: int = b.size()
	return float(b[n / 2]) if n % 2 == 1 else (float(b[n / 2 - 1]) + float(b[n / 2])) * 0.5
