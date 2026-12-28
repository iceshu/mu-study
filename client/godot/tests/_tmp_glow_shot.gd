extends SceneTree

## 临时验证脚本（2026-11-04 自发光/氛围光）：对准四个发光地标各拍一张特写，
## 并打印地标包围盒在屏幕上的投影矩形，方便外部做前后像素差分。
const OUT_DIR := "/home/hatch/workspace/screenshots/batch_integration/"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 50)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for _i in range(10):
		await process_frame

	var rig = world.camera_rig
	rig.target = null

	var targets := [
		["landmark_tree", "mu_landmark_tree", Vector3(38, 0, 53), 16.0],
		["fountain", "mu_fountain", Vector3(52.5, 0, 55.5), 12.0],
		["stone_a", "mu_stone_a", Vector3(55, 0, 52), 9.0],
		["deadtree", "mu_deadtree", Vector3(41, 0, 47), 12.0],
	]
	for t in targets:
		var label: String = t[0]
		var prop_name: String = t[1]
		var center: Vector3 = t[2]
		var dist: float = t[3]
		# rig 放在地标脚下，yaw 180 → 相机在地标南侧，向北看它
		rig.global_position = Vector3(center.x, 0.0, center.z)
		rig._target_yaw = 180.0
		rig._target_pitch = 18.0
		rig._target_distance = dist
		rig.yaw_deg = 180.0
		rig.pitch_deg = 18.0
		rig.distance = dist
		for _k in range(3):
			await create_timer(0.5).timeout
			await RenderingServer.frame_post_draw
		var cam: Camera3D = rig.get_node("Camera3D")
		cam.make_current()
		for _k in range(2):
			await create_timer(1.0).timeout
			await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		var out := OUT_DIR + "glow_%s.png" % label
		var err := img.save_png(out)
		# 地标世界包围盒 → 屏幕投影矩形
		var prop := _find_prop(world._props_root, prop_name)
		var rect := "n/a"
		if prop != null:
			var aabb := _world_aabb(prop)
			var pts: Array = []
			for i in range(8):
				var c := aabb.get_center()
				c.x = aabb.position.x if i % 2 == 0 else aabb.position.x + aabb.size.x
				c.z = aabb.position.z if i < 4 else aabb.position.z + aabb.size.z
				c.y = aabb.position.y if i % 4 < 2 else aabb.position.y + aabb.size.y
				pts.append(cam.unproject_position(c))
			var xs: Array = []
			var ys: Array = []
			for p in pts:
				xs.append((p as Vector2).x)
				ys.append((p as Vector2).y)
			rect = "[%d,%d .. %d,%d]" % [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())]
		print("GLOW_SHOT %s err=%d path=%s screen_rect=%s" % [label, err, out, rect])
	quit(0)

func _find_prop(root_node: Node, key: String) -> Node3D:
	for c in root_node.get_children():
		var n3 := c as Node3D
		if n3 != null and str(n3.name) == key:
			return n3
	return null

func _world_aabb(node: Node) -> AABB:
	var gmin := Vector3(1e9, 1e9, 1e9)
	var gmax := Vector3(-1e9, -1e9, -1e9)
	var found := false
	var meshes: Array = []
	_collect_mi(node, meshes)
	for m in meshes:
		var mi := m as MeshInstance3D
		var w: AABB = mi.global_transform * mi.get_aabb()
		gmin = Vector3(minf(gmin.x, w.position.x), minf(gmin.y, w.position.y), minf(gmin.z, w.position.z))
		gmax = Vector3(maxf(gmax.x, w.position.x + w.size.x), maxf(gmax.y, w.position.y + w.size.y), maxf(gmax.z, w.position.z + w.size.z))
		found = true
	if not found:
		return AABB()
	return AABB(gmin, gmax - gmin)

func _collect_mi(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect_mi(c, out)
