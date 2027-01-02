extends Node
class_name PlayerController

## Camera-relative WASD / virtual stick + MU Classic Skills (1~4 / Space).

var player: EntityView
var camera_rig: CameraFollow
var map_world: Node  ## MapWorld

var _acc: float = 0.0
var _step_wait: float = 0.18
var _stick: Vector2 = Vector2.ZERO
var _stick_from_virtual: bool = false
var _spawn_blocked_actions: Dictionary = {}
var _skill_cd: float = 0.0
const MOVE_ACTIONS := ["move_left", "move_right", "move_forward", "move_back"]
const SKILL_GCD := 0.35
const BUFFER_MS := 200
var _pending_slot := 0
var _pending_until := 0
var _pending_aim: Dictionary = {}

func _ready() -> void:
	_release_stuck_move_actions()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_stick = Vector2.ZERO
		_acc = 0.0
		_release_stuck_move_actions()
		if is_instance_valid(map_world):
			var stick := map_world.get_node_or_null("%VirtualStick")
			if stick != null and stick.has_method("_end") and bool(stick.get("_active")):
				stick.call("_end")

func _release_stuck_move_actions() -> void:
	_spawn_blocked_actions.clear()
	for act in MOVE_ACTIONS:
		if Input.is_action_pressed(act):
			_spawn_blocked_actions[act] = true
		Input.action_release(act)
	Input.flush_buffered_events()

func _keyboard_move_vector() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var focus := vp.gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:
			return Vector2.ZERO
	var lx := 0.0
	var rx := 0.0
	var fy := 0.0
	var by := 0.0
	for act in MOVE_ACTIONS:
		if _spawn_blocked_actions.has(act):
			if not Input.is_action_pressed(act):
				_spawn_blocked_actions.erase(act)
			continue
		var s := Input.get_action_strength(act)
		match act:
			"move_left": lx = s
			"move_right": rx = s
			"move_forward": fy = s
			"move_back": by = s
	var v := Vector2(rx - lx, by - fy)
	if v.length() > 1.0:
		v = v.normalized()
	return v

# _process and input dispatch continue at time_scale=0; expiry uses real time.
func _process(_delta: float) -> void:
	if _pending_slot == 0:
		return
	if Time.get_ticks_msec() > _pending_until:
		_pending_slot = 0
	elif Engine.time_scale > 0.0 and (_pending_slot == 5 or _skill_cd <= 0.0) and _slot_ready(_pending_slot):
		var slot := _pending_slot
		var aim := _pending_aim.duplicate()
		_pending_slot = 0
		trigger_mu_skill(slot, aim)

func _slot_ready(slot: int) -> bool:
	if slot == 5 and is_instance_valid(map_world):
		return map_world.dash_cooldown() <= 0.0 and not map_world.dash_busy()
	return not is_instance_valid(map_world) or not map_world.has_method("skill_cooldown_remaining") or float(map_world.skill_cooldown_remaining(slot)) <= 0.0

func setup(p: EntityView, cam: CameraFollow, world: Node) -> void:
	player = p
	camera_rig = cam
	map_world = world
	_stick = Vector2.ZERO
	_acc = 0.0
	_release_stuck_move_actions()

func set_stick(v: Vector2) -> void:
	_stick = v
	var stick := map_world.get_node_or_null("%VirtualStick") if is_instance_valid(map_world) else null
	_stick_from_virtual = v != Vector2.ZERO and stick != null and bool(stick.get("_active"))

