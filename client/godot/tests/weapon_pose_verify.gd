## Deterministic close-ups and geometry checks; no game camera/ground changes.
extends SceneTree
var failures := 0
const OUT := "/home/hatch/workspace/verification/bag-equip"
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.inventory.equip["weapon"] = {"tplId":2}
	var stage := Node3D.new()
	root.add_child(stage)
	var view = load("res://scripts/game/entity_view.gd").new()
	stage.add_child(view)
	view.setup(1,"Warrior",0,0,0,1)
	await process_frame
	view.set_process(false)
	var sk: Skeleton3D = view._weapon_skeleton(view._model)
	print("MODEL ",view._model.transform," SK ",sk.global_transform)
	print("CLIPS ",view._anim.get_animation_list())
	view._anim.pause()
	for i in sk.get_bone_count():
		if "RightHand" in sk.get_bone_name(i):
			print("BONE ",sk.get_bone_name(i)," ",sk.get_bone_global_pose(i)," WORLD ",sk.global_transform * sk.get_bone_global_pose(i))
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.position = Vector3(2.6,1.8,3.3)
	cam.look_at(Vector3(0,1,0))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35,-25,0)
	stage.add_child(sun)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for tpl in [2,1,9,10]:
		view.weapon_prop.set_item(tpl)
		for vp in [Vector2i(1280,720),Vector2i(844,390)]:
			root.size = vp
			await shot("weapon_%s%dx%d.png" % ["" if tpl == 2 else view.weapon_prop.family(tpl)+"_",vp.x,vp.y])
		print("PROP ",tpl," ",view.weapon_prop.shape_root.global_transform)
		check_geometry(view.weapon_prop, "idle %s" % view.weapon_prop.family(tpl))
	view.weapon_prop.set_item(2)
	for clip in view._anim.get_animation_list():
		if "SwordSlash" in clip:
			view._anim.play(clip)
			view._anim.pause()
			var length: float = view._anim.get_animation(clip).length
			for fraction in [0.0,0.25,0.5,0.75,1.0]:
				view._anim.seek(length*fraction,true)
				await process_frame
				print("SWING ",fraction," HAND ",view.weapon_prop.global_transform)
				root.size = Vector2i(1280,720)
				await shot("weapon_attack_%03d.png" % int(fraction*100))
			# Sample the entire clip, not just the screenshot poses.
			for sample in range(101):
				view._anim.seek(length * sample / 100.0, true)
				await process_frame
				check_geometry(view.weapon_prop, "swing %d" % sample)
	print("weapon_pose_verify: %d failures" % failures)
	stage.queue_free()
	await process_frame
	quit(1 if failures else 0)
func check_geometry(prop: BoneAttachment3D, label: String) -> void:
	var lowest := INF
	for child in prop.shape_root.get_children():
		if not child is MeshInstance3D: continue
		var box: AABB = child.get_aabb()
		for corner in range(8):
			lowest = minf(lowest, (child.global_transform * box.get_endpoint(corner)).y)
	# Geometry origin lies inside the handle (near its middle). It stays in the
	# palm at a constant bone-local offset, rather than following world space.
	var grip: Vector3 = prop.shape_root.global_position
	var wrist_distance := grip.distance_to(prop.global_position)
	var ok: bool = lowest > 0.1 and wrist_distance < 0.18
	print("%s: %s lowest=%.3fm wrist_to_grip=%.3fm" % ["PASS" if ok else "FAIL",label,lowest,wrist_distance])
	if not ok: failures += 1
func shot(filename: String) -> void:
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OUT+"/"+filename)
