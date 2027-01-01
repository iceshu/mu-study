extends SceneTree

## 场景批量集成自检（2026-11-06）：
## 校验酒馆 v2 / 喷泉 / 风车 / 摊位 / 大树 的实际落点与缩放，
## 广场铠甲展示体的模型、缩放、idle 循环与"不可攻击"属性，
## 以及地面 4 张平铺贴图是否都绑到了 splatting shader 上。
##
## Run: xvfb-run -a godot --rendering-method gl_compatibility --audio-driver Dummy --path client/godot --script res://tests/scene_batch_verify.gd
## 输出: 每项一条 CHECK 行，最后一行 PASS/FAIL。

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var failures := 0
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 50)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	for _i in range(6):
		await process_frame

	var sx := float(app.my_pos.x)
	var sz := float(app.my_pos.y)

	# --- 1) 摆位与缩放 ---
	var props := _collect_props(world)
	# 2482a99: wider avenues, guarded grove + outer ring. d6756d9: distinct stall GLBs.
	var expect := [
		["mu_tavern", sx - 11.5, sz - 10.5, 8.279],
		["mu_fountain", sx + 2.5, sz + 0.5, 3.801],
		["mu_windmill", sx - 21.0, sz - 18.0, 10.216],
		["mu_stall", sx + 5.0, sz + 4.0, 2.561],
		["mu_stall_green", sx - 3.5, sz + 4.0, 2.15],
		["mu_stall_plain", sx + 3.0, sz - 4.0, 2.58],
		["mu_tree", sx + 6.5, sz - 17.5, 5.108],
		["mu_tree", sx + 21.0, sz + 5.5, 5.108],
		["mu_tree", sx + 8.5, sz + 19.0, 5.108],
		["mu_tree", sx - 23.430, sz + 20.451, 2.6814],
		["mu_tree", sx - 12.073, sz - 22.461, 2.4677],
		["mu_tree", sx + 12.237, sz - 28.591, 3.0081],
		# 第三批小道具（2026-11-06）：路灯×3 / 长椅 / 告示牌
		["mu_prop_lamp", sx - 2.0, sz + 0.0, 2.556],
		["mu_prop_lamp", sx + 0.0, sz + 5.0, 2.556],
		["mu_prop_lamp", sx + 8.0, sz - 1.0, 2.556],
		["mu_prop_bench", sx + 0.0, sz + 3.0, 1.121],
		["mu_prop_sign", sx - 1.0, sz - 4.0, 2.047],
	]
	for e in expect:
		var hit := _find_prop(props, str(e[0]), float(e[1]), float(e[2]))
		if hit == null:
			failures += 1
			print("FAIL: 没找到道具 ", e[0])
			continue
		var ok_pos := absf(hit.position.x - float(e[1])) < 0.05 and absf(hit.position.z - float(e[2])) < 0.05
		var ok_scale := absf(hit.scale.x - float(e[3])) < 0.005
		var ok_ground := absf(hit.position.y - world.height_at(hit.position.x, hit.position.z)) < 0.01
		if ok_pos and ok_scale and ok_ground:
			print("CHECK: %-12s pos=(%.2f, %.2f, %.2f) scale=%.3f ground_ok=true" % [e[0], hit.position.x, hit.position.y, hit.position.z, hit.scale.x])
		else:
			failures += 1
			print("FAIL: %-12s pos=(%.2f,%.2f,%.2f) scale=%.3f 期望 pos=(%.2f,%.2f) scale=%.3f ground_ok=%s" % [e[0], hit.position.x, hit.position.y, hit.position.z, hit.scale.x, e[1], e[2], e[3], str(ok_ground)])

	var tree_count := 0
	for p in props:
		if _matches_prop(p, "mu_tree"):
			tree_count += 1
	if tree_count == 6:
		print("CHECK: mu_tree 数量 = 6（内圈 3 + 外圈 3）")
	else:
		failures += 1
		print("FAIL: mu_tree 数量 = ", tree_count, "（应为 6）")

	# --- 2) 铠甲展示体 ---
	var armor = world._entities.get(9001)
	if armor == null:
		failures += 1
		print("FAIL: 没有生成铠甲展示体实体 (id=9001)")
	else:
		var ok_kind: bool = armor.kind == 2          # NPC 通道
		var ok_model: bool = armor._model != null and str(armor._model.name).to_lower().contains("armor")
		var ok_scale: bool = armor._model != null and absf(float(armor._model.scale.x) - 2.4014) < 0.005
		var ok_pos: bool = absf(float(armor.position.x) - sx) < 0.01 and absf(float(armor.position.z) - (sz - 2.0)) < 0.01
		var clip := ""
		if armor._anim != null:
			clip = str(armor._anim.current_animation)
		var ok_idle := clip.to_lower().contains("idle")
		if ok_kind and ok_model and ok_scale and ok_pos and ok_idle:
			print("CHECK: 铠甲展示体 kind=2 model=%s scale=%.4f pos=(%.2f,%.2f) anim=%s" % [str(armor._model.name), float(armor._model.scale.x), float(armor.position.x), float(armor.position.z), clip])
		else:
			failures += 1
			print("FAIL: 铠甲展示体 kind=%s model_ok=%s scale_ok=%s pos_ok=%s anim=%s" % [str(ok_kind), str(ok_model), str(ok_scale), str(ok_pos), str(clip)])
		# 不可攻击：客户端只对 kind==1 的怪物发起自动攻击
		if armor.kind != 1:
			print("CHECK: 铠甲展示体不参与战斗判定（kind=2，无血条/无受击）")
		else:
			failures += 1
			print("FAIL: 铠甲展示体 kind 不是 2")
		# 不占职业槽：class_id 复用现有职业 1
		if armor._class_id == 1:
			print("CHECK: 铠甲展示体复用 class_id=1，未新增职业槽")
		else:
			failures += 1
			print("FAIL: 铠甲展示体 class_id=", armor._class_id)

	# --- 3) 地面材质 ---
	var mat := world.ground.material_override as ShaderMaterial
	if mat == null:
		failures += 1
		print("FAIL: 地面没有 ShaderMaterial")
	else:
		for pname in ["tex_grass", "tex_dirt", "tex_cobble", "tex_plaza"]:
			var tex: Texture2D = mat.get_shader_parameter(pname)
			if tex == null:
				failures += 1
				print("FAIL: 地面材质缺少 ", pname)
			else:
				print("CHECK: 地面材质 %s = %s (%dx%d)" % [pname, tex.resource_path.get_file(), tex.get_width(), tex.get_height()])

	# --- 4) 1d3c6df: world-space fragment weights, no vertex colors ---
	var weights := await _render_weights(world.ground, mat, sx, sz)
	if weights == null or weights.is_empty():
		failures += 1
		print("FAIL: ground weights unavailable; run with GL Compatibility under Xvfb")
	else:
		# Orthographic 32 m square at 8 pixels/m; +Z points down.
		var c_center := weights.get_pixel(128, 128)
		var c_road := weights.get_pixel(136, 192)
		var c_wild := weights.get_pixel(208, 208)
		var ok_plaza := c_center.b > 0.95
		var ok_road := c_road.r > 0.95 and c_wild.r < 0.05
		var ok_wild := c_wild.b < 0.05
		if ok_plaza and ok_road and ok_wild:
			print("CHECK: 地面分区 广场(%.2f,%.2f,%.2f) 路(%.2f,%.2f,%.2f) 野外(%.2f,%.2f,%.2f)" % [c_center.r, c_center.g, c_center.b, c_road.r, c_road.g, c_road.b, c_wild.r, c_wild.g, c_wild.b])
		else:
			failures += 1
			print("FAIL: 地面分区广场=%s 路=%s 野外=%s (center=%.2f/%.2f/%.2f road=%.2f/%.2f/%.2f wild=%.2f/%.2f/%.2f)" % [str(ok_plaza), str(ok_road), str(ok_wild), c_center.r, c_center.g, c_center.b, c_road.r, c_road.g, c_road.b, c_wild.r, c_wild.g, c_wild.b])

	# --- 5) 广场机位下三个主角必须同框可见（投影 + 遮挡检查）---
	var vis := _visibility_check(world, sx, sz)
	for line in vis["lines"]:
		print(line)
	if not vis["ok"]:
		failures += 1
		print("FAIL: 广场机位可见性检查未通过")

	if failures == 0:
		print("PASS: 场景批量集成自检（摆位/缩放/落地/展示体/地面材质）")
	else:
		print("FAIL: 共 %d 项未通过" % failures)
	quit(0 if failures == 0 else 1)

