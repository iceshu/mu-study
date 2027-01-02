## MapWorld combat / targeting / skill / damage presentation (O6).
extends RefCounted
var world: MapWorld

func _init(owner_world: MapWorld) -> void:
	world = owner_world


func _feel_tier_rank(tier: String) -> int:
	match tier:
		"large":
			return 2
		"medium":
			return 1
		_:
			return 0

func skill_cooldown_remaining(slot: int) -> float:
	return float(world._skill_cd.get(ServerRules.slot_skill_id(GameApp.my_class, slot), 0.0))


func _handle_world_click(hit_pos: Vector3) -> void:
	if GameApp.is_petrified():
		return
	world._adventure.set_enabled(false)
	if world._me != null and not world._me.cancel_attack_recovery(): return
	# 先看是不是点在地面掉落上（点一下就发 1021 拾取）
	for drop_id in world._drops.keys():
		var drop_node: Node3D = world._drops[drop_id]
		if drop_node == null or not is_instance_valid(drop_node):
			continue
		var dd := Vector2(drop_node.position.x, drop_node.position.z).distance_to(Vector2(hit_pos.x, hit_pos.z))
		if dd < 1.6:
			if GameApp.send_pick_up(int(drop_id)):
				world._pickup_attempted[drop_id] = true
				world._pickup_pending[drop_id] = true
				world.show_tip("拾取中…")
			else:
				world.show_tip("拾取失败（需要连接服务器）", true)
			return
	# 查找点击处 2.2 米内是否有怪物或 NPC
	var best_ent: EntityView = null
	var best_dist := 2.2
	for id in world._entities.keys():
		var ev: EntityView = world._entities[id]
		if not is_instance_valid(ev) or not ev.visible or ev == world._me:
			continue
		var d := Vector2(ev.position.x, ev.position.z).distance_to(Vector2(hit_pos.x, hit_pos.z))
		if d < best_dist:
			best_dist = d
			best_ent = ev
	
	world.cancel_target()
	world._me.stop_movement()
	world._chase_cooldown = 0.0
	world._chase_tile = Vector2i(-1, -1)
	if best_ent != null:
		if best_ent.kind == 0 and best_ent.entity_id != GameApp.my_entity_id:
			GameApp.party_ui.show_player_menu(best_ent.entity_id, best_ent.display_name)
			return # Players are menu targets only, never combat targets.
		world._selected_target = best_ent
		world._selected_target.set_selected(true)
		if best_ent.kind == 2:
			if best_ent.get_meta("npc_tpl_id", 0) == -38:
				world.show_tip("护送途中 · 击败劫匪保护镖车")
				return
			world.show_tip("与 [%s] 对话：愿女神的荣光庇佑你在勇者大陆的征途！" % best_ent.display_name)
			world._me.look_at_pos(best_ent.position)
			if world._hud and world._hud.has_method("show_npc_dialog"):
				var npc_id := int(best_ent.get_meta("npc_tpl_id", best_ent.entity_id))
				world._hud.show_npc_dialog(npc_id, best_ent.display_name)
				world._hud.request_npc_dialog(npc_id)
		else:
			world.show_tip("锁定目标：【%s】" % best_ent.display_name)
	else:
		var destination := Vector2i(roundi(hit_pos.x / GameConfig.TILE), roundi(hit_pos.z / GameConfig.TILE))
		var path := GridPathfinder.find_path(world.is_blocked, world._me.tile, destination, 2000)
		if path.is_empty() and destination != world._me.tile:
			world.show_tip("无法到达 / No route", true)
		world._follow_local_path(path)

func cancel_target() -> void:
	if is_instance_valid(world._selected_target):
		world._selected_target.set_selected(false)
	world._selected_target = null
	world._chase_search = null
	world._chase_key.clear()


# Safe rectangles mirror server/configs/server.yaml. Unknown maps fail closed.

func _in_pvp_safe(tile: Vector2i) -> bool:
	var rect: Array = world.PVP_SAFE.get(GameApp.map_id, [])
	return rect.is_empty() or (tile.x >= rect[0] and tile.y >= rect[1] and tile.x <= rect[2] and tile.y <= rect[3])

func player_attack_allowed(entity: EntityView) -> bool:
	if not is_instance_valid(world._me) or not is_instance_valid(entity) or entity == world._me or entity.hp <= 0:
		return false
	if GameApp.map_id == "loren" and GameApp.war_state.get("inside", false):
		for ally in GameApp.war_state.get("allies", []):
			if int(ally) == entity.entity_id: return false
		return true
	if world._adventure.enabled:
		if not world._adventure.defending(entity): return false
	elif not GameApp.pk_mode:
		return false
	if world._in_pvp_safe(world._me.tile) or world._in_pvp_safe(entity.tile):
		return false
	for member in GameApp.party_members:
		if str(member.get("name", "")) == entity.display_name:
			return false
	return true

## Shared eligibility for auto-select and manual cycling: alive, not dying,
## attackable monster or PvP-allowed player.

func _is_attack_candidate(entity: EntityView) -> bool:
	if not is_instance_valid(entity) or entity == world._me or entity.hp <= 0 or entity.is_in_group(world.DYING_GROUP): return false
	return entity.kind == 1 or (entity.kind == 0 and world.player_attack_allowed(entity))

## G9: true when a live hostile lock exists beyond this skill's server range
## (same chebyshev rule as world._send_skill). Buffs need no target -> never out of range.

