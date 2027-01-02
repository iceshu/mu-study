## Party / trade / chat / guild / mail / quest / rank S2C handlers + related C2S helpers.
extends RefCounted
var app: Node
var guild_clock := preload("res://scripts/net/guild_clock.gd").new()

func guild_notice(text: String) -> void:
	app.toast.emit(text)

func _init(owner: Node) -> void:
	app = owner


func routes() -> Dictionary:
	return {
		Proto.S2C_PARTY_LOOT: handle_loot,
		Proto.S2C_LFG: handle_lfg,
		Proto.S2C_PARTY_INVITE: handle_party_invite,
		Proto.S2C_PARTY_SYNC: handle_party_sync,
		Proto.S2C_FOLLOW: handle_follow,
		Proto.S2C_WALL: handle_wall,
		Proto.S2C_PARTY_RESULT: handle_party_result,
		Proto.S2C_PK_STATE: handle_pk_state,
		Proto.S2C_TRADE_REQUEST: handle_trade_request,
		Proto.S2C_TRADE_STATE: handle_trade_state,
		Proto.S2C_TRADE_RESULT: handle_trade_result,
		Proto.S2C_QUEST_SYNC: handle_quest_sync,
		Proto.S2C_QUEST_RESULT: handle_quest_result,
		Proto.S2C_RANK_RESULT: handle_rank_result,
		Proto.S2C_MARKET: handle_market,
		Proto.S2C_MAIL_LIST: handle_mail_list,
		Proto.S2C_MAIL_CLAIM: handle_mail_claim,
		Proto.S2C_MAIL_NOTIFY: handle_mail_notify,
		Proto.S2C_GUILD_SYNC: handle_guild_sync,
		Proto.S2C_GUILD_WAR: handle_war,
		Proto.S2C_MARRIAGE: handle_marriage,
		Proto.S2C_FRIEND: handle_friend,
		Proto.S2C_MENTOR: handle_mentor,
			Proto.S2C_GUILD_RESULT: handle_guild_result,
		Proto.S2C_GUILD_HALL: handle_guild_hall,
		Proto.S2C_GUILD_INVITE: handle_guild_invite,
		Proto.S2C_CHAT: handle_chat,
		Proto.S2C_RED_PACKET: handle_packet,
		Proto.S2C_SYS_NOTICE: handle_sys_notice,
	}

