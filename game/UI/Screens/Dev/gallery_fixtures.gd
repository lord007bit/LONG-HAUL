class_name GalleryFixtures
extends RefCounted
## Fixture view-models for the component gallery and UI tests. Place, cargo and
## vehicle names are String IDs; person names are generated data.


static func vehicle() -> Dictionary:
	return {"id": &"veh_0001", "name_key": &"VEH_SAHYADRI_LP1109_NAME", "plate": "MH 25 AB 4021",
		"status": StatusBadge.Status.OK, "status_key": &"BIZ_VEHICLE_STATUS_ON_TRIP",
		"condition_pm": 640, "fuel_l": 72, "fuel_capacity_l": 160, "location_key": &"MAP_CITY_SOLAPUR"}


static func driver() -> Dictionary:
	return {"id": &"drv_0007", "name": "Ramesh Pawar", "skill": 3, "fatigue_pm": 420,
		"wage_paise_per_day": Money.rupees(850), "status": StatusBadge.Status.OK, "status_key": &"BIZ_DRIVER_STATUS_AVAILABLE"}


static func depot() -> Dictionary:
	return {"id": &"dep_0001", "name_key": &"BIZ_DEPOT_NAME_DHARASHIV_YARD", "city_key": &"MAP_CITY_DHARASHIV",
		"used_slots": 7, "total_slots": 8, "cost_paise_per_day": Money.rupees(2400), "modules": 3}


static func contract() -> Dictionary:
	return {"id": &"con_0042", "cargo_key": &"CARGO_CEMENT_NAME", "from_key": &"MAP_CITY_DHARASHIV", "to_key": &"MAP_CITY_PUNE",
		"weight_kg": 9000, "distance_km": 258, "reward": Money.rupees(26400), "deadline_hours": 14, "eligible": true}


static func route() -> Dictionary:
	return {"from_key": &"MAP_CITY_DHARASHIV", "to_key": &"MAP_CITY_PUNE", "econ_km": 258, "minutes": 395,
		"toll_paise": Money.rupees(1290), "fuel_litres": 47, "fuel_paise": Money.mul_ratio(Money.rupees(47), 9783, 100),
		"total_paise": Money.rupees(1290) + Money.mul_ratio(Money.rupees(47), 9783, 100),
		"rest_stops": [&"MAP_POI_DHABA_SAHYADRI"]}


static func achievement() -> Dictionary:
	return {"id": &"ach_first_ghat", "title_key": &"ACH_FIRST_GHAT_DESCENT_TITLE", "desc_key": &"ACH_FIRST_GHAT_DESCENT_DESC",
		"progress": 1, "target": 1, "unlocked_day": 3}


static func skill_tree() -> Dictionary:
	return {
		"nodes": [
			{"id": &"drv_smooth", "name_key": &"RPG_SKILL_DRIVER_SMOOTH_SHIFTING", "max_rank": 3, "pos": Vector2(10, 20), "state": SkillNode.State.OWNED, "rank": 2},
			{"id": &"drv_fuel", "name_key": &"RPG_SKILL_DRIVER_FUEL_EFFICIENCY", "max_rank": 3, "pos": Vector2(230, 0), "state": SkillNode.State.AVAILABLE, "rank": 0},
			{"id": &"drv_ghat", "name_key": &"RPG_SKILL_DRIVER_GHAT_MASTERY", "max_rank": 1, "pos": Vector2(230, 110), "state": SkillNode.State.LOCKED, "rank": 0},
		],
		"links": [{"from": &"drv_smooth", "to": &"drv_fuel"}, {"from": &"drv_smooth", "to": &"drv_ghat"}],
	}