func skill_target_out_of_range(skill_id: int) -> bool:
	if not is_instance_valid(world._me) or not is_instance_valid(world._selected_target): return false
	if ServerRules.skill_kind(skill_id) in ["buff", "dash"]: return false
	if not world._is_attack_candidate(world._selected_target): return false
	return world._chebyshev(world._me.tile, world._selected_target.tile) > ServerRules.effective_skill_range(skill_id, GameApp.my_class)

static func _hp_fraction(entity: EntityView) -> float:
	return float(entity.hp) / float(maxi(entity.max_hp, 1))

func choose_attack_target(max_tiles: int, origin: Vector2i = Vector2i(-1,-1), radius: int = -1) -> EntityView:
	if not is_instance_valid(world._me): return null
	var best: EntityView
	var best_rank := 99
	var best_distance := 2147483647
	var best_hp := INF
	var afk: bool = world._adventure.enabled
	var lowest_hp := afk or GameApp.target_lowest_hp_first
	for entity: EntityView in world._entities.values():
		if not world._is_attack_candidate(entity): continue
		# Do not repeatedly lock a capture target that auto-attack must release.
		if entity.has_meta("wild") and (afk or entity.hp * 10 <= entity.max_hp * 3): continue
		if radius >= 0 and world._chebyshev(origin, entity.tile) > radius: continue
		var distance := world._chebyshev(world._me.tile, entity.tile)
		if distance > max_tiles: continue
		var rank := 0 if (entity.kind == 0) == GameApp.attack_players_first else 1
		if afk and entity.kind == 1:
			var level := int(entity.get_meta('level', entity.monster_spec().get('level', 0)))
			rank = 1 if level > 0 and (level < GameApp.level - 5 or level > GameApp.level + 3) else 0
		var hp_frac := world._hp_fraction(entity) if lowest_hp else 0.0
		var better := false
		if rank != best_rank: better = rank < best_rank
		elif hp_frac != best_hp: better = hp_frac < best_hp
		elif distance != best_distance: better = distance < best_distance
		else: better = best == null or entity.entity_id < best.entity_id
		if better:
			best = entity; best_rank = rank; best_distance = distance; best_hp = hp_frac
	return best


## G8: eligible targets within max_tiles, ordered by (distance, entity_id).
func target_cycle_candidates(max_tiles: int = world.TARGET_CYCLE_TILES) -> Array[EntityView]:
	var out: Array[EntityView] = []
	if not is_instance_valid(world._me): return out
	for entity: EntityView in world._entities.values():
		if world._is_attack_candidate(entity) and world._chebyshev(world._me.tile, entity.tile) <= max_tiles:
			out.append(entity)
	var me_tile := world._me.tile
	out.sort_custom(func(a: EntityView, b: EntityView) -> bool:
		var da := world._chebyshev(me_tile, a.tile)
		var db := world._chebyshev(me_tile, b.tile)
		return da < db or (da == db and a.entity_id < b.entity_id))
	return out

## G8 "切换目标": advance to the next candidate in distance order (wraps).
## No current lock (or lock no longer eligible) -> nearest candidate.

func cycle_target(max_tiles: int = world.TARGET_CYCLE_TILES) -> EntityView:
	var list := world.target_cycle_candidates(max_tiles)
	var current := world._selected_target if is_instance_valid(world._selected_target) else null
	if list.is_empty():
		world.cancel_target()
		return null
	var idx := list.find(current)
	var next: EntityView = list[(idx + 1) % list.size()] if idx >= 0 else list[0]
	world.cancel_target()
	world._selected_target = next
	next.set_selected(true)
	world.show_tip("锁定目标：【%s】" % next.display_name)
	return next

func request_basic_attack() -> void:
	if GameApp.is_petrified():
		return
	world.cancel_target()
	world._selected_target = world.choose_attack_target(12)
	if is_instance_valid(world._selected_target): world._selected_target.set_selected(true)

func _process_combat_auto_attack() -> void:
	if GameApp.is_petrified():
		return
	if world._selected_target == null or not is_instance_valid(world._selected_target) or world._me == null:
		world._chase_search = null
		world._chase_key.clear()
		return
	if world._adventure.enabled and world._chebyshev(world._adventure.origin, world._selected_target.tile) > world._adventure.radius:
		world.cancel_target()
		if world._me._attack_remaining <= 0.0: world._me.stop_movement()
		return
	if world._selected_target.kind != 1 and (world._selected_target.kind != 0 or not world.player_attack_allowed(world._selected_target)):
		return
	if world._selected_target.has_meta("wild") and world._selected_target.hp * 10 <= world._selected_target.max_hp * 3:
		world.cancel_target()
		return
	if world._selected_target.hp <= 0 or world._me.hp <= 0 or world._me._attack_remaining > 0.0:
		return
	# 服务端用 chebyshev 格子距离判定射程（普攻：剑士1格，法师/弓箭手5格），客户端用同一口径，
	# 否则会出现“客户端在砍、服务端说 out of range”。
	var tile_dist := world._chebyshev(world._me.tile, world._selected_target.tile)
	var attack_range := ServerRules.effective_skill_range(0, GameApp.my_class)
	if tile_dist <= attack_range:
		world._chase_search = null
		world._chase_key.clear()
		if world._me._moving:
			world._me.stop_movement()
		if world._attack_cooldown <= 0.0:
			world._attack_cooldown = _basic_attack_interval()
			world._perform_mu_attack(world._me, world._selected_target, 0)
	else:
		var target_tile := world._selected_target.tile
		var key := [world._selected_target.entity_id, target_tile, world._me.tile, attack_range]
		if world._chase_search != null and key != world._chase_key:
			world._chase_search = null
		if world._chase_search == null:
			if world._me._moving and target_tile == world._chase_tile:
				return
			# Cache completed failures as well as unchanged successful requests.
			# Map collision is immutable for the lifetime of this world.
			if key == world._chase_key or world._chase_cooldown > 0.0:
				return
			world._chase_key = key
			world._chase_tile = target_tile
			world._me.stop_movement()
			var blocked := func(x: int, y: int) -> bool: return world._adventure.blocked(x, y) or Vector2i(x, y) == target_tile
			world._chase_search = GridPathfinder.Search.new(blocked, world._me.tile, target_tile, 400, attack_range)
		var started := Time.get_ticks_usec()
		var finished := world._chase_search.advance(24, 2000)
		preload("res://scripts/game/frame_observer.gd").event("chase_slice", started, {"expanded": world._chase_search.expanded, "done": finished})
		if finished:
			var path := world._chase_search.path
			world._chase_search = null
			world._chase_cooldown = 0.5
			world._follow_local_path(path)

