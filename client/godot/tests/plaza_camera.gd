extends RefCounted
class_name PlazaCamera

## 广场机位求解器（2026-11-06 场景批量集成）
##
## 任务书要求广场视角截图里必须同时看到「酒馆 v2 + 喷泉 + 铠甲展示」。
## 手调 yaw/pitch 很容易把其中一个挤出画面，所以这里直接做投影搜索：
## 在候选参数里挑一组，使三个目标的外接矩形都落在 1280x720 画面内（留安全边距），
## 并且三者在画面里都尽可能大。
##
## 投影用的是与 Godot Camera3D 等价的解析式（已用渲染实测校验：
## 预测 (945.3,262.3) vs 实际着色球像素中心 (945.7,261.5)），
## 所以不依赖 headless / xvfb 下的 viewport 尺寸差异。
##
## tests/screenshot_verify.gd 与 tests/scene_batch_verify.gd 共用这里的参数，
## 保证“验证用的机位”和“出图的机位”是同一个。

const VIEW_W := 1280.0
const VIEW_H := 720.0
const FOV_DEG := 30.0
const MARGIN := 45.0

## 需要同框的三个目标
static func find_targets(world: Node, sx: float, sz: float) -> Array:
	var out: Array = []
	var props := collect_props(world)
	var tavern := find_prop(props, "mu_tavern", sx - 6.5, sz - 5.5)
	var fountain := find_prop(props, "mu_fountain", sx + 2.5, sz + 0.5)
	if tavern != null:
		out.append({"label": "酒馆v2", "node": tavern})
	if fountain != null:
		out.append({"label": "喷泉", "node": fountain})
	var armor = world._entities.get(9001)
	if armor != null:
		out.append({"label": "铠甲展示", "node": armor._model if armor._model != null else armor})
	return out

## 搜索相机参数。返回 {ok, yaw, pitch, distance, focus, score, screens, boxes}
static func solve(world: Node, sx: float, sz: float) -> Dictionary:
	var targets := find_targets(world, sx, sz)
	if targets.is_empty():
		return {"ok": false}
	# 目标包围盒与相机无关，先算好（并把 8 个角点也预先展开）
	var boxes: Array = []
	var corners: Array = []
	var labels: Array = []
	for t in targets:
		var box := world_aabb(t["node"])
		boxes.append(box)
		labels.append(t["label"])
		var cs: Array = []
		for c in range(8):
			cs.append(Vector3(
				box.position.x + (box.size.x if c & 1 else 0.0),
				box.position.y + (box.size.y if c & 2 else 0.0),
				box.position.z + (box.size.z if c & 4 else 0.0)
			))
		corners.append(cs)

	var best: Dictionary = {"ok": false, "score": -1.0}
	for fdy in [0.0, 2.0, 4.0]:
		for fdx in [-4.0, -2.0, 0.0, 2.0, 4.0]:
			for fdz in [-4.0, -2.0, 0.0, 2.0, 4.0]:
				var focus := Vector3(sx - 2.0 + fdx, fdy, sz - 3.0 + fdz)
				for yaw in [25.0, 35.0, 45.0, 55.0, 65.0, 75.0]:
					for pitch in [42.0, 48.0]:
						for dist in [16.0, 20.0, 24.0, 28.0, 32.0, 36.0, 40.0]:
							var res := _score(focus, yaw, pitch, dist, corners)
							if res["ok"] and float(res["score"]) > float(best.get("score", -1.0)):
								best = {
									"ok": true,
									"score": res["score"],
									"yaw": yaw, "pitch": pitch, "distance": dist,
									"focus": focus,
									"screens": res["screens"],
								}
	if best["ok"]:
		for i in range(best["screens"].size()):
			best["screens"][i]["label"] = labels[i]
		apply(world.camera_rig, best)
	return best

## 把解出的参数套到相机上（含 target 归零，避免被跟随逻辑拉回玩家身上）
static func apply(rig: Node, params: Dictionary) -> void:
	rig.target = null
	rig.global_position = params["focus"]
	rig.yaw_deg = params["yaw"]
	rig.pitch_deg = params["pitch"]
	rig.distance = params["distance"]
	rig._target_yaw = params["yaw"]
	rig._target_pitch = params["pitch"]
	rig._target_distance = params["distance"]
	rig._update_rig(0.0)

static func _score(focus: Vector3, yaw: float, pitch: float, dist: float, corners: Array) -> Dictionary:
	var p := deg_to_rad(pitch)
	var y := deg_to_rad(yaw)
	var cam_pos := focus + Vector3(dist * cos(p) * sin(y), dist * sin(p), dist * cos(p) * cos(y))
	var fwd := ((focus + Vector3(0.0, 1.0, 0.0)) - cam_pos).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var up := right.cross(fwd).normalized()
	var t := tan(deg_to_rad(FOV_DEG) * 0.5)
	var aspect := VIEW_W / VIEW_H
	var min_h := 1e9
	var screens: Array = []
	for i in range(corners.size()):
		var cs: Array = corners[i]
		var lox := 1e9
		var loy := 1e9
		var hix := -1e9
		var hiy := -1e9
		for c in range(8):
			var v: Vector3 = cs[c] - cam_pos
			var depth := v.dot(fwd)
			if depth <= 0.01:
				return {"ok": false, "score": 0.0, "screens": screens}
			var sx := (1.0 + (v.dot(right) / depth) / t / aspect) * VIEW_W * 0.5
			var sy := (1.0 - (v.dot(up) / depth) / t) * VIEW_H * 0.5
			lox = minf(lox, sx)
			loy = minf(loy, sy)
			hix = maxf(hix, sx)
			hiy = maxf(hiy, sy)
		screens.append({"rect": Rect2(Vector2(lox, loy), Vector2(hix - lox, hiy - loy)), "center": Vector2((lox + hix) * 0.5, (loy + hiy) * 0.5)})
		if lox < MARGIN or loy < MARGIN or hix > VIEW_W - MARGIN or hiy > VIEW_H - MARGIN:
			return {"ok": false, "score": 0.0, "screens": screens}
		min_h = minf(min_h, hiy - loy)
	return {"ok": true, "score": min_h, "screens": screens}

## 世界包围盒：模型常常是 “根节点 + 多个 MeshInstance3D 子节点”，
## 所以要把整棵子树的网格 AABB 合并起来（只看根节点会退化成 1x1x1）。
static func world_aabb(node: Node) -> AABB:
	var box := AABB()
	var has := false
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		box = mi.global_transform * mi.get_aabb()
		has = true
	for c in node.get_children():
		var cb := world_aabb(c)
		if cb.size.length() < 0.0001:
			continue
		if not has:
			box = cb
			has = true
		else:
			box = box.merge(cb)
	if not has and node is Node3D:
		return AABB((node as Node3D).global_position, Vector3.ONE)
	return box

static func collect_props(world: Node) -> Array:
	var out: Array = []
	for c in world._props_root.get_children():
		var n3 := c as Node3D
		if n3 != null:
			out.append(n3)
	return out

## 在名字含 key 的道具里，取离 (x,z) 最近的那个
static func find_prop(props: Array, key: String, x: float, z: float) -> Node3D:
	var best: Node3D = null
	var best_d := 1e9
	for p in props:
		if not p.name.to_lower().contains(key.to_lower()):
			continue
		var d := Vector2(p.position.x - x, p.position.z - z).length()
		if d < best_d:
			best_d = d
			best = p
	if best_d > 0.6:
		return null
	return best
