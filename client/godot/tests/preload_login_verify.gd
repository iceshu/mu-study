extends SceneTree

# No live server or production account: exercise the real login/reconnect code
# against a transport double; map scenes deliberately remain out of this test.
class TestClient extends MirClient:
	var sent: Array[int] = []
	func is_open() -> bool:
		return true
	func poll() -> void:
		pass
	func notify_connected() -> void:
		pass
	func send_cmd(cmd: int, _payload: Variant = {}, _seq: int = 0) -> int:
		sent.append(cmd)
		return sent.size()

var failures := 0
var ui
var app
var data
var screenshot_dir := ""

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func frames(count: int = 3) -> void:
	for i in range(count):
		await process_frame

func step() -> void:
	data.test_permits += 1
	await frames()

func screenshot(state: String) -> void:
	if screenshot_dir.is_empty():
		return
	await frames()
	await RenderingServer.frame_post_draw
	var size := root.size
	var viewport_rect := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var progress := [ui.preload_label, ui.preload_bar]
	if StaticGameData.is_ready and ui.resource_bar.visible:
		progress = [ui.resource_label, ui.resource_bar]
	for control in progress:
		check(control.is_visible_in_tree() and viewport_rect.encloses(control.get_global_rect()),
			state + ": progress control fully inside viewport")
	if state == "ready":
		var scale_y := root.get_final_transform().get_scale().y
		for control in [ui.url_edit, ui.recent, ui.reconnect, ui.user_edit, ui.pass_edit, ui.class_option, ui._dev_toggle] + ui._entry_buttons.slice(0, 3):
			check(control.is_visible_in_tree() and viewport_rect.encloses(control.get_global_rect())
				and control.size.y * scale_y >= 44, control.name + ": visible with 44px touch height")
	if ui.retry_button.visible:
		check(viewport_rect.encloses(ui.retry_button.get_global_rect()), state + ": retry fully inside viewport")
	var path := screenshot_dir.path_join("%dx%d-%s.png" % [size.x, size.y, state])
	check(root.get_texture().get_image().save_png(path) == OK, "screenshot " + path)

func blocked(message: String) -> void:
	var before = app.session_state
	app.login("test-only", "not-a-real-password")
	app.register_account("test-only", "not-a-real-password")
	app._enter_game()
	app.enter_offline()
	app.connect_server("ws://127.0.0.1:1")
	check(app.session_state == before and app._username.is_empty() and not app.offline,
		message + ": all GameApp entry points blocked")
	for button in ui._entry_buttons:
		check(button.disabled, message + ": entry button disabled")

func check_login_fonts() -> void:
	# Every text control on the login screen must resolve to a font with CJK
	# glyphs. The login root has no themed ancestor, so without an explicit
	# theme on the root the controls fall back to Godot's built-in font (no
	# CJK) and the web login screen shows tofu for all body text — only the
	# title (explicit Serif override) rendered. Regression: 2026-11-14.
	var checked := 0
	for node in ui.find_children("*", "Control", true, false):
		if node is Label or node is Button or node is LineEdit or node is OptionButton:
			var font := (node as Control).get_theme_default_font()
			check(font != null and font.has_char(0x8D26) and font.has_char(0x5BC6) and font.has_char(0x767B),
				"login font has CJK: " + node.name + " (" + node.get_class() + ")")
			checked += 1
	check(checked >= 8, "login font checked %d text controls" % checked)