func _basic_attack_interval() -> float:
	var weapon: Dictionary = GameApp.inventory.equip.get("weapon", {})
	var tpl_id := int(weapon.get("tplId", 0))
	var spd := int(ServerRules.item_data(tpl_id).get("speed", 0)) if tpl_id > 0 else 0
	var agi_bonus := maxi(0, int(GameApp.stat_agi) - 25)
	var reduction := float(spd) * 0.005 + float(agi_bonus) * 0.0015
	return clampf(0.65 - reduction, 0.36, 0.65)

func _chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))

## 发一次真实攻击：只发请求，伤害完全由服务端裁决（1016 / 1017）。
## 音效分层（hok-feel §7）：挥击即播 slash；命中+材质卡在冲击帧（可提前 1 帧），不等 1016。

func _is_archer_class(class_id: int) -> bool:
	return class_id == 3 or class_id == 6

func _is_mage_class(class_id: int) -> bool:
	return class_id == 2 or class_id == 5

func _tint_projectile(node: Node3D, col: Color) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var base := mi.get_active_material(0)
			var mat: StandardMaterial3D = base.duplicate() if base is StandardMaterial3D else StandardMaterial3D.new()
			mat.albedo_color = col
			mat.emission_enabled = true
			mat.emission = col
			mat.emission_energy_multiplier = 2.2
			mi.material_override = mat
		elif child is Node3D:
			_tint_projectile(child as Node3D, col)

func _spawn_ranged_basic_vfx(from_pos: Vector3, to_pos: Vector3, class_id: int) -> float:
	var is_archer := _is_archer_class(class_id)
	var model_key := "arrow" if is_archer else "fireball"
	var col := Color(0.45, 1.0, 0.55) if is_archer else Color(0.35, 0.72, 1.0)
	var dist_tiles := from_pos.distance_to(to_pos) / maxf(GameConfig.TILE, 0.01)
	var dur := clampf(0.10 + dist_tiles * 0.036, 0.16, 0.28)
	var proj := CombatEffect.make(model_key)
	_tint_projectile(proj, col)
	world.add_child(proj)
	var start_p := from_pos + Vector3(0.0, 1.15, 0.0)
	var end_p := to_pos + Vector3(0.0, 1.10, 0.0)
	var delta := to_pos - from_pos
	var ang := atan2(delta.x, delta.z)
	proj.position = start_p
	if is_archer:
		proj.rotation = Vector3(PI * 0.5, ang, 0.0)
	else:
		proj.rotation = Vector3(0.0, ang, 0.0)
		proj.scale = Vector3.ONE * 0.65
	var tw := world.create_tween().set_parallel(true)
	tw.tween_property(proj, "position", end_p, dur).set_trans(Tween.TRANS_LINEAR)
	tw.tween_method(proj.set_opacity, 1.0, 0.0, 0.10).set_delay(maxf(0.0, dur - 0.02))
	tw.chain().tween_callback(proj.queue_free)
	return dur

func _record_impact_window(target_id: int, skill_id: int, delay_sec: float) -> void:
	if delay_sec <= 0.0 or target_id <= 0:
		return
	var now_ms := Time.get_ticks_msec()
	var at_ms := now_ms + roundi(delay_sec * 1000.0)
	world._target_impact_until_ms[target_id] = maxi(int(world._target_impact_until_ms.get(target_id, 0)), at_ms)
	world._pending_skill_impacts[skill_id] = at_ms
	var queue: Array = world._pending_impacts.get(target_id, [])
	queue.append({"skill_id": skill_id, "at_ms": at_ms})
	if queue.size() > 8:
		queue = queue.slice(queue.size() - 8, queue.size())
	world._pending_impacts[target_id] = queue

