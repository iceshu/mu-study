extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func drain(data: Node) -> void:
	while not data.world_resources_finished():
		check(data.resource_active.size() <= 4, "four request limit")
		await process_frame

func run() -> void:
	var data = root.get_node("GameApp").static_data
	# Do not change a developer's saved map preference.
	var path := StaticGameData.LAST_WORLD_FILE
	var existed := FileAccess.file_exists(path)
	var previous := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	data.remember_world("devias")
	data.start_world_preload()
	check(data.resource_world == "devias", "saved last map selected before login")
	# Switch with old work still active: obsolete requests must drain, not multiply.
	await process_frame
	data.request_world("raklion")
	await drain(data)
	check(data.resource_errors.is_empty(), "switch resources load successfully")
	check(data.resource_loaded.size() == data.world_paths("raklion").size(), "retain only common and current map")
	for resource_path in data.resource_loaded:
		check(data.world_paths("raklion").has(resource_path), "no previous map retained")
	var requests: int = data.resource_request_count
	data.request_world("raklion")
	await drain(data)
	check(data.resource_request_count == requests, "repeat map needs zero new requests")
	check(data.peak_active > 1 and data.peak_active <= 4, "bounded parallel peak")
	check(data.world_paths("invalid-map") == data.world_paths("lorencia"), "unknown map uses safe default")
	if existed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(previous)
		file.close()
	else:
		DirAccess.remove_absolute(path)
	print("PRELOAD_WORLD_CACHE failures=%d" % failures)
	quit(0 if failures == 0 else 1)
