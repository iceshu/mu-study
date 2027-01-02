## Per-world automation. No timers survive map changes; commands retain server authority.
extends RefCounted
var world: Node
var enabled := false
var origin := Vector2i.ZERO
var radius := 8
var elapsed := 0.0
var potion_wait := 0.0
var skill_wait := 0.0
var loot_wait := 0.0
var navigation_goal: Dictionary = {}
var navigation_search: GridPathfinder.Search
var navigation_path: Array = []
var navigation_id := 0
var roam_search: GridPathfinder.Search
var roaming := false
var roam_wait := 0.0
var aggressor: EntityView
var defend_until := 0

func _init(owner_world: Node) -> void:
	world = owner_world

func set_enabled(value: bool) -> void:
	var was_enabled := enabled
	enabled = value and is_instance_valid(world._me) and world._me.hp > 0
	if enabled != was_enabled:
		GameApp.request_afk("start" if enabled else "stop")
	world.cancel_target()
	_stop_roaming()
	aggressor = null
	roam_wait = 0.0
	navigation_goal.clear()
	navigation_search = null
	navigation_path.clear()
	_notify_nav_draw()
	if enabled:
		radius = GameApp.auto_radius
		origin = world._me.tile
		if world._me._attack_remaining <= 0.0: world._me.stop_movement()

func blocked(x: int, y: int) -> bool:
	if not enabled: return world.is_blocked(x, y)
	return world._chebyshev(origin, Vector2i(x,y)) > radius or _travel_blocked(x, y)

func _travel_blocked(x: int, y: int) -> bool:
	if world.is_blocked(x, y): return true
	for portal in world._region_data.get('portals', []):
		if Vector2(x,y).distance_to(Vector2(portal.x,portal.y)) < 1.4: return true
	return false

func _stop_roaming() -> void:
	roam_search = null
	if roaming and is_instance_valid(world._me):
		world._me.stop_movement()
	roaming = false

const LOCAL_PACKS = {
	'kanturu_ruins': preload('res://scripts/game/kanturu_ruins_region.gd').PACKS,
	'icarus': preload('res://scripts/game/icarus_region.gd').PACKS,
	'atlans': preload('res://scripts/game/atlans_region.gd').PACKS,
	'tarkan': preload('res://scripts/game/tarkan_region.gd').PACKS,
}

# Same-map only: never spend teleport fees or route through a portal.
# monsters.yaml fits attackRate ≈ 4.62 × level. Power is a conservative
# second budget, not a server requirement or a damage multiplier.
func recommended_spot(level: int, power: int) -> Dictionary:
	var budget := maxi(1, level)
	if power > 0:
		budget = mini(budget, maxi(1, power / 100))
	var packs: Dictionary = LOCAL_PACKS.get(GameApp.map_id, {})
	var candidates := {}
	for id in ServerRules.MONSTER_SPAWNS:
		var spawn: Dictionary = ServerRules.MONSTER_SPAWNS[id]
		if spawn.map == GameApp.map_id:
			candidates[id] = Vector2i(spawn.x, spawn.y)
	for id in packs:
		var point: Array = packs[id][0]
		candidates[id] = Vector2i(point[0], point[1])
	var best := {}
	var score := INF
	for id in candidates:
		if id in [13, 18, 23, 38, 40, 50, 67, 78, 87, 95, 109, 114]: continue
		var rate := int(ServerRules.MONSTER_RATES.get(str(id), {}).get('attackRate', 0))
		var difficulty := maxi(1, roundi(rate / 4.62))
		var cost := absi(difficulty - budget) + (1000 if difficulty > budget else 0)
		if cost < score:
			score = cost
			best = {'map': GameApp.map_id, 'tile': candidates[id], 'hunt': true,
				'monster': ServerRules.MONSTER_NAMES.get(str(id), '怪物'), 'risk': difficulty > budget}
	return best

func _hunt_point() -> Vector2i:
	var best := Vector2i(world._map_w / 2, world._map_h / 2)
	var distance := INF
	var at_spawn := false
	var spawns := ServerRules.MONSTER_SPAWNS.values()
	if LOCAL_PACKS.has(GameApp.map_id):
		for packs in LOCAL_PACKS[GameApp.map_id].values():
			for point in packs:
				spawns.append({'map': GameApp.map_id, 'x': point[0], 'y': point[1]})
	for spawn in spawns:
		if spawn.map != GameApp.map_id: continue
		var tile := Vector2i(spawn.x, spawn.y)
		var d: int = world._chebyshev(world._me.tile, tile)
		if d <= 1:
			at_spawn = true # Already scanned this empty area; try the next one.
			continue
		if d < distance:
			distance = d
			best = tile
	if distance == INF:
		if at_spawn: return world._me.tile
		var quest := quest_destination()
		if quest.get('map') == GameApp.map_id: return quest.tile
	return best

