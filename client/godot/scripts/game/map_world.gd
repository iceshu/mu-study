class_name MapWorld
extends Node3D

var _game_feel: GameFeel
var _adventure = preload("res://scripts/game/auto_adventure.gd").new(self)
var _combat = preload("res://scripts/game/map_world_combat.gd").new(self)
var _aoi = preload("res://scripts/game/map_world_aoi.gd").new(self)
var _move = preload("res://scripts/game/map_world_move.gd").new(self)
## D1: one GameFeel.landed() per skillId within this window (AOE multi-hit).
const FEEL_LAND_DEDUP_MS := 100
var _feel_land_skill_id: int = -1
var _feel_land_msec: int = -999999
var _feel_land_tier: String = ""
## Batch3: invalidate pending swing-contact callbacks when a newer swing starts.
var _swing_contact_token: int = 0
## Dota-style impact sync: hold damage/death presentation until weapon swing lands or projectile arrives.
var _pending_impacts: Dictionary = {}        ## target_id -> Array[{skill_id, at_ms}]
var _pending_skill_impacts: Dictionary = {}  ## skill_id -> at_ms
var _target_impact_until_ms: Dictionary = {} ## target_id -> at_ms

func _feel() -> GameFeel:
	if not is_instance_valid(_game_feel):
		_game_feel = GameFeel.new()
		add_child(_game_feel)
	# X1: the settings panel owns the haptics switch.
	_game_feel.haptics_enabled = GameApp.haptics_enabled
	return _game_feel

func _feel_tier_rank(tier: String) -> int: return _combat._feel_tier_rank(tier)

func skill_cooldown_remaining(slot: int) -> float: return _combat.skill_cooldown_remaining(slot)

@onready var entities_root: Node3D = $Entities
@onready var ground: MeshInstance3D = $Ground
@onready var camera_rig: CameraFollow = $CameraRig
@onready var hud_name: Label = %HudName
@onready var hud_pos: Label = %HudPos
@onready var tip: Label = %Tip
@onready var sun: DirectionalLight3D = $Sun

const TIP_INTRO_TEXT := "点地面移动 · 点怪物攻击 · 点NPC对话"
const TIP_INTRO_SECS := 8.0
const TIP_INTRO_FADE := 0.6
## Desired Tip visibility ignoring open panels (intro window / status toasts).
var _tip_want_visible := false
var _tip_intro_tween: Tween

const Icewind = preload("res://scripts/game/icewind_region.gd")
const Raklion = preload("res://scripts/game/raklion_region.gd")
const Calmness = preload("res://scripts/game/calmness_region.gd")
const Elbeland = preload("res://scripts/game/elbeland_region.gd")
const DarkForest = preload("res://scripts/game/darkforest_region.gd")
const Crywolf = preload("res://scripts/game/crywolf_region.gd")
const Kanturu = preload("res://scripts/game/kanturu_region.gd")
const Kalima = preload("res://scripts/game/kalima_region.gd")
const Ruins = preload("res://scripts/game/kanturu_ruins_region.gd")
const Icarus = preload("res://scripts/game/icarus_region.gd")
const Tarkan = preload("res://scripts/game/tarkan_region.gd")
const Atlans = preload("res://scripts/game/atlans_region.gd")
const Karutan = preload("res://scripts/game/karutan_region.gd")
const Loren = preload("res://scripts/game/loren_region.gd")
const MapProps = preload("res://scripts/game/map_props.gd")
var _combat_audio: Node
var _region_data: Dictionary = {}
var _portal_cooldown: float = 0.0
var _me: EntityView
var _entities: Dictionary = {}  ## id -> EntityView
var _controller: PlayerController
var _map_w: int = 100
var _map_h: int = 100
var _walls: Dictionary = {}  ## "x,y" -> true
var _props_root: Node3D
var _hud: Node
var _road_mask: Dictionary = {}  ## "x,y" -> true near town roads
var _town_center: Vector2 = Vector2(50.0, 55.0)  ## Lorencia flatten/splat center; fixed at ground build
var _selected_target: EntityView = null
var _attack_cooldown: float = 0.0
var _chase_cooldown: float = 0.0
var _chase_tile := Vector2i(-1, -1)
var _chase_search: GridPathfinder.Search
var _chase_key: Array = []
var _visual_queue: Array[EntityView] = []
var _minimap_elapsed := 0.0
var _drops: Dictionary = {}  ## dropId -> Node3D（地面掉落标记）
var _pickup_pending: Dictionary = {} # Cleared on 1022 or despawn.
var _pickup_attempted: Dictionary = {} # Lifetime suppression, including rejections.
var _pickup_result_seen: Dictionary = {} # Existing tip once per drop.
var _pickup_scan_elapsed: float = 0.0
var _pickup_last_sent_ms: int = -150
var _pickup_dead: bool = false
var _skill_cd: Dictionary = {}  ## 服务端技能 id -> 剩余冷却秒数

const ENV_DIR := "res://assets/models/env/"
const DYING_GROUP := "mu_dying_entities"  ## 正在播死亡动作、尚未释放的实体
# 服务端 AOI 快照里的 kind 是字符串（"player" / "monster" / "npc"），
# 客户端沿用 EntityView 的 int 约定：0=玩家，1=怪物，2=NPC。
const AOI_KIND_PLAYER := 0
const AOI_KIND_MONSTER := 1
const AOI_KIND_NPC := 2

var ready_ms: float = 0.0
## Entry probe: CPU sections only; first rendered frame is measured by the test.
var entry_timings: Dictionary = {}
var _entry_tick := 0

func _entry_step(label: String) -> void:
	var now := Time.get_ticks_usec()
	entry_timings[label] = (now - _entry_tick) / 1000.0
	_entry_tick = now

func _ready() -> void:
	var started := Time.get_ticks_usec()
	_entry_tick = started
	_combat_audio = preload("res://scripts/game/combat_audio.gd").new()
	add_child(_combat_audio)
	var music_director = preload("res://scripts/game/music_director.gd").attach_to(self)
	var mid := str(GameApp.map_id).strip_edges().to_lower()
	if music_director and music_director.is_town_map(mid):
		music_director.play_town(mid)
	else:
		# BGM 归属统一到 MusicDirector（Music bus）；combat_audio 只负责 SFX。
		if music_director:
			music_director.play_battle()
	_entry_step("audio")
	_load_map_data()
	_entry_step("map_data")
	if GameApp.map_id == "devilsquare":
		var traps := preload("res://scripts/game/dungeon_traps.gd").new()
		traps.name = "DungeonTraps"
		add_child(traps)
	_props_root = Node3D.new()
	_props_root.name = "Props"
	add_child(_props_root)
	_setup_sun()
	_entry_step("roots_sun")
	_build_ground()
	_entry_step("ground")
	_build_ground_skirt()
	_entry_step("ground_skirt")
	_setup_sky_env()
	_entry_step("sky_environment")
	_place_env_props()
	_entry_step("env_props")
	if not _is_lorencia() and _grade.is_empty():
		_setup_glow() # Don't override emission caps on graded props.
	_entry_step("glow")
	if GameApp.map_id not in ["devias", "raklion", "calmness", "elbeland", "darkforest", "crywolf", "kanturu", "kalima", "karutan", "loren", "atlans", "tarkan", "icarus", "kanturu_ruins"]:
		_setup_town_torches()
	_entry_step("torches_particles")
	Icewind.place_portals(self, _region_data.get("portals", []))
	_entry_step("portals")
	_spawn_self()
	GameApp.emote_received.connect(_show_emote)
	_entry_step("player")
	_spawn_placeholders_if_offline()
	_entry_step("offline_entities")
	if GameApp.map_id not in ["devias", "raklion", "calmness", "elbeland", "darkforest", "crywolf", "kanturu", "kalima", "karutan", "loren", "atlans", "tarkan", "icarus", "kanturu_ruins"]:
		_spawn_armor_display()
	_entry_step("armor")
	if GameApp.map_id in ["dungeon", "bloodcastle", "devilsquare"]:
		preload("res://scripts/game/wall_markers.gd").build(self)
	_entry_step("wall_markers")
	preload("res://scripts/game/ground_details.gd").build(self)
	_entry_step("ground_details")
	add_child(preload("res://scripts/game/mining_markers.gd").new())
	add_child(preload("res://scripts/game/field_markers.gd").new())
	add_to_group("movement_authority")
	_controller = PlayerController.new()
	add_child(_controller)
	_controller.setup(_me, camera_rig, self)
	camera_rig.target = _me
	camera_rig.set_occlusion_root(_props_root)
	if not camera_rig.height_preset_changed.is_connected(_on_camera_height_preset_changed):
		camera_rig.height_preset_changed.connect(_on_camera_height_preset_changed)
	GameApp.aoi_spawn.connect(_on_aoi_spawn)
	GameApp.aoi_despawn.connect(_on_aoi_despawn)
	GameApp.entity_move.connect(_on_entity_move)
	GameApp.follow_move.connect(_on_follow_move)
	GameApp.mount_jump.connect(_on_mount_jump)
	GameApp.dash_move.connect(func(id: int, path: Array, speed: float) -> void: _on_entity_move(id, path, speed, true))
	add_child(preload("res://scripts/game/boss_warnings.gd").new())
	GameApp.damage_event.connect(_on_damage)
	GameApp.entity_die.connect(_on_entity_die)
	GameApp.exp_gain.connect(_on_exp_gain)
	GameApp.attr_sync.connect(_on_attr_sync)
	GameApp.monster_gaze.connect(_on_monster_gaze)
	GameApp.drop_spawn.connect(_on_drop_spawn)
	GameApp.map_event_changed.connect(_sync_rain)
	_sync_rain()
	GameApp.drop_despawn.connect(_on_drop_despawn)
	GameApp.attack_result.connect(_on_attack_result)
	# EnterGame may deliver SkillSync before the map is instantiated.
	for id in ServerRules.cast_costs:
		var left := int(ServerRules.cast_costs[id].get("ready_at", 0)) - Time.get_ticks_msec()
		if left > 0:
			_skill_cd[id] = left / 1000.0
	GameApp.skill_sync.connect(func(skills: Array) -> void:
		for sk in skills:
			_skill_cd[int(sk.get("skillId", 0))] = float(sk.get("cooldownMs", 0)) / 1000.0
		_dash_pending = false
	)
	GameApp.pick_up_result.connect(_on_pick_up_result)
	GameApp.toast.connect(show_tip)
	hud_name.text = "%s  (%s)" % [GameApp.my_name, GameApp.map_id]
	# MuHud now owns the top-left player block; these debug labels would cover the portrait/HP bars.
	hud_name.visible = false
	hud_pos.visible = false
	var stick := get_node_or_null("%VirtualStick")
	if stick and stick.has_signal("stick_moved"):
		# Death gates movement; stick itself stays free so revive restores instantly.
		stick.stick_moved.connect(func(v: Vector2) -> void:
			if _pickup_dead:
				_controller.set_stick(Vector2.ZERO)
			else:
				_controller.set_stick(v)
		)
		# Enter-map safety: never inherit a latched stick from a previous session/focus glitch.
		if stick.has_method("_end"):
			stick.call("_end")
		if _controller:
			_controller.set_stick(Vector2.ZERO)
	Input.flush_buffered_events()
	# Warm HUD script in the controller slice so entry_timings["hud"] is construction-only (O11).
	var _hud_script: Script = preload("res://scripts/ui/mu_hud.gd")
	_entry_step("controller_signals_ui")
	_ensure_mu_hud(_hud_script)
	if _is_lorencia():
		var race_hud := preload("res://scripts/ui/race_hud.gd").new()
		race_hud.world = self
		_hud.add_child(race_hud)
	var war_ui := preload("res://scripts/ui/guild_war.gd").new()
	war_ui.name = "GuildWar"
	war_ui.world = self
	_hud.add_child(war_ui)
	_entry_step("hud")
	_start_ui_prefetch()
	apply_graphics_quality(GameApp.effective_quality())
	GameApp.graphics_quality_changed.connect(apply_graphics_quality)
	_setup_tip_intro()
	if GameApp.has_meta("quest_navigation"):
		GameApp.remove_meta("quest_navigation")
		_adventure.navigate_quest()
	ready_ms = (Time.get_ticks_usec() - started) / 1000.0
	print("[transition] map_ready map=%s ms=%.3f" % [GameApp.map_id, ready_ms])

