extends SceneTree

var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app = root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	var data = app.static_data
	data.start()
	data.request_world("lorencia")
	while not data.world_resources_finished() or not data.is_ready:
		await process_frame
	check(data.resource_errors.is_empty(), "preload succeeds")
	var original_walls: Dictionary = data.expand_walls(data.table("res://assets/map_data.json").maps.lorencia)
	check(original_walls == data.wall_tables.lorencia, "precomputed collision equals rectangle expansion")
	var requests: int = data.resource_request_count
	var overlay = load("res://scripts/game/map_loading.gd").new()
	root.add_child(overlay)
	var started := Time.get_ticks_usec()
	var packed: PackedScene = await overlay.load_world("lorencia")
	var loaded := Time.get_ticks_usec()
	var world = packed.instantiate()
	var instantiated := Time.get_ticks_usec()
	root.add_child(world)
	var ready_at := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var rendered := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var second_frame_ms := (Time.get_ticks_usec() - rendered) / 1000.0
	print("ENTRY_BENCH ", JSON.stringify({"load_world_ms": (loaded-started)/1000.0, "instantiate_ms": (instantiated-loaded)/1000.0, "add_ready_ms": (ready_at-instantiated)/1000.0, "first_render_ms": (rendered-ready_at)/1000.0, "second_frame_ms": second_frame_ms, "total_ms": (rendered-started)/1000.0, "sections": world.entry_timings}))
	check(data.resource_request_count == requests, "warm entry no resource requests")
	check(world._walls == original_walls, "collision walls retained exactly")
	world._walls["-999,-999"] = true
	check(not data.wall_tables.lorencia.has("-999,-999"), "world collision mutations do not leak into session cache")
	world._walls.erase("-999,-999")
	check((rendered-started)/1000.0 < 1000.0, "warm entry including first draw below 1 second")
	print("ENTRY_VERIFY failures=", failures)
	world.queue_free()
	overlay.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