func _consume_impact_delay_sec(target_id: int, skill_id: int) -> float:
	var now_ms := Time.get_ticks_msec()
	var queue: Array = world._pending_impacts.get(target_id, [])
	var keep: Array = []
	var matched_at := 0
	for item in queue:
		var at_ms := int(item.get("at_ms", 0))
		if at_ms <= now_ms - 40 or at_ms > now_ms + 2000:
			continue
		if matched_at == 0 and int(item.get("skill_id", -1)) == skill_id:
			matched_at = at_ms
			continue
		keep.append(item)
	if keep.is_empty():
		world._pending_impacts.erase(target_id)
	else:
		world._pending_impacts[target_id] = keep
	if matched_at == 0:
		var skill_at := int(world._pending_skill_impacts.get(skill_id, 0))
		if skill_at > now_ms and skill_at <= now_ms + 2000:
			matched_at = skill_at
			world._target_impact_until_ms[target_id] = maxi(int(world._target_impact_until_ms.get(target_id, 0)), skill_at)
	if matched_at <= now_ms:
		return 0.0
	return float(matched_at - now_ms) / 1000.0

func _perform_mu_attack(attacker: EntityView, defender: EntityView, skill_id: int) -> void:
	attacker.play_attack_towards(defender.position, skill_id)
	if skill_id == 0 and (_is_archer_class(attacker._class_id) or _is_mage_class(attacker._class_id)):
		world.play_combat_sfx("magic_zap")
		var flight_dur := _spawn_ranged_basic_vfx(attacker.position, defender.position, attacker._class_id)
		world.schedule_swing_contact(defender.position, flight_dur, maxf(0.0, flight_dur - CONTACT_EARLY_SEC))
		_record_impact_window(defender.entity_id, skill_id, flight_dur)
	else:
		world.play_combat_sfx("slash")
		# Slash trail rides the swing; contact spark/SFX land on the damage frame (§9).
		world._spawn_slash_vfx(attacker.position, defender.position)
		world.schedule_swing_contact(defender.position, attacker._attack_duration)
		var melee_impact := maxf(0.05, attacker._attack_duration * EntityView.DAMAGE_FRAME_FRACTION)
		_record_impact_window(defender.entity_id, skill_id, melee_impact)
	GameApp.send_attack(defender.entity_id, skill_id)

## 技能提示：离线预览时不刷服务端式的报错。

func _skill_tip(text: String) -> void:
	if GameApp.offline:
		return
	world.show_tip(text, true)

## HUD 技能槽（1~4）-> 服务端技能请求。
## 返回 true 表示请求已发出（离线预览返回 false，但仍会播本地特效）。

func request_skill(slot: int) -> bool:
	if GameApp.is_petrified():
		return false
	var skill_id := ServerRules.slot_skill_id(GameApp.my_class, slot)
	if skill_id == 0:
		return false
	if not GameApp.skill_learned(skill_id):
		_skill_tip("未学习该技能")
		return false
	if world._me != null and ServerRules.skill_kind(skill_id) not in ["buff", "heal"] and not (is_instance_valid(world._selected_target) and (world._selected_target.kind == 1 or (world._selected_target.kind == 0 and world.player_attack_allowed(world._selected_target)))):
		# No lock: pick the nearest monster in cast range and keep it locked so
		# auto-attack continues on it (one-tap casting, no prior click needed).
		var nearest := world._nearest_monster(ServerRules.skill_range(skill_id))
		if nearest != null:
			world.cancel_target()
			world._selected_target = nearest
			nearest.set_selected(true)
	return world._send_skill(skill_id)

## Protocol is target-ID based, not free-aim ground casting. Resolve the aimed
## sector/ground point to an eligible monster without changing auto-attack lock.

func request_aimed_skill(slot: int, aim: Dictionary) -> bool:
	if GameApp.is_petrified():
		return false
	var skill_id := ServerRules.slot_skill_id(GameApp.my_class, slot)
	if skill_id == 0:
		return false
	if not GameApp.skill_learned(skill_id):
		_skill_tip("未学习该技能")
		return false
	var kind := ServerRules.skill_kind(skill_id)
	if kind in ["buff", "heal"]:
		return world.request_skill(slot)
	var direction: Vector3 = aim.get("direction", Vector3.ZERO)
	var ground := kind == "magic" and bool(ServerRules.skill(skill_id).get("aoe", false))
	var point: Vector3 = world._me.position + direction * float(aim.get("distance", 0.0))
	var best: EntityView = null
	var score := INF
	for entity: EntityView in world._entities.values():
		if not is_instance_valid(entity) or entity.kind != 1 or entity.hp <= 0:
			continue
		if world._chebyshev(world._me.tile, entity.tile) > ServerRules.skill_range(skill_id):
			continue
		var delta: Vector3 = entity.position - world._me.position
		delta.y = 0
		if direction.dot(delta.normalized()) < cos(PI / 6.0):
			continue
		var cost := entity.position.distance_squared_to(point) if ground else 1.0 - direction.dot(delta.normalized())
		if cost < score:
			score = cost
			best = entity
	if best == null:
		# Mobile aim assist: a small miss should not waste a long-press. Fall back
		# to the nearest valid monster in cast range, but never invent a target
		# outside the server's normal range contract.
		best = world.choose_attack_target(ServerRules.skill_range(skill_id))
	if best == null:
		world._skill_tip("瞄准方向没有目标")
		return false
	return world._send_skill(skill_id, best)

