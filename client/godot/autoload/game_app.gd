## Autoload: connection, login/enter, cmd bus, player state.
extends Node

signal login_ok(token: String, account_id: int, class_id: int)
signal enter_ok(entity_id: int, map_id: String, x: int, y: int, player_name: String)
signal aoi_spawn(entities: Array)
signal aoi_despawn(ids: Array)
signal entity_move(entity_id: int, path: Array, speed: float)
signal toast(msg: String)
signal status(msg: String)
signal ping_updated(rtt_ms: int)  ## -1 means unavailable (`PING: --`)

## —— 战斗/背包推送（G-02）——
signal boss_cast(payload: Dictionary)
signal damage_event(payload: Dictionary)      ## S2C_Damage 1016
signal entity_die(entity_id: int, killer_id: int)  ## S2C_EntityDie 1017
signal exp_gain(payload: Dictionary)         ## S2C_ExpGain 1018
signal drop_spawn(drops: Array)               ## S2C_DropSpawn 1019
signal drop_despawn(ids: Array)               ## S2C_DropDespawn 1020
# Recent distinct AttrSync readings, retained across map/HUD changes.
var power_history: Array[int] = []
var latest_attrs: Dictionary = {} # Last authoritative 1024; retained across HUD recreation.
signal monster_gaze(payload: Dictionary)

func is_petrified() -> bool:
	for buff in latest_attrs.get("buffs", []):
		if int(buff.get("skillId", 0)) == ServerRules.PETRIFY_SKILL_ID and int(buff.get("remainMs", 0)) > 0:
			return true
	return false

signal attr_sync(payload: Dictionary)         ## S2C_AttrSync 1024
signal stat_points_changed                     ## free_points / str/agi/vit/ene updated
signal dash_move(entity_id: int, path: Array, speed: float)
signal skill_sync(skills: Array)
signal skill_level_up(skill_id: int, level: int) ## S2C_SkillLevelUp 1041
signal learn_skill_result(payload: Dictionary) ## S2C_LearnSkillResult 1101
## skillId → level（可学技能默认 0=未学习；普攻/突进默认 1）。
var skill_levels: Dictionary = {}
var talent_tree: Dictionary = {}
var skill_exps: Dictionary = {}
var skill_levels_version: int = 0
# Login snapshot can arrive before or after HUD creation. Keep reminders across maps.
var skills_synced := false
var skill_notices_seen := {}
signal attack_result(ok: bool, msg: String)   ## S2C_AttackResult 1025
signal enhance_result(payload: Dictionary)
signal inherit_result(payload: Dictionary)
signal attune_result(payload: Dictionary)
signal reforge_result(payload: Dictionary)
signal unsocket_result(payload: Dictionary)
signal chaos_result(payload: Dictionary)
signal dye_result(payload: Dictionary)   ## S2C_DyeResult 1033
signal shop_result(payload: Dictionary)
signal vault_sync(payload: Dictionary)       ## S2C_VaultSync 1076
signal quest_result(payload: Dictionary)
signal rank_result(payload: Dictionary)       ## S2C_RankResult 1081
signal daily_changed
var daily_state := {}
var daily_reset_ms := 0
var boost_end_ms := 0
signal offline_rewards_changed
signal market_reply(seq: int, payload: Dictionary)
signal mail_list(payload: Dictionary)         ## S2C_MailList 1083
signal mail_claim(payload: Dictionary)        ## S2C_MailClaim 1085
signal mail_notify(payload: Dictionary)       ## S2C_MailNotify 1086 (X10 red-dot)
signal war_changed
signal siege_season_changed(state: Dictionary)
signal open_war
var war_state: Dictionary = {}
var war_received := 0
var war_result := ""
var war_result_until := 0
signal guild_sync(payload: Dictionary)        ## S2C_GuildSync 1095
signal guild_result
signal guild_hall(payload: Dictionary)      ## S2C_GuildResult 1096
signal guild_invite(payload: Dictionary)      ## S2C_GuildInvite 1089
signal packet_result(payload: Dictionary)
signal packet_season_changed(state: Dictionary)
signal chat_msg(payload: Dictionary)          ## S2C_Chat 1014 (guild tab listens)
var quest_state = preload("res://scripts/game/quest_state.gd").new()
signal pick_up_result(payload: Dictionary)    ## S2C_PickUpResult 1022
var vault_slots: Dictionary = {} ## vault index -> item (occupied only)
var vault_npc_id: int = 0
var vault_send_count: int = 0

# Server requires npcId, not shopId; preserve the NPC selected by the dialog.
var shop_npc_id: int = 0
var shop_send_count: int = 0

var trade_state = preload("res://scripts/game/trade_state.gd").new()
var trade_ui: Control
var party_loot: Control
var loot_mode := "free"
var lfg_ui: Control
var party_ui: Control
var dungeon_ui: Control
var dungeon_state: Dictionary = {}
signal dungeon_changed(state: Dictionary)
signal trade_command_requested(cmd: int, payload: Dictionary)
signal inventory_command_requested(cmd: int, payload: Dictionary) # Diagnostic, before connection guard.
signal follow_move(move: Dictionary)
var following := false
signal party_changed
signal party_invite_changed
signal pk_changed
signal chat_changed  ## chat_messages updated (1014 / 1051)

var inventory = preload("res://scripts/game/inventory.gd").new()
var client: MirClient = MirClient.new()
var static_data := StaticGameData.new()
var _settings
var _combat_handler
var _inventory_handler
var _social_handler
var _world_handler
var _frame_handlers: Dictionary = {}  ## cmd -> Callable

func static_data_available() -> bool:
	if StaticGameData.is_ready:
		return true
	status.emit("请等待游戏数据加载完成；失败时请重试")
	return false
var token: String = ""
var my_entity_id: int = 0
var respawn_sec := 0
var my_account_id: int = 0 # Legacy social API uses the gameplay identity.
var character_id := 0
var roster: Array = []
var grace_seconds := 86400
signal roster_changed
var my_name: String = ""
var my_class: int = 1
var my_pos := Vector2i.ZERO
var map_id: String = ""
signal auto_pickup_changed(enabled: bool)
const SETTINGS_PATH := "user://settings.cfg"
var auto_pickup_enabled: bool = true
enum AfkLoot { ALL, SKIP_PLAIN_GEAR, NONE }
var afk_loot := AfkLoot.ALL

func set_afk_loot(rule: int) -> void:
	afk_loot = clampi(rule, AfkLoot.ALL, AfkLoot.NONE) as AfkLoot
	save_setting("auto", "loot", afk_loot)
var offline_rewards := {}
var offline_popup_pending := false
var recycle_include_blue := false
signal attack_priority_changed(players_first: bool)
var attack_players_first := false
## G8: optional auto-target rule; default false keeps "nearest first".
var target_lowest_hp_first := false
var tip_intro_seen := false
var tip_dialog_seen := false
var show_fps := false
## X1 settings panel. New keys live in [graphics] / [audio] of settings.cfg.
signal graphics_quality_changed(quality: String)
const MAX_FPS_CHOICES := [30, 60]
const QUALITY_LEVELS := ["low", "medium", "high"]
const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"
var haptics_enabled := true
var max_fps: int = 60
var graphics_quality: String = "high"
var battery_saver := false
var rarity_markers := false
const FONT_CHOICES := [100, 115, 130]
var font_percent := 100
signal accessibility_changed

var music_volume: float = 1.0 ## linear 0..1, applied to the Music bus
var sfx_volume: float = 1.0   ## linear 0..1, applied to the SFX bus
## X11 auto-battle params in settings.cfg [auto]. Defaults match pre-X11 hardcodes.
const AUTO_RADIUS_CHOICES := [5, 6, 7, 8, 9, 10, 11, 12]
signal auto_params_changed()
var auto_radius: int = 8
var auto_hp_pct: float = 0.4 ## drink red when HP < this fraction of max
var auto_mp_pct: float = 0.4 ## drink blue when MP < this fraction of max
var auto_use_skills: bool = true
## X13 skill-pad layout in settings.cfg [control]. Whole-pad scale + horizontal offset only.
const SKILL_PAD_SCALE_CHOICES := [0.9, 1.0, 1.15]
const SKILL_PAD_OFFSET_CHOICES := [-1, 0, 1] ## left / center / right
signal skill_pad_layout_changed()
var skill_pad_scale: float = 1.0
## Shared mobile hit-target scale, independent from the visual skill-pad scale.
const TOUCH_BUTTON_SCALE_CHOICES := [0.9, 1.0, 1.1, 1.2]
var touch_button_scale: float = 1.0
var skill_pad_offset: int = 0
var pk_mode := false
var pk_count: int = 0
var pk_level: int = 0 # 0 normal / 1 warn orange / 2 murderer red / 3 outlaw violet (1072).
var campfire: Dictionary = {}
var party_members: Array = [] # Authoritative 1061 rows (name/mapId; protocol has no entity id).
var party_leader_id: int = 0 # Account id of current party leader from 1061.
var guild_leader_id := 0
var guild_id: int = 0  # 0 = 未入盟，>0 = 当前战盟 ID，由 S2C_GuildSync 1095 维护。
var party_incoming: Dictionary = {} # Pending 1058 {fromId, fromName}.
var guild_incoming: Dictionary = {} # Pending 1089 {fromId, fromName, guildId, guildName}.
## G5 聊天：权威最近 30 条（channel/fromName/text[/kind]）；仅 world 可发 1013。
const CHAT_MAX_MESSAGES := 30
const CHAT_MAX_RUNES := 140
const CHAT_MIN_INTERVAL_MS := 1000
signal emote_received(id: int, text: String)
signal phrase_saved(slot: int, text: String)
var emotes: Array = ["★ 赞", "你好", "加油", "收到", "谢谢", "抱歉", "等等", "冲呀"]
var quick_phrases: Array = ["", "", ""]
var chat_messages: Array = []
var announcement_history: Array[Dictionary] = []
signal announcement(row: Dictionary)
var _chat_last_sent_ms: int = 0
## G1 活动：1055 日程（服务端 unix ms），1054 副本内状态（离开副本即清空）。
signal timed_changed
var timed_rows: Array = []
var timed_offset_ms := 0
signal boss_contest_changed
var boss_contest: Dictionary = {}
signal chain_changed(data: Dictionary)
signal travel_changed(data: Dictionary)
signal boss_alerts_changed
var boss_alert_ids: Array = []
var boss_warning_sec := 0
signal boss_schedule_changed
var boss_schedule: Array = []
var boss_clock_offset_ms := 0
var boss_reminders := true