## X1 quality presets: toggle only existing features (sun/torch shadows, SSAO, glow).
## high = everything on (the original look); medium drops SSAO; low drops all three.
func _on_camera_height_preset_changed(index: int) -> void:
	load("res://scripts/game/ground_details.gd").apply_visibility(self, index)

func _is_lorencia() -> bool:
	return GameApp.map_id in ["lorencia", ""]

func _renderer() -> String:
	if RenderingServer.has_method("get_current_rendering_method"):
		return str(RenderingServer.call("get_current_rendering_method"))
	# 4.2: Compatibility has no RenderingDevice, including after GL fallback.
	if DisplayServer.get_name() != "headless" and RenderingServer.get_rendering_device() == null:
		return "gl_compatibility"
	var args := OS.get_cmdline_args()
	var index := args.find("--rendering-method")
	if index >= 0 and index + 1 < args.size():
		return args[index + 1]
	return str(ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method"))

func apply_graphics_quality(quality: String) -> void:
	var renderer := _renderer()
	var shadows := quality != "low"
	var ssao := quality == "high" and renderer == "forward_plus"
	var glow := quality != "low" and renderer in ["forward_plus", "mobile"] and GameApp.map_id != "karutan"
	load("res://scripts/game/ground_details.gd").apply_visibility(self, -1, quality)
	if sun != null:
		sun.shadow_enabled = shadows
	if _props_root != null:
		for light in _props_root.get_children():
			if light is OmniLight3D:
				if not light.has_meta("x1_shadow"):
					light.set_meta("x1_shadow", light.shadow_enabled)
				light.shadow_enabled = shadows and bool(light.get_meta("x1_shadow"))
	var env_node := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node != null and env_node.environment != null:
		env_node.environment.ssao_enabled = ssao
		env_node.environment.glow_enabled = glow

func _ensure_mu_hud(script: Script = null) -> void:
	var ui := get_node_or_null("UI")
	if ui == null:
		return
	if ui.get_node_or_null("MuHud") != null:
		_hud = ui.get_node("MuHud")
		return
	if script == null:
		script = preload("res://scripts/ui/mu_hud.gd")
	if script == null:
		return
	_hud = Control.new()
	_hud.name = "MuHud"
	_hud.set_script(script)
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_hud)

func _start_ui_prefetch() -> void:
	if _hud == null or not is_instance_valid(_hud):
		return
	if _hud.get_node_or_null("UiPrefetch") != null:
		return
	var pref: Node = load("res://scripts/ui/ui_prefetch.gd").new()
	pref.name = "UiPrefetch"
	_hud.add_child(pref)
	# Defer start so phase-2 HUD chrome / item_detail exist before icon cache wiring.
	pref.call_deferred("start", _hud)

## Status line → ChatBox system tab. Tip label only for event announcements
## (kind=event) — plus direct player-action feedback (force_tip=true):
## attack/pickup/dash failures, death, level-up. Routine lines stay chat-only
## so they do not stack mid/top of the HUD.
func show_tip(msg: String, force_tip: bool = false) -> void:
	var text := str(msg).strip_edges()
	if text.is_empty():
		return
	var is_event_banner := false
	if not GameApp.chat_messages.is_empty():
		var last = GameApp.chat_messages[GameApp.chat_messages.size() - 1]
		if last is Dictionary and str(last.get("channel", "")) == "system" and str(last.get("text", "")) == text:
			is_event_banner = str(last.get("kind", "")) == "event"
		else:
			GameApp.push_system_chat(text)
	else:
		GameApp.push_system_chat(text)
	if tip == null:
		return
	if is_event_banner or force_tip:
		tip.text = text
		tip.modulate.a = 1.0
		_tip_want_visible = true
		sync_tip_visibility()
	else:
		# Keep Tip clear so routine system lines do not stack mid/top of the HUD.
		_tip_want_visible = false
		sync_tip_visibility()

## Panel open → hide Tip; panel close restores only when _tip_want_visible.
func sync_tip_visibility() -> void:
	if tip == null:
		return
	var panel_open := false
	if _hud != null and is_instance_valid(_hud):
		panel_open = str(_hud.get("_panel")) != ""
	tip.visible = _tip_want_visible and not panel_open

func _setup_tip_intro() -> void:
	if tip == null:
		return
	if GameApp.tip_intro_seen:
		tip.text = ""
		tip.modulate.a = 1.0
		_tip_want_visible = false
		sync_tip_visibility()
		return
	tip.text = TIP_INTRO_TEXT
	tip.modulate.a = 1.0
	_tip_want_visible = true
	sync_tip_visibility()
	if _tip_intro_tween != null and is_instance_valid(_tip_intro_tween):
		_tip_intro_tween.kill()
	_tip_intro_tween = create_tween()
	_tip_intro_tween.tween_interval(TIP_INTRO_SECS)
	_tip_intro_tween.tween_property(tip, "modulate:a", 0.0, TIP_INTRO_FADE)
	_tip_intro_tween.tween_callback(_finish_tip_intro)

func _finish_tip_intro() -> void:
	_tip_want_visible = false
	if tip != null:
		tip.text = ""
		tip.modulate.a = 1.0
	GameApp.mark_tip_intro_seen()
	sync_tip_visibility()

const PLATE_CAP := 16
const LOOT_LABEL_CAP := 12
var _plate_rects: Array[Rect2] = []
var _plate_elapsed := 1.0

# Stable AOI order after the lock and hero. At most PLATE_CAP rect checks per
# candidate; iterate the dictionary directly (no snapshot or sort per tick).
func _layout_plates() -> void:
	var cam := get_viewport().get_camera_3d()
	if not cam or not is_instance_valid(_me):
		return
	if _plate_rects.is_empty():
		_plate_rects.resize(PLATE_CAP + LOOT_LABEL_CAP)
	var px := get_viewport().get_final_transform().get_scale().y
	var font_px := clampf(18.0 * px, 15.0, 22.0) * GameApp.font_percent / 100.0
	var count := 0
	for pass_id in 3:
		for id in _entities:
			var ev: EntityView = _entities[id]
			if not is_instance_valid(ev) or not ev._label or not ev.visible:
				continue
			var priority := 0 if ev == _selected_target else (1 if ev == _me else 2)
			if priority != pass_id:
				continue
			var dist := ev.position.distance_to(_me.position)
			var alpha := 1.0 if priority < 2 else 1.0 - smoothstep(9.0, 16.0, dist)
			if count < PLATE_CAP and alpha > 0.05 and not cam.is_position_behind(ev._label.global_position) and ev.place_plate(cam, px, font_px, alpha, _plate_rects, count):
				count += 1
			else:
				ev.hide_plate()
	var limit := count + LOOT_LABEL_CAP
	for id in _drops:
		var marker = _drops[id]
		if count >= limit:
			marker.label.visible = false
		elif marker.layout(cam, px, font_px, _me.position, _plate_rects, count):
			count += 1

var _capture_button: Button
var _wild_id := 0

func _scan_wild() -> void:
	if not is_instance_valid(_hud) or not is_instance_valid(_me): return
	_wild_id = 0
	if is_instance_valid(_capture_button): _capture_button.hide()
	for ev: EntityView in _entities.values():
		if not is_instance_valid(ev) or not ev.has_meta("wild") or ev.hp <= 0 or ev.max_hp <= 0: continue
		var distance := _chebyshev(_me.tile, ev.tile)
		if distance > 6: continue
		if not is_instance_valid(_capture_button):
			_capture_button = Button.new()
			_capture_button.name = "Capture"
			_capture_button.z_index = 12
			_hud.add_child(_capture_button)
			preload("res://scripts/ui/hud_panel_style.gd").chip(_capture_button, true)
			_capture_button.pressed.connect(func() -> void:
				_capture_button.disabled = true
				GameApp.mount_action("capture", _wild_id))
		_wild_id = ev.entity_id
		_capture_button.disabled = distance > 3 or ev.hp * 10 > ev.max_hp * 3
		if distance > 3:
			_capture_button.text = "距野生坐骑 %d 格 · 还需靠近 %d 格" % [distance, distance - 3]
		elif _capture_button.disabled:
			var health_percent := ceili(100.0 * ev.hp / ev.max_hp)
			_capture_button.text = "生命 %d%% · 再削弱 %d%% 后可捕捉" % [health_percent, max(0, health_percent - 30)]
		else:
			# Preview server tameChance; inventory and daily limits still checked on request.
			var percent := floori(100.0 * ev.hp / ev.max_hp)
			var chance := clampi(100 - 2 * percent - 10 * (int(ev.get_meta("wild")) - 1), 5, 95)
			var item := str(GameApp.mounts.get("stable", {}).get("item", "祝福宝石"))
			_capture_button.text = "捕捉 %d%%  ·  %s × 1" % [chance,item]
		_capture_button.size = Vector2(256,44)
		_capture_button.position = Vector2((_hud.size.x - _capture_button.size.x) / 2, _hud.size.y * 0.59)
		_capture_button.visible = _hud.get_node_or_null("MountUI") == null
		return

var _bubbles := {}

func _show_emote(id: int, text: String) -> void:
	var actor: EntityView = _me if id == GameApp.my_entity_id else _entities.get(id)
	if not is_instance_valid(actor):
		return
	if _bubbles.has(id):
		_bubbles[id].queue_free()
	var bubble := Label.new()
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.text = text
	bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bubble.add_theme_font_size_override("font_size", 18)
	bubble.add_theme_color_override("font_color", Color("ffe7ac"))
	bubble.add_theme_stylebox_override("normal", preload("res://scripts/ui/mu_theme.gd")._flat_box(Color("13141bf5"), Color("e7b765"), 2, 15, 14, 5))
	_hud.add_child(bubble)
	_bubbles[id] = bubble
	var tween := bubble.create_tween()
	tween.tween_interval(2.6)
	tween.tween_property(bubble, "modulate:a", 0.0, 0.4)
	tween.tween_callback(func():
		_bubbles.erase(id)
		bubble.queue_free())

func _position_bubbles() -> void:
	var cam := get_viewport().get_camera_3d()
	for id in _bubbles.keys():
		var actor: EntityView = _me if id == GameApp.my_entity_id else _entities.get(id)
		var bubble: Label = _bubbles[id]
		if not is_instance_valid(actor):
			_bubbles.erase(id)
			bubble.queue_free()
			continue
		var anchor := actor._label.global_position if actor._label else actor.global_position + Vector3.UP * 2.5
		bubble.visible = cam != null and not cam.is_position_behind(anchor) and actor.is_visible_in_tree()
		if bubble.visible:
			bubble.global_position = cam.unproject_position(anchor) - Vector2(bubble.size.x * 0.5, bubble.size.y + 42)

