extends SceneTree

## Run: godot --headless --path client/godot --script res://tests/playable_smoke.gd
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var bounded := func(x: int, y: int) -> bool: return x < 0 or y < 0 or x > 8 or y > 8 or (x == 3 and y < 6)
	var path := GridPathfinder.find_path(bounded, Vector2i(1, 1), Vector2i(6, 1))
	assert(not path.is_empty())
	assert(path.back() == {"x": 6, "y": 1})
	var previous := Vector2i(1, 1)
	for step: Dictionary in path:
		var cell := Vector2i(step.x, step.y)
		var delta := cell - previous
		assert(absi(delta.x) <= 1 and absi(delta.y) <= 1)
		assert(not bounded.call(cell.x, cell.y))
		if delta.x != 0 and delta.y != 0:
			assert(not bounded.call(previous.x + delta.x, previous.y))
			assert(not bounded.call(previous.x, previous.y + delta.y))
		previous = cell
	assert(GridPathfinder.find_path(bounded, Vector2i.ONE, Vector2i.ONE).is_empty())
	assert(GridPathfinder.find_path(bounded, Vector2i.ONE, Vector2i(3, 1)).is_empty())
	assert(GridPathfinder.find_path(bounded, Vector2i.ONE, Vector2i(6, 1), 1).is_empty())
	var corner := func(x: int, y: int) -> bool: return Vector2i(x, y) not in [Vector2i.ZERO, Vector2i.ONE]
	assert(GridPathfinder.find_path(corner, Vector2i.ZERO, Vector2i.ONE).is_empty())
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 50)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	hud.set_vitals(80, 100, 50, 100, 0.4)
	assert(hud.spend_mp(20))
	assert(not hud.spend_mp(100))
	hud.show_npc_dialog(0, "Test")
	assert(hud._panel == "npc")
	world._controller.trigger_mu_skill(1)
	assert(hud.active_skill_idx == 0)
	world._handle_world_click(world._me.position + Vector3(2, 0, 0))
	var remote = world._entities[201]
	# Offline placeholders share one budgeted visual stage/frame; flush this entity so HpBar exists.
	# Untyped: a typed EntityView hint compiles entity_view.gd before GameApp autoload under --script.
	# Yield only when a step makes no progress (threaded GLB load); otherwise busy-flush materials.
	var visual_steps := 0
	while not remote.visuals_ready and visual_steps < 5000:
		var stage: int = remote._visual_stage
		var attach: int = remote._attach_phase
		remote.build_visual_step()
		visual_steps += 1
		if not remote.visuals_ready and remote._visual_stage == stage and remote._attach_phase == attach:
			await process_frame
	assert(remote.visuals_ready, "offline placeholder 201 should finish staged visuals")
	remote.apply_network_tile(remote.tile.x + 1, remote.tile.y, 8.0)
	assert(remote._net_has_target)
	await create_timer(0.8).timeout

	# ---- G-02：伤害 / 死亡 / 普通 despawn 都由服务端推送驱动 ----
	# 1016 Damage：血量用服务端值，并飘伤害数字
	var hp_before: int = remote.hp
	world._on_damage({"attackerId": 1, "targetId": 201, "skillId": 0, "amount": 7, "exc": true,
		"targetHp": 23, "targetMaxHp": 30})
	assert(remote.hp == 23, "1016 后血量应等于服务端下发的 targetHp")
	assert(remote.get_node_or_null("HpBar") != null)
	assert(_count_damage_pops(remote) == 1, "1016 应该飘一个伤害数字")

	# 1012 AOIDespawn：普通 despawn，不播死亡动画、不滞留
	world._on_aoi_despawn([201])
	assert(not world._entities.has(201), "1012 后实体应从 _entities 移除")
	assert(not remote.is_in_group(world.DYING_GROUP), "1012 不应走死亡动画路径")
	await process_frame
	assert(not is_instance_valid(remote) or remote.is_queued_for_deletion(), "1012 应立即释放节点")

	# 1017 EntityDie：真正的死亡语义（进死亡组，播完再释放）
	world._on_aoi_spawn([{"id": 202, "name": "蜘蛛", "x": 52, "y": 51, "kind": "monster", "hp": 30, "maxHp": 30}])
	var doomed = world._entities[202]
	assert(doomed != null)
	world._on_entity_die(202, 1)
	assert(not world._entities.has(202), "1017 后实体应从 _entities 移除")
	assert(doomed.is_in_group(world.DYING_GROUP), "1017 应走死亡动画路径")
	await process_frame

	# 客户端本地不再产生假伤害：普攻只发请求，不改血量
	var target2 = world._entities[201] if world._entities.has(201) else null
	if target2 == null:
		world._on_aoi_spawn([{"id": 203, "name": "蜘蛛", "x": 52, "y": 51, "kind": "monster", "hp": 30, "maxHp": 30}])
		target2 = world._entities[203]
	var hp_snapshot: int = int(target2.hp)
	world._perform_mu_attack(world._me, target2, 0)
	assert(target2.hp == hp_snapshot, "普攻不应在本地结算伤害")
	assert(_count_damage_pops(target2) == 0, "普攻不应本地飘伤害数字")

	# 服务端拒绝时的中文提示
	world._on_attack_result(false, "out of range")
	assert(world.tip.text.contains("距离太远"), "攻击失败提示应为中文")

	print("PASS: A* bounds/corners/budget, world startup, HUD, skill, click and remote interpolation")
	print("PASS: 1016 服务端伤害驱动、1017 死亡语义、1012 普通 despawn、无本地假伤害")
	world.queue_free()
	await process_frame
	quit()

## 统计实体下面的伤害飘字数量（普通飘字以 "-" 开头，卓越一击以 "卓越一击" 开头）。
func _count_damage_pops(node: Node) -> int:
	var n := 0
	for child in node.get_children():
		if child is Label3D and (str(child.text).begins_with("-") or str(child.text).begins_with("卓越一击")):
			n += 1
	return n