## Clear only input latched while VirtualStick was held (outside-release bug).
## Programmatic input set while the on-screen stick is idle must survive.
func _stick_failsafe() -> void:
	if not _stick_from_virtual or _stick.length() <= 0.2:
		return
	if not is_instance_valid(map_world):
		return
	var stick := map_world.get_node_or_null("%VirtualStick")
	if stick == null:
		return
	# While the on-screen stick is actively held, keep the vector.
	if bool(stick.get("_active")):
		return
	_stick = Vector2.ZERO

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: trigger_mu_skill(1)
			KEY_2: trigger_mu_skill(2)
			KEY_3: trigger_mu_skill(3)
			KEY_4: trigger_mu_skill(4)
			KEY_SPACE: trigger_mu_skill(3) # 第三技能槽；当前职业没有该技能时不施放
			KEY_Q, KEY_SHIFT: trigger_mu_skill(5) # 突进快捷施放
			KEY_H:
				if is_instance_valid(map_world) and is_instance_valid(map_world.get("_hud")):
					map_world.get("_hud").use_hp_potion()
			KEY_R:
				if is_instance_valid(map_world) and is_instance_valid(map_world.get("_hud")):
					map_world.get("_hud").use_mp_potion()

func _physics_process(delta: float) -> void:
	if GameApp.is_petrified():
		return
	if _skill_cd > 0.0:
		_skill_cd -= delta
	if player == null or camera_rig == null:
		return
	if GameApp.my_entity_id == 0 or (not GameApp.offline and not GameApp.client.game_commands_enabled):
		return
	# X4: death gate — stick stays unbound; revive clears _pickup_dead and movement resumes.
	if is_instance_valid(map_world) and map_world.get("_pickup_dead") == true:
		_stick = Vector2.ZERO
		_acc = 0.0
		return
	if player.walk_recovering:
		_acc = 0.0
		return
	_acc += delta
	if map_world.has_method("dash_busy") and map_world.dash_busy():
		return
	if _acc < _step_wait and player._attack_remaining <= 0.0:
		return

	_stick_failsafe()
	var input := _keyboard_move_vector()
	if _stick.length() > 0.2:
		input = _stick
	if input.length() < 0.2:
		return

	var axes := camera_rig.move_axes()
	var wish: Vector3 = axes["right"] * input.x - axes["forward"] * input.y
	wish.y = 0.0
	if wish.length_squared() < 0.01:
		return
	wish = wish.normalized()

	var dx := 0
	var dz := 0
	if absf(wish.x) >= 0.38:
		dx = 1 if wish.x > 0.0 else -1
	if absf(wish.z) >= 0.38:
		dz = 1 if wish.z > 0.0 else -1
	if dx == 0 and dz == 0:
		return

	if map_world.get("_adventure") != null and (map_world._adventure.enabled or not map_world._adventure.navigation_goal.is_empty()):
		map_world._adventure.set_enabled(false)
	# Movement wins (MOBA convention): steering drops the lock at once so
	# auto-attack cannot queue another swing; only the current wind-up holds.
	if map_world.has_method("cancel_target"):
		map_world.cancel_target()
	# Input stays held through wind-up; only recovery may yield to movement.
	if not player.cancel_attack_recovery():
		return

	# 智能沿墙滑行（Wall-Sliding）：斜向被挡时自动尝试单轴移动，彻底告别卡墙角
	# Manual input cancels click/chase movement from the current rendered tile.
	player.stop_movement(false)
	var next := Vector2i(player.tile.x + dx, player.tile.y + dz)
	if _is_tile_blocked(next.x, next.y) or (dx != 0 and dz != 0 and (_is_tile_blocked(player.tile.x + dx, player.tile.y) or _is_tile_blocked(player.tile.x, player.tile.y + dz))):
		if dx != 0 and not _is_tile_blocked(player.tile.x + dx, player.tile.y):
			next = Vector2i(player.tile.x + dx, player.tile.y)
			dz = 0
		elif dz != 0 and not _is_tile_blocked(player.tile.x, player.tile.y + dz):
			next = Vector2i(player.tile.x, player.tile.y + dz)
			dx = 0
		else:
			player.stop_movement() # No replacement tween: do not leave walk stuck.
			return

	# 根据直线(1.0)还是斜角(1.414)动态计算步长耗时，杜绝 Tween 被提前打断造成鬼畜
	var step_dist := Vector2(float(dx), float(dz)).length() * GameConfig.TILE
	_step_wait = step_dist / maxf(GameApp.walk_speed(), 1.0)
	_acc = 0.0

	var path := [{"x": next.x, "y": next.y}]
	# Preserve the clip through tile boundaries and a full missing-input interval.
	player.follow_path(path, GameApp.walk_speed(), _step_wait)
	GameApp.my_pos = next
	if map_world.has_method("send_predicted_move"):
		map_world.send_predicted_move(path)
	else:
		GameApp.send_move(path)

