## Per-class presentation lookup: class id -> catalog `key` -> assets/class_visuals.json.
## A class added in the admin backend without shipped art falls back to `default`.
extends Object
class_name ClassVisuals

const PATH := "res://assets/class_visuals.json"

static var _table: Dictionary = _load()

static func _load() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (parsed is Dictionary) or not (parsed as Dictionary).has("default"):
		push_error("ClassVisuals: %s missing or has no default entry" % PATH)
		return {"default": {}}
	return parsed

static func of(class_id: int) -> Dictionary:
	var entry: Variant = _table.get(ServerRules.class_key(class_id), null)
	return entry if entry is Dictionary else _table.default

static func model(class_id: int) -> String:
	return str(of(class_id).get("model", _table.default.get("model", "warrior.glb")))

static func portrait(class_id: int) -> String:
	return str(of(class_id).get("portrait", ""))

static func color(class_id: int, field: String, fallback: Color) -> Color:
	var v: Variant = of(class_id).get(field, null)
	if v is Array and (v as Array).size() >= 3:
		return Color(float(v[0]), float(v[1]), float(v[2]))
	return fallback

static func skill_sfx(class_id: int) -> String:
	return str(of(class_id).get("skillSfx", ""))

## role: "ring" (slot 1) / "blade" (slot 2) CombatEffect kinds.
static func vfx(class_id: int, role: String, fallback: String) -> String:
	var table: Variant = of(class_id).get("vfx", {})
	return str((table as Dictionary).get(role, fallback)) if table is Dictionary else fallback

## Attack presentation section: {clip, from, to, duration}. Empty = keep legacy full-clip play.
static func attack(class_id: int) -> Dictionary:
	var v: Variant = of(class_id).get("attack", _table.default.get("attack", null))
	return v if v is Dictionary else {}

## Idle loop start: {from}. Empty = play from the beginning (legacy).
static func idle(class_id: int) -> Dictionary:
	var v: Variant = of(class_id).get("idle", _table.default.get("idle", null))
	return v if v is Dictionary else {}

## Tiles covered by one walk/run cycle at speed_scale=1. 0 = leave playback rate alone.
static func walk_stride(class_id: int) -> float:
	var v: Variant = of(class_id).get("walkStride", _table.default.get("walkStride", 0.0))
	return float(v) if typeof(v) in [TYPE_FLOAT, TYPE_INT] else 0.0
