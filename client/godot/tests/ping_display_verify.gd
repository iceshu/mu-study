extends SceneTree

# xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/ping_display_verify.gd
const OUT := "/home/hatch/workspace/verification/ping-display"
var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280, 720)
	var app := root.get_node("GameApp")
	var old_offline: bool = app.offline
	var old_rtt: int = app.last_rtt_ms
	var old_sends: int = app.ping_send_count
	var old_class: int = app.my_class
	var old_level: int = app.level
	app.offline = true
	app.my_class = 1
	app.level = 17
	app.last_rtt_ms = -1

	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud._layout_touch_ui()

	check(Proto.C2S_PING == 1077 and Proto.S2C_PONG == 1078, "ping/pong use free 1077/1078 (1028/1029 are discard)")
	check(hud._ping_label != null and hud._ping_label is Label, "ping control is a real Label")
	check(hud._ping_label.text == "PING: --", "starts unavailable as PING: --")
	check(hud._ping_label.get_theme_color("font_color") == hud.PING_GREY, "unavailable colour is grey")
	check(hud._ping_label.get_theme_font_size("font_size") <= hud.MuTheme.FS_TINY, "ping font is small")
	check("PING" in hud._ping_label.text and not ("键" in hud._ping_label.text), "no keyboard/mouse hints on ping")

	var vp: Vector2 = hud.get_viewport_rect().size
	var mini := Rect2(Vector2(vp.x - hud.MINIMAP_SIZE - hud.MINIMAP_MARGIN, hud.TOP_RIGHT_RESERVED), Vector2(hud.MINIMAP_SIZE, hud.MINIMAP_SIZE))
	var ping_rect := Rect2(hud._ping_label.position, hud._ping_label.size)
	var back := Rect2(Vector2(vp.x - 120.0, 12.0), Vector2(104.0, 32.0))
	check(not ping_rect.intersects(mini), "ping label does not overlap the circular minimap")
	check(not ping_rect.intersects(back), "ping label does not overlap 返回登录")
	check(ping_rect.position.y >= mini.position.y + hud.MAP_BANNER_H, "ping sits under the map-name banner")
	check(ping_rect.end.x <= mini.position.x + 0.5, "ping sits to the left of the minimap")
	var info: Dictionary = hud._minimap_circle_info(mini)
	var mcenter: Vector2 = info["center"]
	var mradius: float = float(info["radius"])
	check(ping_rect.get_center().distance_to(mcenter) > mradius, "ping is outside the minimap circle")

	# (a) injected pong with a known sent timestamp → text + Honor-of-Kings colours
	_check_injected(hud, 23, hud.PING_GREEN, "green < 80ms")
	_check_injected(hud, 100, hud.PING_YELLOW, "yellow 80–150ms")
	_check_injected(hud, 200, hud.PING_RED, "red > 150ms")
	hud.set_ping_ms(23)
	check(hud._ping_label.text == "PING: 23ms", "exact 23ms label")
	check(hud._ping_label.get_theme_color("font_color") == hud.PING_GREEN, "exact 23ms is green")
	hud.set_ping_ms(80)
	check(hud._ping_label.text == "PING: 80ms" and hud.ping_color(80) == hud.PING_YELLOW, "80ms is yellow")
	hud.set_ping_ms(150)
	check(hud._ping_label.text == "PING: 150ms" and hud.ping_color(150) == hud.PING_YELLOW, "150ms is yellow")
	hud.set_ping_ms(151)
	check(hud._ping_label.text == "PING: 151ms" and hud.ping_color(151) == hud.PING_RED, "151ms is red")
	check(hud.ping_color(79) == hud.PING_GREEN, "79ms is green")

	var sent_via_app := Time.get_ticks_msec() - 40
	app.apply_pong(sent_via_app)
	check(app.last_rtt_ms >= 40 and app.last_rtt_ms <= 50, "GameApp.apply_pong stores rtt from sent timestamp")
	check(hud._ping_label.text == "PING: %dms" % app.last_rtt_ms, "HUD follows GameApp.ping_updated")

	# (b) no ping is sent while offline / disconnected / reconnecting
	var before: int = app.ping_send_count
	app.offline = true
	check(app.send_ping() < 0, "send_ping refused while offline")
	check(app.ping_send_count == before, "offline send_ping does not increment")
	app._ping_acc = 10.0
	app._process(0.5)
	check(app.ping_send_count == before, "no ping from _process while offline")

	app.offline = false
	check(not app.client.is_open(), "client is disconnected")
	check(app.send_ping() < 0, "send_ping refused while disconnected")
	app._ping_acc = 10.0
	app._process(0.5)
	check(app.ping_send_count == before, "no ping from _process while disconnected")

	app.client._reconnect_at_ms = Time.get_ticks_msec() + 60000
	check(app.client.is_reconnecting(), "reconnecting flag set")
	check(app.send_ping() < 0, "send_ping refused while reconnecting")
	app.client._reconnect_at_ms = 0
	check(app.ping_send_count == before, "reconnect path did not send")

	# (c) disconnect shows --
	hud.set_ping_ms(23)
	check(hud._ping_label.text == "PING: 23ms", "pre-disconnect value is kept until disconnect")
	app._on_disconnected()
	check(app.last_rtt_ms == -1, "disconnect clears last_rtt_ms")
	check(hud._ping_label.text == "PING: --", "disconnect shows --")
	check(hud._ping_label.get_theme_color("font_color") == hud.PING_GREY, "disconnect colour is grey")

	hud.queue_free()
	await process_frame

	# In-game screenshot for placement / colour review
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 1234
	app.max_hp = 3303
	app.mp = 440
	app.max_mp = 500
	app.level = 17
	app.my_class = 1
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var game_hud = world._hud
	check(game_hud != null, "in-game HUD loaded")
	game_hud.set_vitals(1234, 3303, 440, 500, 0.5)
	game_hud.close_panel()
	game_hud.set_ping_ms(23)
	check(game_hud._ping_label.text == "PING: 23ms", "in-game HUD shows simulated 23ms")
	check(game_hud._ping_label.get_theme_color("font_color") == game_hud.PING_GREEN, "in-game 23ms is green")
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(OUT)
	var shot := OUT.path_join("ping_label.png")
	check(root.get_texture().get_image().save_png(shot) == OK, "HUD screenshot saved: " + shot)

	world.queue_free()
	await process_frame
	app.offline = old_offline
	app.last_rtt_ms = old_rtt
	app.ping_send_count = old_sends
	app.my_class = old_class
	app.level = old_level
	print("ping_display_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)

func _check_injected(hud, offset_ms: int, want_color: Color, label: String) -> void:
	var sent := Time.get_ticks_msec() - offset_ms
	hud.apply_pong(sent)
	# Read the number the label actually shows: re-reading the clock here
	# races apply_pong's own read by 1ms and flakes (100 -> 101).
	var shown: int = hud._ping_label.text.trim_prefix("PING: ").trim_suffix("ms").to_int()
	check(abs(shown - offset_ms) <= 5, "injected %s text shows ~%dms (got %dms)" % [label, offset_ms, shown])
	check(hud._ping_label.get_theme_color("font_color") == want_color, "injected %s colour" % label)