signal event_schedule_changed(events: Array)
signal marriage_changed(state: Dictionary)
signal spouse_changed(id: int, line: String)
var marriage_state: Dictionary = {}
signal friends_changed(state: Dictionary)
var friend_state: Dictionary = {}
signal mentor_changed(state: Dictionary)
signal honor_changed(state: Dictionary)
signal streak_changed(state: Dictionary)
signal afk_report(state: Dictionary)
signal arena_changed(state: Dictionary)
signal arena_broadcasts(matches: Array)
signal arena_five_changed(data: Dictionary)
signal arena_trio_changed(data: Dictionary)
signal arena_season_changed(board: Dictionary)
var arena_state: Dictionary = {}
signal pass_changed
var season_pass: Dictionary = {}
signal journey_changed
var journey: Dictionary = {}
var journey_seen := 0
signal sevenday_changed
var sevenday: Dictionary = {}
signal map_event_changed
var map_event := {}
signal invasion_changed
var invasion := {}
signal pricewatch_reply(payload: Dictionary)
signal blackmarket_changed
var blackmarket := {}
signal hunter_changed
var hunter := {}
signal pvp_changed(state: Dictionary)
signal bounty_changed
var bounty := {}
signal story_changed
var story := {}
signal codex_changed(state: Dictionary)
signal fashion_changed(state: Dictionary)
signal fashion_season_changed(state: Dictionary)
signal wardrobe_changed
signal appearance_changed(id: int, look: Dictionary)
var wardrobe: Dictionary = {}

signal achievements_changed(state: Dictionary)
signal title_changed(id: int, title: String, rebirth: int)
signal rebirth_result(payload: Dictionary)
var achievements: Dictionary = {}
signal sprites_changed(state: Dictionary)
signal sprite_season_changed(state: Dictionary)
signal expedition_season_changed(state: Dictionary)
signal beast_season_changed(state: Dictionary)
signal companion_changed(id: int, tier: int, stage: int)
var sprites: Dictionary = {}

func sprite_action(action := "info", id := 0, fee := 0, lv := 0) -> void:
	if offline or not client.is_open():
		if action == "expedition_season":
			expedition_season_changed.emit({"season":{"msg":"连接服务器后查看榜单"}})
		elif action == "beast_season":
			beast_season_changed.emit({"season":{"msg":"连接服务器后查看榜单"}})
		elif action == "season":
			sprite_season_changed.emit({"season":{"msg":"连接服务器后查看榜单"}})
		elif action != "info": toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_SPRITE, {"action":action,"id":id,"fee":fee,"level":lv})

signal merc_changed(payload: Dictionary)
signal mounts_changed(state: Dictionary)
signal mount_jump(entity_id: int, path: Array, speed: float)
signal rider_changed(id: int, tier: int, star: int, tint: String)
var mounts: Dictionary = {}

func walk_speed() -> float:
	return float(mounts.get("speed", GameConfig.MOVE_SPEED))

func mount_action(action := "info", id := 0, fee := 0, nickname := "") -> void:
	if offline or not client.is_open():
		if action != "info": toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_MOUNT, {"action": action, "id": id, "fee": fee, "name": nickname})

signal wanted_changed(state: Dictionary)
signal caravan_changed(state: Dictionary)
signal worldraid_changed(state: Dictionary)
signal bossrush_changed(state: Dictionary)
signal raid_season_changed(state: Dictionary)
signal dungeonspeed_changed(state: Dictionary)
signal seasonboss_changed(state: Dictionary)
signal blessing_changed(state: Dictionary)
signal totem_changed(state: Dictionary)
signal runeword_changed(state: Dictionary)
signal artifact_changed(state: Dictionary)
signal heist_changed(state: Dictionary)
signal vault_season_changed(state: Dictionary)
signal dice_changed(state: Dictionary)
signal dice_season_changed(state: Dictionary)
signal quiz_changed(state: Dictionary)
signal quiz_season_changed(state: Dictionary)
signal trust_changed(state: Dictionary)
signal trust_season_changed(state: Dictionary)
signal preset_changed(state: Dictionary)
signal skill_preset_changed(state: Dictionary)
signal wheel_changed(state: Dictionary)
signal wheel_season_changed(state: Dictionary)
signal wall_changed(state: Dictionary)
signal wall_season_changed(state: Dictionary)
signal sweep_changed(state: Dictionary)
signal weekly_changed(state: Dictionary)
signal mining_changed(state: Dictionary)
signal craft_changed(state: Dictionary)
signal commission_changed(state: Dictionary)
signal fishing_changed(state: Dictionary)
signal journal_changed(state: Dictionary)
signal escort_changed(state: Dictionary)
signal field_changed(state: Dictionary)
signal treasure_changed(state: Dictionary)
var treasure: Dictionary = {}
signal housing_changed(state: Dictionary)
signal farm_changed(state: Dictionary)
signal secret_changed(state: Dictionary)
signal realm_season_changed(state: Dictionary)
var secret_state := {}
signal duel_changed(state: Dictionary)
signal duel_season_changed(state: Dictionary)
signal trial_changed(state: Dictionary)
signal trial_season_changed(state: Dictionary)
var trial_state := {}
signal tower_changed(state: Dictionary)
var tower_state: Dictionary = {}
signal event_state_changed(state: Dictionary)
var event_schedule: Array = []
var event_state: Dictionary = {}
var event_schedule_recv_ms: int = 0 # Local unix ms when 1055 arrived (countdown is local-clock based).

func _init() -> void:
	_settings = preload("res://scripts/game/game_app_settings.gd").new(self)  # needed before _ready (.new() in tests)

func set_attack_priority(players_first: bool) -> void:
	_settings.set_attack_priority(players_first)

func set_target_lowest_hp_first(enabled: bool) -> void:
	_settings.set_target_lowest_hp_first(enabled)

func load_pickup_settings() -> void:
	_settings.load_pickup_settings()

func save_setting(section: String, key: String, value: Variant) -> bool:
	return _settings.save_setting(section, key, value)

func apply_runtime_settings() -> void:
	_settings.apply_runtime_settings()

func set_haptics_enabled(enabled: bool) -> void:
	_settings.set_haptics_enabled(enabled)

func reset_settings_to_defaults() -> void:
	_settings.reset_settings_to_defaults()

# Saver overrides rendering only; manual preferences survive toggles and restarts.
func effective_quality() -> String:
	return "low" if battery_saver else graphics_quality

func reading_size(base: int) -> int:
	return roundi(base * font_percent / 100.0)

func set_battery_saver(enabled: bool) -> void:
	battery_saver = enabled
	_settings.save_setting("graphics", "battery_saver", enabled)
	_settings.apply_frame_cap()
	graphics_quality_changed.emit(effective_quality())

func set_font_percent(percent: int) -> void:
	if percent not in FONT_CHOICES:
		return
	font_percent = percent
	_settings.save_setting("accessibility", "font_percent", percent)
	accessibility_changed.emit()

func set_rarity_markers(enabled: bool) -> void:
	rarity_markers = enabled
	_settings.save_setting("accessibility", "rarity_markers", enabled)
	accessibility_changed.emit()

func set_max_fps(fps: int) -> void:
	_settings.set_max_fps(fps)

func set_graphics_quality(quality: String) -> void:
	_settings.set_graphics_quality(quality)

func set_music_volume(linear: float) -> void:
	_settings.set_music_volume(linear)

func set_sfx_volume(linear: float) -> void:
	_settings.set_sfx_volume(linear)

func set_auto_radius(radius: int) -> void:
	_settings.set_auto_radius(radius)

func set_auto_hp_pct(pct: float) -> void:
	_settings.set_auto_hp_pct(pct)

func set_auto_mp_pct(pct: float) -> void:
	_settings.set_auto_mp_pct(pct)

func set_auto_use_skills(enabled: bool) -> void:
	_settings.set_auto_use_skills(enabled)

func set_skill_pad_scale(scale: float) -> void:
	_settings.set_skill_pad_scale(scale)

func set_skill_pad_offset(offset: int) -> void:
	_settings.set_skill_pad_offset(offset)

func set_touch_button_scale(scale: float) -> void:
	_settings.set_touch_button_scale(scale)

func set_show_fps(enabled: bool) -> void:
	_settings.set_show_fps(enabled)

func mark_tip_intro_seen() -> void:
	_settings.mark_tip_intro_seen()

func mark_tip_dialog_seen() -> void:
	_settings.mark_tip_dialog_seen()

func request_chain(action := "info", date := "", ring := 0) -> bool:
	if offline or not client.is_open():
		return false
	return client.send_cmd(Proto.C2S_CHAIN, {"action":action, "date":date, "ring":ring}) >= 0

func request_travel(id := "") -> bool:
	if offline or not client.is_open():
		return false
	return client.send_cmd(Proto.C2S_TRAVEL, {} if id.is_empty() else {"mapId": id}) >= 0

