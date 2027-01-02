## MapWorld AOI spawn/despawn, visual queue, drops, entity move sync (O6).
extends RefCounted
var world: MapWorld

func _init(owner_world: MapWorld) -> void:
	world = owner_world


func _allows_drop(node: Node3D) -> bool:
	if not is_instance_valid(node): return false
	if not GameApp.inventory.auto_allows(node.tpl_id, node.reach_bonus): return false
	if node.junk and GameApp.inventory.bag.size() >= GameApp.inventory.capacity:
		return false
	if world._adventure != null and world._adventure.enabled:
		match GameApp.afk_loot:
			GameApp.AfkLoot.NONE: return false
			GameApp.AfkLoot.SKIP_PLAIN_GEAR: return not node.get("plain_gear")
	return true

## One auto request per scan, never catch up in bursts after a slow frame.
func _scan_auto_pickup() -> void:
	if not GameApp.auto_pickup_enabled or GameApp.offline or not GameApp.client.is_open():
		return
	if world._pickup_dead or GameApp.hp <= 0 or not is_instance_valid(world._me):
		return
	var now := Time.get_ticks_msec()
	if now - world._pickup_last_sent_ms < 150:
		return
	var best_id: int = -1
	var best_dist: int = 999
	var best_bonus := -1
	for drop_id in world._drops:
		if world._pickup_attempted.has(drop_id):
			continue
		var node: Node3D = world._drops[drop_id]
		if not _allows_drop(node):
			continue
		var tile := Vector2i(roundi(node.position.x / GameConfig.TILE), roundi(node.position.z / GameConfig.TILE))
		var dist := maxi(absi(tile.x - world._me.tile.x), absi(tile.y - world._me.tile.y))
		var bonus: int = node.reach_bonus
		if dist > int(GameApp.sprites.get("radius", 2)) + bonus:
			continue
		if bonus > best_bonus or (bonus == best_bonus and dist < best_dist):
			best_bonus = bonus
			best_dist = dist
			best_id = int(drop_id)
	if best_id != -1 and GameApp.send_pick_up(best_id, true):
		world._pickup_pending[best_id] = true
		world._pickup_attempted[best_id] = true
		world._pickup_last_sent_ms = now
		world.show_tip("拾取中…")

## Walk only toward drops outside the current server-authorized scan radius.
func nearest_pickup_tile(max_tiles: int = 8) -> Vector2i:
	if not GameApp.auto_pickup_enabled or GameApp.offline or not GameApp.client.is_open():
		return Vector2i(-1, -1)
	if world._pickup_dead or GameApp.hp <= 0 or not is_instance_valid(world._me):
		return Vector2i(-1, -1)
	var best_tile := Vector2i(-1, -1)
	var best_dist := max_tiles + 1
	for drop_id in world._drops:
		if world._pickup_attempted.has(drop_id):
			continue
		var node: Node3D = world._drops[drop_id]
		if not _allows_drop(node):
			continue
		var tile := Vector2i(roundi(node.position.x / GameConfig.TILE), roundi(node.position.z / GameConfig.TILE))
		var dist := maxi(absi(tile.x - world._me.tile.x), absi(tile.y - world._me.tile.y))
		if dist > int(GameApp.sprites.get("radius", 2)) + node.reach_bonus and dist < best_dist:
			best_dist = dist
			best_tile = tile
	return best_tile

## 新增：左键点击地面移动 / 点击怪物锁定并自动追击砍杀


func _wire_entity(ev: EntityView) -> void:
	ev.set_height_sampler(Callable(world, "height_at"))

func _spawn_self() -> void:
	world._me = EntityView.new()
	world.entities_root.add_child(world._me)
	world._wire_entity(world._me)
	world._me.setup(GameApp.my_entity_id, GameApp.my_name, GameApp.my_pos.x, GameApp.my_pos.y, 0, GameApp.my_class)
	world._entities[GameApp.my_entity_id] = world._me

