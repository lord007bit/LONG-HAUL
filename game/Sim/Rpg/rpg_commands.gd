class_name RpgCommands
extends RefCounted
## Typed commands for the owner-driver's RPG state: background, skill and
## attribute allocation, specialisations and rest stops.


## Applies a background's starting attributes (allowed until the first
## contract is accepted; a fresh career starts as Khalasi se Driver).
class ChooseBackground extends SimCommand:
	var background_id: StringName

	func _init(p_background: StringName) -> void:
		background_id = p_background

	func command_name() -> StringName:
		return &"ChooseBackground"

	func apply(world: SimWorld) -> SimResult:
		var b: Dictionary = CareerData.shared().background(background_id)
		if b.is_empty():
			return SimResult.failure(&"ERR_RPG_UNKNOWN_BACKGROUND", {"background": String(background_id)})
		if world.profile.background_locked:
			return SimResult.failure(&"ERR_RPG_BACKGROUND_LOCKED")
		RpgCommands.apply_background(world.profile, background_id)
		return SimResult.success([SimEvent.new(&"background_chosen", world.clock.game_seconds, {"background": String(background_id)})])


## Sets a profile to a background's starting attributes. Points earned by
## levelling and already placed are refunded to attr_points, so switching
## background (before the first contract) never loses a point.
static func apply_background(p: RpgProfile, background_id: StringName) -> void:
	var old: Dictionary = CareerData.shared().background(p.background).get("attributes", {})
	var placed: int = 0
	for a: StringName in p.attributes:
		placed += maxi(int(p.attributes[a]) - int(old.get(String(a), 0)), 0)
	var b: Dictionary = CareerData.shared().background(background_id)
	p.background = background_id
	p.attributes.clear()
	for a: String in b.get("attributes", {}):
		p.attributes[StringName(a)] = int(b["attributes"][a])
	p.attr_points += placed


class AllocateSkill extends SimCommand:
	var node_id: StringName

	func _init(p_node: StringName) -> void:
		node_id = p_node

	func command_name() -> StringName:
		return &"AllocateSkill"

	func apply(world: SimWorld) -> SimResult:
		var p: RpgProfile = world.profile
		var prob: Dictionary = RpgRules.allocate_problem(p, node_id)
		if not prob.is_empty():
			return SimResult.failure(prob["key"], prob["args"])
		p.skills[node_id] = p.rank(node_id) + 1
		p.skill_points -= 1
		return SimResult.success([SimEvent.new(&"skill_learned", world.clock.game_seconds,
			{"skill": String(node_id), "rank": p.rank(node_id), "points_left": p.skill_points})])


class AllocateAttribute extends SimCommand:
	var attribute_id: StringName

	func _init(p_attr: StringName) -> void:
		attribute_id = p_attr

	func command_name() -> StringName:
		return &"AllocateAttribute"

	func apply(world: SimWorld) -> SimResult:
		var p: RpgProfile = world.profile
		if not CareerData.shared().attribute_ids().has(attribute_id):
			return SimResult.failure(&"ERR_RPG_UNKNOWN_ATTRIBUTE", {"attribute": String(attribute_id)})
		if p.attr_points <= 0:
			return SimResult.failure(&"ERR_RPG_NO_ATTRIBUTE_POINTS")
		if p.attr(attribute_id) >= int(CareerData.shared().progression["attribute_max"]):
			return SimResult.failure(&"ERR_RPG_ATTRIBUTE_MAXED")
		p.attributes[attribute_id] = p.attr(attribute_id) + 1
		p.attr_points -= 1
		return SimResult.success([SimEvent.new(&"attribute_raised", world.clock.game_seconds,
			{"attribute": String(attribute_id), "value": p.attr(attribute_id)})])


class ChooseSpecialisation extends SimCommand:
	var spec_id: StringName

	func _init(p_spec: StringName) -> void:
		spec_id = p_spec

	func command_name() -> StringName:
		return &"ChooseSpecialisation"

	func apply(world: SimWorld) -> SimResult:
		var prob: Dictionary = RpgRules.specialisation_problem(world.profile, spec_id)
		if not prob.is_empty():
			return SimResult.failure(prob["key"], prob["args"])
		world.profile.specialisations.append(spec_id)
		return SimResult.success([SimEvent.new(&"specialisation_chosen", world.clock.game_seconds, {"spec": String(spec_id)})])


## A rest stop (rpg §9): tea, dhaba meal, bed at a Vishram Ghar or a night in
## the cab. Pays the food_rest account, recovers fatigue and resets the
## continuous-driving counter (sleep also resets the day's hours). The caller
## then advances the clock by the event's "minutes".
class Rest extends SimCommand:
	var kind: StringName
	var region: StringName

	func _init(p_kind: StringName, p_region: StringName = &"") -> void:
		kind = p_kind
		region = p_region

	func command_name() -> StringName:
		return &"Rest"

	func apply(world: SimWorld) -> SimResult:
		var rests: Dictionary = CareerData.shared().progression["fatigue"]["rests"]
		if not rests.has(String(kind)):
			return SimResult.failure(&"ERR_RPG_UNKNOWN_REST", {"rest": String(kind)})
		var r: Dictionary = rests[String(kind)]
		var cost: int = int(r["cost_inr"]) * 100
		if world.credit.available(world) < cost:
			return SimResult.failure(&"ERR_LEDGER_INSUFFICIENT_FUNDS", {"amount": {"money": cost}})
		var p: RpgProfile = world.profile
		var before: float = p.fatigue
		p.fatigue = clampf(snappedf(p.fatigue - RpgRules.rest_recovery(p, kind), 0.0001), 0.0, 100.0)
		p.drive_cont_s = 0
		if int(r["minutes"]) >= 480:
			p.drive_today_s = 0
		if cost > 0:
			FleetState.post(world, &"food_rest", &"cash", cost, &"rest", &"FIN_MEMO_DHABA_MEAL" if kind != &"sleep_bed" else &"FIN_MEMO_REST_STAY", world.fleet.active_truck)
		if kind == &"meal" and region != &"":
			p.add_to_set("meal_regions", String(region))
		return SimResult.success([SimEvent.new(&"rested", world.clock.game_seconds,
			{"kind": String(kind), "minutes": int(r["minutes"]), "cost": cost, "before": before, "after": p.fatigue})])