func request_boss_alert(id := "", enabled := false) -> void:
	if offline or not client.is_open():
		if not id.is_empty():
			toast.emit("请连接服务器")
		return
	var data := {} if id.is_empty() else {"id": id, "enabled": enabled}
	if client.send_cmd(Proto.C2S_BOSS_ALERT, data) < 0:
		toast.emit("订阅请求发送失败")

func set_boss_reminders(enabled: bool) -> void:
	boss_reminders = enabled
	save_setting("gameplay", "boss_reminders", enabled)

func set_recycle_include_blue(enabled: bool) -> void:
	recycle_include_blue = enabled
	save_setting("gameplay", "recycle_include_blue", enabled)

func set_auto_pickup(enabled: bool) -> void:
	_settings.set_auto_pickup(enabled)

var offline: bool = false

var ws_url: String = GameConfig.get_default_ws_url()

## 服务端同步过来的自身状态（AttrSync / ExpGain）。
var hp: int = 100
var max_hp: int = 100
var mp: int = 100
var max_mp: int = 100
var level: int = 1
var exp: int = 0
## 基础属性与可分配点数（只信 AttrSync / ExpGain / 1044，客户端不自行推算）。
var free_points: int = 0
var stat_str: int = 0
var stat_agi: int = 0
var stat_vit: int = 0
var stat_ene: int = 0

var _pending: Dictionary = {}  ## seq -> {cb, expect_cmd, generation}
var _session_generation: int = 0

const _REQUEST_RESULT_CMD := {
	Proto.C2S_REGISTER: Proto.S2C_REGISTER_RESULT,
	Proto.C2S_LOGIN: Proto.S2C_LOGIN_RESULT,
	Proto.C2S_CHARACTERS: Proto.S2C_CHARACTERS,
	Proto.C2S_ENTER_GAME: Proto.S2C_ENTER_GAME_RESULT,
	Proto.C2S_TELEPORT: Proto.S2C_TELEPORT_RESULT,
	Proto.C2S_EVENT_ENTER: Proto.S2C_EVENT_ENTER,
}
var _heartbeat_acc: float = 0.0
var _ping_acc: float = 0.0
var _was_open: bool = false
enum SessionState { LOGGED_OUT, AUTHENTICATING, ENTERING, BOOTSTRAPPING, PLAYING, RECONNECTING, SELECTING }
var session_state: SessionState = SessionState.LOGGED_OUT
var _username := ""
var _password := "" # Memory only; never persisted or logged.
var _restoring := false
var _session_deadline_ms := 0
var _bootstrap_received := false

var last_rtt_ms: int = -1
var ping_send_count: int = 0  ## test-visible: increments only when a ping is actually sent

func _ready() -> void:
	var body := MuTheme.body_font()
	if body != null:
		ThemeDB.fallback_font = body
	add_child(static_data)
	load_pickup_settings()
	apply_runtime_settings()
	_combat_handler = preload("res://scripts/net/handlers/combat.gd").new(self)
	_inventory_handler = preload("res://scripts/net/handlers/inventory.gd").new(self)
	_social_handler = preload("res://scripts/net/handlers/social.gd").new(self)
	_world_handler = preload("res://scripts/net/handlers/world.gd").new(self)
	_frame_handlers = {}
	_frame_handlers.merge(_combat_handler.routes())
	_frame_handlers.merge(_inventory_handler.routes())
	_frame_handlers.merge(_social_handler.routes())
	_frame_handlers.merge(_world_handler.routes())
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	trade_ui = preload("res://scripts/ui/trade_ui.gd").new()
	layer.add_child(trade_ui)
	lfg_ui = preload("res://scripts/ui/lfg.gd").new()
	layer.add_child(lfg_ui)
	party_loot = preload("res://scripts/ui/party_loot.gd").new()
	layer.add_child(party_loot)
	party_ui = preload("res://scripts/ui/party_ui.gd").new()
	layer.add_child(party_ui)
	layer.add_child(preload("res://scripts/ui/duel_ui.gd").new())
	dungeon_ui = preload("res://scripts/ui/party_dungeon.gd").new()
	layer.add_child(dungeon_ui)
	client.frame_received.connect(_on_frame)
	client.disconnected.connect(_on_disconnected)
	client.error.connect(func(m: String): status.emit(m))

func _process(delta: float) -> void:
	_social_handler.tick_trade(delta)
	client.poll()
	var open := client.is_open()
	if guild_id > 0 and open:
		_social_handler.guild_clock.tick(Time.get_ticks_msec(), _social_handler.guild_notice, send_guild_query)
	if open and not _was_open:
		_was_open = true
		client.notify_connected()
		status.emit("已连接")
		if session_state == SessionState.RECONNECTING:
			if _username.is_empty() or _password.is_empty():
				_session_failed("会话无法恢复，请重新登录")
			else:
				_restoring = true
				login(_username, _password)
		_ping_acc = 0.0
		send_ping()
	elif not open and _was_open:
		_was_open = false
		_clear_ping()
	var now := Time.get_ticks_msec()
	if open and last_rtt_ms >= 0 and now - client.last_pong_ms >= MirClient.PONG_STALE_MS:
		_clear_ping()
	if _session_deadline_ms > 0 and now >= _session_deadline_ms:
		_session_failed("恢复会话超时，请重新登录")
	if session_state == SessionState.BOOTSTRAPPING and _bootstrap_received and not transitioning:
		session_state = SessionState.PLAYING
		_session_deadline_ms = 0
		_restoring = false
		client.game_commands_enabled = true
		status.emit("已进入游戏")
	if open:
		_heartbeat_acc += delta
		if _heartbeat_acc >= GameConfig.HEARTBEAT_SEC:
			_heartbeat_acc = 0.0
			client.send_cmd(Proto.HEARTBEAT, {})
		_ping_acc += delta
		if _ping_acc >= GameConfig.PING_SEC:
			_ping_acc = 0.0
			send_ping()
	else:
		_ping_acc = 0.0

func connect_server(url: String = "") -> void:
	if not static_data_available():
		return
	set_daily_state({})
	set_offline_rewards({})
	session_state = SessionState.LOGGED_OUT
	_username = ""
	_password = ""
	_pending.clear()
	_restoring = false
	_session_deadline_ms = 0
	my_entity_id = 0
	token = ""
	client.game_commands_enabled = false
	_was_open = false
	_clear_ping()
	trade_state.reset()
	story = {}
	quest_state.reset()
	inventory.reset()
	vault_slots.clear()
	vault_npc_id = 0
	latest_attrs.clear()
	offline = false
	if url != "":
		ws_url = url
	status.emit("连接中… %s" % ws_url)
	client.connect_to(ws_url)

func enter_offline() -> void:
	set_daily_state({})
	if not static_data_available():
		return
	trade_state.reset()
	story = {}
	quest_state.reset()
	inventory.reset()
	vault_slots.clear()
	vault_npc_id = 0
	latest_attrs.clear()
	end_session()
	offline = true
	_clear_ping()
	token = ""
	my_entity_id = 1
	friend_state = {}
	marriage_state = {}
	my_name = "预览"
	my_class = 1
	my_pos = Vector2i(16, 16)
	map_id = "lorencia"
	enter_ok.emit(my_entity_id, map_id, my_pos.x, my_pos.y, my_name)

func register_account(username: String, password: String, class_id: int = 1) -> void:
	if not static_data_available():
		return
	_request(Proto.C2S_REGISTER, {"username": username, "password": password, "classId": class_id, "emptyRoster": true},
		func(payload: Variant) -> void:
			var p: Dictionary = payload if payload is Dictionary else {}
			if bool(p.get("ok", false)):
				toast.emit("注册成功，正在登录…")
				login(username, password)
			else:
				toast.emit(str(p.get("msg", "注册失败")))
	)

func login(username: String, password: String) -> void:
	if not static_data_available():
		return
	_username = username
	_password = password
	session_state = SessionState.AUTHENTICATING
	_session_deadline_ms = Time.get_ticks_msec() + 8000
	_request(Proto.C2S_LOGIN, {"username": username, "password": password},
		func(payload: Variant) -> void:
			var p: Dictionary = payload if payload is Dictionary else {}
			if not bool(p.get("ok", false)):
				_session_failed(str(p.get("msg", "登录失败")))
				return
			token = str(p.get("token", ""))
			my_account_id = int(p.get("accountId", 0))
			my_class = int(p.get("class", 1))
			login_ok.emit(token, my_account_id, my_class)
			if _restoring and character_id > 0:
				_enter_game()
			else:
				_restoring = false
				characters("list")
	)

func characters(action: String, payload: Dictionary = {}) -> void:
	if action == "leave" and (offline or token.is_empty()):
		end_session()
		get_tree().change_scene_to_file("res://scenes/boot.tscn")
		return
	var data := payload.duplicate()
	data.merge({"action": action, "token": token}, true)
	_request(Proto.C2S_CHARACTERS, data, func(p: Dictionary) -> void:
		if not p.get("ok", false):
			toast.emit(str(p.get("msg", "操作失败")))
			return
		if action == "leave":
			end_session(true)
		character_id = 0
		_session_deadline_ms = 0
		session_state = SessionState.SELECTING
		roster = p.characters
		grace_seconds = int(p.graceSeconds)
		if action == "leave":
			get_tree().change_scene_to_file("res://scenes/boot.tscn")
		else:
			roster_changed.emit()
	)

func select_character(id: int) -> void:
	if session_state != SessionState.SELECTING:
		return
	if character_id != id: power_history.clear()
	character_id = id
	_enter_game()

