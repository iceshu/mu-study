extends SceneTree

# G16 offline preview samples must never appear in online lorencia.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/offline_samples_verify.gd
#
# 1. Online (GameApp.offline = false) map entry + normal AOI spawn: no id 101..206 sample.
# 2. Online guard: calling the sample spawner while online is refused.
# 3. Online guard: a leftover sample (preview_sample meta) is replaced by the server entity.
# 4. Offline regression: preview samples (incl. 101, 201, 202) still spawn and carry the meta.

const SAMPLE_IDS := [101, 102, 103, 104, 105, 110, 111, 112, 201, 202, 203, 204, 205, 206]

var failures := 0

func check(ok: bool, text: String) -> void:
	print(('PASS: ' if ok else 'FAIL: ') + text)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred('run')

func _sample_ids_in(world) -> Array:
	var found := []
	for id in world._entities.keys():
		if int(id) >= 101 and int(id) <= 206:
			found.append(int(id))
	return found

func run() -> void:
	var app = root.get_node('GameApp')

	# ---- 1. online lorencia ----
	app.offline = false
	app.map_id = 'lorencia'
	app.my_entity_id = 10001
	app.my_name = 'online'
	app.my_class = 1
	app.my_pos = Vector2i(50, 55)
	var world = load('res://scenes/map.tscn').instantiate()
	root.add_child(world)
	await process_frame
	check(_sample_ids_in(world).is_empty(), 'online entry: no sample ids 101..206 after _ready')
	# Normal server AOI spawn (server ids start at 10000; kind is a string).
	app.aoi_spawn.emit([
		{"id": 10002, "name": "Budge Dragon", "x": 60, "y": 60, "kind": "monster", "hp": 50, "maxHp": 50},
		{"id": 10003, "name": "Hans", "x": 52, "y": 54, "kind": "npc", "tplId": 3},
	])
	await process_frame
	check(world._entities.has(10002) and world._entities.has(10003), 'online AOI spawn registers server entities')
	check(_sample_ids_in(world).is_empty(), 'online after AOI spawn: no sample ids 101..206')

	# ---- 2. sample spawner refuses while online ----
	world._spawn_lorencia_preview_samples()
	check(_sample_ids_in(world).is_empty(), 'online: _spawn_lorencia_preview_samples refused')
	world._spawn_placeholders_if_offline()
	check(_sample_ids_in(world).is_empty(), 'online: _spawn_placeholders_if_offline is a no-op')

	# ---- 3. leftover sample replaced by server entity ----
	app.offline = true
	world._spawn_lorencia_preview_samples()
	app.offline = false
	check(world._entities.has(201) and world._entities[201].has_meta(world.PREVIEW_SAMPLE_META), 'setup: leftover sample 201 injected')
	var leftover = world._entities[201]
	app.aoi_spawn.emit([{"id": 201, "name": "server-201", "x": 61, "y": 61, "kind": "monster", "hp": 10, "maxHp": 10}])
	await process_frame
	var replaced = world._entities.get(201)
	check(replaced != null and replaced != leftover, 'online AOI spawn replaces the leftover sample node')
	check(replaced != null and not replaced.has_meta(world.PREVIEW_SAMPLE_META), 'replacement is a server entity (no preview meta)')
	check(replaced != null and replaced.display_name == 'server-201', 'replacement carries server name')
	world.queue_free()
	await process_frame
	await process_frame

	# ---- 4. offline preview regression ----
	app.offline = true
	app.map_id = 'lorencia'
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 50)
	var off = load('res://scenes/map.tscn').instantiate()
	root.add_child(off)
	await process_frame
	var found := _sample_ids_in(off)
	found.sort()
	print('offline sample ids: ', found)
	check(found == SAMPLE_IDS, 'offline: all 14 preview samples spawned')
	var tagged := true
	for id in SAMPLE_IDS:
		if off._entities.has(id) and not off._entities[id].has_meta(off.PREVIEW_SAMPLE_META):
			tagged = false
	check(tagged, 'offline: samples carry preview_sample meta')
	off.queue_free()
	await process_frame

	print('OFFLINE_SAMPLES failures=%d' % failures)
	quit(1 if failures > 0 else 0)