func _spawn_placeholders_if_offline() -> void:
	if not GameApp.offline:
		return
	if GameApp.map_id == "calmness":
		world.Calmness.spawn_preview(world)
		return
	if GameApp.map_id == "tarkan":
		world.Tarkan.spawn_preview(world)
		return
	if GameApp.map_id == "icarus":
		world.Icarus.spawn_preview(world)
		return
	if GameApp.map_id == "kanturu_ruins":
		world.Ruins.spawn_preview(world)
		return
	if GameApp.map_id == "atlans":
		world.Atlans.spawn_preview(world)
		return
	if GameApp.map_id == "elbeland":
		world.Elbeland.spawn_preview(world)
		return
	if GameApp.map_id == "darkforest":
		world.DarkForest.spawn_preview(world)
		return
	if GameApp.map_id == "crywolf":
		world.Crywolf.spawn_preview(world)
		return
	if GameApp.map_id == "kanturu":
		world.Kanturu.spawn_preview(world)
		return
	if GameApp.map_id == "kalima":
		world.Kalima.spawn_preview(world)
		return
	if GameApp.map_id == "loren":
		world.Loren.spawn_preview(world)
		return
	if GameApp.map_id == "karutan":
		world.Karutan.spawn_preview(world)
		return
	if GameApp.map_id == "raklion":
		world.Raklion.spawn_preview(world, world._region_data)
		return
	if GameApp.map_id == "devias":
		world.Icewind.spawn_preview(world, world._region_data)
		return
	_spawn_lorencia_preview_samples()

## G16：勇者大陆离线预览样本（id 101–206）。只允许在离线预览里生成；
## 联网时服务端实体 id 从 10000 起分配（server/internal/game/entity.go firstEntityID），
## 这里再加一道守卫，防止以后有调用方在在线路径上误调它。


func _spawn_lorencia_preview_samples() -> void:
	if not GameApp.offline:
		push_error("G16: lorencia preview samples requested while online; refused")
		return
	var sx := GameApp.my_pos.x
	var sy := GameApp.my_pos.y
	var samples: Array = [
		{"id": 101, "name": "铁匠汉斯", "x": sx + 4, "y": sy - 2, "kind": 2, "class": 1},
		{"id": 102, "name": "仓库使者", "x": sx - 3, "y": sy + 3, "kind": 2, "class": 1},
		{"id": 103, "name": "老板娘莉雅", "x": sx - 5, "y": sy - 3, "kind": 2, "class": 1},
		{"id": 104, "name": "皇家卫兵", "x": sx - 1, "y": sy + 8, "kind": 2, "class": 1},
		{"id": 105, "name": "皇家卫兵", "x": sx + 1, "y": sy + 8, "kind": 2, "class": 1},
		{"id": 110, "name": "大魔法师", "x": sx + 6, "y": sy + 4, "kind": 0, "class": 2},
		{"id": 111, "name": "圣射手", "x": sx - 6, "y": sy + 5, "kind": 0, "class": 3},
		{"id": 112, "name": "黑龙波剑士", "x": sx + 5, "y": sy - 6, "kind": 0, "class": 1},
		{"id": 201, "name": "幼龙蜘蛛", "x": sx + 2, "y": sy + 15, "kind": 1, "class": 1},
		{"id": 202, "name": "骷髅战士", "x": sx - 15, "y": sy + 3, "kind": 1, "class": 1},
		{"id": 203, "name": "蛮牛怪", "x": sx + 14, "y": sy + 3, "kind": 1, "class": 1},
		{"id": 204, "name": "魔猎犬", "x": sx - 5, "y": sy + 17, "kind": 1, "class": 1},
		{"id": 205, "name": "剧毒蜘蛛", "x": sx + 6, "y": sy + 18, "kind": 1, "class": 1},
		{"id": 206, "name": "骷髅队长", "x": sx + 11, "y": sy + 15, "kind": 1, "class": 1},
	]
	for s in samples:
		var id := int(s.id)
		world._add_entity(id, str(s.name), int(s.x), int(s.y), int(s.kind), int(s.get("class", 1)))
		var ev: EntityView = world._entities.get(id)
		if ev != null:
			ev.set_meta(world.PREVIEW_SAMPLE_META, true)