func _enter_game() -> void:
	if not static_data_available():
		return
	session_state = SessionState.ENTERING
	_session_deadline_ms = Time.get_ticks_msec() + 8000
	_request(Proto.C2S_ENTER_GAME, {"token": token, "characterId": character_id},
		func(payload: Variant) -> void:
			var p: Dictionary = payload if payload is Dictionary else {}
			if not bool(p.get("ok", false)):
				if _restoring:
					_session_failed(str(p.get("msg", "进图失败")))
				else:
					_session_deadline_ms = 0
					session_state = SessionState.SELECTING
					character_id = 0
					toast.emit(str(p.get("msg", "进图失败")))
				return
			my_entity_id = int(p.get("entityId", 0))
			my_account_id = int(p.characterId)
			quick_phrases = p.get("quickPhrases", ["", "", ""])
			if p.get("emotes", []).size() == 8:
				emotes = p.emotes
			friend_state = {}
			marriage_state = {}
			my_name = str(p.get("name", ""))
			inventory.load_favorites(str(my_account_id), SETTINGS_PATH)
			my_pos = Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
			map_id = str(p.get("mapId", ""))
			if p.has("class"):
				my_class = int(p["class"])
			var remote_version := str(p.get("catalogVersion", ""))
			if not remote_version.is_empty() and remote_version != ServerRules.version:
				refresh_catalog(remote_version)
			session_state = SessionState.BOOTSTRAPPING
			_bootstrap_received = false
			_session_deadline_ms = Time.get_ticks_msec() + 30000
			if _restoring:
				# No LoginUI survives in the world. Rebuild it through the normal
				# map loader; its existing frame queue preserves the AOI bootstrap.
				_apply_map_change({"mapId": map_id, "entityId": my_entity_id, "x": my_pos.x, "y": my_pos.y})
			else:
				enter_ok.emit(my_entity_id, map_id, my_pos.x, my_pos.y, my_name)
	)

signal catalog_changed(version: String)
var _catalog_http: HTTPRequest
var _catalog_wanted := ""

## ws://host:port/ws -> http://host:port/content/catalog.json
static func catalog_url_for(ws: String) -> String:
	var url := ws.strip_edges()
	if url.begins_with("wss://"):
		url = "https://" + url.substr(6)
	elif url.begins_with("ws://"):
		url = "http://" + url.substr(5)
	var scheme_end := url.find("://")
	var path_start := url.find("/", scheme_end + 3 if scheme_end >= 0 else 0)
	if path_start >= 0:
		url = url.substr(0, path_start)
	return url + "/content/catalog.json"

## Fetch the server catalog when EnterGameResult reports a version we lack.
## Gameplay keeps the previous tables until the new body validates.
func refresh_catalog(expected_version: String = "") -> void:
	_catalog_wanted = expected_version
	if _catalog_http == null:
		_catalog_http = HTTPRequest.new()
		_catalog_http.timeout = 10.0
		add_child(_catalog_http)
		_catalog_http.request_completed.connect(_on_catalog_response)
	else:
		_catalog_http.cancel_request()
	var err := _catalog_http.request(catalog_url_for(ws_url))
	if err != OK:
		push_warning("catalog request failed: %s" % error_string(err))

func _on_catalog_response(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		push_warning("catalog fetch failed: result=%d http=%d" % [result, code])
		return
	var text := body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary) or not ServerRules.apply(parsed):
		push_warning("catalog body rejected")
		return
	if not _catalog_wanted.is_empty() and ServerRules.version != _catalog_wanted:
		push_warning("catalog version %s, expected %s" % [ServerRules.version, _catalog_wanted])
	var file := FileAccess.open(ServerRules.CACHE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()
	catalog_changed.emit(ServerRules.version)

## 同一地图场景 + map_data.json；联网以 1050 为准，不在客户端绕过等级/费用检查。
func request_boss_teleport(row: Dictionary) -> void:
	if offline:
		_apply_map_change({"mapId":row.map, "entityId":my_entity_id, "x":row.x, "y":row.y})
		return
	_send_teleport({"mapId":row.map, "bossId":row.id})

func request_teleport(destination: String) -> void:
	if offline:
		var preview := {"mapId": destination, "entityId": my_entity_id}
		var arrival := _offline_teleport_spawn(destination)
		preview["x"] = arrival.x
		preview["y"] = arrival.y
		_apply_map_change(preview)
		return
	_send_teleport({"mapId":destination})

func _send_teleport(request: Dictionary) -> void:
	_request(Proto.C2S_TELEPORT, request, func(payload: Variant) -> void:
		var p: Dictionary = payload if payload is Dictionary else {}
		if not bool(p.get("ok", false)):
			toast.emit("传送失败：%s" % str(p.get("msg", "未知错误")))
	)

## Offline arrival tile: region JSON array spawn, else map_data.json {x,y}; missing → (0,0).
func _offline_teleport_spawn(destination: String) -> Vector2i:
	match destination:
		"calmness":
			var s: Array = preload("res://scripts/game/calmness_region.gd").read_data().spawn
			return Vector2i(int(s[0]), int(s[1]))
		"elbeland":
			var el: Array = preload("res://scripts/game/elbeland_region.gd").read_data().spawn
			return Vector2i(int(el[0]), int(el[1]))
		"darkforest":
			var df: Array = preload("res://scripts/game/darkforest_region.gd").read_data().spawn
			return Vector2i(int(df[0]), int(df[1]))
		"crywolf":
			var cw: Array = preload("res://scripts/game/crywolf_region.gd").read_data().spawn
			return Vector2i(int(cw[0]), int(cw[1]))
		"kanturu":
			var kt: Array = preload("res://scripts/game/kanturu_region.gd").read_data().spawn
			return Vector2i(int(kt[0]), int(kt[1]))
		"kalima":
			var km: Array = preload("res://scripts/game/kalima_region.gd").read_data().spawn
			return Vector2i(int(km[0]), int(km[1]))
		"loren":
			var lr: Array = preload("res://scripts/game/loren_region.gd").read_data().spawn
			return Vector2i(int(lr[0]), int(lr[1]))
		"karutan":
			var kr: Array = preload("res://scripts/game/karutan_region.gd").read_data().spawn
			return Vector2i(int(kr[0]), int(kr[1]))
	var maps: Dictionary = {}
	if StaticGameData.is_ready:
		maps = StaticGameData.table("res://assets/map_data.json").get("maps", {})
	else:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map_data.json"))
		if parsed is Dictionary:
			maps = parsed.get("maps", {})
	var m: Dictionary = maps.get(destination, {})
	var sp: Variant = m.get("spawn", {})
	if sp is Dictionary:
		return Vector2i(int(sp.get("x", 0)), int(sp.get("y", 0)))
	if sp is Array and sp.size() >= 2:
		return Vector2i(int(sp[0]), int(sp[1]))
	return Vector2i(0, 0)

## G1: 发 1052；成功时服务端随后推 1050 换图，这里只处理失败提示。

var transitioning: bool = false
var _transition_frames: Array = []
var _transition_generation: int = 0
const _WorldHandlerScript = preload("res://scripts/net/handlers/world.gd")

func event_enter_payload(event_id: String, npc_id: int) -> Dictionary:
	return _world_handler.event_enter_payload(event_id, npc_id)

func request_event_enter(event_id: String, npc_id: int) -> void:
	_world_handler.request_event_enter(event_id, npc_id)

func apply_event_enter_result(payload: Variant) -> void:
	_world_handler.apply_event_enter_result(payload)

func apply_event_schedule(p: Dictionary) -> void:
	_world_handler.apply_event_schedule(p)

func apply_event_state(p: Dictionary) -> void:
	_world_handler.apply_event_state(p)

func event_name(event_id: String) -> String:
	return _world_handler.event_name(event_id)

## 一行日程文本：开放中/进行中/下次开门倒计时。now_ms 便于测试注入。
static func event_slot_text(row: Dictionary, now_ms: int) -> String:
	return _WorldHandlerScript.event_slot_text(row, now_ms)

static func format_countdown(ms: int) -> String:
	return _WorldHandlerScript.format_countdown(ms)

## HUD 顶部的活动横幅文本；不在副本内为空。
static func event_banner_text(state: Dictionary, now_ms: int) -> String:
	return _WorldHandlerScript.event_banner_text(state, now_ms)

func _apply_map_change(p: Dictionary) -> void:
	await _world_handler.apply_map_change(p)

func _tick_trade(delta: float) -> void:
	_social_handler.tick_trade(delta)

func send_trade_request(target_id: int) -> bool:
	return _social_handler.send_trade_request(target_id)

func send_trade_reply(accept: bool) -> bool:
	return _social_handler.send_trade_reply(accept)

func trade_offer_payload(slots: Array, gold: int) -> Dictionary:
	return _social_handler.trade_offer_payload(slots, gold)

func send_trade_offer(slots: Array, gold: int) -> bool:
	return _social_handler.send_trade_offer(slots, gold)

func send_trade_lock() -> bool:
	return _social_handler.send_trade_lock()

func send_trade_cancel() -> bool:
	return _social_handler.send_trade_cancel()

func quest_id_payload(quest_id: int) -> Dictionary:
	return _social_handler.quest_id_payload(quest_id)

func set_arena_state(data: Dictionary) -> void:
	if data.has("five"):
		arena_five_changed.emit(data.five)
		return
	if data.has("trio"):
		arena_trio_changed.emit(data.trio)
		return
	if data.get("broadcasts") is Array:
		arena_broadcasts.emit(data.broadcasts)
		return
	# Season replies carry no challenge offers or fee quote.
	if data.get("season") is Dictionary:
		arena_season_changed.emit(data.season)
		return
	arena_state = data
	arena_changed.emit(data)

func marriage_action(action: String, target := "") -> void:
	if offline or not client.is_open():
		if action != "info": toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_MARRIAGE, {"action": action, "name": target.strip_edges()})

func friend_action(action: String, target := "", text := "") -> void:
	if offline or not client.is_open():
		if action != "info": toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_FRIEND, {"action": action, "name": target.strip_edges(), "text": text})

func mentor_action(action: String, target := "") -> void:
	if offline or not client.is_open():
		if action != "info": toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_MENTOR, {"action": action, "name": target.strip_edges()})