func _is_tile_blocked(x: int, y: int) -> bool:
	if map_world and map_world.has_method("is_blocked"):
		return map_world.is_blocked(x, y)
	return false

## ==================== 技能数据驱动特效（真实请求走 1015） ====================
## slot: HUD 技能槽 1~4。真实伤害由服务端裁决，这里只负责特效与本地表现。
func trigger_mu_skill(slot: int, aim: Dictionary = {}) -> void:
	if GameApp.is_petrified():
		return
	if not GameApp.offline and not GameApp.client.game_commands_enabled:
		GameApp.toast.emit("会话未就绪，正在恢复连接")
		return
	if player == null or map_world == null or slot < 1 or slot > 5:
		return
	var server_skill := ServerRules.slot_skill_id(GameApp.my_class, slot)
	if slot != 5 and server_skill == 0:
		return
	# Dash uses its own cooldown/busy gate, not damage skills' global cooldown.
	if (slot != 5 and _skill_cd > 0.0) or not _slot_ready(slot) or Engine.time_scale == 0.0:
		_pending_slot = slot
		_pending_aim = aim.duplicate()
		_pending_until = Time.get_ticks_msec() + BUFFER_MS
		return
	_pending_slot = 0
	if slot == 5:
		map_world.request_dash(dash_direction())
		return
	if ServerRules.skill_kind(server_skill) == "dash":
		var wish: Vector3 = aim.get("direction", Vector3.ZERO)
		var dir := dash_direction() if wish.is_zero_approx() else _dash_step(wish.normalized())
		if map_world.request_dash(dir, server_skill):
			play_skill_vfx(server_skill, player.position, player.position)
		return
	# 真实请求由 map_world 发给服务端（C2S_Attack 1015）。
	var sent := false
	if map_world.has_method("request_skill"):
		if aim.is_empty():
			sent = bool(map_world.request_skill(slot))
		else:
			sent = bool(map_world.request_aimed_skill(slot, aim))
	if not sent and not GameApp.offline:
		return # 冷却 / 距离不够 / 没有目标 → 不播特效
	var hud: Node = map_world.get("_hud")
	if hud:
		# 魔力由 map_world 按服务端技能表预扣（_send_skill），这里不再重复扣。
		if hud.has_method("notify_skill"):
			hud.notify_skill(slot)
	# 短后摇公共冷却（避免长 CD Buff/大招把其余技能锁死 4–15 秒）
	_skill_cd = SKILL_GCD
	var center := player.position
	var facing: Vector3 = aim.get("direction", Vector3(sin(player._target_yaw), 0, cos(player._target_yaw)))
	player.play_attack_towards(center + facing, server_skill)
	var kind := ServerRules.skill_kind(server_skill)
	if map_world.has_method("play_combat_sfx"):
		var class_sfx := ClassVisuals.skill_sfx(GameApp.my_class)
		if kind == "heal":
			map_world.play_combat_sfx("heal_chime")
		elif kind in ["magic", "buff"] and class_sfx.is_empty():
			map_world.play_combat_sfx("magic_zap")
		elif not class_sfx.is_empty():
			# Class cast whoosh at press; contact layers land on the swing impact frame.
			map_world.play_combat_sfx(class_sfx)
		elif kind == "phys" and ServerRules.skill_range(server_skill) <= 2:
			map_world.play_combat_sfx("slash")
		elif kind not in ["buff", "heal"]:
			map_world.play_combat_sfx("slash")
	var target: Vector3 = map_world.get_meta("skill_vfx_target", center + facing * ServerRules.skill_range(server_skill) * GameConfig.TILE)
	if kind not in ["buff", "heal"] and map_world.has_method("schedule_swing_contact"):
		map_world.schedule_swing_contact(target, player._attack_duration)
	if ServerRules.skill(server_skill).get("aoe", false):
		_telegraph(server_skill, center, target)
	else:
		play_skill_vfx(server_skill, center, target)