## 广场上的“铠甲展示体”：走现有 NPC 通道（kind=2），不是新职业、不进服务端职业表。
## - 模型：mu_armor_imperial.glb（65 骨，idle/walk/SwordSlash/defeat_02 已对齐），缩放 2.4014
##   = 目标世界高 2.35u / GLB bbox 高 0.9786，沿用角色系 2.4 的缩放惯例。
## - idle 循环由 EntityView._play_idle() 驱动（GLB 里的片段名就是 "idle"）。
## - 不可攻击：客户端只对 kind==1 的怪物发起自动攻击/追击；NPC 只会被点击后弹对话。
## - 不参与战斗判定：没有血条、没有受击回调，也不会被写进任何战斗列表。
## - 位置：镇中心南侧 2 格 (sx, sz-2) 的广场石板上，正好在默认镜头前方。

func _spawn_armor_display() -> void:
	const ARMOR_DISPLAY_ID := 9001
	if world._entities.has(ARMOR_DISPLAY_ID):
		return
	var sx := int(GameApp.my_pos.x)
	var sz := int(GameApp.my_pos.y)
	var ev := EntityView.new()
	world.entities_root.add_child(ev)
	world._wire_entity(ev)
	ev.setup(ARMOR_DISPLAY_ID, "铠甲展示", sx, sz - 2, 2, 1)
	world._entities[ARMOR_DISPLAY_ID] = ev


func _add_entity(id: int, name_: String, x: int, y: int, kind: int, class_id: int) -> void:
	if world._entities.has(id):
		var existing: EntityView = world._entities[id]
		var destination := Vector3(x * GameConfig.TILE, world.height_at(x, y), y * GameConfig.TILE)
		if existing != world._me and existing.has_method("apply_network_tile") and existing.position.distance_to(destination) < 20.0 * GameConfig.TILE:
			existing.apply_network_tile(x, y, GameConfig.MOVE_SPEED)
		else:
			existing.set_tile_instant(x, y)
		return
	# 同一个 id 在死亡动作期间重新出现时，先把还在播死亡动画的旧节点清掉，避免两个模型叠在一起
	for d in world.get_tree().get_nodes_in_group(world.DYING_GROUP):
		var dv := d as EntityView
		if dv != null and dv.entity_id == id and not dv.is_queued_for_deletion():
			dv.queue_free()
	var ev := EntityView.new()
	world.entities_root.add_child(ev)
	world._wire_entity(ev)
	ev.setup_logical(id, name_, x, y, kind, class_id)
	world._entities[id] = ev
	world._visual_queue.append(ev)

# 把服务端字符串 kind 映射到客户端的 int 约定。
# 注意：GDScript 的 int("monster") 会静默返回 0，所以必须显式映射。

func _parse_aoi_kind(raw: Variant) -> int:
	if raw is int or raw is float:
		return int(raw)
	match str(raw).strip_edges().to_lower():
		"monster", "mob":
			return world.AOI_KIND_MONSTER
		"npc", "guard":
			return world.AOI_KIND_NPC
		_:
			# "player" 以及任何未知值都按玩家处理：0 表示玩家，不可被选中攻击。
			return world.AOI_KIND_PLAYER

## O14: prefer nearest pending entity; >40 m wait until no nearer work remains.


