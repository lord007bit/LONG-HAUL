extends SceneTree
## Plays one story campaign with CampaignBot and prints progress every 5 real
## hours: level, chapter, company size, active main quests and time per chunk.
## Run from game/:
##   ENDING=merge|independent|patil SEED=4242 HOURS=140 \
##     godot --headless --path . -s ../tools/balance/campaign_probe.gd


const FLOW_ACCOUNTS: Array[StringName] = [&"freight_income", &"fuel", &"tolls", &"maintenance", &"salaries", &"interest",
	&"fines", &"insurance", &"depot_costs", &"fees", &"business_tax", &"training", &"food_rest", &"loans"]


func _init() -> void:
	var ending: StringName = StringName(_env("ENDING", "merge"))
	var b: CampaignBot = CampaignBot.new_campaign(int(_env("SEED", "4242")), ending)
	var stop_h: float = float(_env("HOURS", "140"))
	var h: float = 0.0
	var t_all: int = Time.get_ticks_msec()
	var flows: bool = _env("FLOWS", "") != ""
	var prev: Dictionary = {}
	var active_h: Dictionary = {}
	var last_h: float = 0.0
	while h < stop_h and not b.finished():
		h += float(_env("STEP", "5"))
		var t0: int = Time.get_ticks_msec()
		b.play_campaign(h)
		var act: Array[String] = []
		for id: StringName in CareerData.shared().quest_ids():
			if b.world.story.quest_state(id) == StoryState.ACTIVE and String(CareerData.shared().quest(id)["kind"]) == "main":
				act.append(String(id))
				active_h[id] = float(active_h.get(id, 0.0)) + (b.real_s / 3600.0 - last_h)
		last_h = b.real_s / 3600.0
		print("h %5.1f day %3d L%2d ch%d cash %9d od %8d/%8d trucks %2d drv %2d dep %d reg %s int %3d %6d ms active %s" % [
			b.real_s / 3600.0, b.world.clock.day(), b.world.profile.level, b.world.story.chapter,
			b.world.ledger.balance(&"cash") / 100, CreditLine.drawn(b.world) / 100, b.world.credit.limit_paise / 100, b.world.fleet.trucks.size(), b.world.business.drivers.size(),
			b.world.business.depots.depots.size(), b.world.business.registered, b.world.profile.integrity,
			Time.get_ticks_msec() - t0, act])
		if flows:
			var fl: String = "      trucks"
			for tid: StringName in b.world.fleet.truck_ids():
				var ft: FleetTruck = b.world.fleet.truck(tid)
				fl += " %s(%s%s)" % [tid, ft.model, " *" if tid == b.world.fleet.active_truck else ""]
			fl += " loans"
			for l: Variant in b.world.fleet.loans.values():
				var tl: TruckLoan = l
				fl += " %s/%s out %d emi %d missed %d" % [tl.kind, tl.truck_id, tl.outstanding_paise / 100, tl.emi_paise / 100, tl.missed]
			print(fl)
			var line: String = "      "
			for a: StringName in FLOW_ACCOUNTS:
				var v: int = b.world.ledger.balance(a) / 100
				line += "%s %+d  " % [a, v - int(prev.get(a, 0))]
				prev[a] = v
			print(line)
	print("ending '%s' at %.1f real h, rescues %d, wc loans %d, stuck %s, %d ms" % [b.world.story.ending, b.real_s / 3600.0, b.rescues, b.loans_taken, b.stuck, Time.get_ticks_msec() - t_all])
	var slow: Array[String] = []
	for id: StringName in active_h:
		if float(active_h[id]) >= 8.0:
			slow.append("%s %.0fh" % [id, float(active_h[id])])
	print("slow main quests (>= 8 real h active, chunk resolution): %s" % [slow])
	if b.world.story.ending == "" or _env("DUMP", "") != "":
		_dump(b)
	quit()


## Why the active main quests are not moving: their story contracts, states
## and what stops the player's truck taking them.
func _dump(b: CampaignBot) -> void:
	var w: SimWorld = b.world
	var t: FleetTruck = w.fleet.active()
	var cat: TruckCatalog = TruckCatalog.shared()
	print("growth reserve %d, cash %d" % [b._growth_reserve() / 100, w.ledger.balance(&"cash") / 100])
	for item: Variant in w.fleet.dealer_listings(&"dharashiv"):
		var it: Dictionary = item
		var price: int = int(it["price"])
		var down: int = FleetPricing.min_down_paise(cat, price, true)
		print("  listing %s %s price %d down %d payload %.0f problem %s" % [it["listing"], it["model"], price / 100, down / 100,
			cat.spec(StringName(it["model"])).max_payload_kg(), w.fleet.purchase_problem(w, cat, price, true, down, 60)])
	for did: StringName in BusinessData.shared().depot_ids():
		var lr: SimResult = null
		print("  depot %s allowed %s lease/mo %d owned %s" % [did, DepotRules.region_allowed(w, did), DepotRules.lease_day_paise(did) * SimClock.DAYS_PER_MONTH / 100, w.business.depots.has_depot(did)])
	print("  ch5_depot state %s, registered %s, depots %s" % [w.story.quest_state(&"ch5_depot"), w.business.registered, w.business.depots.ids()])
	for d: Driver in w.business.drivers.values():
		var dt: FleetTruck = w.fleet.truck(d.truck) if d.truck != &"" else null
		print("  driver %s status %s truck %s at %s certs %s place %s" % [d.id, d.status, d.truck, dt.location if dt else &"-", d.certs, d.place])
		if dt != null:
			var shown: int = 0
			for place: StringName in [dt.location, &"pune", &"solapur", &"dharashiv"]:
				w.execute(ContractCommands.OpenJobBoard.new(place))
				for c: Contract in w.contracts.offers(place):
					if shown < 6:
						shown += 1
						print("    %s %s->%s %s %d kg: %s" % [place, c.origin_place, c.dest_place, c.cargo, c.weight_kg, FleetSim.dispatch_problem(w, c, dt, d)])
	print("truck %s at %s model %s; targets %s; skipped %s" % [t.id if t else &"-", t.location if t else &"-", t.model if t else &"-", w.story.targets(w), b._skip.keys()])
	for id: StringName in CareerData.shared().quest_ids():
		if w.story.quest_state(id) != StoryState.ACTIVE:
			continue
		var q: Dictionary = w.story.quests[String(id)]
		print("  %s progress %s contracts %s" % [id, q["progress"], q.get("contracts", {})])
		for sid: Variant in (q.get("contracts", {}) as Dictionary):
			var c: Contract = w.contracts.find(StringName(q["contracts"][sid]))
			if c == null:
				print("    %s: contract gone" % sid)
				continue
			print("    %s: %s %s->%s cargo %s %d kg state %s expires in %.1f h; eligibility %s" % [sid, c.id, c.origin_place, c.dest_place, c.cargo, c.weight_kg,
				c.state, float(c.expires_at - w.clock.game_seconds) / 3600.0, ContractRules.eligibility(w, c, t) if t else {}])


func _env(k: String, d: String) -> String:
	var v: String = OS.get_environment(k)
	return v if v != "" else d
