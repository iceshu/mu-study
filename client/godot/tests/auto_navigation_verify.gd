extends SceneTree
var failures := 0
class PotionProbe extends Node:
	var uses := 0
	func use_hp_potion() -> void: uses += 1
func check(ok: bool, text: String) -> void:
	print(('PASS: ' if ok else 'FAIL: ') + text)
	if not ok: failures += 1
func _initialize() -> void: call_deferred('run')
func run() -> void:
	var script = load('res://scripts/game/auto_adventure.gd')
	check(script != null, 'auto adventure controller exists')
	if script == null:
		quit(1); return
	var app = root.get_node('GameApp')
	app.offline = true; app.map_id = 'lorencia'; app.my_entity_id = 1
	app.static_data.start()
	while not StaticGameData.is_ready: await process_frame
	var world = load('res://scenes/map.tscn').instantiate()
	root.add_child(world); world.set_process(false); world._controller.set_physics_process(false)
	world._walls.clear(); world._me.set_tile_instant(10,10)
	for ev in world._entities.values():
		if ev != world._me: ev.hp = 0
	world._add_entity(99001,'test',12,10,1,1)
	world._add_entity(99002,'far',19,10,1,1)
	# Real AFK requires a stocked bag and learned skill, even in simulation.
	app.inventory.bag = {0: {'tplId': 101, 'count': 2}}
	app.my_class = 1; app.skill_levels = {102: 1}
	app.auto_radius = 8; app.auto_use_skills = true; app.auto_hp_pct = 0.4
	var auto = world._adventure
	auto.set_enabled(true)
	var real_hud = world._hud
	var probe := PotionProbe.new()
	root.add_child(probe); world._hud = probe
	app.hp = 20; app.max_hp = 100
	auto.tick(0.3)
	check(probe.uses == 1, 'low HP invokes existing potion entry')
	auto.tick(0.1)
	check(probe.uses == 1, 'potion retry is throttled')
	world._hud = real_hud; probe.queue_free(); app.hp = 100
	check(auto.skill_wait > 0.0, 'auto attempts available in-range skill through controller')
	world._me._attack_remaining = 0
	world._controller._skill_cd = 0
	world._attack_cooldown = 0
	world._entities[99001].tile = Vector2i(11,10)
	world._process_combat_auto_attack()
	check(world._attack_cooldown > 0 and world._me._attack_remaining > 0, 'auto lock enters real basic attack / windup')
	world._me._attack_remaining = 0
	check(world._selected_target == world._entities[99001], 'auto locks eligible nearby target via shared selector')
	check(auto.origin == Vector2i(10,10) and auto.radius == 8, 'fixed activation origin / N=8')
	world._entities[99001].hp = 0; world.cancel_target(); auto.tick(0.3)
	check(world._selected_target == null, 'outside leash target never selected')
	check(auto.blocked(19,10), 'path search cannot leave activation radius')
	world._me._attack_remaining = 1.0
	auto.set_enabled(false)
	check(world._me._attack_remaining == 1.0, 'toggle never interrupts attack windup')
	app.quest_state.apply_sync({'quests':[{'id':1,'kills':[]}]})
	var goal: Dictionary = auto.quest_destination()
	check(goal.get('map') == 'lorencia' and goal.get('tile') == Vector2i(50,68), 'unfinished quest resolves monster area')
	app.quest_state.apply_sync({'quests':[{'id':1,'kills':[{'tplId':1,'count':10}]}]})
	goal = auto.quest_destination()
	check(goal.is_empty() and not auto.navigate_quest(), 'remote claim never routes back to giver')
	check(auto.first_portal('raklion').get('target') == 'devias', 'cross map chooses first portal hop, not teleport bypass')
	world._me._attack_remaining = 0
	world._me.set_tile_instant(50,60)
	check(auto.navigate_quest(2), 'unaccepted offer starts GridPathfinder NPC route')
	for i in range(100): auto._advance_navigation()
	check(world._me._moving, 'navigation supplies movement path')
	world.queue_free(); await process_frame
	quit(failures)
