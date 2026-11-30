extends SceneTree
## Fleet economics probe (Stage 5 §8.1 / Stage 6 A1): a 40-truck company on
## dispatch rules runs `--days` game days under each hours policy; prints
## ₹/day and the cost split by expense account (ledger deltas after a
## 3-day warm-up). Pure Sim, no autoloads:
##   godot --headless --path game -s tools/balance/fleet_probe.gd -- --days=20 --seed=777

const TRUCKS: int = 40
const SPLIT: Array[StringName] = [&"fuel", &"salaries", &"tolls", &"maintenance", &"food_rest", &"insurance", &"fines", &"depot_costs", &"fees", &"interest", &"business_tax", &"training"]


func _init() -> void:
	var days: int = 20
	var seed_value: int = 777
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--days="):
			days = int(a.trim_prefix("--days="))
		elif a.begins_with("--seed="):
			seed_value = int(a.trim_prefix("--seed="))
	var out: Dictionary = {}
	for policy: StringName in [&"extended", &"legal"]:
		out[policy] = _run(policy, days, seed_value)
	print("FLEET_PROBE ", JSON.stringify(out))
	quit(0)


func _run(policy: StringName, days: int, seed_value: int) -> Dictionary:
	var w: SimWorld = FleetFixture.company(seed_value, 2_000_000_000)
	w.profile.skills[&"fleet_management"] = 2
	for i: int in TRUCKS:
		var t: FleetTruck = FleetFixture.add_truck(w, &"lp1109" if i % 4 != 0 else &"signa_3523", FleetFixture.PLACES[i % FleetFixture.PLACES.size()])
		FleetFixture.add_driver(w, t, 2 + i % 10)
	FleetFixture.staff_office(w, 40)
	w.execute(BusinessCommands.SetHoursPolicy.new(policy))
	w.execute(BusinessCommands.SetDispatchRules.new(true))
	for h: int in 72:
		w.tick(SimClock.SECONDS_PER_HOUR)
	var b0: Dictionary = {}
	for acc: StringName in SPLIT + [&"freight_income", &"cash"] as Array[StringName]:
		b0[acc] = w.ledger.balance(acc)
	var km0: float = _km(w)
	for h: int in days * 24:
		w.tick(SimClock.SECONDS_PER_HOUR)
	var cost: Dictionary = {}
	var total: int = 0
	for acc: StringName in SPLIT:
		var d: int = w.ledger.balance(acc) - int(b0[acc])
		cost[acc] = d
		total += d
	var share: Dictionary = {}
	for acc: StringName in SPLIT:
		if int(cost[acc]) != 0:
			share[acc] = snappedf(100.0 * float(cost[acc]) / float(maxi(total, 1)), 0.1)
	var income: int = w.ledger.balance(&"freight_income") - int(b0[&"freight_income"])
	var km: float = _km(w) - km0
	return {"inr_per_day": roundi(float(w.ledger.balance(&"cash") - int(b0[&"cash"])) / 100.0 / float(days)),
		"income_inr_per_day": roundi(float(income) / 100.0 / float(days)), "cost_inr_per_day": roundi(float(total) / 100.0 / float(days)),
		"km_per_truck_day": roundi(km / float(TRUCKS * days)), "maint_inr_per_km": snappedf(float(cost[&"maintenance"]) / 100.0 / maxf(km, 1.0), 0.01),
		"share_pct": share}


func _km(w: SimWorld) -> float:
	var s: float = 0.0
	for id: StringName in w.fleet.truck_ids():
		s += w.fleet.truck(id).condition.odometer_km
	return s
