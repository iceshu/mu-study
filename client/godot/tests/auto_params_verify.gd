extends SceneTree

# X11 auto-battle params.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/auto_params_verify.gd
#
# 1) radius=5 → AFK never chases past 5 tiles
# 2) HP threshold 50% → drinks when HP drops below half (offline)
# 3) settings.cfg [auto] survives reload
# 4) AFK button text shows the live radius
const OUT := "/home/hatch/workspace/verification/ux-gap/x11"
const SIZES := [Vector2i(1280, 720), Vector2i(844, 390)]

var failures := 0

class PotionProbe extends Node:
	var hp_uses := 0
	var mp_uses := 0
	func use_hp_potion() -> void:
		hp_uses += 1
	func use_mp_potion() -> void:
		mp_uses += 1

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _cfg(section: String, key: String) -> Variant:
	var config := ConfigFile.new()
	if config.load("user://settings.cfg") != OK:
		return null
	return config.get_value(section, key, null)

func _wait(sec: float) -> void:
	await create_timer(sec).timeout

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	var path: String = app.SETTINGS_PATH
	var existed := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	DirAccess.remove_absolute(path)
	app.load_pickup_settings()
	app.set_auto_radius(8)
	app.set_auto_hp_pct(0.4)
	app.set_auto_mp_pct(0.4)
	app.set_auto_use_skills(true)

	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(10, 10)
	app.hp = 100
	app.max_hp = 100
	app.mp = 100
	app.max_mp = 100
	app.static_data.start()
	while not StaticGameData.is_ready:
		await process_frame

	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world._controller.set_physics_process(false)
	world._walls.clear()
	world._me.set_tile_instant(10, 10)
	for ev in world._entities.values():
		if ev != world._me:
			ev.hp = 0
	await process_frame
	await process_frame
	var hud = world._hud

	# Settings page exposes auto controls and persists to [auto].
	var ui = hud.open_settings()
	await process_frame
	check(ui.tab_buttons.size() == 4 and ui.tab_buttons[3].text == "挂机", "settings has 挂机 tab")
	ui.show_tab(3)
	check(ui.controls.has("auto_radius") and ui.controls.has("auto_hp_pct") and ui.controls.has("auto_mp_pct") and ui.controls.has("auto_use_skills"), "挂机 page controls present")
	ui.controls["auto_radius"].value = 7
	check(app.auto_radius == 7, "radius slider accepts intermediate tiles")
	ui.controls["auto_radius"].value = 5
	check(app.auto_radius == 5 and int(_cfg("auto", "radius")) == 5, "radius 5 saved to [auto]")
	ui.controls["auto_hp_pct"].value = 50
	check(is_equal_approx(app.auto_hp_pct, 0.5) and is_equal_approx(float(_cfg("auto", "hp_pct")), 0.5), "hp_pct 50% saved")
	ui.controls["auto_mp_pct"].value = 30
	check(is_equal_approx(app.auto_mp_pct, 0.3) and is_equal_approx(float(_cfg("auto", "mp_pct")), 0.3), "mp_pct 30% saved")
	ui.controls["auto_use_skills"].button_pressed = false
	check(not app.auto_use_skills and _cfg("auto", "use_skills") == false, "use_skills OFF saved")

	for res in SIZES:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
		root.size = res
		hud._test_vp = Vector2.ZERO
		await process_frame
		await process_frame
		hud._layout_touch_ui()
		ui._fit()
		ui.show_tab(3)
		await _wait(0.15)
		await RenderingServer.frame_post_draw
		var tag := "%dx%d" % [res.x, res.y]
		var f := OUT.path_join("settings_auto_%s.png" % tag)
		check(root.get_texture().get_image().save_png(f) == OK, "screenshot " + f)
	ui.close()
	await process_frame

	# Restart re-reads [auto].
	var fresh = load("res://autoload/game_app.gd").new()
	fresh.load_pickup_settings()
	check(fresh.auto_radius == 5, "restart: auto_radius 5")
	check(is_equal_approx(fresh.auto_hp_pct, 0.5), "restart: auto_hp_pct 0.5")
	check(is_equal_approx(fresh.auto_mp_pct, 0.3), "restart: auto_mp_pct 0.3")
	check(not fresh.auto_use_skills, "restart: use_skills OFF")
	fresh.free()
	app.load_pickup_settings()

	# Radius 5 leash: far monster at +9 never selected; edge at +5 ok for blocked().
	app.set_auto_radius(5)
	app.set_auto_use_skills(false)
	world._add_entity(99001, "near", 12, 10, 1, 1)
	world._add_entity(99002, "far", 19, 10, 1, 1)
	var auto = world._adventure
	auto.set_enabled(true)
	check(auto.radius == 5, "enable applies radius 5")
	check(auto.blocked(16, 10), "tile beyond 5 blocked")
	check(not auto.blocked(15, 10), "tile at radius 5 allowed")
	auto.tick(0.3)
	check(world._selected_target == world._entities[99001], "locks in-radius target")
	world._entities[99001].hp = 0
	world.cancel_target()
	auto.tick(0.3)
	check(world._selected_target == null, "outside leash never selected")

	check(auto.roaming and auto._hunt_point() == Vector2i(12, 12), "empty scan starts moving to nearest local spawn")
	auto.set_enabled(false)
	world._me.set_tile_instant(10, 10)
	world._on_aoi_spawn([{'id': 99003, 'name': 'edge', 'x': 15, 'y': 10, 'kind': 'monster', 'level': 15, 'hp': 20, 'maxHp': 100}])
	world._add_entity(99004, "middle", 14, 10, 1, 1)
	var near = world._entities[99001]
	var edge = world._entities[99003]
	var middle = world._entities[99004]
	app.level = 20
	for mob in [near, edge, middle]:
		mob.max_hp = 100
	near.set_meta('level', 24)
	check(edge.get_meta('level', 0) == 15, "AOI monster level retained when provided")
	middle.set_meta('level', 23)
	near.hp = 1
	edge.hp = 20
	middle.hp = 80
	auto.set_enabled(true)
	auto.tick(0.3)
	check(world._selected_target == edge, "level band first, then wounded fraction")
	middle.hp = 20
	near.set_meta('level', 14)
	check(world.choose_attack_target(5) == middle, "equal HP uses nearest; -6 excluded when matched")
	near.remove_meta('level')
	check(world.choose_attack_target(5) == near, "unknown level still eligible")

	app.my_class = 1
	app.skill_levels = {101: 1, 102: 1}
	var order: Array = ServerRules.CLASS_SKILL_ORDER[1]
	order.reverse()
	check(auto.rotation_slot(1) == 2, "strongest learned damage wins even in later slot")
	world._skill_cd[101] = 2.0
	check(auto.rotation_slot(1) == 1, "cooldown falls back to weaker skill")
	world._skill_cd.clear()
	app.mp = 8
	check(auto.rotation_slot(1) == 1, "MP limits rotation")
	app.mp = 100
	app.skill_levels.erase(102)
	check(auto.rotation_slot(2) == 0, "out of range and unlearned fall back to basic")
	order.reverse()

	world._add_entity(99005, 'attacker', 11, 10, 0, 1)
	var hit := {'attackerId': 99005, 'targetId': 1, 'amount': 1, 'targetHp': 99, 'targetMaxHp': 100}
	app.pk_mode = false
	world._on_damage(hit)
	check(world._selected_target == world._entities[99005] and not app.pk_mode, "auto counters actual attacker without enabling PK")
	auto.set_enabled(false)
	world._on_damage(hit)
	check(world._selected_target == null, "manual mode never retaliates automatically")
	auto.set_enabled(true)

	# AFK button text shows live radius.
	hud._sync_auto_battle_label(world)
	check(hud._auto_battle_button.text == "挂机 ON · 5格", "button shows 5格: %s" % hud._auto_battle_button.text)
	app.set_auto_radius(12)
	check(auto.radius == 12 and hud._auto_battle_button.text == "挂机 ON · 12格", "live radius change updates button")
	auto.set_enabled(false)
	check(hud._auto_battle_button.text == "挂机 OFF", "OFF label")

	# HP threshold 50%: 51% no drink, 49% drinks once then throttled.
	app.set_auto_radius(8)
	app.set_auto_hp_pct(0.5)
	app.set_auto_mp_pct(0.3)
	app.set_auto_use_skills(false)
	app.hp = 51
	app.max_hp = 100
	app.mp = 100
	var real_hud = world._hud
	var probe := PotionProbe.new()
	root.add_child(probe)
	app.inventory.bag = {0: {'tplId': 101, 'count': 1}}
	world._hud = probe
	auto.set_enabled(true)
	auto.potion_wait = 0.0
	auto.tick(0.05)
	check(probe.hp_uses == 0, "HP 51% does not drink at 50% threshold")
	app.hp = 49
	auto.potion_wait = 0.0
	auto.tick(0.05)
	check(probe.hp_uses == 1, "HP 49% drinks red potion")
	auto.tick(0.1)
	check(probe.hp_uses == 1, "potion throttled by potion_wait")

	# MP threshold: after HP is fine, low MP drinks blue.
	app.hp = 100
	app.mp = 20
	auto.potion_wait = 0.0
	auto.tick(0.05)
	check(probe.mp_uses == 1, "MP below threshold drinks blue potion")

	world._hud = real_hud
	probe.queue_free()
	app.inventory.bag.clear()
	app.hp = 49
	auto.potion_wait = 0.0
	auto.tick(0.3)
	check(not auto.enabled and world._selected_target == null, "no red potion stops auto and drops lock")
	check(auto.navigation_goal.get('retreat', false) and world._in_pvp_safe(auto.navigation_goal.tile), "retreat heads to safe rectangle")
	for i in range(100):
		if world._me._moving: break
		auto.tick(0.05)
	check(world._me._moving and not auto.navigation_path.is_empty(), "retreat follows a path with auto disabled")
	app.hp = 100
	auto.set_enabled(false)

	for res in SIZES:
		root.size = res
		await process_frame
		await process_frame
		hud._layout_touch_ui()
		app.set_auto_radius(5)
		auto.set_enabled(true)
		hud._sync_auto_battle_label(world)
		await _wait(0.2)
		await RenderingServer.frame_post_draw
		var tag := "%dx%d" % [res.x, res.y]
		var f := OUT.path_join("afk_radius_%s.png" % tag)
		check(root.get_texture().get_image().save_png(f) == OK, "screenshot " + f)
		check(hud._auto_battle_button.text == "挂机 ON · 5格", "%s button text" % tag)
		auto.set_enabled(false)

	world.queue_free()
	await process_frame
	root.size = Vector2i(1280, 720)

	# Restore settings.cfg.
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(backup)
		file.close()
	else:
		DirAccess.remove_absolute(path)
	app.load_pickup_settings()

	print("auto_params_verify failures=%d" % failures)
	quit(failures)
