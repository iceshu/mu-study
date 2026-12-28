extends SceneTree
var failures := 0
func check(ok: bool, text: String) -> void:
	print(('PASS: ' if ok else 'FAIL: ') + text)
	if not ok: failures += 1
func _initialize() -> void:
	call_deferred('run')
func run() -> void:
	var app = root.get_node('GameApp')
	var world = load('res://scripts/game/map_world.gd').new()
	check(world.has_method('choose_attack_target'), 'shared attack selector exists')
	if not world.has_method('choose_attack_target'):
		world.free()
		quit(1)
		return
	app.map_id = 'lorencia'
	app.pk_mode = true
	app.party_members = [{"name": "party"}]
	world._me = load('res://scripts/game/entity_view.gd').new()
	world._me.tile = Vector2i(10,10)
	for row in [[10,1,12,10], [20,0,11,10], [30,0,11,11], [40,0,50,55]]:
		var ev = load('res://scripts/game/entity_view.gd').new()
		ev.entity_id = row[0]; ev.kind = row[1]; ev.tile = Vector2i(row[2],row[3]); ev.hp = 100
		ev.display_name = 'party' if ev.entity_id == 20 else str(ev.entity_id)
		world._entities[ev.entity_id] = ev
	app.attack_players_first = false
	check(world.choose_attack_target(10).entity_id == 10, 'default monsters before nearer players')
	app.attack_players_first = true
	check(world.choose_attack_target(10).entity_id == 30, 'player priority excludes party')
	world._entities[30].tile = Vector2i(50,55)
	check(world.choose_attack_target(100).entity_id == 10, 'safe target excluded')
	world._me.tile = Vector2i(50,55)
	check(not world.player_attack_allowed(world._entities[30]), 'attacker safe zone excluded')
	world._me.tile = Vector2i(10,10)
	app.pk_mode = false
	check(not world.player_attack_allowed(world._entities[20]), 'PK off fails closed')
	app.map_id = 'bloodcastle'; app.pk_mode = true
	check(not world.player_attack_allowed(world._entities[30]), 'event instance excludes PvP')
	var original := FileAccess.get_file_as_bytes(app.SETTINGS_PATH)
	app.set_attack_priority(true)
	app.attack_players_first = false
	app.load_pickup_settings()
	check(app.attack_players_first, 'priority persists in existing settings')
	if original.is_empty(): DirAccess.remove_absolute(app.SETTINGS_PATH)
	else:
		var file := FileAccess.open(app.SETTINGS_PATH, FileAccess.WRITE); file.store_buffer(original); file.close()
	for ev in world._entities.values(): ev.free()
	world._me.free(); world.free()
	quit(failures)
