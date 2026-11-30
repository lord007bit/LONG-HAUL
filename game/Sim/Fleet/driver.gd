class_name Driver
extends RefCounted
## A hired (or candidate) AI driver (business-economy §6). Skills are 0..1;
## morale and fatigue 0..100. `potential` is hidden until the Recruitment
## skill reveals traits/potential. Salary accrues daily and is billed with
## the compressed month (like loans), so the ledger is exact in paise.

const IDLE: StringName = &"idle"
const ON_TRIP: StringName = &"on_trip"
const TRAINING: StringName = &"training"
const SUSPENDED: StringName = &"suspended"

var id: StringName = &""
var name: String = ""                 # generated person name (data, not UI text)
var female: bool = false
var age: int = 30
var home_region: StringName = &"marathwada"
var level: int = 1
var xp: int = 0
var driving: float = 0.5               # pace + accident risk
var fuel_eff: float = 0.5              # diesel use
var care: float = 0.5                  # cargo damage
var ghat: float = 0.4                  # ghat speed and risk
var reliability: float = 0.6           # gate delays, no-shows
var potential: float = 0.5             # hidden: growth per level
var traits: Array[StringName] = []
var certs: Array[StringName] = []
var salary_month_paise: int = 0
var expectation_month_paise: int = 0
var morale: float = 70.0
var fatigue: float = 0.0
var status: StringName = IDLE
var truck: StringName = &""
var depot: StringName = &""            # home depot (&"" = none)
var place: StringName = &"dharashiv"   # where the driver is now (idle)
var hired_day: int = -1
var probation_until: int = -1
var warnings: int = 0
var low_morale_days: int = 0
var training_until: int = -1
var training_course: StringName = &""
var trips: int = 0
var km: float = 0.0
var accidents: int = 0
var drive_today_s: int = 0
var drive_cont_s: int = 0
var drive_day: int = -1
var accrued_salary_paise: int = 0
var _salary_carry: int = 0


func has_trait(t: StringName) -> bool:
	return traits.has(t)


## Sum/product of a trait effect over this driver's traits.
func trait_effect(key: String, default_value: float = 1.0) -> float:
	var v: float = default_value
	var bd: BusinessData = BusinessData.shared()
	for t: StringName in traits:
		var eff: Dictionary = bd.trait_def(t).get("effects", {})
		if eff.has(key):
			if key.ends_with("_add"):
				v += float(eff[key])
			else:
				v *= float(eff[key])
	return v


## Stars 1..5 for cards (driving skill).
func stars() -> int:
	return clampi(1 + int(driving * 5.0), 1, 5)


func daily_salary_paise() -> int:
	return salary_month_paise * 12 / FleetPricing.DAYS_PER_YEAR


## One game day of salary accrual (carried remainder, exact paise).
func accrue_day() -> void:
	var num: int = salary_month_paise * 12 + _salary_carry
	accrued_salary_paise += num / FleetPricing.DAYS_PER_YEAR
	_salary_carry = num % FleetPricing.DAYS_PER_YEAR


## Snaps the float state (see VehicleCondition.quantize).
func quantize() -> void:
	driving = snappedf(driving, 1e-9)
	fuel_eff = snappedf(fuel_eff, 1e-9)
	care = snappedf(care, 1e-9)
	ghat = snappedf(ghat, 1e-9)
	reliability = snappedf(reliability, 1e-9)
	potential = snappedf(potential, 1e-9)
	morale = snappedf(morale, 1e-9)
	fatigue = snappedf(fatigue, 1e-9)
	km = snappedf(km, 1e-6)


func serialize() -> Dictionary:
	return {"id": String(id), "name": name, "female": female, "age": age, "home": String(home_region), "level": level, "xp": xp,
		"driving": driving, "fuel_eff": fuel_eff, "care": care, "ghat": ghat, "reliability": reliability, "potential": potential,
		"traits": Array(traits).map(func(t: StringName) -> String: return String(t)),
		"certs": Array(certs).map(func(t: StringName) -> String: return String(t)),
		"salary": salary_month_paise, "expect": expectation_month_paise, "morale": morale, "fatigue": fatigue,
		"status": String(status), "truck": String(truck), "depot": String(depot), "place": String(place),
		"hired": hired_day, "probation": probation_until, "warnings": warnings, "low_days": low_morale_days,
		"training_until": training_until, "course": String(training_course), "trips": trips, "km": km, "accidents": accidents,
		"today": drive_today_s, "cont": drive_cont_s, "dday": drive_day, "acc_sal": accrued_salary_paise, "sal_carry": _salary_carry}


static func deserialize(d: Dictionary) -> Driver:
	var r: Driver = Driver.new()
	r.id = StringName(d.get("id", ""))
	r.name = String(d.get("name", ""))
	r.female = bool(d.get("female", false))
	r.age = int(d.get("age", 30))
	r.home_region = StringName(d.get("home", "marathwada"))
	r.level = int(d.get("level", 1))
	r.xp = int(d.get("xp", 0))
	r.driving = float(d.get("driving", 0.5))
	r.fuel_eff = float(d.get("fuel_eff", 0.5))
	r.care = float(d.get("care", 0.5))
	r.ghat = float(d.get("ghat", 0.4))
	r.reliability = float(d.get("reliability", 0.6))
	r.potential = float(d.get("potential", 0.5))
	for t: Variant in d.get("traits", []):
		r.traits.append(StringName(t))
	for c: Variant in d.get("certs", []):
		r.certs.append(StringName(c))
	r.salary_month_paise = int(d.get("salary", 0))
	r.expectation_month_paise = int(d.get("expect", 0))
	r.morale = float(d.get("morale", 70.0))
	r.fatigue = float(d.get("fatigue", 0.0))
	r.status = StringName(d.get("status", "idle"))
	r.truck = StringName(d.get("truck", ""))
	r.depot = StringName(d.get("depot", ""))
	r.place = StringName(d.get("place", "dharashiv"))
	r.hired_day = int(d.get("hired", -1))
	r.probation_until = int(d.get("probation", -1))
	r.warnings = int(d.get("warnings", 0))
	r.low_morale_days = int(d.get("low_days", 0))
	r.training_until = int(d.get("training_until", -1))
	r.training_course = StringName(d.get("course", ""))
	r.trips = int(d.get("trips", 0))
	r.km = float(d.get("km", 0.0))
	r.accidents = int(d.get("accidents", 0))
	r.drive_today_s = int(d.get("today", 0))
	r.drive_cont_s = int(d.get("cont", 0))
	r.drive_day = int(d.get("dday", -1))
	r.accrued_salary_paise = int(d.get("acc_sal", 0))
	r._salary_carry = int(d.get("sal_carry", 0))
	r.quantize()
	return r