func _send_skill(skill_id: int, aimed_target: EntityView = null) -> bool:
	if GameApp.is_petrified():
		return false
	if world._me == null:
		return false
	if world._skill_cd.has(skill_id) and float(world._skill_cd[skill_id]) > 0.0:
		world._skill_tip("技能冷却中")
		return false
	var kind := ServerRules.skill_kind(skill_id)
	var mp_cost := ServerRules.skill_mp(skill_id)
	# 先做目标/距离/魔力可用性校验；全部通过后再本地预扣魔力。
	# 服务端不在施法后推送 AttrSync，收到 AttrSync 时再以服务端值为准校准。
	if not GameApp.offline and mp_cost > 0 and GameApp.mp < mp_cost:
		world._skill_tip("魔力不足")
		return false
	var target_id := GameApp.my_entity_id
	var target := aimed_target if is_instance_valid(aimed_target) else world._selected_target
	# A hostile auto lock must never receive the caster's heal.
	if kind == "heal" and world._adventure.enabled:
		target = null
	if kind != "buff":
		if is_instance_valid(target) and (target.kind == 1 or (target.kind == 0 and world.player_attack_allowed(target))):
			var rng := ServerRules.skill_range(skill_id)
			if world._chebyshev(world._me.tile, target.tile) > rng:
				world._skill_tip("距离太远（需要 %d 格）" % rng)
				return false
			target_id = target.entity_id
		elif kind == "heal":
			target_id = GameApp.my_entity_id
		else:
			world._skill_tip("先点选一个怪物再施放技能")
			return false
	# Preserve the exact resolved aimed/locked target for the presentation hook.
	world.set_meta("skill_vfx_target", target.position if kind != "buff" and is_instance_valid(target) else world._me.position)
	if not GameApp.offline and mp_cost > 0:
		GameApp.mp -= mp_cost
		world._sync_hud_vitals()
	world._skill_cd[skill_id] = float(ServerRules.skill_cd_ms(skill_id)) / 1000.0
	if not GameApp.send_attack(target_id, skill_id):
		world._skill_cd.erase(skill_id)
		# 请求没发出去（未连接）：把预扣的魔力还回去。
		if not GameApp.offline and mp_cost > 0:
			GameApp.mp += mp_cost
			world._sync_hud_vitals()
		return false
	if kind not in ["buff", "heal"] and target_id != GameApp.my_entity_id:
		var is_proj := (skill_id in [301, 304]) or (kind == "magic" and not bool(ServerRules.skill(skill_id).get("aoe", false)))
		_record_impact_window(target_id, skill_id, 0.28 if is_proj else GameFeel.AOE_WINDUP)
	return true

func play_combat_sfx(sfx_name: String) -> void:
	if is_instance_valid(world._combat_audio):
		world._combat_audio.play_sfx(sfx_name)

## One frame early at 60 fps (hok-feel §7: 命中音效可提前 1 帧).
const CONTACT_EARLY_SEC := 1.0 / 60.0

func schedule_swing_contact(at: Vector3, swing_duration: float, exact_delay: float = -1.0) -> void:
	world._swing_contact_token += 1
	var token := world._swing_contact_token
	var delay := exact_delay if exact_delay >= 0.0 else maxf(0.0, swing_duration * EntityView.DAMAGE_FRAME_FRACTION - CONTACT_EARLY_SEC)
	if delay <= 0.0:
		_fire_swing_contact(at, token)
		return
	var tw := world.create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		_fire_swing_contact(at, token)
	)

func _fire_swing_contact(at: Vector3, token: int) -> void:
	if token != world._swing_contact_token:
		return
	if is_instance_valid(world._combat_audio) and world._combat_audio.has_method("play_contact_layers"):
		world._combat_audio.play_contact_layers()
	else:
		world.play_combat_sfx("impact")
		world.play_combat_sfx("material")
	_spawn_contact_spark(at)

func _spawn_contact_spark(at: Vector3) -> void:
	# Local spark on the impact frame so high-RTT 1016 pops don't feel empty (§9).
	var burst := CombatEffect.make("hit")
	world.add_child(burst)
	burst.position = at + Vector3(0, 1.15, 0)
	burst.scale = Vector3.ONE * 0.28
	var fx := world.create_tween().set_parallel(true)
	fx.tween_property(burst, "scale", Vector3.ONE * 0.7, 0.16)
	fx.tween_method(burst.set_opacity, 1.0, 0.0, 0.2)
	fx.chain().tween_callback(burst.queue_free)

func _spawn_slash_vfx(from_pos: Vector3, to_pos: Vector3) -> void:
	CombatEffect.slash(world, from_pos, to_pos)

func _nearest_monster(max_tiles: int) -> EntityView:
	var best: EntityView = null
	var best_d := INF
	for entity: EntityView in world._entities.values():
		if not is_instance_valid(entity) or entity.kind != 1 or entity.hp <= 0 or entity.is_in_group(world.DYING_GROUP):
			continue
		if entity.has_meta("wild") and (world._adventure.enabled or entity.hp * 10 <= entity.max_hp * 3):
			continue
		if world._chebyshev(world._me.tile, entity.tile) > max_tiles:
			continue
		var d := entity.position.distance_squared_to(world._me.position)
		if d < best_d:
			best_d = d
			best = entity
	return best

## 改造：暗黑奇迹风月光主光源 + 高清软阴影


# ==================== 服务端战斗推送（G-02） ====================