# Keep scanning while travelling; freeze the new leash as soon as we lock on.
func _seek_spawn() -> void:
	if world._me._moving or roam_wait > 0: return
	if roam_search == null:
		var goal := _hunt_point()
		if world._chebyshev(world._me.tile, goal) <= 1:
			roam_wait = 1.0
			return
		roam_search = GridPathfinder.Search.new(_travel_blocked, world._me.tile, goal, 10000, 1)
	if not roam_search.advance(128, 2000): return
	var path := roam_search.path
	roam_search = null
	roam_wait = 1.0
	if not path.is_empty():
		roaming = true
		# Short predictions keep the server close when a new lock interrupts travel.
		world._follow_local_path(path.slice(0, radius))

func _has_red_potion() -> bool:
	for item in GameApp.inventory.bag.values():
		if int(item.get('tplId', 0)) == 101 and int(item.get('count', 0)) > 0:
			return true
	return false

func _retreat() -> void:
	var safe: Array = world.PVP_SAFE.get(GameApp.map_id, [])
	world._me.stop_movement()
	var goal := {}
	if not safe.is_empty():
		goal.tile = Vector2i((safe[0] + safe[2]) / 2, (safe[1] + safe[3]) / 2)
	else:
		var maps: Dictionary = StaticGameData.table('res://assets/map_data.json').get('maps', {})
		var spawn: Dictionary = maps.get(GameApp.map_id, {}).get('spawn', {})
		if not spawn.is_empty(): goal.tile = Vector2i(spawn.x, spawn.y)
	if goal.is_empty():
		set_enabled(false)
		GameApp.toast.emit('生命值过低，红药已用尽，停止挂机')
	else:
		goal.retreat = true
		navigate_to(goal)
		GameApp.toast.emit('生命值过低，红药已用尽，停止挂机并撤退')

func defending(entity: EntityView) -> bool:
	return enabled and entity == aggressor and Time.get_ticks_msec() < defend_until

func counterattack(attacker: EntityView) -> void:
	if not enabled or not is_instance_valid(attacker) or attacker.kind != 0: return
	if world._chebyshev(origin, attacker.tile) > radius: return
	# Shorter than server pk.go's 60s self-defence window. Never toggle PK.
	aggressor = attacker
	defend_until = Time.get_ticks_msec() + 10000
	if not world.player_attack_allowed(attacker):
		aggressor = null
		return
	_stop_roaming()
	world.cancel_target()
	world._selected_target = attacker
	attacker.set_selected(true)

func _try_walk_to_drop(max_tiles: int) -> bool:
	if loot_wait > 0.0 or world._me._moving or world._me._attack_remaining > 0.0 or world.dash_busy():
		return false
	if world._aoi == null or not world._aoi.has_method("nearest_pickup_tile"):
		return false
	var drop_tile: Vector2i = world._aoi.nearest_pickup_tile(max_tiles)
	if drop_tile.x < 0:
		return false
	if enabled and world._chebyshev(origin, drop_tile) > radius:
		return false
	var search := GridPathfinder.Search.new(blocked, world._me.tile, drop_tile, 800, 2)
	search.advance(800, 1000)
	if search.path.is_empty():
		return false
	loot_wait = 0.45
	world._follow_local_path(search.path)
	return true

