extends SceneTree

## O12: first-open panel latency after idle prefetch; each <50 ms warm.
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _open_ms(hud: Node, key: String) -> float:
	# Wall-clock to panel constructed. Do NOT await a rendered frame — on llvmpipe
	# that alone is multi-second and swamps the load/build cost O12 targets.
	var t0 := Time.get_ticks_usec()
	match key:
		"rank":
			hud.open_rank()
		"mail":
			hud.open_mail()
		"guild":
			hud.open_guild()
		"settings":
			hud.open_settings()
		"quest":
			hud._open_quest_panel(0)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var visible_ok := false
	match key:
		"rank":
			visible_ok = hud.get_node_or_null("RankUI") != null
		"mail":
			visible_ok = hud.get_node_or_null("MailUI") != null
		"guild":
			visible_ok = hud.get_node_or_null("GuildUI") != null
		"settings":
			visible_ok = hud.get_node_or_null("SettingsUI") != null
		"quest":
			visible_ok = false
			for c in hud.get_children():
				var sp = c.get_script()
				if sp != null and str(sp.resource_path).ends_with("quest_ui.gd"):
					visible_ok = true
					break
	check(visible_ok, "%s panel visible after open (%.3f ms)" % [key, ms])
	# Close for next open.
	for child in hud.get_children():
		var sp = child.get_script()
		if sp == null:
			continue
		var path := str(sp.resource_path)
		if path.ends_with("rank_ui.gd") or path.ends_with("mail_ui.gd") or path.ends_with("guild_ui.gd") or path.ends_with("settings_ui.gd") or path.ends_with("quest_ui.gd"):
			child.queue_free()
	await process_frame
	return ms

func run() -> void:
	var out := OS.get_environment("O12_OUT")
	if out.is_empty():
		out = "/home/hatch/workspace/verification/opt/O12/after"
	DirAccess.make_dir_recursive_absolute(out)
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "O12面板"
	app.my_class = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	# Seed a couple bag icons so prefetch has item textures to warm.
	app.inventory.bag[0] = {"tplId": 1, "count": 1, "lvl": 0}
	app.inventory.bag[1] = {"tplId": 10, "count": 1, "lvl": 0}
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	check(hud != null, "hud present")
	if hud and hud.has_method("_ensure_hud_phase2"):
		hud._ensure_hud_phase2()
	var pref = hud.get_node_or_null("UiPrefetch") if hud else null
	check(pref != null, "UiPrefetch attached")
	# --- cold path (prefetch disabled, empty cache) ---
	var cold: Dictionary = {}
	if pref:
		pref.enabled = false
		for ui in pref._prebuilt.values():
			if is_instance_valid(ui):
				ui.queue_free()
		pref._prebuilt.clear()
		pref._cache.clear()
	for key in ["rank", "mail", "guild", "settings", "quest"]:
		cold[key] = await _open_ms(hud, key)
	# --- warm path ---
	var warm: Dictionary = {}
	if pref:
		pref.enabled = true
		for ui in pref._prebuilt.values():
			if is_instance_valid(ui):
				ui.queue_free()
		pref._prebuilt.clear()
		pref._cache.clear()
		pref._pending.clear()
		pref._active.clear()
		pref._started = false
		pref._font_done = false
		pref._font_index = 0
		pref.start(hud)
		pref.flush_for_tests()
		for path in pref.PANEL_SCRIPTS.values():
			check(pref.has_cached(path), "cached script %s" % path)
		check(pref._prebuilt.size() >= 5, "prebuilt panels ready (%d)" % pref._prebuilt.size())
	for key in ["rank", "mail", "guild", "settings", "quest"]:
		warm[key] = await _open_ms(hud, key)
		check(float(warm[key]) < 50.0, "warm %s <50ms (%.3f)" % [key, float(warm[key])])
	var payload := {"cold_ms": cold, "warm_ms": warm}
	var f := FileAccess.open("%s/panel_open_ms.json" % out, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(payload))
	print("O12_PANEL_OPEN ", JSON.stringify(payload))
	print("O12_PANEL_OPEN_VERIFY failures=%d" % failures)
	quit(1 if failures else 0)
