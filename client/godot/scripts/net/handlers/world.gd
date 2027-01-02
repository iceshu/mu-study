## World / map / AOI / event S2C handlers + map transition.
extends RefCounted
var app: Node

func _init(owner: Node) -> void:
	app = owner

const EVENT_ENTER_ERRORS := {
	"event closed": "入口未开放",
	"level too low": "等级不足",
	"too far": "离 NPC 太远",
	"in event": "已在活动中",
	"dead": "死亡状态无法进入",
	"not found": "活动不存在",
	"not in game": "未进入游戏",
}


func routes() -> Dictionary:
	return {
		Proto.S2C_MAP_CHANGE: handle_map_change,
		Proto.S2C_EVENT_ENTER: handle_event_enter,
		Proto.S2C_EVENT_STATE: handle_event_state,
		Proto.S2C_PARTY_DUNGEON: handle_dungeon,
		Proto.S2C_SEVENDAY: handle_sevenday,
		Proto.S2C_JOURNEY: handle_journey,
		Proto.S2C_PASS: handle_pass,
		Proto.S2C_CODEX: handle_codex,
		Proto.S2C_STORY: handle_story,
		Proto.S2C_MAP_EVENT: handle_map_event,
		Proto.S2C_INVASION: handle_invasion,
		Proto.S2C_PVP: handle_pvp,
		Proto.S2C_BOUNTY: handle_bounty,
		Proto.S2C_HUNTER: handle_hunter,
		Proto.S2C_BLACKMARKET: handle_blackmarket,
		Proto.S2C_PRICEWATCH: handle_pricewatch,
		Proto.S2C_ACHIEVEMENTS: handle_achievements,
		Proto.S2C_TITLE: handle_title,
		Proto.S2C_WARDROBE: handle_wardrobe,
		Proto.S2C_FASHION: handle_fashion,
		Proto.S2C_MOUNT_STATE: handle_mount,
		Proto.S2C_SPRITE_STATE: handle_sprites,
		Proto.S2C_SPRITE_CHANGE: handle_companion,
		Proto.S2C_RIDER: handle_rider,
		Proto.S2C_MERC_AOI: handle_merc,
		Proto.S2C_DICE: handle_dice,
		Proto.S2C_HEIST: handle_heist,
		Proto.S2C_WANTED: handle_wanted,
		Proto.S2C_CARAVAN: handle_caravan,
		Proto.S2C_BLESSING: handle_blessing,
		Proto.S2C_WORLDRAID: handle_worldraid,
		Proto.S2C_SEASONBOSS: handle_seasonboss,
		Proto.S2C_BOSSRUSH: handle_bossrush,
		Proto.S2C_DUNGEONSPEED: handle_dungeonspeed,
		Proto.S2C_TOTEM: handle_totem,
		Proto.S2C_RUNEWORD: handle_runeword,
		Proto.S2C_ARTIFACT: handle_artifact,
		Proto.S2C_QUIZ: handle_quiz,
		Proto.S2C_TRUST: handle_trust,
		Proto.S2C_PRESET: handle_preset,
		Proto.S2C_SWEEP: handle_sweep,
		Proto.S2C_WHEEL: handle_wheel,
		Proto.S2C_FISHING: handle_fishing,
		Proto.S2C_WEEKLY: handle_weekly,
		Proto.S2C_MINING: handle_mining,
		Proto.S2C_CRAFT: handle_craft,
		Proto.S2C_COMMISSION: handle_commission,
		Proto.S2C_JOURNAL: handle_journal,
		Proto.S2C_ESCORT: handle_escort,
		Proto.S2C_TREASURE: handle_treasure,
		Proto.S2C_HOUSING: handle_housing,
		Proto.S2C_FARM: handle_farm,
		Proto.S2C_SECRET: handle_secret,
		Proto.S2C_TRIAL: handle_trial,
		Proto.S2C_DUEL: handle_duel,
		Proto.S2C_TOWER_STATE: handle_tower,
		Proto.S2C_ARENA_STATE: handle_arena,
		Proto.S2C_HONOR: handle_honor,
		Proto.S2C_STREAK: handle_streak,
		Proto.S2C_AFK: handle_afk,
		Proto.S2C_EVENT_SCHEDULE: handle_event_schedule,
		Proto.S2C_TIMED: handle_timed,
		Proto.S2C_BOSS_SCHEDULE: handle_boss_schedule,
		Proto.S2C_BOSS_ALERT: handle_boss_alert,
		Proto.S2C_TRAVEL: handle_travel,
		Proto.S2C_CHAIN: handle_chain,
		Proto.S2C_BOSS_CONTEST: handle_boss_contest,
		Proto.S2C_AOI_SPAWN: handle_aoi_spawn,
		Proto.S2C_AOI_DESPAWN: handle_aoi_despawn,
		Proto.S2C_MOVE_RESULT: handle_move_result,
		Proto.S2C_ENTITY_MOVE: handle_entity_move,
	}