func tick(delta: float) -> void:
	potion_wait = maxf(0,potion_wait-delta)
	skill_wait = maxf(0,skill_wait-delta)
	loot_wait = maxf(0,loot_wait-delta)
	if not is_instance_valid(world._me): return
	if world._me.hp <= 0 or GameApp.hp <= 0 or (not GameApp.offline and not GameApp.client.game_commands_enabled):
		if enabled: set_enabled(false)
		navigation_goal.clear(); navigation_search = null; navigation_path.clear(); _notify_nav_draw()
		return
	if not navigation_goal.is_empty():
		_advance_navigation()
		return
	if not enabled:
		# Even outside auto-battle, gently step toward nearby drops when idle and auto-pickup is ON.
		if not is_instance_valid(world._selected_target) and not world._me._moving:
			var ctrl = world.get("_controller")
			var manual_hold := false
			if ctrl != null:
				manual_hold = ctrl._stick.length() >= 0.2 or ctrl._keyboard_move_vector().length() >= 0.2
			if not manual_hold:
				_try_walk_to_drop(6)
		return
	roam_wait = maxf(0, roam_wait - delta)
	if roaming:
		origin = world._me.tile
		roaming = world._me._moving
	if world._chebyshev(origin, world._me.tile) > radius:
		set_enabled(false) # External displacement: never chase from a new origin.
		return
	radius = GameApp.auto_radius
	if potion_wait <= 0:
		if GameApp.max_hp > 0 and GameApp.hp < GameApp.max_hp * GameApp.auto_hp_pct:
			potion_wait = 1.0
			if not _has_red_potion():
				_retreat()
				return
			if is_instance_valid(world._hud): world._hud.use_hp_potion()
		elif GameApp.max_mp > 0 and GameApp.mp < GameApp.max_mp * GameApp.auto_mp_pct:
			potion_wait = 1.0
			if is_instance_valid(world._hud) and world._hud.has_method("use_mp_potion"):
				world._hud.use_mp_potion()
	elapsed += delta
	if elapsed < 0.25: return
	elapsed = 0.0
	if world._me._attack_remaining > 0.0 or world.dash_busy(): return
	var target = world._selected_target
	if not is_instance_valid(target) or target.hp <= 0 or world._chebyshev(origin,target.tile) > radius or (target.kind == 0 and (not defending(target) or not world.player_attack_allowed(target))):
		world.cancel_target()
		if roam_search == null and _try_walk_to_drop(radius):
			return
		target = world.choose_attack_target(radius * 2, origin, radius)
		world._selected_target = target
		if is_instance_valid(target): target.set_selected(true)
	if not is_instance_valid(target):
		_seek_spawn()
		return
	_stop_roaming()
	if GameApp.auto_use_skills and skill_wait <= 0 and world._controller._skill_cd <= 0:
		var slot := rotation_slot(world._chebyshev(world._me.tile, target.tile))
		if slot > 0:
			skill_wait = 0.40
			world._controller.trigger_mu_skill(slot)

func _has_aoe_pack(sid: int) -> bool:
	if not is_instance_valid(world._selected_target): return false
	var center: Vector2i = world._me.tile if ServerRules.aoe_on_caster(sid) else world._selected_target.tile
	var splash := ServerRules.aoe_radius(sid)
	var count := 0
	for mob in world._entities.values():
		if not is_instance_valid(mob) or mob.kind != 1 or mob.hp <= 0: continue
		if world._chebyshev(center, mob.tile) <= splash:
			count += 1
			if count >= 3: return true
	return false

func rotation_slot(distance: int) -> int:
	var best := 0
	var best_pack := false
	var mult := 0.0
	for slot in range(1, 5):
		var sid := ServerRules.slot_skill_id(GameApp.my_class, slot)
		if sid == 0 or not GameApp.skill_learned(sid): continue
		if world.skill_cooldown_remaining(slot) > 0 or GameApp.mp < ServerRules.skill_mp(sid): continue
		match ServerRules.skill_kind(sid):
			'heal':
				if GameApp.hp < GameApp.max_hp * 0.75: return slot
			'buff':
				var active := false
				for b in GameApp.latest_attrs.get('buffs', []):
					if int(b.get('skillId', 0)) == sid and int(b.get('remainMs', 0)) > 500:
						active = true
						break
				if not active: return slot
			'phys', 'magic', 'dot':
				if distance > ServerRules.effective_skill_range(sid, GameApp.my_class): continue
				var pack := bool(ServerRules.skill(sid).get('aoe', false)) and _has_aoe_pack(sid)
				if (pack and not best_pack) or (pack == best_pack and ServerRules.skill_mult(sid) > mult):
					best_pack = pack
					best = slot
					mult = ServerRules.skill_mult(sid)
	return best

# X7: quest tiles come from catalog (monsterSpawns / npcLocations) or quest.target.
static func _nav_point(row: Dictionary, extra: Dictionary = {}) -> Dictionary:
	if row.is_empty() or str(row.get('map', '')) == '':
		return {}
	var dest := {"map": str(row.map), "tile": Vector2i(int(row.x), int(row.y))}
	for key in extra:
		dest[key] = extra[key]
	return dest

static func _monster_destination(tpl_id: int) -> Dictionary:
	return _nav_point(ServerRules.MONSTER_SPAWNS.get(tpl_id, {}))

static func _npc_destination(npc_id: int) -> Dictionary:
	if npc_id <= 0:
		return {}
	return _nav_point(ServerRules.NPC_LOCATIONS.get(npc_id, {}), {"npc": npc_id})

