extends SceneTree
var failures := 0
func check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok:
		failures += 1
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world._me.set_tile_instant(10, 10)
	world._walls.clear()
	for y in range(100):
		world._walls["20,%d" % y] = true
	world._add_entity(990001, "skeleton", 30, 10, 1, 1)
	var target = world._entities[990001]
	world._selected_target = target
	var max_ms := 0.0
	for i in range(100):
		var start := Time.get_ticks_usec()
		world._process_combat_auto_attack()
		max_ms = maxf(max_ms, (Time.get_ticks_usec() - start) / 1000.0)
	check(max_ms < 16.0, "walled chase max slice %.3f ms <16" % max_ms)
	check(world._chase_search == null, "unreachable search completes")
	world._chase_key.clear()
	world._chase_cooldown = 0.0
	world._process_combat_auto_attack()
	world.cancel_target()
	for i in range(20):
		world._process_combat_auto_attack()
	check(world._chase_search == null and world._chase_key.is_empty(), "cancel discards chase work")
	world._on_aoi_despawn([990001])
	await process_frame
	world._process_visual_queue()
	check(not is_instance_valid(target), "despawn before visual build frees logical node")
	check(not world._entities.has(990001), "despawn removes lookup")
	for ev in world._visual_queue:
		check(is_instance_valid(ev) and ev.entity_id != 990001, "no stale pending node")
	var blocked := func(x: int, y: int) -> bool: return x < 0 or y < 0 or x > 8 or y > 8 or Vector2i(x, y) in [Vector2i(1, 0), Vector2i(0, 1)]
	check(GridPathfinder.find_path(blocked, Vector2i.ZERO, Vector2i(1, 1)).is_empty(), "diagonal never cuts blocked corners")
	check(GridPathfinder.find_path(blocked, Vector2i.ZERO, Vector2i(2, 2), 0).is_empty(), "max_steps contract")

	# Stage-0 attach tail must yield between take_root, helpers, find_anim, materials.
	var staged = load("res://scripts/game/entity_view.gd").new()
	root.add_child(staged)
	staged.setup_logical(991001, "骷髅战士", 0, 0, 1)
	var saw_attach_phases := {}
	var stage0_peak := 0.0
	var steps := 0
	while not staged.visuals_ready and steps < 400:
		var before_phase: int = staged._attach_phase
		var before_stage: int = staged._visual_stage
		var t0 := Time.get_ticks_usec()
		var done: bool = staged.build_visual_step()
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		stage0_peak = maxf(stage0_peak, ms)
		check(ms < 16.0, "staged step stage=%d attach=%d %.3f ms <16" % [before_stage, before_phase, ms])
		if before_stage == 0 and before_phase >= 1:
			saw_attach_phases[before_phase] = true
		if before_stage == 6:
			check(not staged.visuals_ready, "stage 6 restores overlays without finishing visuals")
			check(not staged.visible, "stage 6 defers visible until first-play frame")
		if before_stage == 7:
			check(done and staged.visuals_ready, "stage 7 first-play finishes visuals")
		steps += 1
		await process_frame
	check(staged.visuals_ready, "staged entity eventually ready")
	check(saw_attach_phases.has(1) and saw_attach_phases.has(2) and saw_attach_phases.has(3) and saw_attach_phases.has(4) and saw_attach_phases.has(5) and saw_attach_phases.has(6), "stage 0 tail visited attach phases 1-6")
	check(stage0_peak < 16.0, "stage 0/tail peak %.3f ms <16" % stage0_peak)
	staged.queue_free()

	# Despawn while waiting in attach/material phases must free work.
	var pending = load("res://scripts/game/entity_view.gd").new()
	root.add_child(pending)
	pending.setup_logical(991002, "骷髅战士", 1, 0, 1)
	var partial_root = null
	var guard := 0
	while pending._attach_phase == 0 and guard < 80:
		pending.build_visual_step()
		if pending._model_builder != null:
			partial_root = pending._model_builder.root
		guard += 1
		await process_frame
	check(pending._model_builder != null or pending._attach_phase >= 1, "reached advance completion or attach")
	pending.free()
	check(not is_instance_valid(partial_root), "despawn during staged wait frees detached hierarchy")

	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