func _visual_queue_pick_index() -> int:
	if world._visual_queue.is_empty():
		return -1
	var origin := world._me.global_position if world._me != null and is_instance_valid(world._me) else Vector3.ZERO
	var best_near := -1
	var best_near_d := INF
	var best_far := -1
	var best_far_d := INF
	for i in range(world._visual_queue.size()):
		var ev: EntityView = world._visual_queue[i]
		if not is_instance_valid(ev) or ev.is_queued_for_deletion() or world._entities.get(ev.entity_id) != ev:
			continue
		var d: float = origin.distance_to(ev.global_position)
		if d <= world.VISUAL_NEAR_M:
			if d < best_near_d:
				best_near_d = d
				best_near = i
		else:
			if d < best_far_d:
				best_far_d = d
				best_far = i
	if best_near >= 0:
		return best_near
	return best_far

## One bounded visual stage per frame; pending nodes already accept wire events.

func _process_visual_queue() -> void:
	while not world._visual_queue.is_empty():
		var idx := _visual_queue_pick_index()
		if idx < 0:
			# Only invalid entries left — drop them.
			world._visual_queue.clear()
			break
		var ev: EntityView = world._visual_queue[idx]
		if not is_instance_valid(ev) or ev.is_queued_for_deletion() or world._entities.get(ev.entity_id) != ev:
			world._visual_queue.remove_at(idx)
			continue
		var started := Time.get_ticks_usec()
		var stage := ev._visual_stage
		if ev.build_visual_step():
			world._visual_queue.remove_at(idx)
		preload("res://scripts/game/frame_observer.gd").event("aoi_visual", started, {"pending": world._visual_queue.size(), "stage": stage})
		break

func _on_aoi_spawn(entities: Array) -> void:
	var started := Time.get_ticks_usec()
	for e in entities:
		if not (e is Dictionary):
			continue
		var d: Dictionary = e
		var id := int(d.get("id", 0))
		if id == 0:
			continue
		if id == GameApp.my_entity_id:
			var rx := int(d.get("x", GameApp.my_pos.x))
			var ry := int(d.get("y", GameApp.my_pos.y))
			var rhp := int(d.get("hp", GameApp.hp))
			var rmax := int(d.get("maxHp", GameApp.max_hp))
			if rmax > 0:
				GameApp.max_hp = rmax
			if d.has("hp"):
				GameApp.hp = rhp
			GameApp.my_pos = Vector2i(rx, ry)
			world._revive_self_at(rx, ry, GameApp.hp, GameApp.max_hp)
			continue
		if not GameApp.offline and world._entities.has(id):
			var stale: EntityView = world._entities[id]
			if is_instance_valid(stale) and stale.has_meta(world.PREVIEW_SAMPLE_META):
				# G16: a leftover offline preview sample must never stand in for a server entity.
				push_warning("G16: dropped offline preview sample %d on online AOI spawn" % id)
				world._entities.erase(id)
				stale.queue_free()
		var kind := world._parse_aoi_kind(d.get("kind", world.AOI_KIND_PLAYER))
		world._add_entity(id, str(d.get("name", "")), int(d.get("x", 0)), int(d.get("y", 0)), kind, int(d.get("class", 1)))
		var ev: EntityView = world._entities.get(id)
		if ev != null and is_instance_valid(ev):
			ev.set_meta("npc_tpl_id", int(d.get("tplId", id)))
			if kind == 1 and int(d.get("wild", 0)) > 0:
				ev.set_meta("wild", int(d.wild))
			ev.set_wings_item(int(d.get("wings", 0)))
			ev.plate_spouse = str(d.get("spouse", ""))
			ev.plate_title = str(d.get("title", ""))
			ev.plate_rebirth = int(d.get("rebirth", 0))
			if kind == 0:
				ev.plate_pk = int(d.get("pk", 0))
				ev.set_appearance(d.get("appearance", {}))
				ev.set_merc(int(d.get("mercTier", 0)))
				ev.set_mount(int(d.get("mount", 0)), int(d.get("mountStar", 0)), str(d.get("mountTint", "")))
				ev.set_companion(int(d.get("sprite", 0)), int(d.get("sprite_stage", 0)))
			if kind == 1 and int(d.get("level", 0)) > 0:
				ev.set_meta("level", int(d.level))
			ev.set_server_hp(int(d.get("hp", 0)), int(d.get("maxHp", 0)))
	preload("res://scripts/game/frame_observer.gd").event("aoi_register", started, {"count": entities.size()})