func _process(d: float) -> void:
	if not _bubbles.is_empty():
		_position_bubbles()
	_plate_elapsed += d
	if _plate_elapsed >= 0.1:
		_plate_elapsed = 0.0
		_layout_plates()
	load("res://scripts/game/ground_details.gd").advance(self)
	_process_visual_queue()
	_pickup_scan_elapsed += d
	if _pickup_scan_elapsed >= 0.16:
		_pickup_scan_elapsed = 0.0
		_scan_auto_pickup()
		_scan_wild()
	_portal_cooldown = maxf(0.0, _portal_cooldown - d)
	if _me and _portal_cooldown == 0.0 and not GameApp.transitioning:
		for portal in _region_data.get("portals", []):
			if Vector2(_me.tile.x, _me.tile.y).distance_to(Vector2(portal.x, portal.y)) < 1.4:
				_portal_cooldown = 3.0
				# 不在 _process 调用栈里释放当前场景。
				if not _adventure.navigation_goal.is_empty(): GameApp.set_meta("quest_navigation", true)
				GameApp.request_teleport.call_deferred(str(portal.target))
				return
	if _me:
		hud_pos.text = "坐标 (%d, %d)" % [_me.tile.x, _me.tile.y]
	if _attack_cooldown > 0.0:
		_attack_cooldown -= d
	_chase_cooldown = maxf(0.0, _chase_cooldown - d)
	for key in _skill_cd.keys():
		_skill_cd[key] = maxf(0.0, float(_skill_cd[key]) - d)
	_adventure.tick(d)
	_process_combat_auto_attack()
	_minimap_elapsed += d
	if _minimap_elapsed >= 0.125 and _hud and _hud.has_method("set_minimap_entities"):
		_minimap_elapsed = 0.0
		var markers: Array = []
		for ev: EntityView in _entities.values():
			if is_instance_valid(ev):
				markers.append({
					"id": ev.entity_id,
					"name": ev.display_name,
					"x": ev.position.x / GameConfig.TILE,
					"y": ev.position.z / GameConfig.TILE,
					"kind": ev.kind,
					"self": ev == _me,
					"party": ev != _me and ev._party_plate(),
				})
		if _hud.has_method("set_map_overlay_meta"):
			var safe_rect: Array = PVP_SAFE.get(GameApp.map_id, [])
			var portals: Array = _region_data.get("portals", [])
			var self_tile := _me.tile if is_instance_valid(_me) else GameApp.my_pos
			var facing := _me.rotation.y if is_instance_valid(_me) else 0.0
			_hud.set_map_overlay_meta({
				"map_id": GameApp.map_id,
				"map_name": map_display_name(),
				"safe_rect": safe_rect,
				"portals": portals,
				"zones": _map_zone_labels(GameApp.map_id),
				"self_tile": self_tile,
				"facing_yaw": facing,
			})
		_hud.set_minimap_entities(markers, Vector2(_map_w, _map_h))

## One auto request per scan, never catch up in bursts after a slow frame.
func _scan_auto_pickup() -> void: return _aoi._scan_auto_pickup()

func _unhandled_input(event: InputEvent) -> void:
	if dash_busy() or _pickup_dead:
		return
	# A joystick gesture is movement input, never a tap-to-move command. This
	# guard also covers the frame where the pointer leaves the joystick zone.
	var stick := get_node_or_null("%VirtualStick")
	if stick != null and bool(stick.get("_active")):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var cam := get_viewport().get_camera_3d()
		if cam == null or _me == null:
			return
		var mouse_pos: Vector2 = (event as InputEventMouseButton).position
		var ray_origin := cam.project_ray_origin(mouse_pos)
		var ray_dir := cam.project_ray_normal(mouse_pos)
		# 计算射线与地面平面的交点
		if abs(ray_dir.y) > 0.001:
			var t := ( _me.position.y - ray_origin.y ) / ray_dir.y
			if t > 0.0:
				var hit_pos := ray_origin + ray_dir * t
				# Refine against the same height field used by the ground mesh.
				for iteration in range(5):
					t = (height_at(hit_pos.x / GameConfig.TILE, hit_pos.z / GameConfig.TILE) - ray_origin.y) / ray_dir.y
					hit_pos = ray_origin + ray_dir * t
				_handle_world_click(hit_pos)

func _handle_world_click(hit_pos: Vector3) -> void: return _combat._handle_world_click(hit_pos)

func cancel_target() -> void: return _combat.cancel_target()

func _follow_local_path(path: Array) -> void: return _move._follow_local_path(path)

# Safe rectangles mirror server/configs/server.yaml. Unknown maps fail closed.
const PVP_SAFE := {"kanturu_ruins": [26,68,38,78], "icarus": [30,75,42,85], "tarkan": [6,26,16,38], "atlans": [26,4,38,15], "lorencia": [39,44,60,65], "noria": [34,6,46,18], "devias": [34,4,46,16], "dungeon": [3,3,14,13], "raklion": [34,4,46,16], "calmness": [34,6,46,18], "elbeland": [34,4,46,16], "darkforest": [34,4,46,16], "crywolf": [34,4,46,16], "kanturu": [34,4,46,16], "kalima": [34,4,46,16], "karutan": [34,4,46,16], "loren": [34,4,46,16]}

func _in_pvp_safe(tile: Vector2i) -> bool: return _combat._in_pvp_safe(tile)

func player_attack_allowed(entity: EntityView) -> bool: return _combat.player_attack_allowed(entity)

func _is_attack_candidate(entity: EntityView) -> bool: return _combat._is_attack_candidate(entity)

func skill_target_out_of_range(skill_id: int) -> bool: return _combat.skill_target_out_of_range(skill_id)

func _hp_fraction(entity: EntityView) -> float: return _combat._hp_fraction(entity)

func choose_attack_target(max_tiles: int, origin: Vector2i = Vector2i(-1,-1), radius: int = -1) -> EntityView: return _combat.choose_attack_target(max_tiles, origin, radius)

const TARGET_CYCLE_TILES := 12

## G8: eligible targets within max_tiles, ordered by (distance, entity_id).
func target_cycle_candidates(max_tiles: int = TARGET_CYCLE_TILES) -> Array[EntityView]: return _combat.target_cycle_candidates(max_tiles)

func cycle_target(max_tiles: int = TARGET_CYCLE_TILES) -> EntityView: return _combat.cycle_target(max_tiles)

func request_basic_attack() -> void: return _combat.request_basic_attack()

func _process_combat_auto_attack() -> void: return _combat._process_combat_auto_attack()

func _chebyshev(a: Vector2i, b: Vector2i) -> int: return _combat._chebyshev(a, b)

func _perform_mu_attack(attacker: EntityView, defender: EntityView, skill_id: int) -> void: return _combat._perform_mu_attack(attacker, defender, skill_id)

func _skill_tip(text: String) -> void: return _combat._skill_tip(text)

func request_skill(slot: int) -> bool: return _combat.request_skill(slot)

func request_aimed_skill(slot: int, aim: Dictionary) -> bool: return _combat.request_aimed_skill(slot, aim)

func _send_skill(skill_id: int, aimed_target: EntityView = null) -> bool: return _combat._send_skill(skill_id, aimed_target)

func play_combat_sfx(sfx_name: String) -> void: return _combat.play_combat_sfx(sfx_name)

func schedule_swing_contact(at: Vector3, swing_duration: float, exact_delay: float = -1.0) -> void:
	return _combat.schedule_swing_contact(at, swing_duration, exact_delay)

func _spawn_slash_vfx(from_pos: Vector3, to_pos: Vector3) -> void: return _combat._spawn_slash_vfx(from_pos, to_pos)

func _nearest_monster(max_tiles: int) -> EntityView: return _combat._nearest_monster(max_tiles)

