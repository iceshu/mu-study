extends SceneTree
# Read-only audit harness. Dummy/headless renderer: counts and CPU microbenchmarks only.
const OUT := "user://fps_audit.json"
var failures := 0

var report := {}

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", message)

func _initialize() -> void:
	call_deferred("run")
func frames(n: int) -> void:
	for i in range(n):
		await process_frame
func census(n: Node, counts: Dictionary) -> void:
	var key := n.get_class()
	counts[key] = int(counts.get(key, 0)) + 1
	if n is MeshInstance3D and n.is_visible_in_tree() and n.mesh:
		counts["visible_mesh_proxy"] = int(counts.get("visible_mesh_proxy", 0)) + 1
		counts["surface_proxy"] = int(counts.get("surface_proxy", 0)) + n.mesh.get_surface_count()
	if n is MultiMeshInstance3D and n.multimesh:
		counts["multimesh_instances"] = int(counts.get("multimesh_instances", 0)) + n.multimesh.instance_count
	if n is Light3D:
		counts["lights"] = int(counts.get("lights", 0)) + 1
		if n.shadow_enabled:
			counts["shadow_" + key] = int(counts.get("shadow_" + key, 0)) + 1
	for child in n.get_children():
		census(child, counts)
func run() -> void:
	# This is a CPU audit. Keep all process frames and staged builds, but
	# don't rasterize thousands of unused frames on software GL or wait for vsync.
	RenderingServer.render_loop_enabled = false
	Engine.max_fps = 0
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Audit"
	var packed = load("res://scenes/map.tscn")
	for mid in ["lorencia", "devias", "dungeon", "bloodcastle", "devilsquare"]:
		app.map_id = mid
		app.my_pos = Vector2i(1, 1)
		var world = packed.instantiate()
		root.add_child(world)
		await frames(10)
		var deadline := Time.get_ticks_msec() + 30000
		while not world._visual_queue.is_empty():
			if Time.get_ticks_msec() > deadline:
				print("fps_audit: FAIL initial visual queue stalled on ", mid)
				quit(1)
				return
			await frames(1)
		var counts := {}
		census(world, counts)
		var env: Environment = world.get_node("WorldEnvironment").environment
		var data := {"counts": counts, "entities": world._entities.size(), "props_children": world._props_root.get_child_count(), "spawn": str(app.my_pos), "ssao": env.ssao_enabled, "glow": env.glow_enabled, "fog": env.fog_enabled, "fog_density": env.fog_density}
		var camera = world.camera_rig
		var start := Time.get_ticks_usec()
		for i in range(300):
			camera._update_rig(1.0 / 60.0)
		data["camera_cpu_us_per_call"] = (Time.get_ticks_usec() - start) / 300.0
		data["occlusion_props"] = camera._occlusion_props.size()
		data["fading_props"] = camera._occlusion_fades.size()
		start = Time.get_ticks_usec()
		for i in range(300):
			world._process(1.0 / 60.0)
		data["world_cpu_us_per_call_idle"] = (Time.get_ticks_usec() - start) / 300.0
		var existing := get_processed_tweens()
		var before := existing.size()
		for i in range(20):
			world._spawn_drop_marker(70000 + i, 1, 1, app.my_pos.x, app.my_pos.y)
		var drop_tweens := get_processed_tweens().filter(func(t): return not existing.has(t))
		check(drop_tweens.size() == 20, mid + " drop animations")
		await frames(2)
		var with_drops := get_processed_tweens().size()
		check(world._drops.size() == 20, mid + " spawn 20 drops")
		var ids := []
		for i in range(20): ids.append(70000 + i)
		world._on_drop_despawn(ids)
		# A world-bound loop would survive its freed orb until the next 0.8s leg.
		await frames(3)
		check(not drop_tweens.any(func(t): return t.is_valid()), mid + " drop tweens released with holders")
		await create_timer(2.0).timeout
		data["drop_tweens"] = {"before": before, "spawn20": with_drops, "after_despawn_wait2s": get_processed_tweens().size(), "drops_remaining": world._drops.size()}
		check(world._drops.is_empty(), mid + " drop cleanup")
		var after := {}
		census(world, after)
		data["counts_after_drop_cleanup"] = after
		# Duplicate AOI IDs must not grow entity count; plain despawn must release.
		var base_entities: int = world._entities.size()
		for i in range(10):
			world._add_entity(80000, "骷髅战士", app.my_pos.x + 3, app.my_pos.y, 1, 1)
		data["repeat_id_entity_delta"] = world._entities.size() - base_entities
		world._on_aoi_despawn([80000])
		await frames(3)
		data["after_aoi_cleanup_entity_delta"] = world._entities.size() - base_entities
		check(data.repeat_id_entity_delta == 1 and data.after_aoi_cleanup_entity_delta == 0, mid + " duplicate ID and cleanup")
		start = Time.get_ticks_usec()
		for i in range(30):
			world._add_entity(81000 + i, "骷髅战士", app.my_pos.x + i % 5, app.my_pos.y + 3, 1, 1)
		data["spawn30_cpu_ms"] = (Time.get_ticks_usec() - start) / 1000.0
		var construction_max := 0.0
		var construction_total := 0.0
		var construction_frames := 0
		# Disable automatic processing for isolated construction measurements.
		world.set_process(false)
		deadline = Time.get_ticks_msec() + 30000
		while not world._visual_queue.is_empty():
			if Time.get_ticks_msec() > deadline:
				print("fps_audit: FAIL burst visual queue stalled on ", mid)
				quit(1)
				return
			var stage = world._visual_queue[0]._visual_stage if is_instance_valid(world._visual_queue[0]) else -1
			var slice_started := Time.get_ticks_usec()
			world._process_visual_queue()
			var ms := (Time.get_ticks_usec() - slice_started) / 1000.0
			if ms > 16.0:
				print("AOI SLOW map=", mid, " stage=", stage, " ms=", ms)
			construction_max = maxf(construction_max, ms)
			construction_total += ms
			construction_frames += 1
			await frames(1)
		world.set_process(true)
		data["spawn30_visual_max_frame_ms"] = construction_max
		data["spawn30_visual_total_ms"] = construction_total
		data["spawn30_visual_frames"] = construction_frames
		check(construction_frames > 0 and world._entities.size() == base_entities + 30, mid + " staged burst")
		var burst_ids := []
		for i in range(30): burst_ids.append(81000 + i)
		world._on_aoi_despawn(burst_ids)
		await frames(4)
		start = Time.get_ticks_usec()
		for i in range(16):
			GridPathfinder.find_path(world.is_blocked, app.my_pos, app.my_pos + Vector2i(20, 20))
		data["path16_cpu_ms"] = (Time.get_ticks_usec() - start) / 1000.0
		world._add_entity(82000, "骷髅战士", app.my_pos.x + 20, app.my_pos.y + 20, 1, 1)
		world._selected_target = world._entities[82000]
		start = Time.get_ticks_usec()
		for i in range(10):
			world._chase_cooldown = 0.0
			world._chase_tile = Vector2i(-1, -1)
			world._process_combat_auto_attack()
		data["chase_cpu_ms_per_8search_tick"] = (Time.get_ticks_usec() - start) / 10000.0
		var chase_max := 0.0
		deadline = Time.get_ticks_msec() + 5000
		while world._chase_search != null:
			if Time.get_ticks_msec() > deadline:
				print("fps_audit: FAIL chase stalled on ", mid)
				quit(1)
				return
			start = Time.get_ticks_usec()
			world._process_combat_auto_attack()
			chase_max = maxf(chase_max, (Time.get_ticks_usec() - start) / 1000.0)
		data["chase_max_remaining_slice_ms"] = chase_max
		world.cancel_target()
		world._me.stop_movement()
		world._on_aoi_despawn([82000])
		await frames(3)
		start = Time.get_ticks_usec()
		for i in range(300): world._hud._process(1.0 / 60.0)
		data["hud_process_cpu_us"] = (Time.get_ticks_usec() - start) / 300.0
		var stable_before := {}
		census(world, stable_before)
		await frames(300)
		var stable_after := {}
		census(world, stable_after)
		data["idle300_counts_equal"] = stable_before == stable_after
		check(data.idle300_counts_equal, mid + " stable idle census")
		data["idle300_tweens"] = get_processed_tweens().size()
		var max_fades := 0
		for dx in [-8, -4, 0, 4, 8]:
			for dz in [-8, -4, 0, 4, 8]:
				camera.global_position = world._me.global_position + Vector3(dx, 0, dz)
				camera._update_rig(0.25)
				max_fades = maxi(max_fades, camera._occlusion_fades.size())
		data["occlusion_sweep_max_fades"] = max_fades
		check(world._entities.size() == base_entities, mid + " burst and chase cleanup")
		print("FPS_AUDIT map=", mid, " construction_frames=", construction_frames, " idle_counts_equal=", data.idle300_counts_equal)
		report[mid] = data
		world.queue_free()
		await frames(4)
		report[mid]["tweens_after_map_free"] = get_processed_tweens().size()
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	check(file != null, "open " + OUT)
	if file:
		file.store_string(JSON.stringify(report, "\t"))
		file.flush()
		check(file.get_error() == OK, "write " + OUT)
	print("FPS_AUDIT_RESULT " + JSON.stringify(report))
	print("fps_audit: %s (%d maps, %d failures)" % ["PASS" if failures == 0 else "FAIL", report.size(), failures])
	quit(0 if failures == 0 else 1)
