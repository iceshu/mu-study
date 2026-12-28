extends SceneTree

# G8 target switch + lowest-HP% rule test.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/target_switch_verify.gd
#
# Three monsters around the player within 12 tiles (distance 2/5/9, HP% 80/30/60),
# plus one at distance 13 (out of range) and one dying entity at distance 1.
# Expected:
#   1. three presses cycle 2 -> 5 -> 9 tiles (distance order), all three distinct
#   2. fourth press wraps back to the nearest
#   3. out-of-range (13 tiles) and dying-group entities are never picked
#   4. hp set to 0 -> skipped by the next cycle
#   5. default rule: choose_attack_target picks the nearest
#   6. target_lowest_hp_first: choose_attack_target picks the lowest HP%
#   7. setting persists through settings.cfg and defaults to false

var failures := 0

func check(ok: bool, text: String) -> void:
	print(('PASS: ' if ok else 'FAIL: ') + text)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred('run')

func _id(ev) -> int:
	return ev.entity_id if ev != null else -1

func run() -> void:
	var app = root.get_node('GameApp')
	var original := FileAccess.get_file_as_bytes(app.SETTINGS_PATH)
	var EV = load('res://scripts/game/entity_view.gd')
	var world = load('res://scripts/game/map_world.gd').new()
	app.map_id = 'lorencia'
	app.pk_mode = false
	app.attack_players_first = false
	app.target_lowest_hp_first = false
	world._me = EV.new()
	world._me.tile = Vector2i(20, 20)
	# id, tile, hp, max_hp
	for row in [[101, Vector2i(22, 20), 80, 100], [102, Vector2i(20, 25), 30, 100],
			[103, Vector2i(11, 20), 120, 200], [104, Vector2i(33, 20), 1, 100],
			[105, Vector2i(21, 20), 50, 100]]:
		var ev = EV.new()
		ev.entity_id = row[0]; ev.kind = 1; ev.tile = row[1]
		ev.max_hp = row[3]; ev.hp = row[2]; ev.display_name = 'm%d' % row[0]
		world._entities[ev.entity_id] = ev
	world._entities[105].add_to_group(world.DYING_GROUP)

	var seq: Array[int] = []
	for i in 3:
		seq.append(_id(world.cycle_target()))
	print('cycle sequence: ', seq)
	check(seq == [101, 102, 103], 'three presses follow distance order 2/5/9 tiles')
	check(seq[0] != seq[1] and seq[1] != seq[2] and seq[0] != seq[2], 'three targets distinct')
	check(world._selected_target == world._entities[103] and world._entities[103]._selected, 'lock indicator follows the switch')
	check(not world._entities[101]._selected and not world._entities[102]._selected, 'previous lock indicators cleared')
	check(_id(world.cycle_target()) == 101, 'fourth press wraps to nearest')
	check(not (104 in seq) and not (105 in seq), '13-tile and dying entities never picked')

	world._entities[102].hp = 0
	var seq2: Array[int] = []
	for i in 3:
		seq2.append(_id(world.cycle_target()))
	print('cycle after 102 hp=0: ', seq2)
	check(not (102 in seq2) and seq2 == [103, 101, 103], 'hp<=0 target skipped by cycle')
	world._entities[102].hp = 30

	check(_id(world.choose_attack_target(12)) == 101, 'default rule picks nearest (101)')
	app.target_lowest_hp_first = true
	check(_id(world.choose_attack_target(12)) == 102, 'lowest-HP% rule picks 102 (30%)')
	world._entities[102].hp = 0
	check(_id(world.choose_attack_target(12)) == 103, 'lowest-HP% rule skips dead, picks 103 (60%)')
	world._entities[102].hp = 30
	app.target_lowest_hp_first = false

	# Rule switch now lives in 设置 → 操作 (X1): drive it through the panel.
	var settings_ui = load('res://scripts/ui/settings_ui.gd').new()
	root.add_child(settings_ui)
	await process_frame
	settings_ui.press_choice('target_rule', 1)
	check(app.target_lowest_hp_first, 'settings 血量最低 sets the rule')
	check(_id(world.choose_attack_target(12)) == 102, 'settings rule drives choose_attack_target (102)')
	settings_ui.press_choice('target_rule', 0)
	check(not app.target_lowest_hp_first and _id(world.choose_attack_target(12)) == 101, 'settings 最近优先 restores nearest (101)')
	settings_ui.free()

	# Persistence + default.
	app.set_target_lowest_hp_first(true)
	app.target_lowest_hp_first = false
	app.load_pickup_settings()
	check(app.target_lowest_hp_first, 'rule persists in settings.cfg')
	DirAccess.remove_absolute(app.SETTINGS_PATH)
	app.target_lowest_hp_first = false
	app.load_pickup_settings()
	check(not app.target_lowest_hp_first, 'default is nearest-first (false)')
	if not original.is_empty():
		var file := FileAccess.open(app.SETTINGS_PATH, FileAccess.WRITE); file.store_buffer(original); file.close()

	for ev in world._entities.values(): ev.free()
	world._me.free(); world.free()
	print('TARGET_SWITCH failures=%d' % failures)
	quit(failures)