# One palette per world. The horizon doubles as the distant mist colour.
const REGION_GRADES := {
	"devias": {
		"sun": Color("e2f3ff"), "energy": 1.24, "elevation": 41.0, "blur": 0.8,
		"ambient": Color("c1d7f4"), "bounce": 0.58, "fill": Color("b4d3ff"), "rim": 0.26,
		"sky": Color("588ec7"), "mist": Color("b5d2e6"), "density": 0.0032,
		"tint": Color("ebf4ff"),
	},
	"noria": {
		"sun": Color("ffe1a4"), "energy": 1.13, "elevation": 39.0, "blur": 1.8,
		"ambient": Color("d1e1b4"), "bounce": 0.59, "fill": Color("8dcab8"), "rim": 0.31,
		"sky": Color("497b77"), "mist": Color("91aa80"), "density": 0.0045,
		"tint": Color("f5f6df"),
	},
	"dungeon": {
		"sun": Color("a5bcdf"), "energy": 0.65, "elevation": 32.0, "blur": 1.2,
		"ambient": Color("b4beda"), "bounce": 0.51, "fill": Color("ffac69"), "rim": 0.24,
		"sky": Color("141524"), "mist": Color("3e4259"), "density": 0.005,
		"tint": Color("f1e5db"),
	},
	"calmness": {
		"sun": Color("ffcca5"), "energy": 0.78, "elevation": 26.0, "blur": 2.0,
		"ambient": Color("96d5d9"), "bounce": 0.65, "fill": Color("83b8e4"), "rim": 0.32,
		"sky": Color("394264"), "mist": Color("67999c"), "density": 0.0055,
		"tint": Color("daf4f3"),
	},
	"raklion": {
		"sun": Color("daf4ff"), "energy": 1.28, "elevation": 38.0, "blur": 0.9,
		"ambient": Color("adc8ef"), "bounce": 0.62, "fill": Color("9fe3ff"), "rim": 0.28,
		"sky": Color("326ea6"), "mist": Color("add5ed"), "density": 0.0038,
		"tint": Color("c6e3fb"), "desaturate": 0.6,
	},
	"elbeland": {
		"sun": Color("ffdf96"), "energy": 1.32, "elevation": 42.0, "blur": 1.6,
		"ambient": Color("b9e9ca"), "bounce": 0.66, "fill": Color("9ee7ce"), "rim": 0.32,
		"sky": Color("508c7e"), "mist": Color("bed699"), "density": 0.004,
		"tint": Color("f7ffd9"), "desaturate": 0.31,
	},
	"darkforest": {
		"sun": Color("c2e5c8"), "energy": 0.85, "elevation": 32.0, "blur": 1.8,
		"ambient": Color("91b4b8"), "bounce": 0.5, "fill": Color("86bfde"), "rim": 0.33,
		"sky": Color("142434"), "mist": Color("4f847a"), "density": 0.006,
		"tint": Color("b0d1bf"), "desaturate": 0.53,
	},
	"crywolf": {
		"sun": Color("ffa66f"), "energy": 0.96, "elevation": 24.0, "blur": 1.2,
		"ambient": Color("a0afcf"), "bounce": 0.5, "fill": Color("94acd6"), "rim": 0.32,
		"sky": Color("30273d"), "mist": Color("946560"), "density": 0.005,
		"tint": Color("e2d4cd"), "desaturate": 0.58,
	},
	"kanturu": {
		"sun": Color("b4fff2"), "energy": 1.12, "elevation": 36.0, "blur": 1.1,
		"ambient": Color("a69fdc"), "bounce": 0.55, "fill": Color("bc8cff"), "rim": 0.32,
		"sky": Color("231d47"), "mist": Color("538d9c"), "density": 0.005,
		"tint": Color("b6eae9"), "desaturate": 0.48,
	},
	"kalima": {
		"sun": Color("ffac6e"), "energy": 1.06, "elevation": 31.0, "blur": 1.4,
		"ambient": Color("aba5cb"), "bounce": 0.48, "fill": Color("b498c6"), "rim": 0.27,
		"sky": Color("251729"), "mist": Color("9e5342"), "density": 0.005,
		"tint": Color("efc6aa"), "desaturate": 0.58,
	},
	"kanturu_ruins": {
		"sun": Color("ffcf92"), "energy": 1.1, "elevation": 34.0, "blur": 1.2,
		"ambient": Color("c5d8ff"), "bounce": 0.52, "fill": Color("72d6e9"), "rim": 0.38,
		"sky": Color("293049"), "mist": Color("aa6558"), "density": 0.008,
		"tint": Color("f2b984"), "desaturate": 0.18,
	},
	"icarus": {
		"sun": Color("fff2ce"), "energy": 1.05, "elevation": 48.0, "blur": 1.2,
		"ambient": Color("d5e6ff"), "bounce": 0.55, "fill": Color("a4ddff"), "rim": 0.3,
		"sky": Color("468ed2"), "mist": Color("c6e7ff"), "density": 0.004,
		"tint": Color("bde5ff"), "desaturate": 0.32,
	},
	"tarkan": {
		"sun": Color("ffe1b0"), "energy": 1.12, "elevation": 38.0, "blur": 1.2,
		"ambient": Color("ffdbb3"), "bounce": 0.49, "fill": Color("b9cded"), "rim": 0.27,
		"sky": Color("92bbd7"), "mist": Color("efbd82"), "density": 0.005,
		"tint": Color("ffce91"), "desaturate": 0.38,
	},
	"atlans": {
		"sun": Color("d0edff"), "energy": 0.85, "elevation": 64.0, "blur": 1.6,
		"ambient": Color("91baff"), "bounce": 0.55, "fill": Color("60c7ed"), "rim": 0.32,
		"sky": Color("07183b"), "mist": Color("214e76"), "density": 0.006,
		"tint": Color("9edcee"), "desaturate": 0.4,
	},
	"karutan": {
		"sun": Color("ffe1b5"), "energy": 1.15, "elevation": 45.0, "blur": 1.3,
		"ambient": Color("c6d8ec"), "bounce": 0.58, "fill": Color("ade1ec"), "rim": 0.28,
		"sky": Color("577f9a"), "mist": Color("edcda4"), "density": 0.003,
		"tint": Color("ffdfa9"), "desaturate": 0.6,
	},
	"loren": {
		"sun": Color("ffb488"), "energy": 1.18, "elevation": 29.0, "blur": 1.6,
		"ambient": Color("b7b2d6"), "bounce": 0.58, "fill": Color("92acde"), "rim": 0.33,
		"sky": Color("3b304d"), "mist": Color("ad7161"), "density": 0.0045,
		"tint": Color("edc6b0"), "desaturate": 0.53,
	},
	"bloodcastle": {
		"sun": Color("ff8186"), "energy": 0.98, "elevation": 32.0, "blur": 1.0,
		"ambient": Color("bfabc6"), "bounce": 0.47, "fill": Color("9ca4d6"), "rim": 0.31,
		"sky": Color("200f21"), "mist": Color("81253e"), "density": 0.006,
		"tint": Color("f0c1bc"), "desaturate": 0.54,
	},
	"devilsquare": {
		"sun": Color("be98ff"), "energy": 1.02, "elevation": 37.0, "blur": 1.2,
		"ambient": Color("a599d1"), "bounce": 0.46, "fill": Color("758fe7"), "rim": 0.33,
		"sky": Color("18112e"), "mist": Color("583873"), "density": 0.006,
		"tint": Color("d5c7ef"), "desaturate": 0.5,
	},
}
var _grade: Dictionary = {}

func _setup_sun() -> void:
	_grade = REGION_GRADES.get(GameApp.map_id, {})
	if sun == null:
		return
	var az := deg_to_rad(215.0)
	var el := deg_to_rad(_grade.get("elevation", 36.0 if _is_lorencia() else 48.0))
	var dir := Vector3(cos(el) * sin(az), -sin(el), cos(el) * cos(az)).normalized()
	var focus := Vector3(float(GameApp.my_pos.x), 2.0, float(GameApp.my_pos.y))
	sun.position = focus - dir * 55.0
	sun.look_at(focus, Vector3.UP)
	sun.light_energy = 0.96
	sun.light_color = Color("fff0cd")
	sun.shadow_enabled = true
	sun.shadow_bias = 0.02
	sun.shadow_normal_bias = 0.65 if _is_lorencia() else 1.4
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 95.0
	if not _grade.is_empty():
		sun.light_energy = _grade.energy
		sun.light_color = _grade.sun
		sun.shadow_normal_bias = 0.65
		sun.shadow_blur = _grade.blur
		# The scene's fixed omnis belong to Lorencia's plaza, not these regions.
		for light in get_children():
			if light is OmniLight3D:
				light.visible = false

func height_at(x: float, z: float) -> float:
	if GameApp.map_id in ["atlans", "tarkan", "icarus", "kanturu_ruins"]:
		return 0.0
	if GameApp.map_id == "calmness":
		return Calmness.height_at(x, z)
	if GameApp.map_id == "elbeland":
		return Elbeland.height_at(x, z)
	if GameApp.map_id == "darkforest":
		return DarkForest.height_at(x, z)
	if GameApp.map_id == "crywolf":
		return Crywolf.height_at(x, z)
	if GameApp.map_id == "kanturu":
		return Kanturu.height_at(x, z)
	if GameApp.map_id == "kalima":
		return Kalima.height_at(x, z)
	if GameApp.map_id == "karutan":
		return Karutan.height_at(x, z)
	if GameApp.map_id == "loren":
		return Loren.height_at(x, z)
	if GameApp.map_id == "raklion":
		return Raklion.height_at(x, z)
	if GameApp.map_id == "devias":
		return Icewind.height_at(x, z)
	var sx := _town_center.x
	var sz := _town_center.y
	var dx := x - sx
	var dz := z - sz
	var dist := sqrt(dx * dx + dz * dz)
	# 主城中心半径 16 格完全平坦，防止建筑悬空穿模（与地面 shader town_center 同源）
	var town := clampf(1.0 - (dist - 10.0) / 14.0, 0.0, 1.0)
	var h := (
		sin(x * 0.11) * cos(z * 0.09) * 0.65
		+ sin(x * 0.05 + z * 0.07) * 0.35
		+ cos(x * 0.19 - z * 0.13) * 0.18
	)
	return h * (1.0 - town)

func _height_at(x: float, z: float) -> float:
	return height_at(x, z)

func _mark_roads() -> void:
	_road_mask.clear()
	var sx := int(_town_center.x)
	var sy := int(_town_center.y)
	for i in range(-18, 19):
		for w in range(-1, 3):
			_road_mask["%d,%d" % [sx + i, sy + w]] = true
			_road_mask["%d,%d" % [sx + w, sy + i]] = true
	for z in range(-7, 8):
		for x in range(-7, 8):
			_road_mask["%d,%d" % [sx + x, sy + z]] = true

## Lorencia ground. Runtime ArrayMesh is dropped by gl_compatibility/llvmpipe
## (zero fragments even with an unshaded StandardMaterial3D); PlaneMesh draws.
## Splat weights are computed in the shader from world XZ, not vertex colors.
## Visual only: reuse the regional world-space shader, below the playable mesh.
## 64m exceeds the normal/maximum camera footprint; no bodies or wall changes.
const GROUND_SKIRT_MARGIN := 64.0

func _build_ground_skirt() -> void:
	if GameApp.map_id in ["icarus", "kanturu_ruins"]:
		return # Custom backgrounds below the causeways.
	var skirt := MeshInstance3D.new()
	skirt.name = "GroundSkirt"
	var plane := PlaneMesh.new()
	plane.size = Vector2(_map_w, _map_h) + Vector2.ONE * GROUND_SKIRT_MARGIN * 2.0
	plane.subdivide_width = ceili(plane.size.x / 2.0)
	plane.subdivide_depth = ceili(plane.size.y / 2.0)
	skirt.mesh = plane
	skirt.position = ground.position - Vector3(0, 0.04, 0)
	skirt.extra_cull_margin = 4.0
	skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ground.material_override as ShaderMaterial
	if mat:
		# Devias keeps its playable diamond, but continues the same snow beyond it.
		var visual_mat := mat.duplicate() as ShaderMaterial
		var visual_shader := mat.shader.duplicate() as Shader
		visual_shader.code = visual_shader.code.replace(
			"if (abs(world_pos.x - 40.0) + abs(world_pos.z - 40.0) > 39.0) discard;", "")
		visual_mat.shader = visual_shader
		if GameApp.map_id == "lorencia" or GameApp.map_id == "":
			# Continue textured terrain outside the boundary, not the ground's abyss fade.
			visual_mat.set_shader_parameter("abyss_strength", 0.0)
		skirt.material_override = visual_mat
	else:
		skirt.material_override = ground.material_override
	add_child(skirt)

func map_display_name() -> String:
	if is_instance_valid(_hud):
		var guide = _hud.get_node_or_null("FieldGuide")
		if guide and guide.state.has("cave"):
			return guide.state.cave
	if GameApp.dungeon_state.get("phase") == "run":
		return "组队副本"
	if GameApp.arena_state.get("active", false):
		return "竞技场"
	if int(GameApp.secret_state.get("tier", 0)) > 0:
		return "秘境"
	if int(GameApp.trial_state.get("wave", 0)) > 0:
		return "无尽试炼"
	if int(GameApp.tower_state.get("floor", 0)) > 0:
		return "万魔塔"
	for key in ["name", "englishName"]:
		var title := str(_region_data.get(key, "")).strip_edges()
		if not title.is_empty():
			return title
	return GameApp.map_id

func _build_ground() -> void:
	if GameApp.map_id == "atlans":
		Atlans.build_ground(self)
		return
	if GameApp.map_id == "tarkan":
		Tarkan.build_ground(self)
		return
	if GameApp.map_id == "icarus":
		Icarus.build_ground(self)
		return
	if GameApp.map_id == "kanturu_ruins":
		Ruins.build_ground(self)
		return
	if GameApp.map_id == "calmness":
		Calmness.build_ground(self)
		return
	if GameApp.map_id == "elbeland":
		Elbeland.build_ground(self)
		return
	if GameApp.map_id == "darkforest":
		DarkForest.build_ground(self)
		return
	if GameApp.map_id == "crywolf":
		Crywolf.build_ground(self)
		return
	if GameApp.map_id == "kanturu":
		Kanturu.build_ground(self)
		return
	if GameApp.map_id == "kalima":
		Kalima.build_ground(self)
		return
	if GameApp.map_id == "karutan":
		Karutan.build_ground(self)
		return
	if GameApp.map_id == "loren":
		Loren.build_ground(self)
		return
	if GameApp.map_id == "raklion":
		Raklion.build_ground(self)
		return
	if GameApp.map_id == "devias":
		Icewind.build_ground(self)
		return
	if GameApp.map_id in ["noria", "dungeon", "bloodcastle", "devilsquare"]:
		preload("res://scripts/game/other_ground.gd").build(self)
		_build_fallback_wall_visuals()
		return
	var sx := float(GameApp.my_pos.x)
	var sz := float(GameApp.my_pos.y)
	_town_center = Vector2(sx, sz)
	_mark_roads()
	var plane := PlaneMesh.new()
	plane.size = Vector2(float(_map_w), float(_map_h))
	plane.subdivide_width = 50
	plane.subdivide_depth = 50
	ground.mesh = plane
	ground.position = Vector3(float(_map_w) * 0.5, 0.0, float(_map_h) * 0.5)
	ground.extra_cull_margin = 4.0

	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_back, diffuse_lambert;