func verify_connection() -> void:
	const History = preload("res://scripts/ui/login_history.gd")
	const PATH := "user://g180-test-only.cfg"
	for bad in ["", "http://localhost", "ws://:123", "ws://x:0", "ws://x:65536", "ws://host name", "ws://user:pw@host", "ws://999.0.0.1", "ws://host/ws?secret"]:
		check(not History.valid(bad), "reject invalid or sensitive URL: " + bad)
	check(History.valid("wss://example.org/ws") and History.valid("ws://[::1]:123/ws"), "domain and IPv6")
	ui.history = History.new(PATH)
	for i in 7:
		ui.history.remember("ws://localhost:%d/ws" % (9000 + i), "sample")
	app.ws_url = "ws://localhost:9004/ws"
	app._username = "test-only"
	app.login_ok.emit("", 1, 1)
	var saved := History.new(PATH)
	check(saved.account == "test-only" and saved.servers.size() == 5 and saved.servers[0] == app.ws_url and saved.servers.count(app.ws_url) == 1, "persist account and five distinct servers in MRU order")
	var cfg := ConfigFile.new()
	check(cfg.load(PATH) == OK and cfg.get_section_keys("login").size() == 2, "only account and server list saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	ui.recent.get_popup().id_pressed.emit(1)
	check(ui.url_edit.text == saved.servers[1] and ui.pass_edit.text == "", "recent selection fills URL only")
	ui.url_edit.text = "bad"
	check(not await ui._wait_open() and ui.tip_label.text.contains("无效"), "bad address feedback")
	ui.url_edit.text = "ws://127.0.0.1:1/ws"
	app.set_process(true)
	check(not await ui._wait_open() and ui.tip_label.text.contains("拒绝") and not app.client.is_reconnecting(), "refusal stops login backoff")
	await screenshot("refused")
	for label in [ui.tip_label, ui.status_label]:
		check(root.get_visible_rect().encloses(label.get_global_rect()), "connection feedback in view")
	app.set_process(false) # No polling: hold the handshake pending until the deadline.
	var start := Time.get_ticks_msec()
	ui.reconnect.pressed.emit()
	await frames()
	check(ui.status_label.text.contains("/ 10") and ui.reconnect.disabled, "reconnect shows progress, prevents duplicate requests")
	await screenshot("connecting")
	while ui._connecting and Time.get_ticks_msec() - start < 12000:
		await process_frame
	check(Time.get_ticks_msec() - start >= 10000 and ui.tip_label.text.contains("超时") and not ui.reconnect.disabled, "10 second timeout restores controls")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshots="):
			screenshot_dir = arg.trim_prefix("--screenshots=")
	if not screenshot_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(screenshot_dir)
	app = root.get_node("GameApp")
	app.set_process(false)
	app.tip_dialog_seen = true # Keep the first-run modal off the form under test.
	data = app.static_data
	# World streaming has its own verify. Avoid quitting during threaded map loads.
	data.resource_world = "login-test"
	data.test_pause = true
	ui = load("res://scenes/boot.tscn").instantiate()
	root.add_child(ui)
	await frames()
	check_login_fonts()
	check(data.loading and data.completed == 0 and not StaticGameData.is_ready, "loading begins before login")
	blocked("initial loading")
	check(ui.preload_bar.value == 0, "real progress begins at zero")
	await step()
	var step_pct := 100.0 / StaticGameData.PATHS.size()
	check(data.completed == 1 and is_equal_approx(ui.preload_bar.value, step_pct), "one actual JSON read = one step of progress")
	check(StaticGameData.tables.is_empty(), "partial tables are never published")
	await step()
	check(data.completed == 2 and is_equal_approx(ui.preload_bar.value, 2 * step_pct), "two actual JSON reads = two steps of progress")
	await screenshot("loading")
	# Fail after two successful reads: never expose a half-loaded cache.
	data.test_fail_path = StaticGameData.PATHS[2]
	await step()
	check(not data.loading and not StaticGameData.is_ready and StaticGameData.tables.is_empty(), "failure leaves cache unavailable")
	check(ui.retry_button.visible and not ui.retry_button.disabled and ui.retry_button.size.y >= 44,
		"failure exposes enabled touch-sized retry")
	check(ui.preload_label.text.contains("raklion_region.json") and ui.preload_label.text.contains("重试"),
		"failure explains file and retry")
	blocked("failed loading")
	await screenshot("failure")
	data.test_fail_path = ""
	ui.retry_button.pressed.emit()
	await frames()
	check(data.loading and data.completed == 0 and data.error.is_empty(), "retry starts clean")
	for i in range(StaticGameData.PATHS.size()):
		await step()
		check(data.completed == i + 1 and is_equal_approx(ui.preload_bar.value, (i + 1) * step_pct), "retry actual progress step %d" % (i + 1))
	check(StaticGameData.is_ready and not data.loading and StaticGameData.tables.size() == StaticGameData.PATHS.size(), "all tables published atomically")
	for path in StaticGameData.PATHS:
		check(not StaticGameData.table(path).is_empty(), "cached table " + path)
	for button in ui._entry_buttons:
		check(not button.disabled, "entry enabled only after completion")
	check(not ui.retry_button.visible and ui.preload_label.text.contains("100%"), "complete UI reaches 100 percent")
	await screenshot("ready")
	var portraits: HBoxContainer = ui.get_node("ClassPortraits")
	check(portraits.visible and portraits.get_child_count() >= 3, "starter portraits visible")
	for card in portraits.get_children():
		card.pressed.emit()
		check(card.tooltip_text == ui.class_option.get_item_text(ui.class_option.selected), "portrait selects matching class")
		check(card.get_node("Portrait").texture != null, "portrait texture loaded")
		check(root.get_visible_rect().encloses(card.get_global_rect()), "portrait fits viewport")
	await screenshot("selected")
	for i in ui.class_option.item_count:
		ui.class_option.select(i)
		ui.class_option.item_selected.emit(i)
		check(ui._class_id() == ui.class_option.get_item_id(i), "dropdown retains class ID")
		for card in portraits.get_children():
			var selected: bool = card.tooltip_text == ui.class_option.get_item_text(i)
			check((card.get_node("Portrait").modulate == Color.WHITE) == selected, "dropdown syncs portrait highlight")
	ui.class_option.select(0)
	ui.class_option.item_selected.emit(0)
	var reads: int = data.read_count
	var cached: Dictionary = StaticGameData.tables
	await verify_connection()
	var transport := TestClient.new()
	app.client = transport
	app.login("test-only", "not-a-real-password")
	check(app.session_state == app.SessionState.AUTHENTICATING and transport.sent.has(Proto.C2S_LOGIN), "ready allows real login request")
	app._on_disconnected()
	check(app.session_state == app.SessionState.RECONNECTING, "disconnect enters reconnect state")
	var sent_before := transport.sent.size()
	app._process(0.0)
	check(app.session_state == app.SessionState.AUTHENTICATING and transport.sent.size() > sent_before, "reconnect reauthenticates via real process path")
	data.start()
	app.end_session()
	ui.queue_free()
	await frames()
	ui = load("res://scenes/boot.tscn").instantiate()
	root.add_child(ui)
	await frames()
	check_login_fonts()
	app.login("test-only", "not-a-real-password")
	check(ui.preload_bar.value == 100 and not ui._entry_buttons[0].disabled, "logout and new login screen reuse ready state")
	check(data.read_count == reads and is_same(cached, StaticGameData.tables), "reconnect and clean relogin never reread or replace cache")
	app.end_session()
	print("preload_login_verify: %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
