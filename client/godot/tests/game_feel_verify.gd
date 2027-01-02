extends SceneTree

var failures := 0
var trace_stop := false
var last_frame_us := 0
var trace_start_us := 0
var trace_frame := 0

func _process(delta: float) -> bool:
	if trace_stop:
		var now := Time.get_ticks_usec()
		trace_frame += 1
		print("CADENCE frame=%d wall_gap_ms=%.2f delta_ms=%.2f since_stop_ms=%.2f scale=%.1f" % [trace_frame, (now - last_frame_us) / 1000.0, delta * 1000.0, (now - trace_start_us) / 1000.0, Engine.time_scale])
		last_frame_us = now
	return false

func trace_timeout() -> void:
	print("REFERENCE_SCENE_TREE_TIMER frame=%d since_stop_ms=%.2f scale=%.1f" % [trace_frame, (Time.get_ticks_usec() - trace_start_us) / 1000.0, Engine.time_scale])
func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func wait_real(seconds: float) -> void:
	var deadline := Time.get_ticks_usec() + int(seconds * 1000000.0)
	while Time.get_ticks_usec() < deadline:
		await process_frame

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	# Keep real wall-clock timers and real input/physics processing, but don't
	# rasterize the full map with llvmpipe. --fixed-fps is NOT appropriate here:
	# the input buffer expires on Time.get_ticks_msec(), not simulated delta.
	# Opt into the original rendered workload to diagnose frame starvation.
	var render_probe := "--feel-render-probe" in OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = render_probe
	root.disable_3d = not render_probe
	Engine.max_fps = 120
	print("TIMING MODE: real clock, render_loop_enabled=", render_probe)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_class = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	var world = load("res://scenes/map.tscn").instantiate()
	if not render_probe:
		world.hide() # Avoid asynchronous shader compilation in the timing harness.
	root.add_child(world)
	await wait_real(1.0)
	# A fixed one-second warmup can still leave GLB builds in the frame queue.
	# Drain them before measuring wall time; keep the render probe unmodified.
	if not render_probe:
		var deadline := Time.get_ticks_msec() + 30000
		while not world._visual_queue.is_empty() and Time.get_ticks_msec() < deadline:
			await process_frame
	# Drain scene-loading deltas before starting sub-100ms measurements.
	for _frame in range(10):
		await process_frame
	var feel = world._feel()
	for tier in ["small", "medium", "large"]:
		var start := Time.get_ticks_msec()
		trace_stop = tier == "small"
		trace_start_us = Time.get_ticks_usec()
		last_frame_us = trace_start_us
		trace_frame = 0
		feel.hit_stop(float(feel.TIERS[tier].stop))
		if trace_stop:
			create_timer(float(feel.TIERS[tier].stop), true, false, true).timeout.connect(trace_timeout)
		check(Engine.time_scale == 0.0, tier + " freezes simulation")
		while Engine.time_scale == 0.0:
			await process_frame
		if trace_stop:
			print("RESTORE_OBSERVED frame=%d since_stop_ms=%.2f" % [trace_frame, (Time.get_ticks_usec() - trace_start_us) / 1000.0])
		trace_stop = false
		var elapsed := Time.get_ticks_msec() - start
		check(elapsed >= int(float(feel.TIERS[tier].stop) * 1000) - 3 and elapsed < 140, "%s restores in %d ms" % [tier, elapsed])
	feel.hit_stop(0.060)
	await wait_real(0.030)
	feel.hit_stop(0.090)
	await wait_real(0.040)
	check(Engine.time_scale == 0.0, "older stop does not cut newer stop short")
	await wait_real(0.065)
	check(Engine.time_scale == 1.0, "overlapping stops restore")

	var victim = load("res://scripts/game/entity_view.gd").new()
	if not render_probe:
		victim.hide()
	root.add_child(victim)
	victim._mesh = MeshInstance3D.new()
	victim._mesh.mesh = BoxMesh.new()
	victim.add_child(victim._mesh)
	var original := StandardMaterial3D.new()
	original.albedo_color = Color.RED
	victim._mesh.material_override = original
	victim.flash_hit()
	check(victim._mesh.material_override.albedo_color == Color.WHITE, "hit flash white")
	await wait_real(0.040)
	check(victim._mesh.material_override != original, "flash persists before 80ms")
	victim.flash_hit()
	await wait_real(0.050)
	check(victim._mesh.material_override != original, "new flash owns its restore")
	await wait_real(0.045)
	check(victim._mesh.material_override == original, "flash clears to exact original material")

	var controller = world._controller
	controller._skill_cd = 0.060
	controller.trigger_mu_skill(1)
	controller.trigger_mu_skill(2)
	check(controller._pending_slot == 2, "last cooldown press wins")
	await wait_real(0.120)
	check(controller._pending_slot == 0 and controller._skill_cd > 0.0, "buffer fires at cooldown end")
	controller._skill_cd = 0.0
	feel.hit_stop(0.090)
	var key := InputEventKey.new()
	key.keycode = KEY_2
	key.pressed = true
	root.push_input(key, true)
	await process_frame
	check(controller._pending_slot == 2, "actual key input registers during hit-stop")
	await wait_real(0.130)
	check(controller._pending_slot == 0 and controller._skill_cd > 0.0, "hit-stop input fires after restore")
	controller._skill_cd = 1.0
	controller.trigger_mu_skill(1)
	await wait_real(0.230)
	check(controller._pending_slot == 0, "stale buffer expires")

	controller._skill_cd = 0.0
	var skill_id: int = load("res://scripts/game/server_rules.gd").slot_skill_id(1, 2)
	world._skill_cd[skill_id] = 0.060
	controller.trigger_mu_skill(2)
	check(controller._pending_slot == 2, "map skill cooldown also buffers")
	await wait_real(0.120)
	check(controller._pending_slot == 0 and controller._skill_cd > 0.0, "map cooldown buffer fires")

	var audio = world._combat_audio
	check(is_equal_approx(audio._voices.impact.volume_db - audio._voices.slash.volume_db, 8.0), "impact layer is +8dB over swing")
	check(audio._voices.has("material"), "material layer voice exists")
	check(is_equal_approx(audio._voices.material.volume_db - audio._voices.slash.volume_db, 2.0), "material layer is +2dB over swing")
	check(audio._voices.impact.bus == "SFX" and audio._voices.material.bus == "SFX", "contact layers use SFX bus")

	# Scripted in-game sequence through actual 1016/1017 presentation hooks.
	var monster = load("res://scripts/game/entity_view.gd").new()
	world.entities_root.add_child(monster)
	monster.setup(99999, "Feel target", 52, 55, 1)
	world._entities[99999] = monster
	world._on_damage({"attackerId": 1, "targetId": 99999, "amount": 10, "targetHp": 90, "targetMaxHp": 100, "exc": false})
	check(Engine.time_scale == 0.0 and not monster._flash_meshes.is_empty(), "confirmed in-game hit freezes and flashes")
	var rig = world.camera_rig
	var trauma: float = rig._shake_trauma
	rig.add_trauma(0.1)
	check(rig._shake_trauma > trauma, "overlapping trauma accumulates")
	await wait_real(0.400)
	check(monster._flash_meshes.is_empty(), "in-game flash returns to rest")
	check(rig._shake_trauma == 0.0, "trauma decays to zero")
	world._on_entity_die(99999, 1)
	check(world._hud._kill_banner.visible, "local monster kill banner appears")
	await wait_real(1.0)
	check(not world._hud._kill_banner.visible, "kill banner disappears")
	check(Engine.time_scale == 1.0, "sequence leaves normal time scale")
	world.queue_free()
	victim.queue_free()
	await process_frame
	print("GAME_FEEL failures=", failures)
	quit(0 if failures == 0 else 1)