# The rim stays at the real radius; the thinner wave marks time to contact.
func _telegraph(id: int, center: Vector3, target: Vector3) -> void:
	var origin := center if ServerRules.aoe_on_caster(id) else target
	var radius := ServerRules.aoe_radius(id) * GameConfig.TILE
	var color := _skill_fx_color(id)
	var rim := _make_torus_mesh(radius, color, 0.975)
	map_world.add_child(rim)
	rim.position = origin + Vector3.UP * 0.12
	var wave := _make_torus_mesh(radius, color, 0.95)
	rim.add_child(wave)
	wave.scale = Vector3.ONE * 0.12
	var windup := rim.create_tween()
	windup.tween_property(wave, "scale", Vector3.ONE, GameFeel.AOE_WINDUP)
	windup.tween_callback(rim.queue_free)
	windup.tween_callback(play_skill_vfx.bind(id, center, target))

## Presentation is derived from the resolved skill, never from the hotbar index.
func skill_vfx_spec(id: int) -> Dictionary:
	var kind := ServerRules.skill_kind(id)
	var effect := "projectile"
	if kind in ["buff", "heal", "dash"]:
		effect = "aura"
	elif bool(ServerRules.skill(id).get("aoe", false)):
		effect = "ring"
	elif kind == "phys" and not ServerRules.skill(id).is_empty() and ServerRules.skill_range(id) <= 2:
		effect = "slash"
	var radius := ServerRules.aoe_radius(id) if effect == "ring" else ServerRules.skill_range(id)
	return {"effect": effect, "radius": radius * GameConfig.TILE}

static func _tint_fx(fx: CombatEffect, col: Color, energy: float = 2.0) -> void:
	if fx == null:
		return
	for i in range(fx._materials.size()):
		var mat: StandardMaterial3D = fx._materials[i]
		mat.albedo_color = Color(col.r, col.g, col.b, mat.albedo_color.a)
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = energy
		if i < fx._emission.size():
			fx._emission[i] = energy

static func _skill_fx_color(id: int) -> Color:
	match id:
		101: return Color(1.0, 0.42, 0.12)  # 烈火剑法：烈焰橙红
		102: return Color(1.0, 0.78, 0.25)  # 半月弯刀：苍金旋刃
		201: return Color(0.55, 0.65, 1.0)  # 雷电术：紫霄雷弧
		202: return Color(0.38, 0.85, 1.0)  # 冰咆哮：凛霜寒蓝
		203: return Color(0.32, 0.72, 1.0)  # 魔法盾：奥术符文
		301: return Color(1.0, 0.88, 0.32)  # 穿透箭：星芒金箭
		302: return Color(0.38, 1.0, 0.58)  # 多重箭：风灵翠箭
		303: return Color(0.32, 1.0, 0.52)  # 治疗术：圣佑翠光
		103: return Color("ff4877")
		104: return Color("4ee6cf")
		204: return Color("ff882d")
		205: return Color("ff2918")
		206: return Color("c17bff")
		304: return Color("83faff")
		305: return Color("b1f53f")
		1:   return Color(0.85, 0.92, 1.0)  # 突进：破风气浪
		_:
			if bool(ServerRules.skill(id).get("aoe", false)):
				return Color.from_hsv(fposmod(id * 0.618034, 1.0), 0.72, 1.0)
			return Color(0.4, 0.75, 1.0)