func handle_map_change(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		apply_map_change(payload)

func handle_event_enter(_cmd: int, _seq: int, payload: Variant) -> void:
	apply_event_enter_result(payload)

func handle_afk(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.afk_report.emit(payload)

func handle_streak(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.streak_changed.emit(payload)

func handle_honor(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.honor_changed.emit(payload)

func handle_arena(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.set_arena_state(payload)

func handle_dungeon(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("season"):
			app.raid_season_changed.emit(payload)
			return
		if app.dungeon_state.get("phase") in ["run", "council"] and payload.get("phase") not in ["run", "council", "result"]:
			return
		if payload.get("phase") == "error":
			app.toast.emit(str(payload.get("msg", "")))
		else:
			app.set_dungeon_state(payload)

func handle_sprites(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary and payload.has("expedition_season"):
		app.expedition_season_changed.emit({"season": payload.expedition_season})
		return
	if payload is Dictionary and payload.has("beast_season"):
		app.beast_season_changed.emit({"season": payload.beast_season})
		return
	if payload is Dictionary and payload.has("season"):
		app.sprite_season_changed.emit(payload)
		return
	if not payload is Dictionary or not payload.get("rows") is Array: return
	if payload.get("pets") is Dictionary:
		# Both timestamps are server Unix ms. Anchor their difference to monotonic
		# ticks at receipt; the device clock never decides whether a cast succeeds.
		var pets: Dictionary = payload.pets
		var now := int(pets.get("serverNowMs", 0))
		var ready := int(pets.get("collection", {}).get("healReadyAt", 0))
		pets["heal_deadline_ticks"] = Time.get_ticks_msec() + maxi(0, ready - now) if now > 0 else 0
	app.sprites = payload
	app.sprites_changed.emit(payload)
	app.companion_changed.emit(app.my_entity_id, int(payload.active), int(payload.get("stage",0)))

func handle_companion(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.companion_changed.emit(int(payload.id), int(payload.sprite), int(payload.get("stage",0)))

func handle_merc(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.merc_changed.emit(payload)

func handle_mount(_cmd: int, _seq: int, payload: Variant) -> void:
	if not payload is Dictionary or not payload.get("rows") is Array: return
	app.mounts = payload
	app.mounts_changed.emit(payload)
	app.rider_changed.emit(app.my_entity_id, int(payload.mount), int(payload.get("star", 0)), str(payload.get("mountTint", "")))
	if not str(payload.get("msg", "")).is_empty(): app.toast.emit(str(payload.msg))

func handle_rider(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.rider_changed.emit(int(payload.id), int(payload.mount), int(payload.get("star", 0)), str(payload.get("mountTint", "")))

func handle_fashion(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary and payload.has("season"):
		app.fashion_season_changed.emit(payload)
	elif payload is Dictionary:
		app.fashion_changed.emit(payload)

func handle_wardrobe(_cmd: int, _seq: int, payload: Variant) -> void:
	if not payload is Dictionary: return
	if not payload.get("appearance") is Dictionary: payload.appearance = {}
	app.wardrobe = payload
	app.appearance_changed.emit(app.my_entity_id, payload.appearance)
	app.wardrobe_changed.emit()
	if payload.get("msg", ""): app.toast.emit(payload.msg)

func handle_title(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("appearance"):
			app.appearance_changed.emit(int(payload.id), payload.appearance if payload.appearance is Dictionary else {})
		if payload.has("spouse"): app.spouse_changed.emit(int(payload.id), str(payload.spouse))
		app.title_changed.emit(int(payload.id), str(payload.title), int(payload.get("rebirth", 0)))

func handle_pass(_cmd: int, _seq: int, payload: Variant) -> void:
	if not payload is Dictionary: return
	app.season_pass = payload
	app.pass_changed.emit()
	if not str(payload.get("msg", "")).is_empty(): app.toast.emit(str(payload.msg))

func handle_journey(_cmd: int, _seq: int, payload: Variant) -> void:
	if not payload is Dictionary or not payload.get("daily") is Array or not payload.get("guide") is Array: return
	if payload.daily.size() != 7 or payload.guide.size() != 6: return
	app.journey = payload
	app.journey_changed.emit()

func handle_sevenday(_cmd: int, _seq: int, payload: Variant) -> void:
	if not payload is Dictionary: return
	app.sevenday = payload
	app.sevenday_changed.emit()
	if not str(payload.get("msg", "")).is_empty(): app.toast.emit(str(payload.msg))

func handle_map_event(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary and payload.get("mapId") == app.map_id:
		app.map_event = payload if payload.get("active", false) else {}
		app.map_event_changed.emit()

func handle_invasion(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.invasion = payload if payload.get("active", false) else {}
		app.invasion_changed.emit()

func handle_pricewatch(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.pricewatch_reply.emit(payload)

func handle_blackmarket(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.blackmarket = payload
		app.blackmarket_changed.emit()

func handle_hunter(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.hunter = payload
		app.hunter_changed.emit()

func handle_pvp(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.pvp_changed.emit(payload)

func handle_bounty(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		# Progress pushes omit the board; explicit null disables it.
		if not payload.has("season") and app.bounty.has("season"):
			payload.season = app.bounty.season
		app.bounty = payload
		app.bounty_changed.emit()

func handle_story(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.story = payload
		app.story_changed.emit()
		if payload.get("msg", "") != "": app.toast.emit(payload.msg)

func handle_codex(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary and payload.get("tabs") is Array and payload.tabs.size() == 4:
		app.codex_changed.emit(payload)
		if payload.get("msg", ""): app.toast.emit(payload.msg)

func handle_achievements(_cmd: int, _seq: int, payload: Variant) -> void:
	if not payload is Dictionary or not payload.get("rows") is Array: return
	app.achievements = payload
	app.achievements_changed.emit(payload)
	if not str(payload.get("msg", "")).is_empty(): app.toast.emit(str(payload.msg))

func handle_housing(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.housing_changed.emit(payload)

func handle_farm(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.farm_changed.emit(payload)

func handle_craft(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.craft_changed.emit(payload)

func handle_commission(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.commission_changed.emit(payload)

func handle_weekly(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.weekly_changed.emit(payload)

func handle_mining(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary and payload.get("map") == app.map_id:
		app.mining_changed.emit(payload)

func handle_fishing(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.fishing_changed.emit(payload)

func handle_journal(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary and payload.get("rows") is Array:
		app.journal_changed.emit(payload)
		if payload.get("msg", ""): app.toast.emit(payload.msg)

func handle_escort(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.escort_changed.emit(payload)

func handle_treasure(_cmd: int, _seq: int, payload: Variant) -> void:
	if not payload is Dictionary:
		return
	if payload.get("field") is Dictionary and payload.field.get("map") == app.map_id:
		app.field_changed.emit(payload.field)
		if payload.get("notice", ""):
			app.toast.emit(payload.notice)
	if payload.has("stage"):
		app.treasure = payload
		app.treasure_changed.emit(payload)

func handle_dungeonspeed(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.dungeonspeed_changed.emit(payload)

func handle_bossrush(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.bossrush_changed.emit(payload)

func handle_seasonboss(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.seasonboss_changed.emit(payload)

func handle_worldraid(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.worldraid_changed.emit(payload)

func handle_blessing(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.blessing_changed.emit(payload)

func handle_totem(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.totem_changed.emit(payload)

func handle_runeword(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.runeword_changed.emit(payload)

func handle_artifact(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.artifact_changed.emit(payload)

func handle_caravan(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.caravan_changed.emit(payload)

func handle_wanted(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.wanted_changed.emit(payload)

func handle_heist(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("season"):
			app.vault_season_changed.emit(payload)
		else:
			app.heist_changed.emit(payload)

func handle_dice(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("season"):
			app.dice_season_changed.emit(payload)
		else:
			app.dice_changed.emit(payload)

func handle_quiz(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("season"):
			app.quiz_season_changed.emit(payload)
		else:
			app.quiz_changed.emit(payload)

func handle_preset(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.preset_changed.emit(payload)

func handle_trust(_cmd: int, seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("season"):
			app.trust_season_changed.emit(payload)
			return
		app.trust_changed.emit(payload)
		if seq == 0 and not str(payload.get("msg", "")).is_empty():
			app.toast.emit(str(payload.msg))

func handle_wheel(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("season"):
			app.wheel_season_changed.emit(payload)
		else:
			app.wheel_changed.emit(payload)

func handle_sweep(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary and payload.get("rows") is Array:
		if payload.get("claimed", false):
			app.set_offline_rewards({})
		app.sweep_changed.emit(payload)
		if not str(payload.get("msg", "")).is_empty():
			app.toast.emit(str(payload.msg))

func handle_secret(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("season"):
			app.realm_season_changed.emit(payload)
			return
		app.secret_state = payload
		app.secret_changed.emit(payload)
		if not str(payload.get("msg", "")).is_empty():
			app.toast.emit(str(payload.msg))

func handle_duel(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.get("phase") == "season":
			app.duel_season_changed.emit(payload)
			return
		app.duel_changed.emit(payload)
		if not str(payload.get("msg", "")).is_empty():
			app.toast.emit(str(payload.msg))

func handle_trial(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("season"):
			app.trial_season_changed.emit(payload)
			return
		app.trial_state = payload
		app.trial_changed.emit(payload)
		if not str(payload.get("msg", "")).is_empty():
			app.toast.emit(str(payload.msg))

func handle_tower(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.tower_state = payload.duplicate(true)
		app.tower_changed.emit(app.tower_state)
		if not str(payload.get("msg", "")).is_empty():
			app.toast.emit(str(payload.msg))

func handle_event_state(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		apply_event_state(payload)

func handle_timed(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary and payload.get("rows") is Array and payload.has("serverMs"):
		app.timed_offset_ms = int(payload.serverMs) - Time.get_ticks_msec()
		app.timed_rows = payload.rows
		app.timed_changed.emit()

func handle_boss_contest(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary and payload.get("players") is Array and payload.get("guilds") is Array and payload.get("me") is Dictionary:
		app.boss_contest = payload
		app.boss_contest_changed.emit()

func handle_chain(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.chain_changed.emit(payload)

func handle_travel(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.travel_changed.emit(payload)

func handle_boss_alert(_cmd: int, _seq: int, payload: Variant) -> void:
	if not (payload is Dictionary and payload.get("ids") is Array):
		return
	app.boss_alert_ids = payload.ids
	app.boss_warning_sec = int(payload.get("warningSec", 0))
	app.boss_alerts_changed.emit()
	if not str(payload.get("msg", "")).is_empty():
		app.toast.emit(str(payload.msg))

func handle_boss_schedule(_cmd: int, _seq: int, payload: Variant) -> void:
	if not payload is Dictionary or not payload.get("bosses") is Array:
		return
	# Anchor Unix timestamps to a monotonic clock, independent of device time.
	app.boss_clock_offset_ms = int(payload.serverMs) - Time.get_ticks_msec()
	app.boss_schedule = payload.bosses
	app.boss_schedule_changed.emit()
	var spawned := str(payload.get("spawned", ""))
	if spawned.is_empty() or not app.boss_reminders:
		return
	for row in app.boss_schedule:
		if row.id == spawned and row.alive:
			var text := "「%s」已在「%s」刷新！" % [row.name, row.mapName]
			app.apply_sys_notice({"text": text, "kind": "event"})
			break

func handle_event_schedule(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		apply_event_schedule(payload)

func handle_aoi_spawn(_cmd: int, _seq: int, payload: Variant) -> void:
	var p: Dictionary = payload if payload is Dictionary else {}
	app.aoi_spawn.emit(p.get("entities", []))

func handle_aoi_despawn(_cmd: int, _seq: int, payload: Variant) -> void:
	var p2: Dictionary = payload if payload is Dictionary else {}
	app.aoi_despawn.emit(p2.get("ids", []))

func handle_move_result(_cmd: int, seq: int, payload: Variant) -> void:
	var movement_world := app.get_tree().get_first_node_in_group("movement_authority")
	if movement_world and payload is Dictionary:
		movement_world.reconcile_move(seq, payload)

func handle_entity_move(_cmd: int, _seq: int, payload: Variant) -> void:
	var p3: Dictionary = payload if payload is Dictionary else {}
	if p3.get("mountJump", false):
		app.mount_jump.emit(int(p3.entityId), p3.path, float(p3.speed))
	elif ServerRules.skill_kind(int(p3.get("skillId", 0))) == "dash":
		app.dash_move.emit(int(p3.get("entityId", 0)), p3.get("path", []), float(p3.get("speed", GameConfig.MOVE_SPEED)))
	else:
		app.entity_move.emit(int(p3.get("entityId", 0)), p3.get("path", []), float(p3.get("speed", GameConfig.MOVE_SPEED)))

func event_enter_payload(event_id: String, npc_id: int) -> Dictionary:
	return {"eventId": event_id, "npcId": int(npc_id)}

func request_event_enter(event_id: String, npc_id: int) -> void:
	if app.offline or event_id.is_empty():
		return
	app._request(Proto.C2S_EVENT_ENTER, event_enter_payload(event_id, npc_id), apply_event_enter_result)

func apply_event_enter_result(payload: Variant) -> void:
	var p: Dictionary = payload if payload is Dictionary else {}
	if bool(p.get("ok", false)):
		return
	var msg := str(p.get("msg", ""))
	app.toast.emit("进入活动失败：%s" % str(EVENT_ENTER_ERRORS.get(msg, msg if not msg.is_empty() else "未知错误")))

func apply_event_schedule(p: Dictionary) -> void:
	var rows: Variant = p.get("events", [])
	app.event_schedule = (rows as Array).duplicate(true) if rows is Array else []
	app.event_schedule_recv_ms = int(Time.get_unix_time_from_system() * 1000.0)
	app.event_schedule_changed.emit(app.event_schedule)

func apply_event_state(p: Dictionary) -> void:
	app.event_state = p.duplicate(true)
	app.event_state_changed.emit(app.event_state)

func event_name(event_id: String) -> String:
	for row in app.event_schedule:
		if row is Dictionary and str(row.get("id", "")) == event_id:
			return str(row.get("name", event_id))
	return {"bloodcastle": "血色城堡", "devilsquare": "恶魔广场"}.get(event_id, event_id)

## 一行日程文本：开放中/进行中/下次开门倒计时。now_ms 便于测试注入。

static func event_slot_text(row: Dictionary, now_ms: int) -> String:
	var title := str(row.get("name", row.get("id", "")))
	var lv := int(row.get("minLevel", 0))
	match str(row.get("state", "closed")):
		"open":
			return "%s · Lv%d · 入口开放中（%s 后开始）" % [title, lv, format_countdown(int(row.get("startsAt", 0)) - now_ms)]
		"running":
			return "%s · Lv%d · 进行中（%s 后结束）" % [title, lv, format_countdown(int(row.get("endsAt", 0)) - now_ms)]
	return "%s · Lv%d · %s 后开门" % [title, lv, format_countdown(int(row.get("opensAt", 0)) - now_ms)]

static func format_countdown(ms: int) -> String:
	var total := maxi(0, int(ceil(ms / 1000.0)))
	if total >= 3600:
		return "%d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]
	return "%02d:%02d" % [total / 60, total % 60]

## HUD 顶部的活动横幅文本；不在副本内为空。

static func event_banner_text(state: Dictionary, now_ms: int) -> String:
	if state.is_empty():
		return ""
	if state.has("preview"):
		var phase := str(state.get("phase", ""))
		var goal := str(state.get("text", ""))
		if phase == "fight":
			goal = "%d 分 · 第 %d 名" % [state.get("score", 0), state.get("rank", 0)]
		elif phase == "kill":
			goal = "击杀 %d/%d" % [state.kills, state.need]
		elif phase == "over" and state.get("result") == "done":
			goal = "结算 %d 分 · 第 %d 名" % [state.score, state.rank]
		var line := "%s · %s  %s" % [state.name, goal, format_countdown(int(state.endsAt) - now_ms)]
		var detail := str(state.get("warning", ""))
		if state.has("nextWaveAt"):
			detail = "第 %d 波  ›  %s   %s" % [state.wave, format_countdown(int(state.nextWaveAt) - now_ms), detail]
		return line + "\n" + (str(state.preview) if detail.is_empty() else detail)
	var text := "%s · %s" % [str(state.get("name", "")), str(state.get("text", ""))]
	if int(state.get("rank", 0)) > 0 and str(state.get("eventId", "")) == "devilsquare":
		text += " · 分数 %d 第 %d 名" % [int(state.get("score", 0)), int(state.get("rank", 0))]
	var ends := int(state.get("endsAt", 0))
	if ends > 0:
		text += " · " + format_countdown(ends - now_ms)
	return text

func discard_stale_transition(overlay: Node, old: Node) -> void:
	if is_instance_valid(overlay):
		overlay.queue_free()
	if is_instance_valid(old):
		old.process_mode = Node.PROCESS_MODE_INHERIT

func apply_map_change(p: Dictionary) -> void:
	if app.transitioning:
		app._transition_frames.append([Proto.S2C_MAP_CHANGE, 0, p.duplicate(true)])
		return
	app.transitioning = true
	var generation: int = app._transition_generation
	var started := Time.get_ticks_usec()
	app.map_id = str(p.get("mapId", app.map_id))
	app.map_event = {}
	app.map_event_changed.emit()
	app.set_arena_state({})
	if app.dungeon_state.get("phase") != "result":
		app.set_dungeon_state({})
	app.secret_state = {}
	app.secret_changed.emit({})
	app.trial_state = {}
	app.trial_changed.emit({})
	app.tower_state = {}
	app.tower_changed.emit(app.tower_state)
	if not app.event_state.is_empty() and app.map_id != str(app.event_state.get("eventId", "")):
		apply_event_state({})
	app.my_entity_id = int(p.get("entityId", app.my_entity_id))
	app.my_pos = Vector2i(int(p.get("x", 0)), int(p.get("y", 0)))
	var tree := app.get_tree()
	var old := tree.current_scene
	if old != null:
		old.process_mode = Node.PROCESS_MODE_DISABLED
	var overlay := preload("res://scripts/game/map_loading.gd").new()
	tree.root.add_child(overlay)
	var packed: PackedScene = await overlay.load_world(app.map_id)
	if generation != app._transition_generation:
		discard_stale_transition(overlay, old)
		return
	if packed == null:
		app.transitioning = false
		app._transition_frames.clear()
		if old != null:
			old.process_mode = Node.PROCESS_MODE_INHERIT
		overlay.queue_free()
		app.toast.emit("地图加载失败，请重新连接")
		return
	if old != null:
		tree.root.remove_child(old)
		old.free() # Disconnect old world's signals before replaying AOI.
	var world: Node = packed.instantiate()
	tree.root.add_child(world)
	tree.current_scene = world
	# Signals are now connected: replay every world event in wire order BEFORE
	# revealing the first frame, including despawn/move/damage, not just AOI.
	var replayed := await drain_transition_frames()
	await tree.process_frame
	if generation != app._transition_generation:
		if is_instance_valid(overlay):
			overlay.queue_free()
		if is_instance_valid(world):
			world.queue_free()
		return
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if generation != app._transition_generation:
			if is_instance_valid(overlay):
				overlay.queue_free()
			if is_instance_valid(world):
				world.queue_free()
			return
	print("[transition] first_frame map=%s ms=%.3f renderer=%s queued_events=%d" % [app.map_id, (Time.get_ticks_usec() - started) / 1000.0, DisplayServer.get_name(), replayed])
	# Include events received while waiting for the render barrier as well.
	await drain_transition_frames()
	await overlay.reveal()
	if generation != app._transition_generation:
		if is_instance_valid(overlay):
			overlay.queue_free()
		if is_instance_valid(world):
			world.queue_free()
		return
	await drain_transition_frames()
	if generation != app._transition_generation:
		if is_instance_valid(overlay):
			overlay.queue_free()
		if is_instance_valid(world):
			world.queue_free()
		return
	preload("res://scripts/game/frame_observer.gd").event("map_transition", started, {"map": app.map_id})
	app.transitioning = false
	# A second map-change is a wire-order barrier: subsequent AOI belongs to
	# that world, never to the scene we just built.
	var remaining: Array = app._transition_frames
	app._transition_frames = []
	for frame in remaining:
		app._on_frame(frame[0], frame[1], frame[2])

func drain_transition_frames() -> int:
	var total := 0
	while not app._transition_frames.is_empty() and app._transition_frames[0][0] != Proto.S2C_MAP_CHANGE:
		total += replay_transition_frames()
		await app.get_tree().process_frame
	return total

func replay_transition_frames() -> int:
	var started := Time.get_ticks_usec()
	var count := 0
	while not app._transition_frames.is_empty() and count < 32 and Time.get_ticks_usec() - started < 2000:
		if app._transition_frames[0][0] == Proto.S2C_MAP_CHANGE:
			break
		var frame: Array = app._transition_frames.pop_front()
		app._dispatch_frame(frame[0], frame[1], frame[2])
		count += 1
	return count

