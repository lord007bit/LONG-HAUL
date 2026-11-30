class_name FleetUi
extends RefCounted
## Shared presentation helpers for the garage, dealer and workshop screens:
## the fixture career (so each screen always shows real Sim data, like the
## ledger prototype), sim-event → toast mapping and paint colours.

const FIXTURE_SEED: int = 20261129
const TOASTS: Dictionary = {
	&"truck_acquired": [&"DLR_TOAST_BOUGHT", "price"],
	&"truck_sold": [&"DLR_TOAST_SOLD", "proceeds"],
	&"active_truck_changed": [&"GAR_TOAST_ACTIVE", ""],
	&"truck_inspected": [&"WSH_TOAST_INSPECTED", ""],
	&"truck_repaired": [&"WSH_TOAST_REPAIRED", "cost"],
	&"truck_serviced": [&"WSH_TOAST_SERVICED", "cost"],
	&"upgrade_installed": [&"GAR_TOAST_UPGRADE", "cost"],
	&"body_changed": [&"WSH_TOAST_BODY", "cost"],
	&"truck_customised": [&"GAR_TOAST_CUSTOMISED", "cost"],
}


## A career for the screen to work on: the active one, or a seeded starter
## career when the screen is opened from the main menu without one.
static func ensure_career() -> SimWorld:
	if not SimHost.has_world():
		SimHost.new_career(FIXTURE_SEED)
	return SimHost.world


## Where the active truck stands (the open world spawns there).
static func truck_place() -> StringName:
	var t: FleetTruck = SimHost.world.fleet.active() if SimHost.has_world() else null
	return t.location if t != null and t.location != &"" else &"dharashiv"


## [key, args] for a fleet sim event, or [] if it has no toast.
static func toast_for(e: SimEvent) -> Array:
	if not TOASTS.has(e.type):
		return []
	var spec: Array = TOASTS[e.type]
	var args: Dictionary = {}
	if String(spec[1]) != "":
		args["amount"] = {"money": int(e.payload.get(String(spec[1]), 0))}
	return [spec[0], args]


static func paint_color(cat: TruckCatalog, paint_id: StringName) -> Color:
	return Color(String(FleetPricing.cosmetic_entry(cat, "paints", paint_id).get("hex", "c4623a")))


## Clears a container of runtime rows.
static func clear(box: Node) -> void:
	for c: Node in box.get_children():
		box.remove_child(c)
		c.queue_free()


## Adds KeyValueRows from FleetViews rows ({label_key, value_key, args} or {label_key, money}).
static func add_rows(box: Node, rows: Array[Dictionary]) -> void:
	for r: Dictionary in rows:
		var kv: KeyValueRow = KeyValueRow.create(StringName(r["label_key"]))
		if r.has("money"):
			kv.set_money(int(r["money"]))
		else:
			kv.set_value(StringName(r["value_key"]), r.get("args", {}))
		box.add_child(kv)


static func cash(world: SimWorld) -> int:
	return world.ledger.balance(&"cash")


## Header cash label: cash in hand, or the drawn overdraft against its limit
## while the bank's line is in use (business-economy §11).
static func set_cash_label(label: LocLabel, world: SimWorld) -> void:
	var drawn: int = CreditLine.drawn(world)
	if drawn > 0:
		label.set_key(&"GAR_CASH_OVERDRAFT", {"drawn": {"money": drawn}, "limit": {"money": world.credit.limit_paise}})
	else:
		label.set_key(&"GAR_CASH", {"amount": {"money": cash(world)}})
