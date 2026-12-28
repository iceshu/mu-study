extends SceneTree

var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var dwell := 5.0
	for arg in args:
		if arg.begins_with("--dwell="):
			dwell = float(arg.trim_prefix("--dwell="))
	var ui = load("res://scenes/boot.tscn").instantiate()
	root.add_child(ui)
	await create_timer(dwell).timeout
	var data = root.get_node("GameApp").static_data
	var upgraded: bool = data.has_method("request_world")
	var before_requests: int = data.resource_request_count if upgraded else 0
	var overlay = load("res://scripts/game/map_loading.gd").new()
	root.add_child(overlay)
	var started := Time.get_ticks_msec()
	var scene: PackedScene = await overlay.load_world("lorencia")
	var elapsed := Time.get_ticks_msec() - started
	check(scene != null, "world scene loads")
	if upgraded:
		check(data.peak_active <= 4 and data.peak_active > 1, "bounded parallel queue")
		check(data.resource_pending.is_empty() and data.resource_active.is_empty(), "queue drained")
		check(data.resource_errors.is_empty(), "no resource failures")
		check(overlay.retained.size() == data.world_paths("lorencia").size(), "overlay retains all world resources")
		for resource in overlay.retained:
			check(resource != null and data.resource_loaded.values().has(resource), "overlay shares strong cached references")
		check(data.resource_loaded.size() == data.world_paths("lorencia").size(), "common + one map only retained")
		if dwell >= 5.0:
			check(data.resource_request_count == before_requests, "warm load_world issues no new requests")
	print("PRELOAD_BENCH upgraded=%s dwell_s=%.1f load_world_ms=%d retained=%d requests_before=%d failures=%d" % [upgraded, dwell, elapsed, overlay.retained.size(), before_requests, failures])
	overlay.queue_free()
	ui.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