func mentor_gift(choice: String, serial: int) -> void:
	if offline or not client.is_open():
		toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_MENTOR, {"action":"graduate", "name":choice, "serial":serial})

func mentor_buy(id: int, cost: int, serial: int) -> void:
	if offline or not client.is_open():
		toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_MENTOR, {"action":"buy", "id":id, "cost":cost, "serial":serial})

func request_afk(action: String) -> void:
	if offline or not client.is_open() or client.send_cmd(Proto.C2S_AFK, {"action": action}) < 0:
		if action == "history":
			afk_report.emit({"action": action, "msg": "请连接服务器"})

func query_streak() -> void:
	if offline or not client.is_open():
		streak_changed.emit({"msg": "请连接服务器"})
		return
	client.send_cmd(Proto.C2S_STREAK, {})

func honor_action(action: String, id := 0) -> void:
	if offline or not client.is_open():
		honor_changed.emit({"msg": "请连接服务器"})
		return
	client.send_cmd(Proto.C2S_HONOR, {"action": action, "id": id})

func arena_action(action: String, target := 0) -> void:
	if offline or not client.is_open():
		if action != "info":
			toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_ARENA, {"action": action, "target": target, "fee": int(arena_state.get("fee", 0))})

func dungeon_action(action: String, raid_info := false, couple_info := false, depth := -1) -> void:
	if offline or not client.is_open():
		toast.emit("请连接服务器")
		return
	if depth < 0:
		depth = 0 if action == "info" else int(dungeon_state.get("depth", 0))
	client.send_cmd(Proto.C2S_PARTY_DUNGEON, {"action": action, "depth": depth, "couple": couple_info if action == "info" else dungeon_state.get("couple", false), "raid": raid_info if action == "info" else dungeon_state.get("raid", false), "fee": int(dungeon_state.get("fee", 0)), "check": int(dungeon_state.get("check", 0))})

func set_dungeon_state(data: Dictionary) -> void:
	dungeon_state = data
	dungeon_changed.emit(data)

func pass_action(action := "info", tier := 0, track := "") -> void:
	if offline or not client.is_open():
		if action != "info": toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_PASS, {"action":action, "season":int(season_pass.get("season", 0)), "tier":tier, "track":track})

func journey_action(action := "info", id := 0) -> void:
	if offline or not client.is_open():
		if id: toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_JOURNEY, {"action":action, "id":id, "start":int(journey.get("start", 0))})

func sevenday_action(id := 0) -> void:
	if offline or not client.is_open():
		if id: toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_SEVENDAY, {"action": "claim" if id else "info", "id": id})

func request_pricewatch(action := "info", id := 0, price := 0) -> void:
	if not offline and client.is_open():
		client.send_cmd(Proto.C2S_PRICEWATCH, {"action":action, "id":id, "price":price})

func request_blackmarket(action := "info", day := 0, id := 0, price := 0, bought := 0) -> void:
	if not offline and client.is_open():
		client.send_cmd(Proto.C2S_BLACKMARKET, {"action":action, "day":day, "id":id, "price":price, "bought":bought})

func request_hunter(action := "info", id := 0, week := 0, bought := 0) -> void:
	if not offline and client.is_open():
		client.send_cmd(Proto.C2S_HUNTER, {"action":action, "id":id, "week":week, "bought":bought})

func request_pvp(board: String, action := "info", id := 0, target := "", gold := 0) -> void:
	if not offline and client.is_open():
		client.send_cmd(Proto.C2S_PVP, {"board":board, "action":action, "id":id, "target":target, "gold":gold})

func request_bounty(action := "info", id := 0) -> void:
	if not offline and client.is_open():
		client.send_cmd(Proto.C2S_BOUNTY, {"action":action, "id":id, "date":bounty.get("date", ""), "refresh":bounty.get("refresh", 0)})

func settle_story_scene(id: int) -> void:
	if not offline and client.is_open():
		client.send_cmd(Proto.C2S_STORY, {"action":"scene", "id":id})

func request_story(id := 0, choice := 0) -> void:
	if not offline and client.is_open():
		client.send_cmd(Proto.C2S_STORY, {"action":"claim" if id else "info", "id":id, "choice":choice})

func feed_gear_codex(id: int, target: int) -> void:
	if offline or not client.is_open():
		toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_GEAR_CODEX, {"id":id, "target":target})

func bind_card(id: int, target: int) -> void:
	if offline or not client.is_open():
		toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_CARD_ALBUM, {"id":id, "target":target})

func request_codex() -> void:
	if not offline and client.is_open():
		client.send_cmd(Proto.C2S_CODEX, {})

func fashion_action(action := "info", week := "", costume := 0, entry := 0, page := 0) -> void:
	if offline or not client.is_open():
		if action == "season":
			fashion_season_changed.emit({"season":{"msg":"连接服务器后查看榜单"}})
		else:
			fashion_changed.emit({"msg":"连接服务器后参加时装秀"})
		return
	client.send_cmd(Proto.C2S_FASHION, {"action":action, "week":week, "costume":costume, "entry":entry, "page":page})

func wardrobe_action(action := "info", id := 0) -> void:
	if offline or not client.is_open():
		if action != "info": toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_WARDROBE, {"action":action, "id":id})

func buy_achievement(id: int) -> void:
	if offline or not client.is_open():
		toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_ACHIEVEMENT, {"action":"buy", "id":id})

func claim_all_achievements() -> void:
	if offline or not client.is_open():
		toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_ACHIEVEMENT, {"action":"claim_all"})

func achievement_action(id := -1) -> void:
	if offline or not client.is_open():
		if id >= 0: toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_ACHIEVEMENT, {"action": "info"} if id < 0 else {"action": "equip", "id": id})

func daily_ready() -> bool:
	return daily_state.get("claimable", false) or season_pass.get("claimable", false) or sevenday.get("claimable", false) or not offline_rewards.is_empty()

func housing_action(action: String, id: int, peer: String) -> void:
	if offline or not client.is_open():
		housing_changed.emit({"msg": "连接服务器后查看住宅"})
		return
	client.send_cmd(Proto.C2S_HOUSING, {"action": action, "id": id, "peer": peer})

func farm_action(action: String, peer: String, plot: int, seed: int) -> void:
	if offline or not client.is_open():
		farm_changed.emit({"msg": "连接服务器后查看家园"})
		return
	client.send_cmd(Proto.C2S_FARM, {"action": action, "peer": peer, "plot": plot, "seed": seed})

func craft_action(action: String, id := 0) -> void:
	if not offline:
		client.send_cmd(Proto.C2S_CRAFT, {"action": action, "id": id})

func commission_action(action: String, id := 0, recipe := 0, count := 0, reward := 0, expires := 0) -> void:
	if not offline:
		client.send_cmd(Proto.C2S_COMMISSION, {"action": action, "id": id, "recipe": recipe, "count": count, "reward": reward, "expires": expires})

func query_weekly() -> void:
	if not offline:
		client.send_cmd(Proto.C2S_WEEKLY, {})

func mining_action(action: String, id := 0, count := 0) -> void:
	if not offline:
		var payload := {"action": action, "id": id}
		if count > 0: payload["count"] = count
		client.send_cmd(Proto.C2S_MINING, payload)

func fishing_action(action: String, species := 0) -> void:
	if not offline:
		client.send_cmd(Proto.C2S_FISHING, {"action": action, "species": species})

func journal_action(action: String, state: Dictionary = {}, slot := 0, target := 0) -> void:
	if not offline:
		client.send_cmd(Proto.C2S_JOURNAL, {"action": action, "day": state.get("day", ""), "rolls": state.get("rolls", 0), "slot": slot, "target": target})

func escort_action(action: String) -> void:
	if not offline:
		client.send_cmd(Proto.C2S_ESCORT, {"action": action})

func treasure_action(action: String) -> void:
	if not offline:
		client.send_cmd(Proto.C2S_TREASURE, {"action": action})

func request_raid_season() -> void:
	if offline or not client.is_open():
		raid_season_changed.emit({"season":{"msg":"连接服务器后可查看团本赛季榜"}})
		return
	client.send_cmd(Proto.C2S_PARTY_DUNGEON, {"action":"season"})

func request_dungeonspeed() -> void:
	if offline or not client.is_open():
		dungeonspeed_changed.emit({"msg":"连接服务器后可查看副本竞速榜"})
		return
	client.send_cmd(Proto.C2S_DUNGEONSPEED, {})

func request_bossrush() -> void:
	if offline or not client.is_open():
		bossrush_changed.emit({"msg":"连接服务器后可查看首领竞速榜"})
		return
	client.send_cmd(Proto.C2S_BOSSRUSH, {})

func seasonboss_action(month := "", used := 0) -> void:
	if offline or not client.is_open():
		seasonboss_changed.emit({"msg":"连接服务器后可挑战赛季首领"})
		return
	client.send_cmd(Proto.C2S_SEASONBOSS, {"action":"info" if month.is_empty() else "strike", "month":month, "used":used})

func worldraid_action(week := "", used := 0) -> void:
	if offline or not client.is_open():
		worldraid_changed.emit({"msg":"连接服务器后可挑战世界首领"})
		return
	client.send_cmd(Proto.C2S_WORLDRAID, {"action":"info" if week.is_empty() else "strike", "week":week, "used":used})

func blessing_action(day := "", used := 0) -> void:
	if offline or not client.is_open():
		blessing_changed.emit({"msg":"连接服务器后可浇灌祝福之树"})
		return
	client.send_cmd(Proto.C2S_BLESSING, {"action":"info" if day.is_empty() else "water", "day":day, "used":used})

func totem_action(id := 0, level := 0, cost := 0) -> void:
	if offline or not client.is_open():
		totem_changed.emit({"msg":"连接服务器后可收集图腾"})
		return
	var action := "info" if not id else ("upgrade" if level else "collect")
	client.send_cmd(Proto.C2S_TOTEM, {"action":action, "id":id, "level":level, "cost":cost})