static func _explicit_target(definition: Dictionary) -> Dictionary:
	var raw: Variant = definition.get('target', null)
	if raw == null or not (raw is Dictionary):
		return {}
	var dest := _nav_point(raw as Dictionary)
	if dest.is_empty():
		return {}
	var npc_id := int(definition.get('npcId', 0))
	if npc_id > 0:
		var npc: Dictionary = ServerRules.NPC_LOCATIONS.get(npc_id, {})
		if not npc.is_empty() and str(npc.get('map', '')) == str(dest.map) and int(npc.get('x', -1)) == dest.tile.x and int(npc.get('y', -1)) == dest.tile.y:
			dest['npc'] = npc_id
	return dest

func quest_destination(id := 0) -> Dictionary:
	if not id: id = GameApp.quest_state.tracked_id()
	return resolve_quest(GameApp.quest_state, id)

static func resolve_quest(state: QuestState, id: int) -> Dictionary:
	if id and not state.is_finished(id):
		var definition: Dictionary = state.definition(id)
		if not state.quests.has(id):
			return _npc_destination(int(definition.get('npcId', 0)))
		if state.remote_ready(id): return {}
		# Unfinished kill → first spawn of that monster tpl.
		for objective in definition.get('objectives', []):
			if str(objective.get('type', 'kill')) != 'kill': continue
			if state.progress(id, int(objective.tplId)) < int(objective.count):
				var giver: Dictionary = ServerRules.NPC_LOCATIONS.get(int(definition.get('npcId', 0)), {})
				if LOCAL_PACKS.has(giver.get('map')):
					var packs: Array = LOCAL_PACKS[giver.map].get(int(objective.tplId), [])
					if not packs.is_empty():
						return {'map': giver.map, 'tile': Vector2i(packs[0][0], packs[0][1])}
				var monster := _monster_destination(int(objective.tplId))
				if not monster.is_empty():
					return monster
		# Unfinished guide / missing spawn → quest.target from catalog.
		var totals: Vector2i = state.total(id)
		if totals.x < totals.y:
			var target := _explicit_target(definition)
			if not target.is_empty():
				return target
		# Objectives done (or no target): walk to turn-in NPC.
		var npc := _npc_destination(int(definition.get('npcId', 0)))
		if not npc.is_empty():
			return npc
		return _explicit_target(definition)
	return {}

func first_portal(destination: String) -> Dictionary:
	var maps: Dictionary = StaticGameData.table('res://assets/map_data.json').get('maps', {})
	var queue: Array = [{"map":GameApp.map_id, "first":{}}]
	var visited := {GameApp.map_id:true}
	while not queue.is_empty():
		var row: Dictionary = queue.pop_front()
		for portal in maps.get(row.map,{}).get('portals',[]):
			var first: Dictionary = portal if row.first.is_empty() else row.first
			if str(portal.target) == destination: return first
			if not visited.has(str(portal.target)):
				visited[str(portal.target)] = true
				queue.append({"map":str(portal.target), "first":first})
	return {}

func navigate_quest(id := 0) -> bool:
	if not id: id = GameApp.quest_state.tracked_id()
	var goal := quest_destination(id)
	if goal.is_empty(): return false
	if not _start_navigation(goal, id): return false
	GameApp.quest_state.focus(id)
	return true

func navigate_boss(goal: Dictionary) -> bool:
	if goal.map == GameApp.map_id or not first_portal(goal.map).is_empty():
		return navigate_to(goal)
	# No walkable portal chain: guide to a local teleport NPC and leave
	# destination/fee confirmation to the existing dialog. IDs: npcs.yaml.
	for id in [4, 8, 9, 9203, 10, 9301, 9401, 9501]:
		var npc := _npc_destination(id)
		if npc.get("map") == GameApp.map_id:
			return navigate_to(npc)
	return false

func navigate_to(goal: Dictionary) -> bool:
	if goal.is_empty():
		return false
	return _start_navigation(goal, 0)

func _start_navigation(goal: Dictionary, quest_id: int) -> bool:
	if not is_instance_valid(world) or not is_instance_valid(world._me):
		return false
	if world._me.hp <= 0 or GameApp.hp <= 0:
		return false
	set_enabled(false)
	navigation_id = quest_id
	var resolved_goal := goal.duplicate(true)
	if str(resolved_goal.get("map", GameApp.map_id)) != GameApp.map_id:
		var portal := first_portal(str(resolved_goal.get("map", "")))
		if portal.is_empty():
			world._skill_tip('当前地图没有通往目标的传送路线')
			return false
		resolved_goal = {"map": GameApp.map_id, "tile": Vector2i(int(portal.x), int(portal.y)), "portal": true}
	navigation_goal = resolved_goal
	navigation_path.clear()
	navigation_search = null
	_advance_navigation()
	_notify_nav_draw()
	return true