func _collect_props(world: Node) -> Array:
	var out: Array = []
	for c in world._props_root.get_children():
		var n3 := c as Node3D
		if n3 != null:
			out.append(n3)
	return out

## 用与 tests/screenshot_verify.gd 完全相同的广场机位，把酒馆/喷泉/铠甲展示体
## 投影到屏幕坐标，确认都在画面内且没有被其它道具挡住。
func _visibility_check(world: Node, sx: float, sz: float) -> Dictionary:
	var rig = world.camera_rig
	rig.target = null
	rig.global_position = Vector3(sx - 5.5, 0.0, sz - 6.5)
	rig.yaw_deg = 225.0
	rig.pitch_deg = 55.0
	rig.distance = 64.0
	rig._update_rig(0.0)
	var cam: Camera3D = rig.get_node("Camera3D")
	cam.make_current()
	var vsize := Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 1280)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 720))
	)
	var props := _collect_props(world)

	var targets := []
	var tavern := _find_prop(props, "mu_tavern", sx - 11.5, sz - 10.5)
	var fountain := _find_prop(props, "mu_fountain", sx + 2.5, sz + 0.5)
	if tavern != null:
		targets.append(["酒馆v2", tavern])
	if fountain != null:
		targets.append(["喷泉", fountain])
	var armor = world._entities.get(9001)
	if armor != null:
		targets.append(["铠甲展示", armor])

	var lines: Array = []
	var ok := targets.size() == 3
	var cam_pos := cam.global_position
	for t in targets:
		var node = t[1]
		var box := _world_aabb(node)
		# 取模型上部（雕塑/屋顶）作为取景点，比包围盒中心更贴近肉眼看到的轮廓
		var center := box.position + Vector3(0.0, box.size.y * 0.85, 0.0)
		var screen := cam.unproject_position(center)
		var inside := screen.x > 40.0 and screen.x < vsize.x - 40.0 and screen.y > 40.0 and screen.y < vsize.y - 40.0
		var occluder := ""
		if inside:
			for p in props:
				if p == node:
					continue
				if p.name.to_lower().begins_with("path_"):
					continue # 地面贴片，不遮挡
				var b := _world_aabb(p)
				if b.size.length() < 0.01 or b.size.y < 0.6:
					continue # 扁平贴片不遮挡
				if _segment_hits_box(cam_pos, center, b):
					occluder = p.name
					break
		if inside and occluder == "":
			lines.append("CHECK: %s 在广场机位画面内 screen=(%.0f,%.0f) 视口=%dx%d 无遮挡" % [t[0], screen.x, screen.y, int(vsize.x), int(vsize.y)])
		else:
			ok = false
			lines.append("FAIL: %s 屏幕坐标=(%.0f,%.0f) 在画面内=%s 遮挡物=%s" % [t[0], screen.x, screen.y, str(inside), occluder])
	return {"ok": ok, "lines": lines}