func play_skill_vfx(id: int, center: Vector3, target: Vector3) -> void:
	if id == 0:
		return
	var spec := skill_vfx_spec(id)
	var before := map_world.get_children()
	var col := _skill_fx_color(id)
	match spec.effect:
		"ring":
			var impact := center if ServerRules.aoe_on_caster(id) else target
			_vfx_aoe_skill(id, impact, float(spec.radius), col, target - center)
		"aura":
			_vfx_aura_skill(id, center if ServerRules.skill_kind(id) == "buff" else target, col)
		"slash":
			_vfx_slash_skill(id, center, target, col)
		"projectile":
			_vfx_projectile_skill(id, center, target, col)
	for child in map_world.get_children():
		if child is CombatEffect and child not in before:
			child.set_meta("skill_id", id)
			child.set_meta("range_radius", spec.radius)

func _make_torus_mesh(radius: float, col: Color, width_ratio: float = 0.93) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.rings = 48
	torus.ring_segments = 6
	torus.outer_radius = maxf(radius, 0.01)
	torus.inner_radius = maxf(radius * width_ratio, 0.001)
	mesh.mesh = torus
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = col
	material.emission_enabled = true
	material.emission = col
	material.emission_energy_multiplier = 1.6
	# CombatEffect._prepare animates surface overrides, not material_override.
	torus.material = material
	return mesh

## Keep child 0 as exact range TorusMesh so skill_vfx_range_verify preserves contract,
## while layering class-specific 3D GLB bursts inside the single CombatEffect container.
func _spawn_sky_strike(pos: Vector3, col: Color, radius: float, height: float, dur: float = 0.46, forked: bool = true, shake: float = 0.0) -> void:
	var strike := CombatEffect.make_sky_beam(col, radius, height, forked)
	map_world.add_child(strike)
	strike.position = pos + Vector3(0.0, 0.05, 0.0)
	strike.scale = Vector3(0.45, 1.0, 0.45)
	if shake > 0.0 and camera_rig != null and camera_rig.has_method("add_trauma"):
		camera_rig.add_trauma(shake)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(strike, "scale", Vector3(1.35, 1.0, 1.35), dur * 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(a: float) -> void: CombatEffect.fade_sky_beam(strike, a), 1.0, 0.0, dur)
	tw.chain().tween_callback(strike.queue_free)

func _aoe_sparks(radius: float, col: Color) -> CPUParticles3D:
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.amount = 24 if OS.has_feature("mobile") else 48
	sparks.lifetime = 0.46
	sparks.explosiveness = 0.9
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	sparks.emission_ring_axis = Vector3.UP
	sparks.emission_ring_radius = radius * 0.94
	sparks.emission_ring_inner_radius = radius * 0.45
	sparks.emission_ring_height = 0.08
	sparks.direction = Vector3.UP
	sparks.spread = 12.0
	sparks.initial_velocity_min = 1.8
	sparks.initial_velocity_max = 5.5
	sparks.gravity = Vector3.DOWN * 5.0
	var shard := PrismMesh.new()
	shard.size = Vector3(0.075, 0.24, 0.075)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	shard.material = mat
	sparks.mesh = shard
	return sparks