## S2C_Damage 1016：伤害与血量完全由服务端下发，客户端只做表现。
func _on_damage(p: Dictionary) -> void:
	var attacker_id := int(p.get("attackerId", 0))
	var target_id := int(p.get("targetId", 0))
	var skill_id := int(p.get("skillId", 0))
	if attacker_id != 0 and attacker_id != GameApp.my_entity_id and world._entities.has(attacker_id):
		var attacker: EntityView = world._entities[attacker_id]
		if attacker != null and is_instance_valid(attacker) and not attacker.is_in_group(world.DYING_GROUP):
			if attacker._attack_remaining <= 0.0:
				var aim := attacker.position
				if target_id == GameApp.my_entity_id and world._me != null and is_instance_valid(world._me):
					aim = world._me.position
				elif world._entities.has(target_id):
					var victim: EntityView = world._entities[target_id]
					if victim != null and is_instance_valid(victim):
						aim = victim.position
				attacker.play_attack_towards(aim, skill_id)
				if skill_id == 0 and (_is_archer_class(attacker._class_id) or _is_mage_class(attacker._class_id)) and aim.distance_squared_to(attacker.position) > 0.01:
					_spawn_ranged_basic_vfx(attacker.position, aim, attacker._class_id)
	if attacker_id == GameApp.my_entity_id and target_id != GameApp.my_entity_id:
		var wait_sec := _consume_impact_delay_sec(target_id, skill_id)
		if wait_sec > 0.005:
			var snap := p.duplicate(true)
			var tw := world.create_tween()
			tw.tween_interval(wait_sec)
			tw.tween_callback(func() -> void:
				if is_instance_valid(world):
					_apply_damage_now(snap)
			)
			return
	_apply_damage_now(p)

# Local confirmed hits only. Anchor the total in the world so a dying first
# victim cannot take it away. Reuse the same label as further packets arrive.
var _area_hits := 0
var _area_amount := 0
var _area_center := Vector3.ZERO
var _total: Label3D

func _area_hit(at: Vector3, amount: int, same_swing: bool) -> void:
	if not same_swing:
		_area_hits = 0
		_area_amount = 0
	_area_hits += 1
	_area_amount += amount
	_area_center = at if _area_hits == 1 else _area_center.lerp(at, 1.0 / _area_hits)
	if _area_hits == 1: return
	if _area_hits == 2:
		var anchor := Node3D.new()
		world.add_child(anchor)
		anchor.position = _area_center
		var pop := DamagePopFx.new().spawn(anchor, _area_amount, DamagePopFx.T_DAMAGE)
		pop.font_size = 48
		pop.modulate = Color("ffcb55")
		# Short landscape screens reserve the upper band for the target frame.
		pop.lane = -1 if world.get_viewport().get_visible_rect().size.y < 500 else 1
		pop.place()
		pop.motion.tween_callback(anchor.queue_free)
		_total = pop
	if is_instance_valid(_total):
		_total.get_parent().position = _area_center
		_total.text = "合计 %d" % _area_amount

func _apply_damage_now(p: Dictionary) -> void:
	var attacker_id := int(p.get("attackerId", 0))
	var target_id := int(p.get("targetId", 0))
	var skill_id := int(p.get("skillId", 0))
	var amount := int(p.get("amount", 0))
	var exc := bool(p.get("exc", false))
	var crit := bool(p.get("crit", false))
	var miss := bool(p.get("miss", false))
	var target_hp := int(p.get("targetHp", 0))
	var target_max_hp := int(p.get("targetMaxHp", 0))
	if target_id == GameApp.my_entity_id:
		# 自己被打 / 被治疗：血量以服务端为准
		GameApp.hp = target_hp
		if target_max_hp > 0:
			GameApp.max_hp = target_max_hp
		world._sync_hud_vitals()
		if world._me != null and is_instance_valid(world._me):
			if miss:
				world._me.apply_server_damage(0, false, target_hp, target_max_hp, false, true)
			elif amount > 0:
				world._me.apply_server_damage(amount, exc, target_hp, target_max_hp, crit, false, skill_id)
				if target_hp > 0 and world._adventure.enabled:
					world._adventure.counterattack(world._entities.get(attacker_id))
				world.play_combat_sfx("impact")
			else:
				# amount 0 = 治疗（proto.Damage）；无 miss 标记时不造 Miss。
				# AttrSync 往往先到并已抬过 world._me.hp，这里用差值兜底（旁观/乱序）。
				var healed := maxi(0, target_hp - world._me.hp)
				if healed > 0 and ServerRules.skill_kind(skill_id) == "heal":
					world._me.apply_server_heal(healed, target_hp, target_max_hp)
				else:
					world._me.set_server_hp(target_hp, target_max_hp)
		return
	if not world._entities.has(target_id):
		return
	var ev: EntityView = world._entities[target_id]
	if ev == null or not is_instance_valid(ev):
		return
	# 目标已经在播死亡动作时不要再叠加受击反馈，否则受击动作会把死亡动画顶掉
	if ev.is_in_group(world.DYING_GROUP):
		return
	if miss:
		ev.apply_server_damage(0, false, target_hp, target_max_hp, false, true)
		return
	if amount > 0:
		var area := attacker_id == GameApp.my_entity_id and bool(ServerRules.skill(skill_id).get("aoe", false))
		ev.apply_server_damage(amount, exc, target_hp, target_max_hp, crit, false, skill_id, str(p.get("element", "")), area)
		if attacker_id == GameApp.my_entity_id:
			if is_instance_valid(world._me):
				ev.recoil_from(world._me.position, exc or crit)
			if crit or exc:
				world.play_combat_sfx("crit")
			# One discrete confirmed impact, not a held-input/frame callback.
			# D1: same skillId within 100ms shares one hit-stop (AOE multi-packet).
			var tier := "large" if (exc or crit) else ("medium" if skill_id > 0 else "small")
			var now_ms := Time.get_ticks_msec()
			var same_swing := (
				skill_id == world._feel_land_skill_id
				and (now_ms - world._feel_land_msec) < world.FEEL_LAND_DEDUP_MS
			)
			if area:
				_area_hit(ev.position, amount, same_swing)
			if same_swing:
				# Excellent (or higher tier) upgrades shake without another stop.
				if world._feel_tier_rank(tier) > world._feel_tier_rank(world._feel_land_tier):
					world._feel().upgrade_landed(world.camera_rig, world._feel_land_tier, tier, skill_id)
					world._feel_land_tier = tier
				# Own-hit SFX already fired on the local swing contact frame (§7).
			else:
				if skill_id > 0:
					world.play_combat_sfx("spell_hit")
				world._feel().landed(world.camera_rig, tier, skill_id)
				world._feel_land_skill_id = skill_id
				world._feel_land_msec = now_ms
				world._feel_land_tier = tier
		else:
			world.play_combat_sfx("impact")
	else:
		# amount 0 = 治疗（服务端约定）。旁观者只收到 1016，用 HP 差值飘 "+N"。
		var healed_other := maxi(0, target_hp - ev.hp)
		if healed_other > 0 and ServerRules.skill_kind(skill_id) == "heal":
			ev.apply_server_heal(healed_other, target_hp, target_max_hp)
		else:
			ev.set_server_hp(target_hp, target_max_hp)