func _world_aabb(node: Node) -> AABB:
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		var a := mi.get_aabb()
		return mi.global_transform * a
	if node is Node3D:
		return AABB((node as Node3D).global_position, Vector3.ONE)
	return AABB()

## 线段 cam->target 是否与 AABB 相交（用于粗略遮挡判断）
func _segment_hits_box(a: Vector3, b: Vector3, box: AABB) -> bool:
	# 用 AABB 的 slab 法做线段-AABB 相交测试
	var d := b - a
	var tmin := 0.0
	var tmax := 1.0
	for axis in 3:
		if absf(d[axis]) < 1e-6:
			if a[axis] < box.position[axis] or a[axis] > box.position[axis] + box.size[axis]:
				return false
			continue
		var t1 := (box.position[axis] - a[axis]) / d[axis]
		var t2 := (box.position[axis] + box.size[axis] - a[axis]) / d[axis]
		if t1 > t2:
			var tmp := t1
			t1 = t2
			t2 = tmp
		tmin = maxf(tmin, t1)
		tmax = minf(tmax, t2)
		if tmin > tmax:
			return false
	return true

# Isolate the real mesh + shader from props/lighting. Only change the output,
# not the production weight expressions, world transform or bound uniforms.
func _render_weights(ground: MeshInstance3D, mat: ShaderMaterial, sx: float, sz: float) -> Image:
	if ground.mesh == null or mat == null or mat.shader == null or DisplayServer.get_name() == "headless":
		return null
	var code := mat.shader.code
	if not code.contains("ALBEDO = col;"):
		return null
	var probe := mat.duplicate() as ShaderMaterial
	probe.shader = Shader.new()
	probe.shader.code = code.replace("render_mode ", "render_mode unshaded, fog_disabled, ").replace("ALBEDO = col;", "ALBEDO = vec3(road_w, dirt_w, plaza_w);")
	probe.set_shader_parameter("town_center", mat.get_shader_parameter("town_center"))
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 256)
	vp.own_world_3d = true
	root.add_child(vp)
	var plane := MeshInstance3D.new()
	plane.mesh = ground.mesh
	plane.transform = ground.global_transform
	plane.material_override = probe
	vp.add_child(plane)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 32.0
	camera.position = Vector3(sx, 40, sz)
	camera.rotation_degrees.x = -90
	vp.add_child(camera)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	vp.queue_free()
	return image

## Match the actual GLB, not generated node names or similarly named variants.
# G161 keeps the original placement anchor and scales KayKit art inside it.
const KAYKIT := {
	"mu_tavern": "building_tavern_red", "mu_windmill": "building_windmill_red",
	"mu_stall": "building_market_red", "mu_stall_green": "building_market_green",
	"mu_stall_plain": "building_market_yellow", "mu_tree": "tree_single_B",
}

func _matches_prop(p: Node3D, key: String) -> bool:
	if not KAYKIT.has(key):
		return p.scene_file_path == "res://assets/models/env/mu_gen/%s.glb" % key
	var id := str(p.name)
	if id != key and not id.trim_prefix(key + "_").is_valid_int(): return false
	return p.get_child_count() > 0 and p.get_child(0).scene_file_path == "res://assets/models/env/kaykit/%s.gltf" % KAYKIT[key]

func _find_prop(props: Array, key: String, x: float, z: float) -> Node3D:
	var best: Node3D = null
	var best_d := 1e9
	for p in props:
		if not _matches_prop(p, key):
			continue
		var d := Vector2(p.position.x - x, p.position.z - z).length()
		if d < best_d:
			best_d = d
			best = p
	if best_d > 0.6:
		return null
	return best
