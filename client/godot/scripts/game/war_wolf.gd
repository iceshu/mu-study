extends Node3D

# The imported walk/idle rotate the spine vertically. Keep the horizontal
# bind pose and articulate its four limbs in opposing diagonal pairs.
var phase := 0.0
var stride := 0.0
var rig: Skeleton3D
var rider: Skeleton3D
var limbs: Dictionary = {}

func _ready() -> void:
	var wolf: Node3D = load("res://assets/models/characters/mu_gen/mu_raklion_hound.glb").instantiate()
	add_child(wolf)
	rig = wolf.find_children("*", "Skeleton3D")[0]
	rig.reset_bone_poses()
	for side in ["Left", "Right"]:
		var sign_x := 1 if side == "Left" else -1
		for limb in ["UpLeg", "Arm"]:
			var index := rig.find_bone("mixamorig_" + side + limb)
			if index >= 0: limbs[index] = sign_x if limb == "Arm" else -sign_x

func update_pose(model: Node3D, moving: bool, delta: float) -> void:
	stride = move_toward(stride, 1.0 if moving else 0.0, delta * 6.0)
	phase = fmod(phase + delta * (13.0 if moving else 2.5), TAU)
	position.y = absf(sin(phase)) * 0.07 * stride
	for index in limbs:
		var pose := rig.get_bone_global_rest(index)
		pose.basis = pose.basis.rotated(Vector3.RIGHT, sin(phase) * stride * 0.46 * limbs[index])
		rig.set_bone_global_pose_override(index, pose, 1.0, true)
	if rider: return
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty(): return
	rider = skeletons[0]
	# Bend and spread the thighs, with lower legs hanging beside the saddle.
	for side in ["Left", "Right"]:
		var thigh := rider.find_bone("mixamorig_" + side + "UpLeg")
		var knee := rider.find_bone("mixamorig_" + side + "Leg")
		if thigh < 0 or knee < 0: continue
		var upper := rider.get_bone_global_rest(thigh)
		var lower := rider.get_bone_global_rest(knee)
		var bend := Basis(Vector3.FORWARD, -0.86 if side == "Left" else 0.86) * Basis(Vector3.RIGHT, -0.75)
		lower.origin = upper.origin + bend * (lower.origin - upper.origin)
		upper.basis = bend * upper.basis
		rider.set_bone_global_pose_override(thigh, upper, 1.0, true)
		rider.set_bone_global_pose_override(knee, lower, 1.0, true)