## S2C_EntityDie 1017：真正的死亡语义在这里（播 defeat_02 后 despawn）。

func _on_entity_die(entity_id: int, killer_id: int) -> void:
	if entity_id == 0:
		return
	if entity_id == GameApp.my_entity_id:
		world._handle_self_death(killer_id)
		return
	if not world._entities.has(entity_id):
		return
	var ev: EntityView = world._entities.get(entity_id) as EntityView
	var is_mob := ev != null and is_instance_valid(ev) and ev.kind == 1
	var was_locked_mob := (world._selected_target == ev and is_mob)
	var killed_by_me_mob := (killer_id == GameApp.my_entity_id and is_mob and (world._me == null or not world._me._moving))
	var should_chain := was_locked_mob or (killed_by_me_mob and not is_instance_valid(world._selected_target))
	if killer_id == GameApp.my_entity_id:
		var until_ms := int(world._target_impact_until_ms.get(entity_id, 0))
		var now_ms := Time.get_ticks_msec()
		if until_ms > now_ms and until_ms <= now_ms + 2000:
			world._target_impact_until_ms.erase(entity_id)
			var wait_sec := float(until_ms - now_ms + 18) / 1000.0
			var tw := world.create_tween()
			tw.tween_interval(wait_sec)
			tw.tween_callback(func() -> void:
				if is_instance_valid(world):
					_apply_entity_die_now(entity_id, killer_id, should_chain)
			)
			return
	world._target_impact_until_ms.erase(entity_id)
	_apply_entity_die_now(entity_id, killer_id, should_chain)

func _apply_entity_die_now(entity_id: int, killer_id: int, force_chain: bool = false) -> void:
	var was_locked_mob := force_chain
	if world._entities.has(entity_id):
		var ev: EntityView = world._entities[entity_id]
		world._entities.erase(entity_id)
		if world._selected_target == ev:
			if ev.kind == 1:
				was_locked_mob = true
			world.cancel_target()
		if ev.kind == 1 and killer_id == GameApp.my_entity_id:
			if is_instance_valid(world._hud):
				world._hud.show_kill_feedback()
			_soul_burst(ev.position)
			world._feel().vibrate(40)
		world._despawn_with_death(ev)
		world.play_combat_sfx("death_sting")
	# A delayed death must not steal a newer manual or auto lock.
	if is_instance_valid(world._selected_target):
		return
	if was_locked_mob and not world._pickup_dead and world._me != null and is_instance_valid(world._me) and world._me.hp > 0:
		var chain_origin: Vector2i = world._adventure.origin if world._adventure.enabled else world._me.tile
		var chain_radius: int = world._adventure.radius if world._adventure.enabled else 12
		# Match AutoAdventure.tick across opposite edges of the same patrol area.
		var reach := chain_radius * 2 if world._adventure.enabled else chain_radius
		var next_target: EntityView = world.choose_attack_target(reach, chain_origin, chain_radius)
		if is_instance_valid(next_target):
			world._chase_search = null
			world._chase_key.clear()
			world._chase_cooldown = 0.0
			world._selected_target = next_target
			next_target.set_selected(true)

# A shared shard mesh and at most four one-shot emitters even on pack kills.
var _souls: Array[CPUParticles3D] = []
var _shard: PrismMesh

func _soul_burst(at: Vector3) -> void:
	if _souls.size() >= 4: return
	world.play_combat_sfx("heal_chime")
	if not _shard:
		_shard = PrismMesh.new()
		_shard.size = Vector3(0.10, 0.27, 0.10)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("66ffe8")
		_shard.material = mat
	var soul := CPUParticles3D.new()
	soul.mesh = _shard
	soul.amount = 12
	soul.lifetime = 0.65
	soul.one_shot = true
	soul.explosiveness = 0.94
	soul.direction = Vector3.UP
	soul.spread = 42.0
	soul.initial_velocity_min = 2.0
	soul.initial_velocity_max = 4.0
	soul.gravity = Vector3.UP * 1.4
	soul.scale_amount_curve = Curve.new()
	soul.scale_amount_curve.add_point(Vector2(0, 1))
	soul.scale_amount_curve.add_point(Vector2(1, 0))
	soul.position = at + Vector3.UP * 0.45
	world.add_child(soul)
	_souls.append(soul)
	soul.finished.connect(func():
		_souls.erase(soul)
		soul.queue_free()
	)
	soul.restart()