## X6: map-panel click. Same-map only; blocked tiles snap via GridPathfinder radius.
func navigate_to_tile(tile: Vector2i) -> bool:
	if not is_instance_valid(world) or not is_instance_valid(world._me):
		return false
	if world._me.hp <= 0 or GameApp.hp <= 0:
		return false
	set_enabled(false)
	var resolved: Vector2i = resolve_map_click_tile(tile)
	if resolved.x <= -9000:
		world._skill_tip('无法到达')
		return false
	navigation_id = 0
	navigation_goal = {"map": GameApp.map_id, "tile": resolved, "map_click": true}
	navigation_path.clear()
	navigation_search = null
	_advance_navigation()
	_notify_nav_draw()
	return true

## Prefer the clicked walkable tile when reachable; otherwise grow Search.radius
## so the path end is the nearest reachable cell (no custom BFS).
func resolve_map_click_tile(want: Vector2i) -> Vector2i:
	var from: Vector2i = world._me.tile
	if want == from:
		return want
	if not world.is_blocked(want.x, want.y):
		var direct := GridPathfinder.find_path(world.is_blocked, from, want, 10000)
		if not direct.is_empty():
			return want
	for r in range(1, 48):
		var search := GridPathfinder.Search.new(world.is_blocked, from, want, 10000, r)
		while not search.done:
			search.advance(10000, 2147483647)
		if search._arrived(from):
			return from
		if not search.path.is_empty():
			var last: Dictionary = search.path.back()
			return Vector2i(int(last.x), int(last.y))
	return Vector2i(-9999, -9999)

func _nav_reach() -> int:
	if navigation_goal.get('portal', false):
		return 0
	if navigation_goal.get('map_click', false):
		return 0
	if navigation_goal.has('npc'):
		return 3
	return 1

func _notify_nav_draw() -> void:
	if not is_instance_valid(world) or not is_instance_valid(world._hud):
		return
	if world._hud.has_method("queue_redraw"):
		world._hud.queue_redraw()
	var layer = world._hud.get("_panel_layer") if world._hud.has_method("get") else null
	if layer != null and is_instance_valid(layer) and layer.has_method("queue_redraw"):
		layer.queue_redraw()
	if world._hud.has_method("_sync_auto_battle_label"):
		world._hud._sync_auto_battle_label(world)

func _advance_navigation() -> void:
	if navigation_goal.is_empty(): return
	if world._me._attack_remaining > 0.0 or world.dash_busy(): return
	var target: Vector2i = navigation_goal.tile
	var reach := _nav_reach()
	if world._chebyshev(world._me.tile,target) <= reach:
		if navigation_goal.get('hunt', false):
			set_enabled(true)
			return
		if navigation_goal.get('portal',false): return # Keep intent until map_world enters portal.
		if is_instance_valid(world._hud) and world._hud.has_method("show_nav_arrival"):
			world._hud.show_nav_arrival()
		if navigation_goal.has('npc') and is_instance_valid(world._hud):
			world._hud.arrive_at_npc(int(navigation_goal.npc))
		navigation_goal.clear(); navigation_search = null; navigation_path.clear(); _notify_nav_draw()
		return
	if world._me._moving: return
	if navigation_search == null:
		var collision: Callable = _travel_blocked if navigation_goal.get('retreat', false) or navigation_goal.get('hunt', false) else world.is_blocked
		navigation_search = GridPathfinder.Search.new(collision,world._me.tile,target,10000,reach)
	if not navigation_search.advance(24,2000): return
	var path := navigation_search.path
	navigation_search = null
	if path.is_empty():
		var retreat := bool(navigation_goal.get('retreat', false))
		navigation_goal.clear()
		navigation_path.clear()
		_notify_nav_draw()
		world._skill_tip('撤退失败：安全点不可达' if retreat else '任务寻路失败：目标不可达')
		return
	# Longer retreats and treasure routes resume at the next segment (server maxPathPoints).
	if navigation_goal.get('retreat', false) or navigation_goal.get('treasure', false) or navigation_goal.get('hunt', false):
		path = path.slice(0, 64)
	navigation_path = path.duplicate()
	_notify_nav_draw()
	world._follow_local_path(path)