func runeword_action(action := "info", gear := {}, rune := "", cost := 0) -> void:
	if offline or not client.is_open():
		runeword_changed.emit({"msg":"连接服务器后可刻印符文"})
		return
	client.send_cmd(Proto.C2S_RUNEWORD, {"action":action, "slot":gear.get("slot", ""), "token":gear.get("token", ""), "rune":rune, "cost":cost})

func artifact_action(action := "info", state := {}) -> void:
	if offline or not client.is_open():
		artifact_changed.emit({"msg":"连接服务器后可锻造神器"})
		return
	client.send_cmd(Proto.C2S_ARTIFACT, {"action":action, "stars":state.get("stars", 0), "cost":state.get("cost", 0)})

func caravan_action(action := "info", state := {}, row := {}) -> void:
	if offline or not client.is_open():
		caravan_changed.emit({"msg":"连接服务器后查看商队行情"})
		return
	client.send_cmd(Proto.C2S_CARAVAN, {"action":action, "map":state.get("map", ""), "day":state.get("day", ""), "id":row.get("id", ""), "price":row.get(action, 0), "held":row.get("held", 0)})

func wanted_action(page: int, row := {}, step := 0) -> void:
	if offline or not client.is_open():
		wanted_changed.emit({"msg":"连接服务器后查看通缉令"})
		return
	client.send_cmd(Proto.C2S_WANTED, {"action":"info" if row.is_empty() else "fund", "page":page, "target":row.get("id", 0), "rev":row.get("rev", 0), "step":step})

func heist_action(action: String, state := {}) -> void:
	if offline or not client.is_open():
		if action == "season":
			vault_season_changed.emit({"season":{"msg":"连接服务器后查看榜单"}})
		else:
			heist_changed.emit({"msg":"连接服务器后潜入金库"})
		return
	client.send_cmd(Proto.C2S_HEIST, {"action":action, "day":state.get("day", ""), "played":state.get("played", 0), "step":state.get("step", 0)})

func dice_action(action: String, day := "", round_no := 0, wager := 0) -> void:
	if offline or not client.is_open():
		if action == "season":
			dice_season_changed.emit({"season":{"msg":"连接服务器后查看榜单"}})
		else:
			dice_changed.emit({"msg":"连接服务器后参加骰子对局"})
		return
	client.send_cmd(Proto.C2S_DICE, {"action":action, "day":day, "round":round_no, "wager":wager})

func quiz_action(action: String, day: String, index: int, choice: int) -> void:
	if offline or not client.is_open():
		if action == "season":
			quiz_season_changed.emit({"season":{"msg":"连接服务器后查看榜单"}})
		else:
			quiz_changed.emit({"msg": "连接服务器后参加答题"})
		return
	client.send_cmd(Proto.C2S_QUIZ, {"action":action, "day":day, "index":index, "choice":choice})

func skill_preset_action(action: String, slot := 0, bar := []) -> void:
	if offline or not client.is_open():
		skill_preset_changed.emit({"msg": "请连接服务器后使用技能栏预设"})
		return
	client.send_cmd(Proto.C2S_SKILL_PRESET, {"action": action, "slot": slot, "bar": bar})

func preset_action(action: String, slot := 0, new_name := "") -> void:
	if offline or not client.is_open():
		preset_changed.emit({"msg": "请连接服务器后使用装备预设"})
		return
	client.send_cmd(Proto.C2S_PRESET, {"action": action, "slot": slot, "name": new_name})

func trust_action(action: String, mask := 0, fee := 0) -> void:
	if offline or not client.is_open():
		if action == "season":
			trust_season_changed.emit({"season": {"msg": "请连接服务器后查看托管赛季"}})
		else:
			trust_changed.emit({"msg": "请连接服务器后设置托管"})
		return
	client.send_cmd(Proto.C2S_TRUST, {"action": action, "mask": mask, "fee": fee})

func wall_action(action: String, text := "", id := 0) -> void:
	if offline or not client.is_open():
		if action == "season":
			wall_season_changed.emit({"season":{"msg":"连接服务器后查看榜单"}})
		else:
			wall_changed.emit({"msg":"请连接服务器"})
		return
	client.send_cmd(Proto.C2S_WALL, {"action":action, "text":text, "id":id})

func wheel_action(action: String, used := 0, fee := 0) -> void:
	if offline or not client.is_open():
		if action == "season":
			wheel_season_changed.emit({"season":{"msg":"连接服务器后查看榜单"}})
		else:
			wheel_changed.emit({"msg":"请连接服务器"})
		return
	client.send_cmd(Proto.C2S_WHEEL, {"action":action, "used":used, "fee":fee})

func sweep_action(action: String, kind := "", fee := 0, id := 0) -> void:
	if offline or not client.is_open():
		sweep_changed.emit({"rows": [], "msg": "连接服务器后查看奖励"})
		return
	client.send_cmd(Proto.C2S_SWEEP, {"action": action, "kind": kind, "fee": fee, "id": id})

func secret_action(action: String, tier := 0) -> void:
	if not offline and client.is_open():
		client.send_cmd(Proto.C2S_SECRET, {"action":action, "tier":tier})
	elif action == "season":
		realm_season_changed.emit({"season":{"msg":"连接服务器后查看榜单"}})
	elif action != "info":
		toast.emit("请连接服务器")

func duel_action(action: String, target: int, token := 0, gold := 0) -> void:
	if offline or not client.is_open():
		toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_DUEL, {"action": action, "target": target, "token": token, "gold": gold})

func trial_action(action: String) -> void:
	if offline or not client.is_open():
		if action == "season":
			trial_season_changed.emit({"season":{"msg":"连接服务器后查看榜单"}})
		elif action != "info":
			toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_TRIAL, {"action": action})

func tower_action(action: String, tpl := 0) -> void:
	if offline or not client.is_open():
		if action != "info":
			toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_TOWER, {"action": action, "tpl": tpl, "fee": int(tower_state.get("fee", 0))})

func send_rank_query() -> bool:
	return _social_handler.send_rank_query()

func request_packet_season() -> void:
	if not send_packet({"action":"season"}):
		packet_season_changed.emit({"season":{"msg":"连接服务器后查看榜单"}})

func send_packet(request: Dictionary) -> bool:
	return _social_handler.send_chat_cmd(Proto.C2S_RED_PACKET, request)

func send_market(request: Dictionary) -> int:
	if offline or not client.is_open():
		return -1
	return client.send_cmd(Proto.C2S_MARKET, request)

func send_mail_list() -> bool:
	return _social_handler.send_mail_list()

func send_mail_claim(mail_id: int, action: String = "") -> bool:
	return _social_handler.send_mail_claim(mail_id, action)

func send_guild_pin(gid: int, action: String, id := 0, text := "", target := 0) -> bool:
	return _social_handler.send_guild_pin(gid, action, id, text, target)

func send_guild_op(payload: Dictionary) -> bool:
	return _social_handler.send_guild_op(payload)

func send_guild_bid(gid: int, lot: int, price: int) -> bool:
	return _social_handler.send_guild_bid(gid, lot, price)

func send_guild_feast(gid: int, day: String, action: String) -> bool:
	return _social_handler.send_guild_feast(gid, day, action)

func send_guild_capture(gid: int, day: String, node: int, attempt: int) -> bool:
	return _social_handler.send_guild_capture(gid, day, node, attempt)

func send_guild_raid(gid: int, day: String, hit: int) -> bool:
	return _social_handler.send_guild_raid(gid, day, hit)

func send_guild_shop(gid: int, action: String, id: int) -> bool:
	return _social_handler.send_guild_shop(gid, action, id)

func send_guild_donate(gold: int) -> bool:
	return _social_handler.send_guild_donate(gold)

func send_war(action: String) -> void:
	if not offline and client.is_open():
		client.send_cmd(Proto.C2S_GUILD_WAR, {"action": action})
	elif action == "season":
		siege_season_changed.emit({"season":{"msg":"连接服务器后可查看赛季榜"}})

func send_guild_query(recruit := "", guild := 0) -> bool:
	return _social_handler.send_guild_query(recruit, guild)

func send_guild_create(guild_name: String) -> bool:
	return _social_handler.send_guild_create(guild_name)

func send_guild_invite(target_id: int) -> bool:
	return _social_handler.send_guild_invite(target_id)

func send_guild_reply(from_id: int, accept: bool) -> bool:
	return _social_handler.send_guild_reply(from_id, accept)

func send_guild_leave() -> bool:
	return _social_handler.send_guild_leave()

func send_guild_transfer(target_account_id: int) -> bool:
	return _social_handler.send_guild_transfer(target_account_id)

func send_guild_disband() -> bool:
	return _social_handler.send_guild_disband()

func send_chat(channel: String, text: String) -> bool:
	return _social_handler.send_chat(channel, text)

func send_quest_accept(quest_id: int) -> bool:
	return _social_handler.send_quest_accept(quest_id)

func send_quest_complete(quest_id: int) -> bool:
	return _social_handler.send_quest_complete(quest_id)

func send_move(path: Array) -> void:
	_combat_handler.send_move(path)

func send_attack(target_id: int, skill_id: int) -> bool:
	return _combat_handler.send_attack(target_id, skill_id)

func send_pick_up(drop_id: int, automatic := false) -> bool:
	return _combat_handler.send_pick_up(drop_id, automatic)

func activate_bag_slot(slot: int) -> void:
	_inventory_handler.activate_bag_slot(slot)

func send_use_item(tpl_id: int) -> void:
	if is_petrified():
		return
	_inventory_handler.send_use_item(tpl_id)

