## MapWorld move prediction / local path / dash (O6).
extends RefCounted
var world: MapWorld

func _init(owner_world: MapWorld) -> void:
	world = owner_world


func _follow_local_path(path: Array) -> void:
	if GameApp.is_petrified():
		return
	if path.is_empty():
		return
	world._me.follow_path(path, GameApp.walk_speed())
	send_predicted_move(path)


func send_predicted_move(path: Array) -> void:
	if GameApp.is_petrified():
		return
	if not GameApp.offline and GameApp.client.is_open():
		var seq: int = GameApp.client.send_cmd(Proto.C2S_MOVE, {"path": path})
		if seq >= 0:
			world._move_pending.append({"seq": seq, "path": path.duplicate(true)})


func reconcile_move(seq: int, state: Dictionary) -> void:
	if seq <= world._move_ack_seq or int(state.get("entityId", 0)) != GameApp.my_entity_id:
		return
	world._move_ack_seq = seq
	world._move_pending = world._move_pending.filter(func(p: Dictionary) -> bool: return int(p.seq) > seq)
	if bool(state.get("ok", false)) or not state.has("tile") or world._me == null or dash_busy():
		return # Success confirms prediction; a historical tile is not a new target.
	var anchor: Dictionary = state.get("position", state.tile)
	var remaining: Array = state.get("path", []).duplicate(true)
	# Replay only still-unacknowledged, adjacent inputs on top of authority.
	var tail: Dictionary = remaining.back() if not remaining.is_empty() else state.tile
	for pending in world._move_pending:
		for point in pending.path:
			var distance := Vector2(float(point.x - tail.x), float(point.y - tail.y)).length()
			if distance > 0.0 and distance <= 1.415:
				remaining.append(point)
				tail = point
	world._me.reconcile_walk(anchor, remaining, float(state.get("speed", GameConfig.MOVE_SPEED)))
	GameApp.my_pos = Vector2i(int(tail.x), int(tail.y))
	if is_instance_valid(world._controller):
		world._controller._acc = 0.0


func dash_cooldown() -> float:
	return float(world._skill_cd.get(1, 0.0))


func dash_busy() -> bool:
	if world._dash_pending and Time.get_ticks_msec() - world._dash_sent_at > 2000:
		world._dash_pending = false
	return world._dash_pending or Time.get_ticks_msec() < world._dash_until


func request_dash(dir: Vector2i, skill_id := 1) -> bool:
	if GameApp.is_petrified():
		return false
	if not world._me or world._me.hp <= 0:
		world.show_tip("已死亡", true)
		return false
	if skill_id != 1 and not GameApp.skill_learned(skill_id):
		world.show_tip("未学习该技能", true)
		return false
	if not GameApp.offline and GameApp.mp < ServerRules.skill_mp(skill_id):
		world.show_tip("魔力不足", true)
		return false
	if dash_busy() or float(world._skill_cd.get(skill_id, 0.0)) > 0.0:
		world.show_tip("技能冷却中", true)
		return false
	if absi(dir.x) > 1 or absi(dir.y) > 1 or dir == Vector2i.ZERO:
		world.show_tip("方向无效", true)
		return false
	world.cancel_target()
	if not GameApp.offline:
		if not GameApp.client.is_open():
			world.show_tip("尚未连接", true)
			return false
		if not GameApp.client.game_commands_enabled:
			world.show_tip("会话未就绪，正在恢复连接", true)
			return false
		var seq := GameApp.client.send_cmd(Proto.C2S_ATTACK, {"targetId": 0, "skillId": skill_id, "direction": {"x": dir.x, "y": dir.y}})
		if seq < 0:
			world.show_tip("突进发送失败")
			return false
		world._dash_pending = true
		world._dash_sent_at = Time.get_ticks_msec()
		return true
	var start := world._me.tile
	var cur := start
	var end := start
	for i in range(ServerRules.skill_range(skill_id)):
		var next := cur + dir
		if world.is_blocked(next.x, next.y) or (dir.x != 0 and dir.y != 0 and (world.is_blocked(cur.x + dir.x, cur.y) or world.is_blocked(cur.x, cur.y + dir.y))):
			break
		var blocked_solid := false
		var occupied_any := false
		for ev in world._entities.values():
			if ev != world._me and ev.hp > 0 and ev.tile == next:
				occupied_any = true
				if ev.kind != 1:
					blocked_solid = true
					break
		if blocked_solid:
			break
		cur = next
		if not occupied_any:
			end = cur
	if end == start:
		world.show_tip("突进受阻")
		return false
	world._skill_cd[skill_id] = ServerRules.skill_cd_ms(skill_id) / 1000.0
	world._on_entity_move(world._me.entity_id, [{"x": start.x, "y": start.y}, {"x": end.x, "y": end.y}], Vector2(end-start).length() / 0.2, true)
	return true


func _dash_trail(ev: EntityView) -> void:
	for i in range(6):
		world.get_tree().create_timer(float(i) * 0.03, false, true).timeout.connect(func() -> void:
			if not is_instance_valid(ev):
				return
			var ghost := MeshInstance3D.new()
			ghost.name = "DashGhost"
			var mesh := CapsuleMesh.new()
			mesh.radius = 0.22
			mesh.height = 1.2
			ghost.mesh = mesh
			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(0.65, 0.82, 1.0, 0.35)
			ghost.material_override = mat
			world.add_child(ghost)
			ghost.position = ev.position + Vector3(0, 0.8, 0)
			var tw := ghost.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
			tw.tween_property(mat, "albedo_color:a", 0.0, 0.22)
			tw.tween_callback(ghost.queue_free)
		)