uniform sampler2D tex_grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cobble : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_plaza : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 town_center = vec2(50.0, 55.0);
uniform vec2 map_size = vec2(100.0, 100.0);
uniform float abyss_strength = 0.92;

varying vec3 world_pos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(world_pos.xz - town_center);
	float town = clamp(1.0 - (dist - 10.0) / 14.0, 0.0, 1.0);
	float h = sin(world_pos.x * 0.11) * cos(world_pos.z * 0.09) * 0.65
		+ sin(world_pos.x * 0.05 + world_pos.z * 0.07) * 0.35
		+ cos(world_pos.x * 0.19 - world_pos.z * 0.13) * 0.18;
	// Gradient of the same height field, including the town falloff.
	vec2 slope = vec2(0.0715 * cos(world_pos.x * 0.11) * cos(world_pos.z * 0.09),
		-0.0585 * sin(world_pos.x * 0.11) * sin(world_pos.z * 0.09))
		+ vec2(0.0175, 0.0245) * cos(world_pos.x * 0.05 + world_pos.z * 0.07)
		+ vec2(-0.0342, 0.0234) * sin(world_pos.x * 0.19 - world_pos.z * 0.13);
	slope *= 1.0 - town;
	if (dist > 10.0 && dist < 24.0) slope += h * (world_pos.xz - town_center) / (14.0 * dist);
	NORMAL = normalize(vec3(-slope.x, 1.0, -slope.y));
	VERTEX.y += h * (1.0 - town);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * 0.2;
	float n = noise(uv * 0.57);
	float grit = noise(uv * 2.8);
	// Grade flat swatches in a common perceptual space.
	vec3 g = texture(tex_grass, uv).rgb;
	vec3 d = texture(tex_dirt, uv * 1.2).rgb;
	vec3 c = texture(tex_cobble, uv * 1.35).rgb;
	vec3 p = texture(tex_plaza, uv * 0.92).rgb;
	if (!OUTPUT_IS_SRGB) {
		g = sqrt(g); d = sqrt(d); c = sqrt(c); p = sqrt(p);
	}
	vec3 wild_grass = g * vec3(0.74, 0.84, 0.72);
	d *= 0.68;
	c *= 0.94;
	p *= vec3(1.00, 1.07, 1.14);
	float dist = length(world_pos.xz - town_center) + (grit - 0.5) * 0.85;
	vec3 wild = mix(wild_grass, d, smoothstep(0.60, 0.72, n) * 0.42);
	float dirt_w = (1.0 - smoothstep(6.0, 13.0, dist)) * 0.55;
	float road_axis = max(
		1.0 - smoothstep(1.6, 2.5, abs(world_pos.x - town_center.x)),
		1.0 - smoothstep(1.6, 2.5, abs(world_pos.z - town_center.y)));
	float road_w = road_axis * (1.0 - smoothstep(18.0, 22.0, dist));
	float plaza_w = 1.0 - smoothstep(5.5, 9.0, dist);

	vec3 col = mix(wild, d, dirt_w);
	col = mix(col, c, road_w);
	col = mix(col, p, plaza_w);
	col *= 0.96 + 0.08 * n;
	if (!OUTPUT_IS_SRGB) col *= col;
	ROUGHNESS = 0.89;
	SPECULAR = 0.19;
	// Fade out beyond playable bounds into dark abyssal mist so players clearly see map boundary.
	float edge_out = max(max(-world_pos.x, world_pos.x - map_size.x), max(-world_pos.z, world_pos.z - map_size.y));
	float rim_line = smoothstep(-0.35, 0.0, edge_out) * (1.0 - smoothstep(0.0, 0.45, edge_out));
	float abyss = smoothstep(0.0, 4.5, edge_out);
	col = mix(col, vec3(0.42, 0.34, 0.16), rim_line * 0.55);
	col = mix(col, vec3(0.025, 0.032, 0.055), abyss * abyss_strength);
	ALBEDO = col;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = shader
	smat.set_shader_parameter("town_center", Vector2(sx, sz))
	smat.set_shader_parameter("map_size", Vector2(float(_map_w), float(_map_h)))
	# Broad turf patches and sandstone blocks share the region splat masks.
	if ResourceLoader.exists("res://assets/textures/lorencia_turf.png"):
		smat.set_shader_parameter("tex_grass", load("res://assets/textures/lorencia_turf.png"))
	elif ResourceLoader.exists("res://assets/textures/grass.png"):
		smat.set_shader_parameter("tex_grass", load("res://assets/textures/grass.png"))
	if ResourceLoader.exists("res://assets/textures/dirt.png"):
		smat.set_shader_parameter("tex_dirt", load("res://assets/textures/dirt.png"))
	if ResourceLoader.exists("res://assets/textures/lorencia_cobble.png"):
		smat.set_shader_parameter("tex_cobble", load("res://assets/textures/lorencia_cobble.png"))
	elif ResourceLoader.exists("res://assets/textures/cobble.png"):
		smat.set_shader_parameter("tex_cobble", load("res://assets/textures/cobble.png"))
	elif ResourceLoader.exists("res://assets/textures/road.png"):
		smat.set_shader_parameter("tex_cobble", load("res://assets/textures/road.png"))
	if ResourceLoader.exists("res://assets/textures/lorencia_plaza.png"):
		smat.set_shader_parameter("tex_plaza", load("res://assets/textures/lorencia_plaza.png"))
	elif ResourceLoader.exists("res://assets/textures/stone_tiles.png"):
		smat.set_shader_parameter("tex_plaza", load("res://assets/textures/stone_tiles.png"))
	elif ResourceLoader.exists("res://assets/textures/road.png"):
		smat.set_shader_parameter("tex_plaza", load("res://assets/textures/road.png"))
	ground.material_override = smat
	# 勇者大陆外围及地形阻挡走 _walls / 边界空气墙判定，不再额外生成密集石头路障。

func _build_fallback_wall_visuals() -> void:
	# Forest maps keep predominantly rocks with sparse pines (1/10 vs old 1/4)
	# so town borders stay airy and legible instead of forming a tree wall.
	var rock_models: Array = [
		["mu_gen/mu_stone_b.glb", 0.281877470], ["mu_gen/mu_stone_b.glb", 0.466859615],
		["mu_gen/mu_stone_a.glb", 1.019339224], ["mu_gen/mu_stone_b.glb", 0.466859615],
		["mu_gen/mu_stone_b.glb", 0.281877470], ["mu_gen/mu_stone_a.glb", 1.019339224],
		["mu_gen/mu_stone_b.glb", 0.348431908], ["mu_gen/mu_stone_b.glb", 0.466859615],
		["mu_gen/mu_stone_a.glb", 1.019339224], ["mu_gen/mu_tree_pine.glb", 1.580403350],
	]
	if GameApp.map_id in ["dungeon", "bloodcastle", "devilsquare"]:
		# Seven stone slots, one dead tree: no living trees on stone/arena floors.
		# The shared inner-10 exclusion also keeps dead trees away from spawn.
		rock_models = [
			["mu_gen/mu_stone_b.glb", 0.281877470], ["mu_gen/mu_stone_b.glb", 0.466859615],
			["mu_gen/mu_stone_a.glb", 1.019339224], ["mu_gen/mu_stone_b.glb", 0.466859615],
			["mu_gen/mu_stone_b.glb", 0.281877470], ["mu_gen/mu_stone_a.glb", 1.019339224],
			["mu_gen/mu_stone_b.glb", 0.466859615], ["mu_gen/mu_deadtree.glb", 1.024180888],
		]
	var shown := 0
	var max_shown := 160 if GameApp.map_id == "lorencia" else 220
	for key in _walls.keys():
		if shown >= max_shown:
			break
		var parts := str(key).split(",")
		var wx := int(parts[0])
		var wz := int(parts[1])
		if abs(wx - GameApp.my_pos.x) > 32 or abs(wz - GameApp.my_pos.y) > 32:
			continue
		if abs(wx - GameApp.my_pos.x) < 10 and abs(wz - GameApp.my_pos.y) < 10:
			continue
		if GameApp.map_id == "lorencia" and (abs(wx - GameApp.my_pos.x) < 4 or abs(wz - GameApp.my_pos.y) < 4):
			continue
		var model: Array = rock_models[(wx * 7 + wz * 13) % rock_models.size()]
		_instance_env(str(model[0]), float(wx), float(wz), float((wx * 31 + wz * 17) % 360), (1.25 + float((wx + wz) % 3) * 0.2) * float(model[1]))
		shown += 1

func _map_zone_labels(mid: String) -> Array:
	if mid == "tarkan":
		return Tarkan.ZONES
	if mid == "icarus":
		return Icarus.ZONES
	if mid == "kanturu_ruins":
		return Ruins.ZONES
	if mid == "atlans":
		return Atlans.ZONES
	if mid == "lorencia":
		return [
			{"name": "南门·幼龙/蜘蛛", "x": 50, "y": 77},
			{"name": "西南·狂暴牛怪", "x": 28, "y": 87},
			{"name": "东南·魔猎犬", "x": 74, "y": 72},
			{"name": "北郊·骷髅兵", "x": 50, "y": 23},
			{"name": "西北·骷髅弓箭", "x": 19, "y": 20},
			{"name": "东北·巫师/巨斧", "x": 82, "y": 19},
			{"name": "东林·暗黑骑士", "x": 89, "y": 54},
		]
	return []

