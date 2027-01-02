extends Node
class_name GameFeel
## Presentation only. Authoritative damage remains entirely on the server.
const TIERS := {
	"small": {"stop": 0.060, "trauma": 0.22},
	"medium": {"stop": 0.075, "trauma": 0.38},
	"large": {"stop": 0.090, "trauma": 0.52},
}
const AOE_WINDUP := 0.20
# Stop in seconds, flash in real microseconds (it must outlast the freeze).
const IMPACTS := {
	"basic": {"stop": 0.045, "trauma": 0.19, "flash": 80000},
	"melee": {"stop": 0.078, "trauma": 0.40, "flash": 112000},
	"arrow": {"stop": 0.038, "trauma": 0.23, "flash": 68000},
	"magic": {"stop": 0.055, "trauma": 0.31, "flash": 96000},
	"area": {"stop": 0.070, "trauma": 0.44, "flash": 118000},
}

static func impact(id: int) -> Dictionary:
	if id == 0: return IMPACTS.basic
	if ServerRules.skill(id).get("aoe", false): return IMPACTS.area
	if ServerRules.skill_kind(id) == "magic": return IMPACTS.magic
	return IMPACTS.arrow if ServerRules.skill_range(id) > 2 else IMPACTS.melee

var haptics_enabled := true # Future settings hook; all vibration goes through vibrate().
var _stop_id := 0
var _stopping := false
var _restore_scale := 1.0
var hit_stop_calls := 0 ## Test/observability: increments once per hit_stop() entry.

func hit_stop(duration: float) -> void:
	hit_stop_calls += 1
	if not _stopping:
		_restore_scale = Engine.time_scale
	_stopping = true
	_stop_id += 1
	var token := _stop_id
	Engine.time_scale = 0.0
	# SceneTreeTimer consumes the current frame's delta, including time before
	# creation. Guard with a monotonic deadline so a long frame cannot end a
	# newly requested stop early. Tokens still cancel superseded restores.
	var deadline := Time.get_ticks_usec() + int(duration * 1000000.0)
	while token == _stop_id and Time.get_ticks_usec() < deadline:
		await get_tree().process_frame
	if token == _stop_id:
		Engine.time_scale = _restore_scale
		_stopping = false

func landed(camera: CameraFollow, tier: String = "small", skill_id := -1) -> void:
	var preset: Dictionary = impact(skill_id) if skill_id >= 0 and tier != "large" else TIERS.get(tier, TIERS.small)
	if is_instance_valid(camera):
		camera.add_trauma(float(preset.trauma))
	hit_stop(float(preset.stop))
	vibrate(15)

## Raise shake/haptics to a higher tier without starting another hit-stop.
func upgrade_landed(camera: CameraFollow, from_tier: String, to_tier: String, skill_id := -1) -> void:
	var from_trauma := float(impact(skill_id).trauma if skill_id >= 0 else TIERS.get(from_tier, TIERS.small).trauma)
	var to_trauma := float(TIERS.get(to_tier, TIERS.small).trauma)
	var delta := maxf(0.0, to_trauma - from_trauma)
	if delta > 0.0 and is_instance_valid(camera):
		camera.add_trauma(delta)
	if delta > 0.0:
		vibrate(15)

func vibrate(milliseconds: int) -> void:
	if haptics_enabled and (OS.has_feature("android") or OS.has_feature("ios")):
		Input.vibrate_handheld(milliseconds)

func _exit_tree() -> void:
	_stop_id += 1
	if _stopping:
		Engine.time_scale = _restore_scale
		_stopping = false