func send_discard(slot: int, count: int) -> void:
	if inventory.locked(inventory.bag.get(slot, {})):
		toast.emit("收藏已锁定，请先解锁")
		return
	_inventory_handler.send_inventory_cmd(Proto.C2S_DISCARD_ITEM, {"slot": slot, "count": count})

func set_daily_state(state: Dictionary) -> void:
	if state.is_empty():
		map_event = {}
		map_event_changed.emit()
		invasion = {}
		invasion_changed.emit()
		blackmarket = {}
		blackmarket_changed.emit()
		hunter = {}
		hunter_changed.emit()
		bounty = {}
		bounty_changed.emit()
	daily_state = state
	# Anchor on receipt, not when the panel is opened. Older servers omit resetIn.
	var remaining := int(state.get("resetIn", 86400 - (int(Time.get_unix_time_from_system()) + 28800) % 86400))
	daily_reset_ms = Time.get_ticks_msec() + remaining * 1000
	boost_end_ms = Time.get_ticks_msec() + int(state.get("festival", {}).get("boostSeconds", 0)) * 1000
	daily_changed.emit()

func claim_daily(kind: String, id: int, bought := -1) -> void:
	var request := {"date": daily_state.get("date", ""), "kind": kind, "id": id}
	if bought >= 0: request.bought = bought
	_inventory_handler.send_inventory_cmd(Proto.C2S_DAILY_CLAIM, request)

func set_offline_rewards(summary: Dictionary) -> void:
	offline_popup_pending = int(summary.get("minutes", 0)) > 0
	offline_rewards = summary if offline_popup_pending else {}
	offline_rewards_changed.emit()

func claim_offline_rewards() -> void:
	_inventory_handler.send_inventory_cmd(Proto.C2S_OFFLINE_CLAIM, {})

signal gem_result(payload: Dictionary)

func send_gem(payload: Dictionary) -> void:
	_inventory_handler.send_inventory_cmd(Proto.C2S_GEM, payload)

signal rune_result(payload: Dictionary)

func send_rune(payload: Dictionary) -> void:
	_inventory_handler.send_inventory_cmd(Proto.C2S_RUNE, payload)

signal salvage_result(payload: Dictionary)

func send_salvage(payload: Dictionary) -> void:
	_inventory_handler.send_inventory_cmd(Proto.C2S_SALVAGE, payload)

func save_loot_rules(target: int, filter: int, skip_potions: bool) -> void:
	_inventory_handler.send_inventory_cmd(Proto.C2S_GEAR_SCORE, {"action": "loot", "loot": {
		"target": target, "filter": filter, "skipPotions": skip_potions}})

func send_gear_score(action: String) -> void:
	_inventory_handler.send_inventory_cmd(Proto.C2S_GEAR_SCORE, {"action": action})

func toggle_favorite(id: int) -> void:
	var next: Array = inventory.favorites.duplicate()
	if id in next:
		next.erase(id)
	else:
		next.append(id)
	if not offline and not save_setting("bag_favorites", str(my_account_id), next):
		toast.emit("收藏保存失败")
		return
	inventory.favorites = next
	inventory.changed.emit()
	toast.emit("已锁定同款物品" if id in next else "已解除同款锁定")

func send_batch(slots: Array, blue: bool, selling := false) -> void:
	if slots.is_empty():
		return
	var quality := "white_blue" if blue else "white"
	if inventory.bag_token.is_empty():
		if not offline or selling or not inventory.favorites.is_empty():
			toast.emit("服务器暂不支持安全批量操作")
			return
		_inventory_handler.send_inventory_cmd(Proto.C2S_RECYCLE, {"quality": quality})
		return
	_inventory_handler.send_inventory_cmd(Proto.C2S_RECYCLE, {"quality": "sell" if selling else "pick_" + quality, "slots": slots, "token": inventory.bag_token, "npcId": shop_npc_id if selling else 0})

func send_expand_bag() -> void:
	_inventory_handler.send_inventory_cmd(Proto.C2S_EXPAND_BAG, {})

func send_unequip(slot: String) -> void:
	_inventory_handler.send_unequip(slot)

func shop_buy_payload(shop_id: int, tpl_id: int, count: int) -> Dictionary:
	return _inventory_handler.shop_buy_payload(shop_id, tpl_id, count)

func shop_sell_payload(bag_slot: int, count: int) -> Dictionary:
	return _inventory_handler.shop_sell_payload(bag_slot, count)

func send_shop_buy(shop_id: int, tpl_id: int, count: int, expected := 0) -> bool:
	return _inventory_handler.send_shop_buy(shop_id, tpl_id, count, expected)

func send_shop_sell(bag_slot: int, count: int, expected := 0) -> bool:
	if inventory.locked(inventory.bag.get(bag_slot, {})):
		toast.emit("收藏已锁定，请先解锁")
		return false
	return _inventory_handler.send_shop_sell(bag_slot, count, expected)

func add_stat_payload(stat: String) -> Dictionary:
	return _inventory_handler.add_stat_payload(stat)

func request_merc(action: String, tier: int, fee: int) -> void:
	if offline or not client.is_open():
		toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_MERC, {"action": action, "tier": tier, "fee": fee})

func request_class_advance(tier: int) -> void:
	if offline or not client.is_open():
		toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_CLASS_ADVANCE, {"tier": tier})

func request_rebirth(quote: Dictionary) -> void:
	if offline or not client.is_open():
		toast.emit("请连接服务器")
		return
	client.send_cmd(Proto.C2S_REBIRTH, quote)

func request_add_stat(stat: String) -> bool:
	return _inventory_handler.request_add_stat(stat)

func apply_add_stat_result(payload: Dictionary) -> void:
	_inventory_handler.apply_add_stat_result(payload)

func vault_req_payload(npc_id: int, slot: int = 0) -> Dictionary:
	return _inventory_handler.vault_req_payload(npc_id, slot)

func request_warehouse(action: String, amount: int) -> bool:
	return _inventory_handler.send_vault_cmd(Proto.C2S_WAREHOUSE, {"npcId": vault_npc_id, "action": action, "amount": amount})

func request_vault_open(npc_id: int) -> bool:
	return _inventory_handler.request_vault_open(npc_id)

func request_vault_put(slot: int) -> bool:
	return _inventory_handler.request_vault_put(slot)

func request_vault_take(slot: int) -> bool:
	return _inventory_handler.request_vault_take(slot)

func apply_vault_sync(payload: Dictionary) -> void:
	_inventory_handler.apply_vault_sync(payload)

func party_invite_payload(target_id: int) -> Dictionary:
	return _social_handler.party_invite_payload(target_id)

func party_reply_payload(from_id: int, accept: bool) -> Dictionary:
	return _social_handler.party_reply_payload(from_id, accept)

func party_kick_payload(target_account_id: int) -> Dictionary:
	return _social_handler.party_kick_payload(target_account_id)

func pk_mode_payload(on: bool) -> Dictionary:
	return _social_handler.pk_mode_payload(on)

func request_party_invite(target_id: int) -> bool:
	return _social_handler.request_party_invite(target_id)

func request_party_reply(accept: bool) -> bool:
	return _social_handler.request_party_reply(accept)

func request_loot(payload: Dictionary) -> bool:
	return _social_handler.send_party_cmd(Proto.C2S_PARTY_LOOT, payload)

func request_lfg(payload: Dictionary) -> bool:
	return _social_handler.send_party_cmd(Proto.C2S_LFG, payload)

func request_follow(enabled: bool) -> bool:
	return _social_handler.send_party_cmd(Proto.C2S_FOLLOW, {"enabled": enabled})

func request_party_leave() -> bool:
	return _social_handler.request_party_leave()

func request_party_kick(target_account_id: int) -> bool:
	return _social_handler.request_party_kick(target_account_id)

func request_pk_mode(on: bool) -> bool:
	return _social_handler.request_pk_mode(on)

func chat_payload(channel: String, text: String) -> Dictionary:
	return _social_handler.chat_payload(channel, text)

func chat_rune_count(text: String) -> int:
	return _social_handler.chat_rune_count(text)

func request_chat(channel: String, text: String) -> bool:
	return _social_handler.request_chat(channel, text)

func save_phrase(slot: int, text: String) -> bool:
	return _social_handler.request_chat("phrase", text, slot)

func apply_chat_msg(payload: Dictionary) -> void:
	_social_handler.apply_chat_msg(payload)

func apply_sys_notice(payload: Dictionary) -> void:
	_social_handler.apply_sys_notice(payload)

func push_system_chat(text: String, kind: String = "system") -> void:
	_social_handler.push_system_chat(text, kind)

func _clear_chat_state() -> void:
	_social_handler.clear_chat_state()

func apply_party_invite(payload: Dictionary) -> void:
	_social_handler.apply_party_invite(payload)

func apply_party_sync(payload: Dictionary) -> void:
	_social_handler.apply_party_sync(payload)

func apply_party_result(payload: Dictionary) -> void:
	_social_handler.apply_party_result(payload)

func apply_pk_state(payload: Dictionary) -> void:
	_social_handler.apply_pk_state(payload)

func skill_level(skill_id: int) -> int:
	return _combat_handler.skill_level(skill_id)

func skill_learned(skill_id: int) -> bool:
	return _combat_handler.skill_learned(skill_id)

func can_learn_class_skill(skill_id: int) -> bool:
	# Gold affects payment, not discovery. Caller enumerates the current class kit.
	return not skill_learned(skill_id) and level >= ServerRules.skill_req_level(skill_id)

func skill_exp(skill_id: int) -> int:
	return _combat_handler.skill_exp(skill_id)

func send_learn_skill(skill_id: int, level: int, variant := 0) -> bool:
	return _combat_handler.send_learn_skill(skill_id, level, variant)

func apply_skill_level_up(payload: Dictionary) -> void:
	_combat_handler.apply_skill_level_up(payload)