## Clear daylight by default; region grades retain their local light and haze.
func _setup_sky_env() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	var is_lorencia := _is_lorencia()
	sky_mat.sky_top_color = Color("49acef")
	sky_mat.sky_horizon_color = Color("fff4cb")
	sky_mat.ground_bottom_color = Color("86b778")
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	if not _grade.is_empty():
		sky_mat.sky_top_color = _grade.sky
		sky_mat.sky_horizon_color = _grade.mist
		sky_mat.ground_horizon_color = _grade.mist
		sky_mat.ground_bottom_color = _grade.sky.darkened(0.5)
	sky_mat.sky_curve = 0.16
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("e1edff")
	e.ambient_light_energy = 0.66
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.05
	
	# 开启 SSAO，让所有树底、建筑墙角、角色脚下产生真实体积暗影
	# Enabled only by apply_graphics_quality after renderer detection.
	e.ssao_radius = 1.4
	e.ssao_intensity = 1.15 if is_lorencia else 1.05
	
	# Glow parameters for renderers that support bloom.
	e.glow_normalized = true
	e.glow_intensity = 0.85 if is_lorencia else 1.45
	e.glow_bloom = 0.06 if is_lorencia else 0.32
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	
	e.fog_enabled = true
	e.fog_light_color = Color("bfe8fa")
	e.fog_density = 0.0022
	e.fog_aerial_perspective = 0.0
	if not _grade.is_empty():
		e.ambient_light_color = _grade.ambient
		e.ambient_light_energy = _grade.bounce + 0.13
		e.tonemap_exposure = 0.98
		e.glow_intensity = 0.82
		e.glow_bloom = 0.05
		e.fog_light_color = _grade.mist
		e.fog_density = _grade.density
	
	# Scene already has a WorldEnvironment; Godot 4 uses the FIRST one, so a
	# second add_child() never applied this daytime sky (ground showed as the
	# tscn BG_COLOR pale blue wherever the mesh did not draw).
	var env_node := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node == null:
		env_node = WorldEnvironment.new()
		env_node.name = "WorldEnvironment"
		add_child(env_node)
	env_node.environment = e

	var fill := DirectionalLight3D.new()
	fill.name = "FillLight"
	fill.light_energy = 0.28 if is_lorencia else 0.50
	fill.light_color = Color(0.64, 0.75, 0.95) if is_lorencia else Color(0.45, 0.55, 0.85)
	if not _grade.is_empty():
		fill.light_color = _grade.fill
		fill.light_energy = _grade.rim
	fill.shadow_enabled = false
	fill.rotation_degrees = Vector3(-35, -140, 0)
	add_child(fill)

## 新增：勇者大陆暖色篝火/火把点光源阵列，营造极致暗黑冷暖对比
func _setup_town_torches() -> void:
	if MapProps.handles(GameApp.map_id):
		MapProps.light_map(self, GameApp.map_id, Vector2(GameApp.my_pos))
		return
	var sx := float(GameApp.my_pos.x)
	var sz := float(GameApp.my_pos.y)
	# Bound the six broad baked-in map lights; the basin already has an omni.
	if _is_lorencia():
		for light in get_children():
			if light is OmniLight3D:
				light.light_energy *= 0.32
				light.omni_range *= 0.38
		$FountainLight.visible = false
	var torch_coords: Array[Vector2] = [
		Vector2(sx - 1.5, sz + 5.5), # 篝火处
		Vector2(sx + 2.5, sz + 0.5), # 中央喷泉（新喷泉中心，随喷泉一起东移）
		Vector2(sx - 2.5, sz - 1.0), # 酒馆门口（新酒馆 8u 见方，门口火把挪到东北角外侧）
		Vector2(sx + 6.0, sz - 4.0), # 铁匠铺
		Vector2(sx + 14.0, sz + 2.0), # 东侧出城木桥
		Vector2(sx - 10.0, sz + 0.0), # 西门通道
	]
	# Lanterns line the plaza approaches, leaving the main roads clear.
	for offset in [Vector2(-3, -2), Vector2(3, -2), Vector2(-3, 7), Vector2(3, 7),
		Vector2(-8, -2), Vector2(8, 2), Vector2(-2, -8), Vector2(2, -8),
		Vector2(-2, 12), Vector2(2, 12)]:
		var coord: Vector2 = Vector2(sx, sz) + offset
		torch_coords.append(coord)
		_instance_env("mu_gen/mu_lantern.glb", coord.x, coord.y)
	for i in range(torch_coords.size()):
		var tc := torch_coords[i]
		var light := OmniLight3D.new()
		var hy := height_at(tc.x, tc.y)
		light.position = Vector3(tc.x, hy + 2.2, tc.y)
		light.light_color = Color(1.0, 0.62, 0.22) if i != 1 else Color(0.35, 0.75, 1.0) # 喷泉散发魔法蓝光，其余为暖火光
		light.light_energy = 1.0 if i != 1 else 0.55
		light.omni_range = 4.2 if i != 1 else 3.2
		light.shadow_enabled = (i < 2) # 前两个主光源开启点光阴影
		_props_root.add_child(light)

## Holds each env PackedScene for the map's lifetime. Instances do not keep their
## PackedScene alive, so without this every load() re-parses the GLB (~190ms each).
var _env_scenes: Dictionary = {}

# Keep placement IDs, transforms and grading keys stable. The inner scale converts
# KayKit's strategy tiles / dungeon modules to the authored prop units.
const TOWN_SKINS := {
	"house_a": ["building_home_A_red.gltf", 2.0], "house_b": ["building_home_B_blue.gltf", 1.65],
	"house_tavern": ["building_tavern_red.gltf", 2.0],
	"mu_house_a": ["building_home_A_red.gltf", .95], "mu_house_b": ["building_home_B_blue.gltf", .77],
	"mu_house2": ["building_blacksmith_blue.gltf", .9], "mu_house3": ["building_home_B_blue.gltf", .77],
	"mu_tavern": ["building_tavern_red.gltf", .71], "mu_windmill": ["building_windmill_red.gltf", .57],
	"mu_stall": ["building_market_red.gltf", .73], "mu_stall_green": ["building_market_green.gltf", .73],
	"mu_stall_plain": ["building_market_yellow.gltf", .73], "fence_simple": ["fence_wood_straight.gltf", 1.6],
	"mu_prop_barrel": ["barrel_large.glb", .48], "mu_prop_crate": ["crates_stacked.glb", .4],
	"mu_tree": ["tree_single_B.gltf", .88], "mu_tree_round": ["tree_single_B.gltf", .88],
	"mu_tree_pine": ["tree_single_A.gltf", .9], "mu_stone_a": ["rock_single_C.gltf", 4.6],
	"mu_stone_b": ["rock_single_A.gltf", 5.5],
}
const DUNGEON_SKINS := {
	"mu_pillar": ["pillar_decorated.glb", 1.0], "mu_chest": ["chest_gold.glb", .72],
	"mu_stone_a": ["rubble_large.glb", .23], "mu_deadtree": ["crates_stacked.glb", .15],
}

func _instance_env(name_: String, x: float, z: float, yaw_deg: float = 0.0, scl: float = 1.0) -> void:
	var base := name_.get_file().get_basename()
	var skin: Array = TOWN_SKINS.get(base, [])
	if GameApp.map_id in ["dungeon", "bloodcastle", "devilsquare"]:
		skin = DUNGEON_SKINS.get(base, skin)
	var path := ENV_DIR + (name_ if skin.is_empty() else "kaykit/" + str(skin[0]))
	var packed: PackedScene = _env_scenes.get(path)
	if packed == null:
		if not ResourceLoader.exists(path):
			return
		packed = load(path) as PackedScene
		if packed == null:
			return
		_env_scenes[path] = packed
	var n: Node = (packed as PackedScene).instantiate()
	if n == null:
		return
	# 同一个 GLB 多次实例化时 Godot 会把重名节点改成 @Node3D@N 这种不可读名，
	# 这里统一改成 “文件名_序号”，方便在编辑器/测试里定位。
	if not skin.is_empty():
		var art := n as Node3D
		n = Node3D.new()
		n.add_child(art)
		art.scale *= float(skin[1])
		if base == "fence_simple":
			# Hexagon edge is authored at local x = -1, along Z.
			art.rotation.y = PI / 2
			art.position.z = -float(skin[1])
	var final_name := base
	var idx := 2
	while _props_root.has_node(NodePath(final_name)):
		final_name = "%s_%d" % [base, idx]
		idx += 1
	n.name = final_name
	_props_root.add_child(n)
	var n3 := n as Node3D
	if n3 == null:
		return
	var hy := height_at(x, z)
	n3.position = Vector3(x, hy, z)
	n3.rotation_degrees.y = yaw_deg
	n3.scale = Vector3(scl, scl, scl)
	if _is_lorencia() or not _grade.is_empty():
		_grade_prop(n3, base)

# Per-world cache: repeated props share overrides, never edit imported resources.
var _prop_materials: Dictionary = {}
var _plaza_shader: Shader

func _grade_prop(node: Node3D, base: String) -> void:
	var meshes: Array = []
	_collect_mesh_instances(node, meshes)
	for mesh in meshes:
		var mi := mesh as MeshInstance3D
		if mi.mesh == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for surface in range(mi.mesh.get_surface_count()):
			var source := mi.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var key := base + ":" + str(source.get_instance_id())
			if not _prop_materials.has(key):
				_prop_materials[key] = _graded_material(source, base)
			mi.set_surface_override_material(surface, _prop_materials[key])

func _graded_material(source: StandardMaterial3D, base: String) -> Material:
	var masonry := base == "mu_fountain"
	var garden := base == "mu_flowerbed"
	var timber := base.begins_with("mu_stall") or base.begins_with("mu_house") or "tavern" in base
	var plaza := _grade.is_empty() and (masonry or garden or timber)
	var forest_house := GameApp.map_id == "noria" and base.begins_with("mu_house")
	if (plaza or forest_house or _grade.has("desaturate")) and source.albedo_texture and source.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
		return _plaza_material(source, masonry, garden)
	var mat := source.duplicate() as StandardMaterial3D
	mat.metallic = minf(mat.metallic, 0.24)
	mat.roughness = maxf(mat.roughness, 0.76)
	mat.metallic_specular = 0.28
	mat.emission_energy_multiplier = minf(mat.emission_energy_multiplier, 0.19)
	if not _grade.is_empty():
		if _grade.has("desaturate"):
			var gray := mat.albedo_color.get_luminance()
			mat.albedo_color = mat.albedo_color.lerp(Color(gray, gray, gray, mat.albedo_color.a), _grade.desaturate)
		mat.albedo_color *= _grade.tint
		if GameApp.map_id == "devias" and base == "mu_icepine":
			mat.albedo_color *= Color("957866")
			mat.emission_enabled = false
		return mat
	mat.albedo_color *= Color(0.96, 0.93, 0.88)
	if base == "mu_pillar":
		match source.resource_name:
			"DarkStone":
				mat.emission_enabled = false
				mat.albedo_color = Color(0.46, 0.43, 0.38)
			"Rune":
				mat.albedo_color = Color(0.18, 0.34, 0.38)
				mat.emission = Color(0.16, 0.56, 0.72)
	elif "flower" in base or "tree" in base:
		mat.albedo_color *= Color(0.87, 0.85, 0.83)
	return mat

