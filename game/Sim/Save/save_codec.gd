class_name SaveCodec
extends RefCounted
## Pure save-envelope logic (no file IO; SaveService does IO). Wraps a
## SimWorld.serialize() payload with a format tag, version and SHA-256
## checksum, and runs registered migrations on load (architecture §6.5).

const FORMAT_TAG: String = "LHSAVE"
const CURRENT_VERSION: int = SimWorld.SAVE_VERSION

## version -> Callable(Dictionary payload) -> Dictionary payload (vN -> vN+1)
var _migrations: Dictionary = {}


func _init() -> void:
	register_migration(1, migrate_v1_to_v2)
	register_migration(2, migrate_v2_to_v3)
	register_migration(3, migrate_v3_to_v4)
	register_migration(4, migrate_v4_to_v5)
	register_migration(5, migrate_v5_to_v6)


## v1 -> v2 (Stage 2): adds regional weather and macro traffic state.
static func migrate_v1_to_v2(p: Dictionary) -> Dictionary:
	var out: Dictionary = p.duplicate(true)
	if not out.has("weather"):
		out["weather"] = WeatherState.new().serialize()
	if not out.has("traffic"):
		out["traffic"] = {"congestion": [1000, 1000, 1000, 1000, 1000, 1000]}
	return out


## v2 -> v3 (Stage 3): adds the fleet (an existing career keeps its money and
## starts with no owned truck record; the new ledger accounts are added by
## SimWorld.migrate on load).
static func migrate_v2_to_v3(p: Dictionary) -> Dictionary:
	var out: Dictionary = p.duplicate(true)
	if not out.has("fleet"):
		out["fleet"] = FleetState.new().serialize()
	return out


## v3 -> v4 (Stage 4): the profile, economy, contracts and story sections
## are absent; SimWorld.deserialize builds them (a default-background
## profile, half-full stockpiles, an empty board, the story started) and
## fills every fuel tank. Marked so that step runs after the version bump.
static func migrate_v3_to_v4(p: Dictionary) -> Dictionary:
	var out: Dictionary = p.duplicate(true)
	out["migrated_from"] = 3
	return out


## v4 -> v5 (Stage 5): no business section; SimWorld.deserialize builds an
## unregistered stage-1 company (the new ledger accounts are added on load).
static func migrate_v4_to_v5(p: Dictionary) -> Dictionary:
	return p.duplicate(true)


## v5 -> v6 (Stage 6 follow-up): no credit section; SimWorld.deserialize
## opens the cash-credit line (drawing any negative cash on it) and marks the
## first truck as the protected original.
static func migrate_v5_to_v6(p: Dictionary) -> Dictionary:
	return p.duplicate(true)


func register_migration(from_version: int, migration: Callable) -> void:
	_migrations[from_version] = migration


static func checksum(payload: Dictionary) -> String:
	return JSON.stringify(payload, "", true).sha256_text()


func encode(payload: Dictionary, meta: Dictionary = {}) -> String:
	var envelope: Dictionary = {
		"format": FORMAT_TAG,
		"version": int(payload.get("version", CURRENT_VERSION)),
		"checksum": checksum(payload),
		"meta": meta,
		"payload": payload,
	}
	return JSON.stringify(envelope, "", true)


## Returns {"ok": bool, "error_key": StringName, "payload": Dictionary, "meta": Dictionary}.
func decode(text: String, target_version: int = CURRENT_VERSION) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _fail(&"ERR_SAVE_CORRUPT")
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return _fail(&"ERR_SAVE_CORRUPT")
	var env: Dictionary = parsed
	if env.get("format", "") != FORMAT_TAG:
		return _fail(&"ERR_SAVE_WRONG_FORMAT")
	if typeof(env.get("payload")) != TYPE_DICTIONARY:
		return _fail(&"ERR_SAVE_CORRUPT")
	var payload: Dictionary = env["payload"]
	# JSON numbers come back as floats; normalise before hashing so the checksum
	# compares the same canonical text that was written.
	payload = _normalize(payload)
	if checksum(payload) != String(env.get("checksum", "")):
		return _fail(&"ERR_SAVE_CHECKSUM_MISMATCH")
	var version: int = int(env.get("version", 0))
	if version > target_version:
		return _fail(&"ERR_SAVE_NEWER_VERSION")
	while version < target_version:
		if not _migrations.has(version):
			return _fail(&"ERR_SAVE_NO_MIGRATION")
		payload = (_migrations[version] as Callable).call(payload)
		version += 1
		payload["version"] = version
	return {"ok": true, "error_key": &"", "payload": payload, "meta": env.get("meta", {})}


static func _fail(key: StringName) -> Dictionary:
	return {"ok": false, "error_key": key, "payload": {}, "meta": {}}


## Canonical save form of a payload (see _normalize).
static func canonical(payload: Dictionary) -> Dictionary:
	return _normalize(payload)


## Converts integral floats produced by the JSON parser back into ints, recursively.
static func _normalize(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var f: float = v
			if is_finite(f) and f == floorf(f) and absf(f) < 9.0e15:
				return int(f)
			return f
		TYPE_DICTIONARY:
			var d: Dictionary = {}
			for k: Variant in (v as Dictionary).keys():
				d[k] = _normalize((v as Dictionary)[k])
			return d
		TYPE_ARRAY:
			var a: Array = []
			for item: Variant in (v as Array):
				a.append(_normalize(item))
			return a
	return v
