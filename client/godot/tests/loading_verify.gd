extends SceneTree

# Finish with no packed scene to exercise the real failure and stale-generation
# branches without disk failures, network access or writing a last-world setting.
class MissingWorld extends StaticGameData:
	func request_world(_mid: String) -> void:
		pass
	func remember_world(_mid: String) -> void:
		pass

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var app = root.get_node("GameApp")
	app.static_data.start()
	while app.static_data.loading:
		await process_frame
	var overlay = load("res://scripts/game/map_loading.gd").new()
	root.add_child(overlay)
	var screen = overlay._shade
	screen.set_destination("devias")
	screen.set_progress(64)
	await create_timer(0.22).timeout
	check(screen.destination == "冰风谷" and screen.percent == 64, "published destination and progress")
	check(screen.size == root.get_visible_rect().size and screen.modulate.a == 1.0, "full blackout")
	await overlay.reveal()
	# Tween completion can resume before the deferred deletion flush.
	await process_frame
	await process_frame
	check(not is_instance_valid(overlay), "reveal removes input blocker")
	var old := Node.new()
	root.add_child(old)
	current_scene = old
	var original = app.static_data
	app.static_data = MissingWorld.new()
	for stale in [false, true]:
		app._apply_map_change({"mapId": "lorencia"})
		var layer := root.get_child(-1)
		check(layer is CanvasLayer and old.process_mode == Node.PROCESS_MODE_DISABLED, "transition mounted")
		if stale:
			app.end_session()
		for i in 120:
			if not is_instance_valid(layer):
				break
			await create_timer(0.01).timeout
		check(not is_instance_valid(layer) and not app.transitioning and old.process_mode == Node.PROCESS_MODE_INHERIT,
			"cleanup after " + ("session invalidation" if stale else "missing scene"))
	app.static_data.free()
	app.static_data = original
	print("loading_verify: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
