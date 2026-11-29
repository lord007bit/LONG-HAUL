class_name LedgerFixture
extends RefCounted
## Deterministic demo/test data: a small owner-operator's month of trips.
## Every posting goes through ledger commands, so fixtures obey the same
## validation as gameplay. Amounts are (cal) illustrative values.


static func populate(world: SimWorld, days: int = 30, trips_per_day_max: int = 2) -> void:
	var rng: SimRng = SimRng.new(&"fixture", world.rng.master_seed ^ 0x5eed)
	if world.ledger.balance(&"cash") == 0:
		world.execute(LedgerCommands.InjectCapital.new(Money.rupees(500000)))
	for d: int in days:
		var trips: int = rng.next_int(0, trips_per_day_max)
		for t: int in trips:
			var km: int = rng.next_int(80, 420)
			var tonnes: int = rng.next_int(4, 9)
			# Freight ≈ ₹3.78 per tonne-km (business-economy pricing anchor).
			var freight: int = Money.mul_ratio(Money.rupees(km * tonnes), 378, 100)
			var cause: StringName = StringName("trip_%d_%d" % [d, t])
			world.execute(LedgerCommands.RecordIncome.new(&"freight_income", freight, cause, &"FIN_MEMO_FREIGHT_PAYMENT", {"truck": &"veh_0001"}))
			# Diesel ≈ ₹97.83/L at ~5.5 km/L for a loaded ICV.
			var litres: int = km * 10 / 55
			world.execute(LedgerCommands.RecordExpense.new(&"fuel", Money.mul_ratio(Money.rupees(litres), 9783, 100), cause, &"FIN_MEMO_DIESEL", {"truck": &"veh_0001"}))
			world.execute(LedgerCommands.RecordExpense.new(&"tolls", Money.rupees(km * 5), cause, &"FIN_MEMO_TOLL", {"truck": &"veh_0001"}))
			world.execute(LedgerCommands.RecordExpense.new(&"food_rest", Money.rupees(rng.next_int(150, 450)), cause, &"FIN_MEMO_DHABA_MEAL"))
		if d % 10 == 9:
			world.execute(LedgerCommands.RecordExpense.new(&"maintenance", Money.rupees(rng.next_int(2000, 9000)), StringName("service_%d" % d), &"FIN_MEMO_SERVICE", {"truck": &"veh_0001"}))
		world.tick(SimClock.SECONDS_PER_DAY)