func _vfx_aoe_skill(id: int, pos: Vector3, radius: float, col: Color, direction: Vector3) -> void:
	var root := CombatEffect.new()
	map_world.add_child(root)
	root.position = pos + Vector3(0, 0.15, 0)
	root.add_child(_make_torus_mesh(radius, col))
	root.add_child(_aoe_sparks(radius, col))
	var extras: Array[CombatEffect] = []
	match id:
		102: # 半月弯刀：六向旋刃风暴 + 炽金劈天光柱 + 强震屏
			_spawn_sky_strike(pos, col, 0.56, 10.5, 0.48, true)
			for i in range(6):
				var ang := float(i) * TAU / 6.0
				var blade := CombatEffect.make("twisting")
				_tint_fx(blade, col, 2.8)
				blade.position = Vector3(cos(ang) * 0.4, 0.75, sin(ang) * 0.4)
				blade.rotation.y = ang
				blade.scale = Vector3.ONE * 1.1
				root.add_child(blade)
				extras.append(blade)
		202: # 冰咆哮：凛冬冰晶爆发 + 寒霜风暴天柱 + 震屏
			_spawn_sky_strike(pos, col, 0.62, 13.0, 0.52, true)
			for i in range(6):
				var ang := float(i) * TAU / 6.0 + PI * 0.15
				var ice := CombatEffect.make("ice")
				_tint_fx(ice, col, 2.6)
				ice.position = Vector3(cos(ang) * radius * 0.52, 0.15, sin(ang) * radius * 0.52)
				ice.rotation = Vector3(0.22, -ang, 0.0)
				ice.scale = Vector3.ONE * 1.15
				root.add_child(ice)
				extras.append(ice)
		302: # 多重箭：七矢翠金扇形齐射 + 穿风冲击光环
			root.rotation.y = atan2(direction.x, direction.z)
			_spawn_sky_strike(pos, col, 0.36, 6.5, 0.38, false)
			for i in range(7):
				var ang := float(i - 3) * 0.26
				var arr := CombatEffect.make("arrow")
				_tint_fx(arr, col, 2.6)
				arr.position = Vector3(0.0, 0.95, 0.0)
				arr.rotation = Vector3(PI * 0.5, ang, 0.0)
				arr.scale = Vector3.ONE * 1.15
				root.add_child(arr)
				extras.append(arr)
	root._prepare(root)
	var tw := create_tween().set_parallel(true)
	tw.tween_method(root.set_opacity, 1.0, 0.0, 0.52)
	if id == 102:
		tw.tween_property(root, "rotation:y", TAU * 0.9, 0.52)
	for idx in range(extras.size()):
		var ex := extras[idx]
		if id == 102:
			var ang := float(idx) * TAU / 6.0
			tw.tween_property(ex, "position", Vector3(cos(ang) * radius * 0.88, 0.75, sin(ang) * radius * 0.88), 0.46).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		elif id == 302:
			var ang := float(idx - 3) * 0.26
			tw.tween_property(ex, "position", Vector3(sin(ang) * radius * 0.90, 0.95, cos(ang) * radius * 0.90), 0.38)
		tw.tween_method(ex.set_opacity, 1.0, 0.0, 0.50)
	tw.chain().tween_callback(root.queue_free)

func _vfx_aura_skill(id: int, pos: Vector3, col: Color) -> void:
	var root := CombatEffect.new()
	map_world.add_child(root)
	root.position = pos + Vector3(0, 0.15, 0)
	root.add_child(_make_torus_mesh(0.65, col))
	root.add_child(_make_torus_mesh(1.05, Color(col.r, col.g, col.b, 0.78), 0.88))
	if id == 203:
		var orb_ring := _make_torus_mesh(1.25, Color(0.55, 0.88, 1.0, 0.88), 0.92)
		orb_ring.position = Vector3(0.0, 1.05, 0.0)
		orb_ring.rotation = Vector3(0.45, 0.0, 0.35)
		root.add_child(orb_ring)
		_spawn_sky_strike(pos, col, 0.42, 8.0, 0.45, false, 0.12)
	elif id == 303:
		_spawn_sky_strike(pos, col, 0.45, 9.5, 0.50, false, 0.10)
		var flare := CombatEffect.make("hit")
		_tint_fx(flare, col, 2.8)
		flare.position = Vector3(0, 1.1, 0)
		flare.scale = Vector3.ONE * 1.05
		root.add_child(flare)
	root._prepare(root)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(root, "scale", Vector3(1.38, 1.38, 1.38), 0.50).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "rotation:y", PI * 0.8, 0.50)
	tw.tween_method(root.set_opacity, 1.0, 0.0, 0.52)
	tw.chain().tween_callback(root.queue_free)

