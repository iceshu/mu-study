## Resource IO runs on ResourceLoader workers; scene-tree mutation stays on main.
## Keep references until the new world owns them (ResourceLoader cache is weak).
extends CanvasLayer

var retained: Array[Resource] = []
var _shade := preload("res://scripts/ui/travel_screen.gd").new()

func _ready() -> void:
	layer = 100
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shade)
	_shade.modulate.a = 0.0
	var fade := create_tween()
	fade.tween_property(_shade, "modulate:a", 1.0, 0.12)
	await fade.finished

func load_world(mid: String) -> PackedScene:
	_shade.set_destination(mid)
	# Request immediately: login normally has already filled the bounded world cache.
	# The old unconditional 140ms blackout delay was paid even on a warm map
	# transition, so it inflated both transition latency and cold-start probes.
	var data = get_node("/root/GameApp").static_data
	data.request_world(mid)
	if not data.world_resources_finished():
		# Keep one visible blackout frame before a genuinely cold resource load.
		await get_tree().create_timer(0.14).timeout
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
	while not data.world_resources_finished():
		_shade.set_progress(int(100.0 * data.resource_progress()))
		await get_tree().process_frame
	retained.clear()
	for resource in data.resource_loaded.values():
		retained.append(resource)
	if not data.resource_errors.is_empty():
		push_error("[transition] resource load failed: " + str(data.resource_errors))
		_shade.failed = true
		_shade.queue_redraw()
		return null
	data.remember_world(mid)
	_shade.set_progress(100)
	await get_tree().process_frame
	return data.resource_loaded.get("res://scenes/map.tscn") as PackedScene

func reveal() -> void:
	var fade := create_tween()
	fade.tween_property(_shade, "modulate:a", 0.0, 0.16)
	await fade.finished
	queue_free()