func _on_aoi_despawn(ids: Array) -> void:
	for idv in ids:
		var id := int(idv)
		if id == GameApp.my_entity_id:
			continue
		if not world._entities.has(id):
			continue
		var n: EntityView = world._entities[id]
		if n == world._selected_target:
			world.cancel_target()
		world._entities.erase(id)
		world._visual_queue.erase(n)
		# 1012 只表示“实体不在视野 / 已下线”，不再承担死亡语义：直接释放，不播死亡动画。
		world._plain_despawn(n)

## 普通 despawn：直接释放节点（不再播死亡动作、不滞留 2s）。

func _plain_despawn(n: EntityView) -> void:
	if n == null or not is_instance_valid(n):
		return
	if n.is_in_group(world.DYING_GROUP):
		# 已经在播死亡动画（1017），让它自己播完释放。
		return
	n.queue_free()

## 1017 only. Ordinary AOI exits still release immediately.
func _despawn_with_death(n: EntityView) -> void:
	if not is_instance_valid(n) or n.is_in_group(world.DYING_GROUP):
		return
	n.add_to_group(world.DYING_GROUP)
	n.play_final_fall()

# ==================== 服务端战斗推送（G-02） ====================

## S2C_Damage 1016：伤害与血量完全由服务端下发，客户端只做表现。


## 服务端复活（会补发一条自己的 AOI spawn）→ 用 AOI 权威坐标/血量恢复待机。
func _revive_self_at(x: int, y: int, hp: int, max_hp: int) -> void:
	var was_dead := world._pickup_dead
	world._pickup_dead = false
	if is_instance_valid(world._controller):
		world._controller.set_stick(Vector2.ZERO)
	if was_dead and is_instance_valid(world._hud) and world._hud.has_method("hide_death_overlay"):
		world._hud.hide_death_overlay()
	elif is_instance_valid(world._hud) and world._hud.has_method("death_overlay"):
		var dui = world._hud.death_overlay()
		if dui != null and dui.has_method("is_showing") and dui.is_showing():
			world._hud.hide_death_overlay()
	if world._me != null and is_instance_valid(world._me):
		world._me.set_tile_instant(x, y)
		world._me.set_server_hp(hp, max_hp)
		world._me._play_idle()
		if was_dead:
			world._me.play_revive_pulse()
	world._sync_hud_vitals()

## S2C_ExpGain 1018：经验 / 升级。
## 服务端的 exp 是“当前级内进度”，升级时会被扣除，所以升级那一帧用 leveledUp 提示。


## S2C_DropSpawn 1019：地面掉落。
func _on_drop_spawn(drops: Array) -> void:
	for d in drops:
		if not (d is Dictionary):
			continue
		var info: Dictionary = d
		var drop_id := int(info.get("id", 0))
		if drop_id == 0:
			continue
		var tpl_id := int(info.get("tplId", 0))
		var count := int(info.get("count", 1))
		var lvl := int(info.get("lvl", 0))
		var exc: Array = info.get("exc", []) if info.get("exc") is Array else []
		var luck := bool(info.get("luck", false))
		var prefix := "[卓越] " if MuTheme.item_quality_kind(info) == "excellent" else ""
		var suffix := "+%d" % lvl if lvl > 0 else ""
		world.show_tip("掉落：%s%s%s x%d" % [prefix, ServerRules.item_name(tpl_id), suffix, count])
		world._spawn_drop_marker(drop_id, tpl_id, count, int(info.get("x", 0)), int(info.get("y", 0)), lvl, exc, luck)

