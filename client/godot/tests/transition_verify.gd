extends SceneTree

var failures := 0
var replayed_spawns := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Timing"
	app.aoi_spawn.connect(func(entities: Array) -> void:
		for entity in entities:
			if int(entity.get("id", 0)) == 98701:
				replayed_spawns += 1
	)
	for mid in ["lorencia", "devias", "lorencia"]:
		var previous_spawns := replayed_spawns
		var started := Time.get_ticks_usec()
		app._apply_map_change({"mapId": mid, "entityId": 1, "x": 50, "y": 55})
		if "transitioning" in app:
			check(app.transitioning, "transition yields before heavy construction")
			var overlay := root.get_child(-1)
			check(overlay is CanvasLayer, "loading overlay attached first")
			# An entity snapshot followed by despawn must not be lost or reordered.
			app._on_frame(Proto.S2C_AOI_SPAWN, 0, {"entities": [{"id": 98701, "name": "Queued", "kind": "player", "x": 51, "y": 55}]})
			app._on_frame(Proto.S2C_AOI_DESPAWN, 0, {"ids": [98701]})
			var frames := 0
			while app.transitioning:
				await process_frame
				frames += 1
			check(frames > 2, "event loop advances while resources load")
			check(not is_instance_valid(overlay) or overlay.is_queued_for_deletion(), "successful reveal retires overlay")
			check(app._transition_frames.is_empty(), "all buffered events drained")
			check(replayed_spawns == previous_spawns + 1, "snapshot delivered exactly once")
			check(not current_scene._entities.has(98701), "snapshot then despawn replayed in order")
		else:
			await process_frame
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
		check(current_scene._me.tile == app.my_pos, "same offline map-data spawn")
		print("TIMING map=%s total_ms=%.3f ready_ms=%.3f renderer=%s" % [mid, (Time.get_ticks_usec() - started) / 1000.0, current_scene.ready_ms, DisplayServer.get_name()])
		await create_timer(0.2).timeout
	# Online spawn coordinates must not be replaced by map_data's offline spawn.
	if "transitioning" in app:
		app.offline = false
		app._apply_map_change({"mapId": "devias", "entityId": 1, "x": 71, "y": 72})
		# Simulate a rapid second map change and the next map's AOI in wire order.
		app._on_frame(Proto.S2C_MAP_CHANGE, 0, {"mapId": "lorencia", "entityId": 1, "x": 73, "y": 74})
		app._on_frame(Proto.S2C_AOI_SPAWN, 0, {"entities": [{"id": 98702, "name": "Next map", "kind": "player", "x": 74, "y": 74}]})
		while app.transitioning:
			await process_frame
		check(app.map_id == "lorencia" and current_scene._me.tile == Vector2i(73, 74), "rapid map changes preserve online spawn")
		check(current_scene._entities.has(98702), "AOI after map barrier reaches next world")
		var hud = current_scene._hud
		app.session_state = app.SessionState.RECONNECTING
		await create_timer(0.25).timeout
		check(hud._reconnect_alpha > 0.0, "reconnect stays visible between retries")
		app.session_state = app.SessionState.PLAYING
		await create_timer(0.3).timeout
		check(hud._reconnect_alpha == 0.0, "reconnect clears after recovery")
	print("transition_verify: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