func handle_packet(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("season"):
			app.packet_season_changed.emit(payload)
		elif payload.get("action") == "season":
			app.packet_season_changed.emit({"season":{"msg":payload.get("msg", "暂未开放")}})
		else:
			app.packet_result.emit(payload)

func handle_marriage(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.marriage_state = payload
		app.marriage_changed.emit(payload)
		if payload.get("msg", "") != "": app.toast.emit(str(payload.msg))

func handle_friend(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("rows"):
			app.friend_state = {"rows": payload.rows, "limit": payload.get("limit", 120)}
			app.friends_changed.emit(payload)
		if payload.has("onlineFriend"):
			push_system_chat("好友 · %s 上线了" % payload.onlineFriend, "friend")
			return
		if payload.get("msg", "") != "": app.toast.emit(str(payload.msg))

func handle_mentor(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.mentor_changed.emit(payload)
		if payload.get("msg", "") != "": app.toast.emit(str(payload.msg))

func handle_loot(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("msg"):
			push_system_chat("队伍 · " + str(payload.msg))
			app.toast.emit(str(payload.msg))
		if app.party_loot: app.party_loot.receive(payload)

func handle_lfg(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary and app.lfg_ui:
		app.lfg_ui.apply_state(payload)

func handle_party_invite(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		apply_party_invite(payload)

func handle_wall(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		if payload.has("season"):
			app.wall_season_changed.emit(payload)
		else:
			app.wall_changed.emit(payload)

func handle_follow(_cmd: int, _seq: int, payload: Variant) -> void:
	if not payload is Dictionary or not payload.get("enabled") is bool:
		return
	if app.following != payload.enabled:
		app.following = payload.enabled
		app.party_changed.emit()
	if payload.get("move") is Dictionary:
		app.follow_move.emit(payload.move)
	if payload.get("msg", "") != "":
		app.toast.emit(str(payload.msg))

func handle_party_sync(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		apply_party_sync(payload)

func handle_party_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		apply_party_result(payload)

func handle_pk_state(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		apply_pk_state(payload)

func handle_trade_request(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.trade_state.receive_request(payload)

func handle_trade_state(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.trade_state.apply_state(payload)

func handle_trade_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.trade_state.apply_result(payload)

func handle_quest_sync(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.quest_state.apply_sync(payload)

func handle_quest_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.quest_result.emit(payload)
		app.toast.emit(("任务成功：" if bool(payload.get("ok", false)) else "任务失败：") + str(payload.get("msg", "")))

func handle_rank_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		var rank_payload: Dictionary = payload.duplicate(true)
		rank_payload["updated"] = int(rank_payload.get("updated", 0))
		var entries: Array = []
		for raw in rank_payload.get("entries", []):
			if raw is Dictionary:
				var row: Dictionary = (raw as Dictionary).duplicate(true)
				row["rank"] = int(row.get("rank", 0))
				row["level"] = int(row.get("level", 0))
				row["exp"] = int(row.get("exp", 0))
				row["class"] = int(row.get("class", 0))
				row["name"] = str(row.get("name", ""))
				entries.append(row)
		rank_payload["entries"] = entries
		app.rank_result.emit(rank_payload)

func handle_market(_cmd: int, seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.market_reply.emit(seq, payload)

func handle_mail_list(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		var mail_payload: Dictionary = payload.duplicate(true)
		var mails: Array = []
		for raw in mail_payload.get("mails", []):
			if raw is Dictionary:
				var row: Dictionary = (raw as Dictionary).duplicate(true)
				row["id"] = int(row.get("id", 0))
				row["isRead"] = bool(row.get("isRead", false))
				row["isClaimed"] = bool(row.get("isClaimed", false))
				var atts: Array = []
				for a in row.get("attachments", []):
					if a is Dictionary:
						var att: Dictionary = (a as Dictionary).duplicate(true)
						att["tplId"] = int(att.get("tplId", 0))
						att["count"] = int(att.get("count", 0))
						att["level"] = int(att.get("level", 0))
						atts.append(att)
				row["attachments"] = atts
				mails.append(row)
		mail_payload["mails"] = mails
		app.mail_list.emit(mail_payload)

func handle_mail_claim(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		var claim_payload: Dictionary = payload.duplicate(true)
		claim_payload["mailId"] = int(claim_payload.get("mailId", 0))
		app.mail_claim.emit(claim_payload)
		if bool(claim_payload.get("ok", false)):
			var msg := str(claim_payload.get("msg", ""))
			app.toast.emit(msg if int(claim_payload.mailId) == 0 else "邮件操作成功")
		else:
			var claim_msg := str(claim_payload.get("msg", "领取失败")).strip_edges()
			if not claim_msg.is_empty():
				app.toast.emit(claim_msg)

func handle_mail_notify(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		var note_payload: Dictionary = payload.duplicate(true)
		note_payload["id"] = int(note_payload.get("id", 0))
		note_payload["title"] = str(note_payload.get("title", ""))
		app.mail_notify.emit(note_payload)
		var note := str(note_payload.get("msg", "")).strip_edges()
		if note.is_empty():
			note = "新邮件：" + str(note_payload.get("title", ""))
		if not note.is_empty():
			app.toast.emit(note)

func handle_war(_cmd: int, _seq: int, payload: Variant) -> void:
	if not payload is Dictionary: return
	if payload.has("season"):
		app.siege_season_changed.emit(payload)
		return
	app.war_state = payload
	app.war_received = Time.get_ticks_msec()
	if payload.get("result", "") != "":
		app.war_result = payload.result
		app.war_result_until = app.war_received + 8000
	if payload.get("msg", "") != "": app.toast.emit(payload.msg)
	app.war_changed.emit()

func handle_guild_sync(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		var sync_payload: Dictionary = payload.duplicate(true)
		sync_payload["guildId"] = int(sync_payload.get("guildId", 0))
		sync_payload["level"] = int(sync_payload.get("level", 1))
		for key in ["exp", "expNext", "memberCap", "expBonusPct", "donateDailyMax", "donateExpPerGold"]:
			sync_payload[key] = int(sync_payload.get(key, 0))
		var options: Array[int] = []
		if sync_payload.get("donateOptions") is Array:
			for gold in sync_payload["donateOptions"]:
				options.append(int(gold))
		sync_payload["donateOptions"] = options
		sync_payload["leaderId"] = int(sync_payload.get("leaderId", 0))
		sync_payload["name"] = str(sync_payload.get("name", ""))
		var members: Array = []
		for raw in sync_payload.get("members", []):
			if raw is Dictionary:
				var row: Dictionary = (raw as Dictionary).duplicate(true)
				row["accountId"] = int(row.get("accountId", 0))
				row["contribution"] = int(row.get("contribution", 0))
				row["donateLeft"] = int(row.get("donateLeft", 0))
				row["class"] = int(row.get("class", 0))
				row["level"] = int(row.get("level", 0))
				row["online"] = bool(row.get("online", false))
				row["name"] = str(row.get("name", ""))
				row["role"] = str(row.get("role", ""))
				members.append(row)
		sync_payload["members"] = members
		app.guild_id = int(sync_payload.get("guildId", 0))
		app.guild_leader_id = int(sync_payload.get("leaderId", 0))
		guild_clock.sync(sync_payload, Time.get_ticks_msec(), guild_notice)
		app.guild_sync.emit(sync_payload)

func handle_guild_result(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		var gres: Dictionary = payload.duplicate(true)
		gres["gold"] = int(gres.get("gold", 0))
		var gmsg := str(gres.get("msg", "")).strip_edges()
		# Donations return the balance on 1096, not inventory sync. Zero is omitted.
		if gres.get("ok", false) and gmsg == "donated":
			app.inventory.gold = gres.gold
			app.inventory.changed.emit()
		gmsg = {
			"donate limit": "今日捐献次数已用完", "not enough gold": "金币不足",
			"bad donate tier": "无效的捐献档位", "not in guild": "请先加入战盟",
			"guild service unavailable": "战盟服务暂不可用", "donated": "捐献成功",
		}.get(gmsg, gmsg)
		gres["msg"] = gmsg
		app.guild_result.emit(gres)
		if not gmsg.is_empty() and gmsg != "ok":
			app.toast.emit(gmsg)

func handle_guild_invite(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		var ginv: Dictionary = payload.duplicate(true)
		ginv["fromId"] = int(ginv.get("fromId", 0))
		ginv["guildId"] = int(ginv.get("guildId", 0))
		ginv["fromName"] = str(ginv.get("fromName", ""))
		ginv["guildName"] = str(ginv.get("guildName", ""))
		app.guild_incoming = {
			"fromId": ginv["fromId"],
			"fromName": ginv["fromName"],
			"guildId": ginv["guildId"],
			"guildName": ginv["guildName"],
		}
		app.guild_invite.emit(ginv)
		app.toast.emit("战盟邀请：" + str(ginv.get("guildName", "")) + "（来自 " + str(ginv.get("fromName", "")) + "）")

func handle_chat(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		var chat_payload: Dictionary = payload.duplicate(true)
		chat_payload["fromId"] = int(chat_payload.get("fromId", 0))
		chat_payload["fromName"] = str(chat_payload.get("fromName", ""))
		chat_payload["channel"] = str(chat_payload.get("channel", ""))
		chat_payload["text"] = str(chat_payload.get("text", ""))
		if chat_payload.channel == "emote":
			app.emote_received.emit(chat_payload.fromId, chat_payload.text)
			return
		if chat_payload.channel == "phrase":
			var slot := int(chat_payload.get("slot", 0))
			if slot >= 1 and slot <= 3:
				app.quick_phrases[slot - 1] = chat_payload.text
				app.phrase_saved.emit(slot, chat_payload.text)
			return
		apply_chat_msg(chat_payload)
		app.chat_msg.emit(chat_payload)

func handle_sys_notice(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		apply_sys_notice(payload)

func tick_trade(delta: float) -> void:
	if not app.trade_state.incoming.is_empty():
		app.trade_state.incoming_seconds -= delta
		if app.trade_state.incoming_seconds <= 0:
			send_trade_reply(false)
	if app.trade_state.outgoing_seconds > 0:
		app.trade_state.outgoing_seconds -= delta
		if app.trade_state.outgoing_seconds <= 0:
			app.trade_state.message = "等待超时；未建立交易，可重新请求"
			app.trade_state.result_visible = true
			app.trade_state.changed.emit()

func send_trade(cmd: int, payload: Dictionary) -> bool:
	app.trade_command_requested.emit(cmd, payload.duplicate(true))
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	return app.client.send_cmd(cmd, payload) >= 0

func send_trade_request(target_id: int) -> bool:
	if target_id <= 0 or target_id == app.my_entity_id or app.trade_state.open:
		return false
	return send_trade(Proto.C2S_TRADE_REQUEST, {"targetId": target_id})

func send_trade_reply(accept: bool) -> bool:
	if app.trade_state.incoming.is_empty():
		return false
	var from_id := int(app.trade_state.incoming.get("fromId", 0))
	app.trade_state.incoming = {}
	app.trade_state.changed.emit()
	return send_trade(Proto.C2S_TRADE_REPLY, {"fromId": from_id, "accept": accept})

func trade_offer_payload(slots: Array, gold: int) -> Dictionary:
	return {"slots": slots.duplicate(), "gold": gold}

func send_trade_offer(slots: Array, gold: int) -> bool:
	if not app.trade_state.open or slots.size() > 12 or gold < 0 or gold > app.inventory.gold:
		return false
	var seen := {}
	for slot in slots:
		if not app.inventory.bag.has(slot) or seen.has(slot):
			return false
		seen[slot] = true
	return send_trade(Proto.C2S_TRADE_OFFER, trade_offer_payload(slots, gold))

func send_trade_lock() -> bool:
	return send_trade(Proto.C2S_TRADE_LOCK, {}) if app.trade_state.open else false

func send_trade_cancel() -> bool:
	return send_trade(Proto.C2S_TRADE_CANCEL, {}) if app.trade_state.open else false

func quest_id_payload(quest_id: int) -> Dictionary:
	return {"questId": quest_id}

func send_rank_query() -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	return app.client.send_cmd(Proto.C2S_RANK_QUERY, {}) >= 0

func send_mail_list() -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	return app.client.send_cmd(Proto.C2S_MAIL_LIST, {}) >= 0

func send_mail_claim(mail_id: int, action: String = "") -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	var request := {"mailId": mail_id} if action.is_empty() else {"action": action}
	return app.client.send_cmd(Proto.C2S_MAIL_CLAIM, request) >= 0

func send_guild_pin(gid: int, action: String, id: int, text: String, target: int) -> bool:
	if app.offline or not app.client.is_open():
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_PIN, {"guildId":gid, "action":action, "id":id, "text":text, "target":target}) >= 0

func handle_guild_hall(_cmd: int, _seq: int, payload: Variant) -> void:
	if payload is Dictionary:
		app.guild_hall.emit(payload)

func send_guild_hall(gid: int, action: String, id := 0) -> bool:
	if app.offline or not app.client.is_open(): return false
	return app.client.send_cmd(Proto.C2S_GUILD_HALL, {"guildId": gid, "action": action, "id": id}) >= 0

func send_guild_op(payload: Dictionary) -> bool:
	if app.offline or not app.client.is_open():
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_OP, payload) >= 0

func send_guild_bid(guild_id: int, lot: int, price: int) -> bool:
	if app.offline or not app.client.is_open():
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_BID, {"guildId": guild_id, "lot": lot, "price": price}) >= 0

func send_guild_feast(gid: int, day: String, action: String) -> bool:
	if app.offline or not app.client.is_open():
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_FEAST, {"guildId":gid, "day":day, "action":action}) >= 0

func send_guild_capture(gid: int, day: String, node: int, attempt: int) -> bool:
	if app.offline or not app.client.is_open():
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_CAPTURE, {"guildId":gid, "day":day, "node":node, "attempt":attempt}) >= 0

func send_guild_raid(guild_id: int, day: String, hit: int) -> bool:
	if app.offline or not app.client.is_open():
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_RAID, {"guildId": guild_id, "day": day, "hit": hit}) >= 0

func send_guild_shop(guild_id: int, action: String, id: int) -> bool:
	if app.offline or not app.client.is_open():
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_SHOP, {"guildId": guild_id, "action": action, "id": id}) >= 0

func send_guild_donate(gold: int) -> bool:
	if app.offline or not app.client.is_open():
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_DONATE, {"gold": gold}) >= 0

func send_guild_query(recruit := "", guild := 0) -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	var body := {} if recruit.is_empty() else {"recruit": recruit, "guildId": guild}
	return app.client.send_cmd(Proto.C2S_GUILD_QUERY, body) >= 0

func send_guild_create(guild_name: String) -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_CREATE, {"name": guild_name}) >= 0

func send_guild_invite(target_id: int) -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_INVITE, {"targetId": target_id}) >= 0

func send_guild_reply(from_id: int, accept: bool) -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_REPLY, {"fromId": from_id, "accept": accept}) >= 0

func send_guild_leave() -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_LEAVE, {}) >= 0

func send_guild_transfer(target_account_id: int) -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_TRANSFER, {"targetAccountId": target_account_id}) >= 0

func send_guild_disband() -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	return app.client.send_cmd(Proto.C2S_GUILD_DISBAND, {}) >= 0

func send_chat(channel: String, text: String) -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	var trimmed := text.strip_edges()
	if trimmed.is_empty():
		return false
	return app.client.send_cmd(Proto.C2S_CHAT, {"channel": channel, "text": trimmed}) >= 0

func send_quest_accept(quest_id: int) -> bool:
	if app.quest_state.quests.has(quest_id) or app.quest_state.definition(quest_id).is_empty():
		return false
	return send_quest_cmd(Proto.C2S_QUEST_ACCEPT, quest_id)

func send_quest_complete(quest_id: int) -> bool:
	var reason: String = app.quest_state.complete_reason(quest_id)
	if not reason.is_empty():
		app.toast.emit(reason)
		return false
	return send_quest_cmd(Proto.C2S_QUEST_COMPLETE, quest_id)

func send_quest_cmd(cmd: int, quest_id: int) -> bool:
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	return app.client.send_cmd(cmd, quest_id_payload(quest_id)) >= 0

func party_invite_payload(target_id: int) -> Dictionary:
	return {"targetId": int(target_id)}

func party_reply_payload(from_id: int, accept: bool) -> Dictionary:
	return {"fromId": int(from_id), "accept": bool(accept)}

func party_kick_payload(target_account_id: int) -> Dictionary:
	return {"targetAccountId": int(target_account_id)}

func pk_mode_payload(on: bool) -> Dictionary:
	return {"on": bool(on)}

func request_party_invite(target_id: int) -> bool:
	var tid := int(target_id)
	if tid <= 0 or tid == app.my_entity_id:
		return false
	return send_party_cmd(Proto.C2S_PARTY_INVITE, party_invite_payload(tid))

func request_party_reply(accept: bool) -> bool:
	if app.party_incoming.is_empty():
		return false
	var from_id := int(app.party_incoming.get("fromId", 0))
	app.party_incoming = {}
	app.party_invite_changed.emit()
	if from_id <= 0:
		return false
	return send_party_cmd(Proto.C2S_PARTY_REPLY, party_reply_payload(from_id, accept))

func request_party_leave() -> bool:
	return send_party_cmd(Proto.C2S_PARTY_LEAVE, {})

func request_party_kick(target_account_id: int) -> bool:
	var aid := int(target_account_id)
	if aid <= 0 or aid == app.my_account_id:
		return false
	return send_party_cmd(Proto.C2S_PARTY_KICK, party_kick_payload(aid))

func request_pk_mode(on: bool) -> bool:
	return send_pk_cmd(Proto.C2S_PK_MODE, pk_mode_payload(on))

func chat_payload(channel: String, text: String) -> Dictionary:
	return {"channel": str(channel), "text": str(text)}

func chat_rune_count(text: String) -> int:
	# Godot 4 String.length() counts Unicode code points (= Go utf8.RuneCountInString).
	return text.length()

## Send 1013 chat (world / party / guild). Empty / >140 runes / <1s throttle are local rejects (no frame).
## Guild send also requires membership (app.guild_id > 0); server silently drops unjoined sends.

func request_chat(channel: String, text: String, slot := 0) -> bool:
	var ch := str(channel)
	if ch not in ["world", "party", "guild", "horn", "emote", "phrase"]:
		return false
	if ch == "guild" and app.guild_id <= 0:
		app.toast.emit("未加入战盟，无法发言")
		return false
	var trimmed := text.strip_edges() if ch == "horn" else text
	var n := chat_rune_count(trimmed)
	if n == 0:
		return false
	if n > app.CHAT_MAX_RUNES:
		app.toast.emit("消息过长（最多 %d 字）" % app.CHAT_MAX_RUNES)
		return false
	var now := Time.get_ticks_msec()
	if app._chat_last_sent_ms > 0 and now - app._chat_last_sent_ms < app.CHAT_MIN_INTERVAL_MS:
		app.toast.emit("发言过快，请稍候")
		return false
	var payload := chat_payload(ch, trimmed)
	if ch == "phrase":
		payload.slot = slot
	# Local accept refreshes throttle (aligned with server acceptChat); emit happens inside send_chat_cmd.
	var ok := send_chat_cmd(Proto.C2S_CHAT, payload)
	app._chat_last_sent_ms = now
	return ok

func send_chat_cmd(cmd: int, payload: Dictionary) -> bool:
	app.inventory_command_requested.emit(cmd, payload)
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	if not app.client.game_commands_enabled:
		app.toast.emit("会话未就绪，正在恢复连接")
		return false
	if app.client.send_cmd(cmd, payload) < 0:
		return false
	return true

func apply_chat_msg(payload: Dictionary) -> void:
	if not (payload is Dictionary):
		return
	var text := str(payload.get("text", ""))
	if text.is_empty():
		return
	var row := {
		"channel": str(payload.get("channel", "world")),
		"fromId": int(payload.get("fromId", 0)),
		"fromName": str(payload.get("fromName", "")),
		"text": text,
	}
	if bool(payload.get("horn", false)) and row.channel == "world":
		row.kind = "horn"
	if int(payload.get("packetId", 0)) > 0:
		row.packetId = int(payload.packetId)
		if row.channel == "world": row.kind = "announcement"
	append_chat(row)

func apply_sys_notice(payload: Dictionary) -> void:
	if not (payload is Dictionary):
		return
	var notice := str(payload.get("text", "")).strip_edges()
	if notice.is_empty():
		return
	var kind := str(payload.get("kind", "system"))
	# Card drops arrive without a fresh album snapshot. Don't infer ownership or stars.
	if kind == "event" and notice.begins_with("获得怪物卡 · ") and notice.ends_with(" ×1"):
		notice = "【稀有掉落】%s  ·  已存入卡牌图鉴，不占背包" % notice.trim_prefix("获得")
	var row := {
		"channel": "system",
		"fromName": "",
		"text": notice,
		"kind": kind,
	}
	append_chat(row)
	# Event announcements may toast (header Tip); other system lines stay in ChatBox only.
	if kind in ["event", "chat_error"]:
		app.toast.emit(notice)

func push_system_chat(text: String, kind: String = "system") -> void:
	var notice := str(text).strip_edges()
	if notice.is_empty():
		return
	if not app.chat_messages.is_empty():
		var last = app.chat_messages[app.chat_messages.size() - 1]
		if last is Dictionary and str(last.get("channel", "")) == "system" and str(last.get("text", "")) == notice:
			return
	append_chat({
		"channel": "system",
		"fromName": "",
		"text": notice,
		"kind": str(kind) if not str(kind).is_empty() else "system",
	})

func append_chat(row: Dictionary) -> void:
	if row.get("kind", "") in ["gm", "announcement", "horn"]:
		row.stamp = Time.get_time_string_from_system().left(5)
		app.announcement_history.append(row)
		if app.announcement_history.size() > 50:
			app.announcement_history.pop_front()
		app.announcement.emit(row)
	app.chat_messages.append(row)
	while app.chat_messages.size() > app.CHAT_MAX_MESSAGES:
		app.chat_messages.pop_front()
	app.chat_changed.emit()

func clear_chat_state() -> void:
	app.announcement_history.clear()
	app.chat_messages.clear()
	app._chat_last_sent_ms = 0
	app.chat_changed.emit()

func send_party_cmd(cmd: int, payload: Dictionary) -> bool:
	app.inventory_command_requested.emit(cmd, payload)
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	if not app.client.game_commands_enabled:
		app.toast.emit("会话未就绪，正在恢复连接")
		return false
	if app.client.send_cmd(cmd, payload) < 0:
		return false
	return true

func send_pk_cmd(cmd: int, payload: Dictionary) -> bool:
	app.inventory_command_requested.emit(cmd, payload)
	if app.offline or not app.client.is_open():
		app.toast.emit("未连接服务器")
		return false
	if not app.client.game_commands_enabled:
		app.toast.emit("会话未就绪，正在恢复连接")
		return false
	if app.client.send_cmd(cmd, payload) < 0:
		return false
	return true

func apply_party_invite(payload: Dictionary) -> void:
	if not (payload is Dictionary):
		return
	app.party_incoming = {
		"fromId": int(payload.get("fromId", 0)),
		"fromName": str(payload.get("fromName", "")),
	}
	app.party_invite_changed.emit()

func apply_party_sync(payload: Dictionary) -> void:
	if not (payload is Dictionary):
		return
	if app.party_leader_id != int(payload.get("leaderId", 0)):
		app.following = false
	app.loot_mode = str(payload.get("lootMode", "free"))
	app.party_leader_id = int(payload.get("leaderId", 0))
	app.campfire = payload.get("campfire", {}) if payload.get("campfire") is Dictionary else {}
	app.party_members = []
	for row in payload.get("members", []):
		if row is Dictionary:
			app.party_members.append(row.duplicate(true))
	if app.party_members.is_empty():
		app.party_leader_id = 0
	app.party_changed.emit()

func apply_party_result(payload: Dictionary) -> void:
	if not (payload is Dictionary):
		return
	var ok := bool(payload.get("ok", false))
	var msg := str(payload.get("msg", "")).strip_edges()
	if ok:
		if not msg.is_empty() and msg != "ok":
			app.toast.emit("组队：" + msg)
	else:
		app.toast.emit("组队失败：" + (msg if not msg.is_empty() else "未知错误"))

func apply_pk_state(payload: Dictionary) -> void:
	if not (payload is Dictionary):
		return
	# Never infer attack permission from red-name level alone.
	app.pk_mode = bool(payload.get("on", false))
	app.pk_count = int(payload.get("count", 0))
	app.pk_level = int(payload.get("level", 0))
	app.pk_changed.emit()

func clear_party_pk_state() -> void:
	app.pk_mode = false
	app.pk_count = 0
	app.pk_level = 0
	app.following = false
	app.campfire = {}
	app.loot_mode = "free"
	if app.party_loot: app.party_loot.clear_offers()
	app.party_members.clear()
	app.party_leader_id = 0
	app.party_incoming = {}
	app.guild_incoming = {}
	guild_clock = preload("res://scripts/net/guild_clock.gd").new()
	app.party_changed.emit()
	app.party_invite_changed.emit()
	app.pk_changed.emit()

