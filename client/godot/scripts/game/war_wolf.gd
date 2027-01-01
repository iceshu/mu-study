extends "res://scripts/game/animal_view.gd"

# Body, scale, measured skinned back Y at |Z| < .075 for Idle and Walk.
const TIERS := [
	["horse_1074", 2.08, .727, .672], ["stag_1076", 2.18, .758, .700],
	["bull_1082", 2.15, .812, .785], ["wolf_1078", 2.68, .628, .581],
]
const RIDER_HIP := .43 # KayKit hips .39–.41, slight overlap with saddle.
var walk_height: float
var idle_height: float
var rider: Skeleton3D
var seat_height: float

func _init(tier: int, band: int) -> void:
	var spec: Array = TIERS[tier - 1]
	super(spec[0])
	scale = Vector3.ONE * (float(spec[1]) + .06 * band)
	idle_height = scale.y * float(spec[2]) - RIDER_HIP
	walk_height = scale.y * float(spec[3]) - RIDER_HIP
	seat_height = idle_height

func update_pose(model: Node3D, moving: bool, delta: float) -> void:
	walk(moving)
	seat_height = move_toward(seat_height, walk_height if moving else idle_height, (idle_height - walk_height) * delta / .15)
	if rider: return
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty(): return
	rider = skeletons[0]
	# KayKit legs: spread away from the spine and swing forward (+Z).
	for side in [".l", ".r"]:
		var thigh := rider.find_bone("upperleg" + side)
		var knee := rider.find_bone("lowerleg" + side)
		if thigh < 0 or knee < 0: continue
		var upper := rider.get_bone_global_rest(thigh)
		var lower := rider.get_bone_global_rest(knee)
		var spread := signf(upper.origin.x) * 1.0
		var bend := Basis(Vector3.BACK, spread) * Basis(Vector3.RIGHT, -.68)
		lower.origin = upper.origin + bend * (lower.origin - upper.origin)
		upper.basis = bend * upper.basis
		rider.set_bone_global_pose_override(thigh, upper, 1.0, true)
		rider.set_bone_global_pose_override(knee, lower, 1.0, true)