func _vfx_slash_skill(id: int, from_pos: Vector3, to_pos: Vector3, col: Color) -> void:
	var vfx := CombatEffect.make("cyclone")
	_tint_fx(vfx, col, 2.8)
	map_world.add_child(vfx)
	vfx.position = from_pos + Vector3(0, 1.05, 0)
	var aim := to_pos + Vector3(0, 1.05, 0)
	if aim.distance_squared_to(vfx.position) > 0.001:
		vfx.look_at(aim, Vector3.UP)
	vfx.scale = Vector3(0.4, 0.4, 0.4)
	if id == 101:
		var burst := CombatEffect.make("hit")
		_tint_fx(burst, Color(1.0, 0.52, 0.16), 3.2)
		burst.position = Vector3(0, 0.1, -0.75)
		burst.scale = Vector3.ONE * 1.15
		vfx.add_child(burst)
		vfx._prepare(vfx)
		_spawn_sky_strike(to_pos, Color(1.0, 0.36, 0.08), 0.52, 9.5, 0.44, true, 0.24)
	var tw := create_tween().set_parallel(true)
	var target_scl := Vector3(2.25, 1.4, 2.25) if id == 101 else Vector3(1.8, 1.1, 1.8)
	tw.tween_property(vfx, "scale", target_scl, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(vfx.set_opacity, 1.0, 0.0, 0.34)
	tw.chain().tween_callback(vfx.queue_free)

func _vfx_projectile_skill(id: int, pos: Vector3, target: Vector3, col: Color) -> void:
	if id == 201:
		_spawn_sky_strike(target, Color(0.32, 0.84, 1.0), 0.65, 18.0, 0.56, true, 0.30)
	elif id == 301:
		_spawn_sky_strike(target, Color(1.0, 0.86, 0.28), 0.40, 8.5, 0.42, true, 0.18)
	else:
		_spawn_sky_strike(target, col, 0.42, 7.5, 0.40, false, 0.14)
	var model_key := "lightning" if id == 201 else ("arrow" if id in [301, 304] else "fireball")
	var delta := target - pos
	var ang := atan2(delta.x, delta.z)
	var proj := CombatEffect.make(model_key)
	_tint_fx(proj, col, 2.4)
	map_world.add_child(proj)
	proj.position = pos + Vector3(0, 1.1, 0)
	if model_key == "arrow":
		proj.rotation = Vector3(PI * 0.5, ang, 0.0)
	else:
		proj.rotation = Vector3(0.0, ang, 0.0)
		proj.scale = Vector3.ONE * 0.75
	# A moving core keeps shots legible against their sky strike, including
	# catalog additions using the generic fireball art.
	var core := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.14
	sphere.height = 0.28
	sphere.radial_segments = 12
	sphere.rings = 6
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.albedo_color = col.lerp(Color.WHITE, 0.8)
	sphere.material = light
	core.mesh = sphere
	proj.add_child(core)
	proj._prepare(core)
	var end_p := target + Vector3(0, 1.1, 0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(proj, "position", end_p, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(proj.set_opacity, 1.0, 0.0, 0.48)
	tw.chain().tween_callback(proj.queue_free)

## The torus outer edge, not a model's unknown native size, marks hit range.
func _vfx_range_ring(pos: Vector3, radius: float, color: Color = Color(0.4, 0.75, 1.0)) -> void:
	var ring := CombatEffect.new()
	map_world.add_child(ring)
	ring.position = pos + Vector3(0, 0.15, 0)
	ring.add_child(_make_torus_mesh(radius, color))
	ring._prepare(ring)
	var tw := create_tween()
	tw.tween_method(ring.set_opacity, 1.0, 0.0, 0.45)
	tw.tween_callback(ring.queue_free)

## Legacy asset preview helpers; gameplay dispatch above is skill-based.
## 1键：旋风斩特效
func _vfx_cyclone_slash(pos: Vector3) -> void:
	for i in range(2):
		var ring := CombatEffect.make(ClassVisuals.vfx(GameApp.my_class, "ring", "cyclone"))
		map_world.add_child(ring)
		ring.position = pos + Vector3(0, 0.8 + i * 0.4, 0)
		ring.scale = Vector3(0.2, 0.2, 0.2)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(ring, "scale", Vector3(2.2, 0.5, 2.2), 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(ring, "rotation:y", TAU, 0.35)
		tw.tween_method(ring.set_opacity, 1.0, 0.0, 0.38)
		tw.chain().tween_callback(ring.queue_free)

## 2键：霹雳回旋斩特效
func _vfx_twisting_slash(pos: Vector3, radius: float) -> void:
	for i in range(8):
		var ang := float(i) * TAU / 8.0
		var blade := CombatEffect.make(ClassVisuals.vfx(GameApp.my_class, "blade", "twisting"))
		map_world.add_child(blade)
		blade.position = pos + Vector3(0, 0.6, 0)
		blade.rotation.y = ang
		var target_p := pos + Vector3(cos(ang) * radius, 0.6, sin(ang) * radius)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(blade, "position", target_p, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(blade, "rotation:y", ang + PI * 1.5, 0.42)
		tw.tween_method(blade.set_opacity, 1.0, 0.0, 0.42)
		tw.chain().tween_callback(blade.queue_free)

## 可选黑龙波美术预览；范围由调用方传入，不绑定槽位。
func _vfx_evil_spirit(pos: Vector3, radius: float) -> void:
	for i in range(6):
		var dragon := CombatEffect.make("dragon")
		map_world.add_child(dragon)
		
		var start_ang := float(i) * TAU / 6.0
		dragon.position = pos + Vector3(0, 1.0, 0)
		var tw := create_tween()
		# 螺旋升天盘旋扩散
		for step in range(1, 9):
			var t := float(step) / 8.0
			var cur_ang := start_ang + t * TAU * 1.2
			var rad := t * radius
			var next_p := pos + Vector3(cos(cur_ang) * rad, 0.8 + sin(t * PI * 2.0) * 1.2, sin(cur_ang) * rad)
			tw.tween_property(dragon, "position", next_p, 0.07)
		tw.parallel().tween_method(dragon.set_opacity, 1.0, 0.0, 0.2)
		tw.tween_callback(dragon.queue_free)

## 单体远程投射物：只发一支，终点为真实施法目标。
func _vfx_triple_shot(pos: Vector3, target: Vector3) -> void:
	# Single-target skills never fan out to imply additional hit targets.
	for i in range(1):
		var delta := target - pos
		var ang := atan2(delta.x, delta.z)
		var arrow := CombatEffect.make("arrow")
		map_world.add_child(arrow)
		arrow.position = pos + Vector3(0, 1.1, 0)
		arrow.rotation = Vector3(PI * 0.5, ang, 0.0)
		var end_p := target + Vector3(0, 1.1, 0)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(arrow, "position", end_p, 0.32)
		tw.tween_method(arrow.set_opacity, 1.0, 0.0, 0.35)
		tw.chain().tween_callback(arrow.queue_free)

func dash_direction() -> Vector2i:
	var input := _keyboard_move_vector()
	if _stick.length() > 0.2:
		input = _stick
	var wish := Vector3(sin(player._target_yaw), 0, cos(player._target_yaw))
	if input.length() >= 0.2 and camera_rig:
		var axes := camera_rig.move_axes()
		wish = axes["right"] * input.x - axes["forward"] * input.y
	wish.y = 0.0
	if wish.length_squared() < 0.0001:
		wish = Vector3(sin(player._target_yaw), 0, cos(player._target_yaw))
	return _dash_step(wish.normalized())

func _dash_step(wish: Vector3) -> Vector2i:
	var dir := Vector2i(int(signf(wish.x)) if absf(wish.x) >= 0.38 else 0, int(signf(wish.z)) if absf(wish.z) >= 0.38 else 0)
	# Cardinal fallback: unit wish can still quantize to ZERO with float noise.
	if dir == Vector2i.ZERO:
		if absf(wish.x) >= absf(wish.z):
			dir = Vector2i(int(signf(wish.x)), 0)
		else:
			dir = Vector2i(0, int(signf(wish.z)))
		if dir == Vector2i.ZERO:
			dir = Vector2i(0, 1)
	return dir