func _spawn_drop_marker(drop_id: int, tpl_id: int, count: int, x: int, y: int, lvl: int = 0, exc: Array = [], luck: bool = false) -> void:
	if world._drops.has(drop_id):
		return
	var holder := preload("res://scripts/game/loot_marker.gd").new(tpl_id, count, lvl, MuTheme.item_quality_kind({"exc": exc}) == "excellent", luck)
	holder.name = "Drop_%d" % drop_id
	holder.position = Vector3(float(x) * GameConfig.TILE, world.height_at(x, y), float(y) * GameConfig.TILE)
	world.entities_root.add_child(holder)
	world._drops[drop_id] = holder

## S2C_DropDespawn 1020：掉落消失（被拾取或超时）。

func _on_drop_despawn(ids: Array) -> void:
	for idv in ids:
		var drop_id := int(idv)
		world._pickup_pending.erase(drop_id)
		world._pickup_attempted.erase(drop_id)
		world._pickup_result_seen.erase(drop_id)
		if world._drops.has(drop_id):
			var n: Node3D = world._drops[drop_id]
			world._drops.erase(drop_id)
			if is_instance_valid(n):
				n.queue_free()

## S2C_AttackResult 1025：服务端拒绝这次挥击。


## S2C_PickUpResult 1022：保留拾取提示；物品栏由 GameApp 的 1026 更新。
func _on_pick_up_result(p: Dictionary) -> void:
	var drop_id := int(p.get("dropId", 0))
	world._pickup_pending.erase(drop_id)
	if p.get("shared", false):
		if world._drops.has(drop_id): world._pickup_attempted[drop_id] = true
		return
	if world._drops.has(drop_id):
		world._pickup_attempted[drop_id] = true
		if world._pickup_result_seen.has(drop_id):
			return
		world._pickup_result_seen[drop_id] = true
	if not bool(p.get("ok", false)):
		world.show_tip("拾取失败：%s" % str(p.get("msg", "")), true)
		return
	var tpl_id := int(p.get("tplId", 0))
	var count := int(p.get("count", 0))
	world.play_combat_sfx("loot")
	var tip := "拾取 %s x%d" % [ServerRules.item_name(tpl_id), count]
	if p.get("mailed", false):
		tip = "背包已满 · %s 已转邮件" % ServerRules.item_name(tpl_id)
	if p.has("scoreDelta"):
		var diff := int(p.scoreDelta)
		tip += " · 相比穿戴 评分%+d" % diff
	world.show_tip(tip, p.has("scoreDelta") or bool(p.get("mailed", false)))


func _on_entity_move(entity_id: int, path: Array, speed: float, dash: bool = false) -> void:
	var ev: EntityView = null
	if world._entities.has(entity_id):
		ev = world._entities[entity_id]
	elif dash and world._me != null and (entity_id == GameApp.my_entity_id or entity_id == world._me.entity_id):
		ev = world._me
	else:
		return
	if dash and path.size() >= 2:
		var p0 = path[0]
		var p1 = path[path.size() - 1]
		var x0 := int(p0["x"] if p0 is Dictionary else p0.x)
		var y0 := int(p0["y"] if p0 is Dictionary else p0.y)
		var x1 := int(p1["x"] if p1 is Dictionary else p1.x)
		var y1 := int(p1["y"] if p1 is Dictionary else p1.y)
		ev.set_tile_instant(x0, y0)
		ev.follow_path([{"x": x1, "y": y1}], speed)
		world._dash_trail(ev)
		if ev == world._me:
			world._dash_until = Time.get_ticks_msec() + 220
			GameApp.my_pos = Vector2i(x1, y1)
			world.play_combat_sfx("slash")
			var cam := world.get_node_or_null("CameraRig")
			if cam and cam.has_method("add_trauma"):
				cam.add_trauma(0.12)
	elif ev != world._me:
		# Ordinary 1009 is remote interpolation only (also protects against
		# delayed legacy self echoes). Dash above remains authoritative.
		ev.follow_path(path, speed)