func _clear_skill_levels() -> void:
	skills_synced = false
	skill_notices_seen.clear()
	_combat_handler.clear_skill_levels()

func enhance_payload(item_slot: int, jewel_slot: int, use_charm := false) -> Dictionary:
	return _inventory_handler.enhance_payload(item_slot, jewel_slot, use_charm)

func unsocket_payload(item_slot: int, jewel_slot: int, socket: int = 0) -> Dictionary:
	return _inventory_handler.unsocket_payload(item_slot, jewel_slot, socket)

func chaos_payload(npc_id: int, slots: Array) -> Dictionary:
	return _inventory_handler.chaos_payload(npc_id, slots)

func send_inherit(payload: Dictionary) -> bool:
	return _inventory_handler.send_gear_cmd(Proto.C2S_INHERIT, payload)

func send_attune(payload: Dictionary) -> bool:
	return _inventory_handler.send_gear_cmd(Proto.C2S_ATTUNE, payload)

func send_reforge(payload: Dictionary) -> bool:
	return _inventory_handler.send_gear_cmd(Proto.C2S_REFORGE, payload)

func send_enhance(item_slot: int, jewel_slot: int, use_charm := false) -> bool:
	return _inventory_handler.send_enhance(item_slot, jewel_slot, use_charm)

func send_unsocket(item_slot: int, jewel_slot: int, socket: int = 0) -> bool:
	return _inventory_handler.send_unsocket(item_slot, jewel_slot, socket)

func send_chaos(npc_id: int, slots: Array) -> bool:
	return _inventory_handler.send_chaos(npc_id, slots)

func send_dye(slot: String, color: Color) -> bool:
	return _inventory_handler.send_dye(slot, color)

func gear_result(cmd: int, payload: Dictionary) -> void:
	_inventory_handler.gear_result(cmd, payload)

func _request(cmd: int, payload: Dictionary, on_ok: Callable) -> void:
	if cmd not in [Proto.C2S_LOGIN, Proto.C2S_REGISTER, Proto.C2S_ENTER_GAME, Proto.C2S_CHARACTERS] and not client.game_commands_enabled:
		toast.emit("会话未就绪，正在恢复连接")
		return
	if not client.is_open():
		toast.emit("未连接服务器")
		return
	var seq := client.send_cmd(cmd, payload)
	if seq < 0:
		return
	var expect_cmd := int(_REQUEST_RESULT_CMD.get(cmd, 0))
	var generation := _session_generation
	var timer := get_tree().create_timer(8.0)
	timer.timeout.connect(func() -> void:
		if not _pending.has(seq):
			return
		var entry: Dictionary = _pending[seq]
		if int(entry.get("generation", 0)) != generation:
			_pending.erase(seq)
			return
		_pending.erase(seq)
		toast.emit("请求超时")
	)
	_pending[seq] = {"cb": on_ok, "expect_cmd": expect_cmd, "generation": generation}

func can_send_ping() -> bool:
	if offline:
		return false
	if client == null:
		return false
	if not client.is_open():
		return false
	if client.is_reconnecting():
		return false
	return true

## Send one C2S_PING with Time.get_ticks_msec(). Returns seq, or -1 if not sent.
func send_ping() -> int:
	if not can_send_ping():
		return -1
	ping_send_count += 1
	return client.send_cmd(Proto.C2S_PING, Time.get_ticks_msec())

func apply_pong(sent_ms: int) -> void:
	var rtt := Time.get_ticks_msec() - sent_ms
	if rtt < 0:
		rtt = 0
	client.last_pong_ms = Time.get_ticks_msec()
	last_rtt_ms = rtt
	ping_updated.emit(rtt)

func _clear_ping() -> void:
	last_rtt_ms = -1
	ping_updated.emit(-1)

func _on_frame(cmd: int, seq: int, payload: Variant) -> void:
	if cmd == Proto.S2C_PONG:
		apply_pong(int(payload))
		return
	if cmd == Proto.S2C_CONTENT_CHANGED:
		if payload is Dictionary:
			var v := str(payload.get("version", ""))
			if not v.is_empty() and v != ServerRules.version:
				refresh_catalog(v)
		return
	if cmd == Proto.S2C_AOI_SPAWN and session_state == SessionState.BOOTSTRAPPING:
		_bootstrap_received = true
	# Reply for our request: require matching expected cmd and live session generation.
	if _pending.has(seq):
		var entry: Dictionary = _pending[seq]
		if int(entry.get("generation", 0)) != _session_generation:
			_pending.erase(seq)
		elif int(entry.get("expect_cmd", 0)) != 0 and cmd != int(entry.get("expect_cmd", 0)):
			pass # keep pending; fall through so a same-seq push still dispatches
		else:
			_pending.erase(seq)
			var cb: Callable = entry.get("cb", Callable())
			if cb.is_valid():
				cb.call(payload)
			return
	if transitioning:
		_transition_frames.append([cmd, seq, payload.duplicate(true) if payload is Dictionary or payload is Array else payload])
		return
	_dispatch_frame(cmd, seq, payload)

func _dispatch_frame(cmd: int, _seq: int, payload: Variant) -> void:
	var handler: Callable = _frame_handlers.get(cmd, Callable())
	if handler.is_valid():
		handler.call(cmd, _seq, payload)

func _apply_vitals(p: Dictionary) -> void:
	_combat_handler.apply_vitals(p)

func end_session(keep_connection := false) -> void:
	power_history.clear()
	trial_state = {}
	trial_changed.emit({})
	secret_state = {}
	secret_changed.emit(secret_state)
	wardrobe = {}
	character_id = 0
	my_account_id = 0
	my_name = ""
	guild_id = 0
	guild_leader_id = 0
	guild_incoming = {}
	friend_state = {}
	marriage_state = {}
	war_state = {}
	roster = []
	client.game_commands_enabled = false
	journey = {}
	journey_seen = 0
	journey_changed.emit()
	season_pass = {}
	pass_changed.emit()
	sevenday = {}
	sevenday_changed.emit()
	achievements = {}
	achievements_changed.emit(achievements)
	set_dungeon_state({})
	set_arena_state({})
	tower_state = {}
	tower_changed.emit(tower_state)
	set_daily_state({})
	set_offline_rewards({})
	mounts = {}
	sprites = {}
	if not keep_connection:
		client.close()
		token = ""
		_username = ""
		_password = ""
	_pending.clear()
	my_entity_id = 0
	_restoring = false
	_session_deadline_ms = 0
	session_state = SessionState.LOGGED_OUT
	_clear_ping()
	trade_state.reset()
	story = {}
	quest_state.reset()
	inventory.reset()
	vault_slots.clear()
	vault_npc_id = 0
	latest_attrs.clear()
	boss_alert_ids.clear()
	boss_warning_sec = 0
	boss_schedule.clear()
	boss_contest.clear()
	boss_contest_changed.emit()
	timed_rows.clear()
	timed_changed.emit()
	event_schedule.clear()
	event_state.clear()
	_clear_party_pk_state()
	_clear_chat_state()
	_clear_skill_levels()
	_session_generation += 1
	hp = 100
	max_hp = 100
	mp = 100
	max_mp = 100
	level = 1
	exp = 0
	free_points = 0
	stat_str = 0
	stat_agi = 0
	stat_vit = 0
	stat_ene = 0
	stat_points_changed.emit()
	# Invalidate any in-flight map transition so its awaits cannot overwrite boot.
	_transition_generation += 1
	transitioning = false
	_transition_frames.clear()

func _session_failed(message: String) -> void:
	end_session()
	get_tree().change_scene_to_file("res://scenes/boot.tscn")
	# Deliver after the new LoginUI has subscribed.
	get_tree().process_frame.connect(func() -> void: toast.emit(message), CONNECT_ONE_SHOT)

func _clear_party_pk_state() -> void:
	if lfg_ui: lfg_ui.hide()
	_social_handler.clear_party_pk_state()

func _on_disconnected() -> void:
	duel_changed.emit({})
	trial_state = {}
	trial_changed.emit({})
	secret_state = {}
	secret_changed.emit(secret_state)
	wardrobe = {}
	wardrobe_changed.emit()
	journey = {}
	journey_seen = 0
	journey_changed.emit()
	season_pass = {}
	pass_changed.emit()
	sevenday = {}
	sevenday_changed.emit()
	achievements = {}
	achievements_changed.emit(achievements)
	set_dungeon_state({})
	set_arena_state({})
	tower_state = {}
	tower_changed.emit(tower_state)
	set_daily_state({})
	set_offline_rewards({})
	mounts = {}
	sprites = {}
	_clear_party_pk_state()
	event_state.clear()
	var had_session := session_state != SessionState.LOGGED_OUT
	my_entity_id = 0
	token = ""
	_pending.clear()
	_bootstrap_received = false
	client.game_commands_enabled = false
	if had_session and StaticGameData.is_ready:
		session_state = SessionState.RECONNECTING
		if _session_deadline_ms == 0:
			_session_deadline_ms = Time.get_ticks_msec() + 45000
	# A failed initial connection has no trade to report.  Reset silently so the
	# autoloaded trade overlay cannot turn the login screen into a trade result.
	var had_trade: bool = trade_state.open or not trade_state.incoming.is_empty() or trade_state.outgoing_seconds > 0.0
	if had_session and (trade_state.partner_id > 0 or not trade_state.mine.is_empty() or not trade_state.theirs.is_empty()):
		had_trade = true
	trade_state.reset()
	if had_trade:
		trade_state.apply_result({"msg": "连接断开；交易已关闭，请重连核对服务器背包"})
	inventory.reset()
	vault_slots.clear()
	story = {}
	quest_state.reset()
	latest_attrs.clear()
	status.emit("连接已断开")
	toast.emit("连接已断开，正在恢复会话，请稍候…")
	_was_open = false
	_clear_ping()