# Opaque GLBs bake saturated paint into one atlas each. Desaturate the
# texels before tinting; keep the plaza's separate water and clay treatments.
func _plaza_material(source: StandardMaterial3D, fountain: bool, garden: bool) -> ShaderMaterial:
	if not _plaza_shader:
		_plaza_shader = Shader.new()
		_plaza_shader.code = """shader_type spatial;
uniform sampler2D paint : source_color, filter_linear_mipmap;
uniform sampler2D relief : hint_normal, filter_linear_mipmap;
uniform bool fountain;
uniform bool garden;
uniform float desaturate = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
void fragment() {
	vec3 tex = texture(paint, UV).rgb;
	float luma = dot(tex, vec3(0.30, 0.58, 0.12));
	vec3 col;
	float water = 0.0;
	if (desaturate > 0.0) {
		col = mix(tex, vec3(luma), desaturate) * tint;
	} else if (fountain) {
		water = smoothstep(0.08, 0.35, min(tex.g, tex.b) - tex.r);
		vec3 stone = mix(vec3(luma), tex, 0.17) * vec3(0.68, 0.66, 0.63);
		vec3 pool = mix(tex, vec3(luma), 0.62) * vec3(0.23, 0.56, 0.51);
		col = mix(stone, pool, water);
	} else if (garden) {
		col = mix(tex, vec3(luma), 0.28) * vec3(0.75, 0.79, 0.69);
	} else {
		// Fade painted canvas; shift red tiles toward fired clay without flattening grain.
		float clay = smoothstep(0.12, 0.48, tex.r - max(tex.g, tex.b));
		col = mix(tex, vec3(luma), 0.43) * vec3(0.76, 0.71, 0.64);
		col += clay * luma * vec3(-0.08, 0.15, -0.03);
	}
	ALBEDO = col;
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 0.68;
	ROUGHNESS = mix(0.83, 0.31, water);
	SPECULAR = mix(0.24, 0.32, water);
	EMISSION = water * vec3(0.002, 0.021, 0.027);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _plaza_shader
	mat.set_shader_parameter("paint", source.albedo_texture)
	mat.set_shader_parameter("relief", source.normal_texture)
	mat.set_shader_parameter("fountain", fountain)
	mat.set_shader_parameter("garden", garden)
	if _grade.has("desaturate"):
		mat.set_shader_parameter("desaturate", _grade.desaturate)
		mat.set_shader_parameter("tint", _grade.tint)
	return mat

# 自发光道具（2026-11-04）：地标树/喷泉/石碑/枯树四件，开启 emission 让它们在白天也发亮。
# 这四个 GLB 都是“单 mesh + 单材质”，所以按道具名整体给材质开 emission
# （树冠/树干符文/光池同色同能量），并先 duplicate 材质避免影响其它道具。
const GLOW_PROPS := {
	"mu_landmark_tree": {"color": Color(0.3, 0.9, 1.0), "energy": 1.0},
	"mu_fountain": {"color": Color(0.4, 0.8, 1.0), "energy": 0.6},
	"mu_stone_a": {"color": Color(1.0, 0.8, 0.3), "energy": 1.2},
	"mu_deadtree": {"color": Color(1.0, 0.75, 0.4), "energy": 1.0},
}

func _setup_glow() -> void:
	for child in _props_root.get_children():
		var n3 := child as Node3D
		if n3 == null:
			continue
		var pname := str(n3.name)
		if not GLOW_PROPS.has(pname):
			continue
		var spec: Dictionary = GLOW_PROPS[pname]
		var glow_color: Color = spec["color"]
		var glow_energy: float = spec["energy"]
		var meshes: Array = []
		_collect_mesh_instances(n3, meshes)
		for m in meshes:
			var mi := m as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat == null or not (mat is StandardMaterial3D):
					continue
				var dup: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
				dup.emission_enabled = true
				dup.emission = glow_color
				dup.emission_energy_multiplier = glow_energy
				mi.set_surface_override_material(s, dup)
		print("GLOW: %s emission=%s energy=%.2f meshes=%d" % [pname, str(glow_color), glow_energy, meshes.size()])

func _collect_mesh_instances(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect_mesh_instances(c, out)

func _place_env_props() -> void:
	if GameApp.map_id == "atlans":
		Atlans.place_props(self)
		return
	if GameApp.map_id == "tarkan":
		Tarkan.place_props(self)
		return
	if GameApp.map_id == "icarus":
		Icarus.place_props(self)
		return
	if GameApp.map_id == "kanturu_ruins":
		Ruins.place_props(self)
		return
	if MapProps.handles(GameApp.map_id):
		MapProps.place(self, GameApp.map_id, Vector2(GameApp.my_pos))
		return
	if GameApp.map_id == "calmness":
		Calmness.place_props(self)
		return
	if GameApp.map_id in ["raklion", "elbeland", "darkforest", "crywolf", "kanturu", "kalima"]:
		if GameApp.map_id == "raklion":
			Raklion.place_props(self, _region_data)
		preload("res://scripts/game/arrival_props.gd").place(self, GameApp.map_id)
		return
	if GameApp.map_id == "loren":
		Loren.place_props(self)
		return
	if GameApp.map_id == "karutan":
		Karutan.place_props(self)
		return
	if GameApp.map_id == "devias":
		Icewind.place_props(self, _region_data)
		return
	var sx := float(GameApp.my_pos.x)
	var sz := float(GameApp.my_pos.y)
	# --- 主城规划布局（宽阔十字大道 + 分区错落建筑 + 树屋间距守卫，避免房屋/树木扎堆重叠） ---
	var buildings: Array = [
		["mu_gen/mu_tavern.glb", -11.5, -10.5, 20.0, 8.279],
		["mu_gen/mu_house2.glb", 11.5, -10.5, -35.0, 6.653],
		["mu_gen/mu_house3.glb", -11.0, 11.5, 95.0, 7.480],
		["mu_gen/mu_house_a.glb", 13.5, 11.0, 200.0, 4.727],
		["mu_gen/mu_house_b.glb", -17.5, 5.5, 75.0, 3.971],
		["mu_gen/mu_house_b.glb", 17.5, -5.0, -80.0, 3.843],
		["mu_gen/mu_windmill.glb", -21.0, -18.0, 30.0, 10.216],
	]
	var building_spots: Array[Vector2] = []
	for b in buildings:
		var bx := sx + float(b[1])
		var bz := sz + float(b[2])
		_instance_env(str(b[0]), bx, bz, float(b[3]), float(b[4]))
		building_spots.append(Vector2(bx, bz))
	# 喷泉：广场中心，向东让开 2.5u
	_instance_env("mu_gen/mu_fountain.glb", sx + 2.5, sz + 0.5, 0.0, 3.801)
	_instance_env("path_stoneCircle.glb", sx + 2.5, sz + 0.5, 0.0, 1.4)
	for offset in [Vector2(-3.5, -3.5), Vector2(4.2, -3.5), Vector2(-3.5, 4.2), Vector2(4.2, 4.2)]:
		_instance_env("mu_gen/mu_pillar.glb", sx + offset.x, sz + offset.y, 0.0, 0.85)
	# 宝箱与装饰沿屋前角落错开摆放，避免与其他摆件/石块重叠
	_instance_env("mu_gen/mu_chest.glb", sx + 8.5, sz - 7.5, 40.0)
	_instance_env("mu_gen/mu_chest.glb", sx - 8.5, sz + 8.5, 110.0)
	# 摊位与营地摆件保留原广场锚点，外围保持通畅人行通道
	_instance_env("mu_gen/mu_stall.glb", sx + 5.0, sz + 4.0, -20.0, 2.561)
	_instance_env("mu_gen/mu_stall_green.glb", sx - 3.5, sz + 4.0, 110.0, 2.15)
	_instance_env("mu_gen/mu_stall_plain.glb", sx + 3.0, sz - 4.0, 40.0, 2.58)
	_instance_env("mu_gen/mu_cart_wood.glb", sx + 5.5, sz + 2.5, 60.0, 1.51)
	_instance_env("mu_gen/mu_cart_wood.glb", sx - 5.5, sz - 2.5, -50.0, 1.51)
	_instance_env("mu_gen/mu_prop_barrel.glb", sx + 6.5, sz + 4.5, 0.0, 1.019)
	_instance_env("mu_gen/mu_prop_crate.glb", sx + 7.2, sz + 3.8, 30.0, 1.295)
	_instance_env("mu_gen/mu_campfire.glb", sx - 1.5, sz + 5.5, 15.0, 0.64)
	_instance_env("mu_gen/mu_flowerbed.glb", sx + 7.5, sz + 1.5, 0.0, 1.228)

	# 守卫列表：树木不贴脸房屋、不遮挡主干道与 NPC/传送点
	var placed_trees: Array[Vector2] = []
	var npcs_and_spawn: Array[Vector2] = [
		Vector2(sx, sz),
		Vector2(sx + 6.0, sz - 7.0), Vector2(sx - 6.0, sz + 7.0), Vector2(sx, sz - 2.0),
		Vector2(sx + 3.0, sz + 8.0), Vector2(sx + 7.0, sz + 3.0), Vector2(sx + 7.0, sz - 1.0),
		Vector2(sx - 7.0, sz + 1.0), Vector2(sx + 6.0, sz),
	]
	var can_place_tree := func(pos: Vector2, min_house_d: float, min_tree_d: float) -> bool:
		if absf(pos.x - sx) < 4.0 or absf(pos.y - sz) < 4.0:
			return false
		for bs in building_spots:
			if pos.distance_to(bs) < min_house_d:
				return false
		for pt in placed_trees:
			if pos.distance_to(pt) < min_tree_d:
				return false
		for npc_pos in npcs_and_spawn:
			if pos.distance_to(npc_pos) < 5.0:
				return false
		return true

	# 地标古树独自立于西侧林荫广场，远离酒馆和西侧民居
	var landmark_pos := Vector2(sx - 16.0, sz - 3.5)
	_instance_env("mu_gen/mu_landmark_tree.glb", landmark_pos.x, landmark_pos.y, 0.0, 12.245)
	placed_trees.append(landmark_pos)

	var grove: Array = [
		[-15.5, 14.0, "mu_gen/mu_tree_round.glb", 6.129],
		[15.0, -15.5, "mu_gen/mu_tree_pine.glb", 6.135],
		[17.5, 16.5, "mu_gen/mu_tree_blossom.glb", 6.129],
		[-18.0, -10.5, "mu_gen/mu_deadtree.glb", 5.123],
		[6.5, -17.5, "mu_gen/mu_tree.glb", 5.108],
		[-5.5, 18.0, "mu_gen/mu_tree_round.glb", 6.129],
		[21.0, 5.5, "mu_gen/mu_tree.glb", 5.108],
		[-22.5, 11.5, "mu_gen/mu_tree_pine.glb", 6.135],
		[-6.5, -18.5, "mu_gen/mu_tree_round.glb", 5.8],
		[8.5, 19.0, "mu_gen/mu_tree.glb", 5.108],
	]
	for t in grove:
		var tpos := Vector2(sx + float(t[0]), sz + float(t[1]))
		if can_place_tree.call(tpos, 7.6, 6.0):
			_instance_env(str(t[2]), tpos.x, tpos.y, float(t[0]) * 11.0 + float(t[1]) * 7.0, float(t[3]))
			placed_trees.append(tpos)

	# 点缀石块与花丛，均错开房屋和人物动线
	var accents: Array = [
		[6.0, 7.5, "flower_yellowA.glb", 1.5], [-5.5, -6.5, "flower_redA.glb", 1.5],
		[8.5, -4.5, "flower_purpleA.glb", 1.5], [-8.5, 4.5, "stump_old.glb", 1.3],
		[14.5, -1.5, "mu_gen/mu_stone_b.glb", 1.5], [-13.5, 1.5, "mu_gen/mu_stone_a.glb", 1.7],
		[5.5, -13.0, "mu_gen/mu_stone_b.glb", 1.4], [-4.5, 14.5, "mu_gen/mu_stone_a.glb", 1.6],
	]
	for item in accents:
		_instance_env(str(item[2]), sx + float(item[0]), sz + float(item[1]), float(item[0]) * 17.0 + float(item[1]) * 13.0, float(item[3]))

	# 外围舒朗林带：由原先 36 棵密集环缩减为 14 处错落林地（间距 >= 6.5m，不堵四门大道）
	var trees: Array = [
		["mu_gen/mu_tree_round.glb", 1.395038450], ["mu_gen/mu_tree_round.glb", 1.220948580],
		["mu_gen/mu_tree_pine.glb", 1.580403350], ["mu_gen/mu_tree.glb", 1.252646601],
		["mu_gen/mu_tree_pine.glb", 1.462317663], ["mu_gen/mu_tree.glb", 1.361110178],
	]
	var rocks: Array = [
		["mu_gen/mu_stone_b.glb", 0.281877470], ["mu_gen/mu_stone_b.glb", 0.466859615],
		["mu_gen/mu_stone_a.glb", 1.019339224], ["mu_gen/mu_stone_b.glb", 0.348431908],
	]
	for i in range(14):
		var ang2 := float(i) * TAU / 14.0 + 0.18
		var r2 := 25.5 + float(i % 3) * 2.8
		var p2 := Vector2(sx + cos(ang2) * r2, sz + sin(ang2) * r2)
		if not can_place_tree.call(p2, 8.0, 6.5):
			continue
		var tree: Array = trees[i % trees.size()]
		_instance_env(str(tree[0]), p2.x, p2.y, float(i * 37), (1.85 + float(i % 4) * 0.12) * float(tree[1]))
		placed_trees.append(p2)
		if i % 2 == 0:
			var rock: Array = rocks[i % rocks.size()]
			_instance_env(str(rock[0]), p2.x + 2.1, p2.y - 1.6, float(i * 19), 1.35 * float(rock[1]))
	_instance_env("bridge_wood.glb", sx + 16.0, sz, 90.0, 1.5)
	_instance_env("fence_simple.glb", sx + 8.5, sz - 7.5, 15.0, 1.3)
	_instance_env("mu_gen/mu_prop_lamp.glb", sx - 2.0, sz + 0.0, 0.0, 2.556)
	_instance_env("mu_gen/mu_prop_lamp.glb", sx + 0.0, sz + 5.0, 0.0, 2.556)
	_instance_env("mu_gen/mu_prop_lamp.glb", sx + 8.0, sz - 1.0, 0.0, 2.556)
	_instance_env("mu_gen/mu_prop_bench.glb", sx + 0.0, sz + 3.0, 135.0, 1.121)
	_instance_env("mu_gen/mu_prop_sign.glb", sx - 1.0, sz - 4.0, 0.0, 2.047)

func _wire_entity(ev: EntityView) -> void: return _aoi._wire_entity(ev)

func _spawn_self() -> void: return _aoi._spawn_self()

func _spawn_placeholders_if_offline() -> void: return _aoi._spawn_placeholders_if_offline()

const PREVIEW_SAMPLE_META := "preview_sample"

func _spawn_lorencia_preview_samples() -> void: return _aoi._spawn_lorencia_preview_samples()

func _spawn_armor_display() -> void: return _aoi._spawn_armor_display()

func _load_map_data() -> void:
	# Shared terrain online/offline; never override the server's arrival tile.
	if GameApp.map_id == "calmness":
		_region_data = Calmness.read_data()
		_map_w = 80
		_map_h = 80
		_walls.clear()
		return
	if GameApp.map_id == "elbeland":
		_region_data = Elbeland.read_data()
		_map_w = 80
		_map_h = 80
		_walls.clear()
		return
	if GameApp.map_id == "darkforest":
		_region_data = DarkForest.read_data()
		_map_w = 80
		_map_h = 80
		_walls.clear()
		return
	if GameApp.map_id == "crywolf":
		_region_data = Crywolf.read_data()
		_map_w = 80
		_map_h = 80
		_walls.clear()
		return
	if GameApp.map_id == "kanturu":
		_region_data = Kanturu.read_data()
		_map_w = 80
		_map_h = 80
		_walls.clear()
		return
	if GameApp.map_id == "kalima":
		_region_data = Kalima.read_data()
		_map_w = 80
		_map_h = 80
		_walls.clear()
		return
	if GameApp.map_id == "loren":
		_region_data = Loren.read_data()
		_map_w = 80
		_map_h = 80
		_walls.clear()
		return
	if GameApp.map_id == "karutan":
		_region_data = Karutan.read_data()
		_map_w = 80
		_map_h = 80
		_walls.clear()
		return
	var path := "res://assets/map_data.json"
	var data_started := Time.get_ticks_usec()
	var parsed: Variant = StaticGameData.table(path) if StaticGameData.is_ready else _read_map_file(path)
	entry_timings["data_json_lookup"] = (Time.get_ticks_usec() - data_started) / 1000.0
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var maps: Dictionary = parsed.get("maps", {})
	var mid := GameApp.map_id if GameApp.map_id != "" else "lorencia"
	if not maps.has(mid):
		mid = str(maps.keys()[0]) if maps.size() > 0 else ""
	if mid == "" or not maps.has(mid):
		return
	var m: Dictionary = maps[mid]
	GameApp.map_id = mid
	_region_data = m
	_map_w = int(m.get("width", _map_w))
	_map_h = int(m.get("height", _map_h))
	_walls.clear()
	var walls_started := Time.get_ticks_usec()
	# Map owns its dictionary; never mutate session collision data on teardown.
	_walls = StaticGameData.wall_tables[mid].duplicate() if StaticGameData.wall_tables.has(mid) else StaticGameData.expand_walls(m)
	entry_timings["data_wall_expansion"] = (Time.get_ticks_usec() - walls_started) / 1000.0
	if GameApp.offline and m.has("spawn"):
		var sp: Dictionary = m["spawn"]
		GameApp.my_pos = Vector2i(int(sp.get("x", GameApp.my_pos.x)), int(sp.get("y", GameApp.my_pos.y)))

# Preserve standalone/offline verification fallback; normal entry uses the cache.
func _read_map_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	return JSON.parse_string(file.get_as_text()) if file != null else null

func is_blocked(x: int, y: int) -> bool:
	if GameApp.map_id == "devias" and GameApp.offline:
		# 新美术布局的离线碰撞；联网仍以现有服务端墙体为准，待地图同步单统一。
		if abs(x - 40) + abs(y - 40) > 38:
			return true
		for rect in Icewind.read_data().get("offlineWalls", []):
			if x >= rect[0] and x <= rect[2] and y >= rect[1] and y <= rect[3]:
				return true
		return false
	if x < 0 or y < 0 or x >= _map_w or y >= _map_h:
		return true
	return _walls.has("%d,%d" % [x, y])

func _add_entity(id: int, name_: String, x: int, y: int, kind: int, class_id: int) -> void: return _aoi._add_entity(id, name_, x, y, kind, class_id)

func _parse_aoi_kind(raw: Variant) -> int: return _aoi._parse_aoi_kind(raw)

const VISUAL_NEAR_M := 40.0

func _visual_queue_pick_index() -> int: return _aoi._visual_queue_pick_index()

func _process_visual_queue() -> void: return _aoi._process_visual_queue()

func _on_aoi_spawn(entities: Array) -> void: return _aoi._on_aoi_spawn(entities)

func _on_aoi_despawn(ids: Array) -> void: return _aoi._on_aoi_despawn(ids)

func _plain_despawn(n: EntityView) -> void: return _aoi._plain_despawn(n)

func _despawn_with_death(n: EntityView) -> void: return _aoi._despawn_with_death(n)

func _on_damage(p: Dictionary) -> void: return _combat._on_damage(p)

func _on_entity_die(entity_id: int, killer_id: int) -> void: return _combat._on_entity_die(entity_id, killer_id)

func _handle_self_death(killer_id: int) -> void: return _combat._handle_self_death(killer_id)

func _resolve_killer_name(killer_id: int) -> String: return _combat._resolve_killer_name(killer_id)

func _revive_self_at(x: int, y: int, hp: int, max_hp: int) -> void: return _aoi._revive_self_at(x, y, hp, max_hp)

func _on_exp_gain(p: Dictionary) -> void: return _combat._on_exp_gain(p)

func _on_monster_gaze(p: Dictionary) -> void:
	var x := float(p.get("x", 0))
	var z := float(p.get("y", 0))
	if is_instance_valid(_controller):
		_controller._vfx_range_ring(Vector3(x, height_at(x, z), z), float(p.get("radius", 5)), Color(0.55, 1.0, 0.55))

func _on_attr_sync(_p: Dictionary) -> void: return _combat._on_attr_sync(_p)

func _sync_hud_vitals() -> void: return _combat._sync_hud_vitals()

var _rain_ids := {}

func _sync_rain() -> void:
	# Restore uncollected piles on arrival without replaying ordinary drop tips.
	var current := {}
	for pile in GameApp.map_event.get("piles", []):
		var id := int(pile.id)
		current[id] = true
		_spawn_drop_marker(id, 0, int(pile.count), int(pile.x), int(pile.y))
	for id in _rain_ids:
		if not current.has(id): _on_drop_despawn([id])
	_rain_ids = current

func _on_drop_spawn(drops: Array) -> void: return _aoi._on_drop_spawn(drops)

func _spawn_drop_marker(drop_id: int, tpl_id: int, count: int, x: int, y: int, lvl: int = 0, exc: Array = [], luck: bool = false) -> void: return _aoi._spawn_drop_marker(drop_id, tpl_id, count, x, y, lvl, exc, luck)

func _on_drop_despawn(ids: Array) -> void: return _aoi._on_drop_despawn(ids)

func _on_attack_result(ok: bool, msg: String) -> void: return _combat._on_attack_result(ok, msg)

func _on_pick_up_result(p: Dictionary) -> void: return _aoi._on_pick_up_result(p)

var _move_ack_seq := 0
var _move_pending: Array = []

func send_predicted_move(path: Array) -> void: return _move.send_predicted_move(path)

func reconcile_move(seq: int, state: Dictionary) -> void: return _move.reconcile_move(seq, state)

func _on_mount_jump(id: int, path: Array, speed: float) -> void:
	var rider: EntityView = _me if id == GameApp.my_entity_id else _entities.get(id)
	if rider == null or path.size() != 2: return
	rider.set_tile_instant(int(path[0].x), int(path[0].y))
	rider.follow_path([path[1]], speed, 0.0, true)
	if rider == _me:
		_move_pending.clear()
		_dash_until = Time.get_ticks_msec() + 250
		GameApp.my_pos = Vector2i(int(path[1].x), int(path[1].y))

func _on_follow_move(move: Dictionary) -> void:
	# Do not overwrite a newer local prediction with the follow-stop packet.
	if _me == null or not _move_pending.is_empty() or int(move.get("entityId", 0)) != GameApp.my_entity_id:
		return
	if GameApp.following:
		cancel_target()
		if _adventure and (_adventure.enabled or not _adventure.navigation_goal.is_empty()):
			_adventure.set_enabled(false)
	var route: Array = move.get("path", [])
	_me.reconcile_walk(move.position, route, float(move.speed))
	_me.walk_recovering = false # Steering must be able to interrupt this tween.
	var end: Dictionary = move.tile if route.is_empty() else route.back()
	GameApp.my_pos = Vector2i(int(end.x), int(end.y))

func _on_entity_move(entity_id: int, path: Array, speed: float, dash: bool = false) -> void: return _aoi._on_entity_move(entity_id, path, speed, dash)

func _on_back_pressed() -> void:
	GameApp.characters("leave")

# Dash remains stationary online until the authority's 1009 arrives.
var _dash_pending := false
var _dash_until := 0
var _dash_sent_at := 0

func dash_cooldown() -> float: return _move.dash_cooldown()

func dash_busy() -> bool: return _move.dash_busy()

func request_dash(dir: Vector2i, skill_id := 1) -> bool: return _move.request_dash(dir, skill_id)

func _dash_trail(ev: EntityView) -> void: return _move._dash_trail(ev)