func _handle_self_death(killer_id: int) -> void:
	world._pickup_dead = true
	GameApp.hp = 0
	if is_instance_valid(world._controller):
		world._controller.set_stick(Vector2.ZERO)
	world.play_combat_sfx("death_sting")
	var killer_name := world._resolve_killer_name(killer_id)
	if killer_name != "":
		world.show_tip("你被 %s 击败" % killer_name, true)
	else:
		world.show_tip("你被击败", true)
	world.cancel_target()
	if world._me != null and is_instance_valid(world._me):
		world._me.stop_movement()
		world._me.play_death_anim()
	world._sync_hud_vitals()
	if is_instance_valid(world._hud) and world._hud.has_method("show_death_overlay"):
		world._hud.show_death_overlay(killer_name)

func _resolve_killer_name(killer_id: int) -> String:
	if killer_id == 0:
		return ""
	if not world._entities.has(killer_id):
		return ""
	var killer: EntityView = world._entities[killer_id]
	if killer == null or not is_instance_valid(killer):
		return ""
	return str(killer.display_name).strip_edges()

## 服务端复活（会补发一条自己的 AOI spawn）→ 用 AOI 权威坐标/血量恢复待机。


## S2C_ExpGain 1018：经验 / 升级。
## 服务端的 exp 是“当前级内进度”，升级时会被扣除，所以升级那一帧用 leveledUp 提示。
func _on_exp_gain(p: Dictionary) -> void:
	var gain := int(p.get("gain", 0))
	var leveled := bool(p.get("leveledUp", false))
	if leveled:
		var new_lv := int(p.get("level", GameApp.level))
		_spawn_level_up_fx(new_lv)
		world.play_combat_sfx("level_up")
	elif gain > 0:
		world.show_tip("获得经验 +%d" % gain)
	world._sync_hud_vitals()

func _spawn_level_up_fx(new_lv: int) -> void:
	if not is_instance_valid(world._me):
		_show_level_banner(new_lv)
		return
	var old: Node = world._me.get_node_or_null("LevelUpFX")
	if old:
		old.free()
	var fx := preload("res://scripts/game/level_up_fx.gd").new()
	fx.name = "LevelUpFX"
	world._me.add_child(fx)
	# On short screens the guidance panel otherwise covers the entire title.
	# Binding to the burst cancels stale prompts on consecutive level gains.
	fx.create_tween().tween_callback(_show_level_banner.bind(new_lv)).set_delay(1.35)

func _show_level_banner(new_lv: int) -> void:
	if is_instance_valid(world._hud) and world._hud.has_method("show_level_up_banner"):
		world._hud.show_level_up_banner(new_lv)

## S2C_AttrSync 1024：血蓝 / 属性同步。
## 药水等只推 AttrSync、不推 1016：HP 上涨时接已有事件飘治疗字。

func _on_attr_sync(_p: Dictionary) -> void:
	if world._me != null and is_instance_valid(world._me):
		world._me.set_petrified(GameApp.is_petrified())
		if GameApp.is_petrified():
			world._move_pending.clear()
			cancel_target()
		var old_hp := world._me.hp
		var new_hp := GameApp.hp
		var healed := new_hp - old_hp
		if healed > 0:
			world._me.apply_server_heal(healed, new_hp, GameApp.max_hp)
		else:
			world._me.set_server_hp(new_hp, GameApp.max_hp)
	world._sync_hud_vitals()

func _sync_hud_vitals() -> void:
	if world._hud == null or not is_instance_valid(world._hud):
		return
	if not world._hud.has_method("set_vitals"):
		return
	world._hud.set_vitals(
		float(GameApp.hp), float(GameApp.max_hp),
		float(GameApp.mp), float(GameApp.max_mp),
		ServerRules.exp_ratio(GameApp.exp, GameApp.level))

## S2C_DropSpawn 1019：地面掉落。


## S2C_AttackResult 1025：服务端拒绝这次挥击。
func _on_attack_result(ok: bool, msg: String) -> void:
	if ok:
		return
	# Online dash waits on 1009; reject must clear the busy gate immediately.
	world._dash_pending = false
	var text := msg
	match msg:
		"out of range":
			text = "距离太远"
		"skill cooling":
			text = "技能冷却中"
		"not enough mp":
			text = "魔力不足"
		"invalid target":
			text = "目标无效"
		"unknown skill":
			text = "未知技能"
		"skill not learned":
			text = "未学习该技能"
		"class mismatch":
			text = "职业不符"
		"dead":
			text = "已死亡"
		"not in game":
			text = "尚未进入游戏"
		"dash blocked":
			text = "突进受阻"
		"bad payload":
			text = "请求无效"
	if text != "":
		world.show_tip("攻击失败：%s" % text, true)

## S2C_PickUpResult 1022：保留拾取提示；物品栏由 GameApp 的 1026 更新。
