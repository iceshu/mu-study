extends RefCounted

# The schedule carries server epoch milliseconds; never consult the device clock.
static func countdown(deadline_ms: int, phase: String) -> String:
	var remaining := deadline_ms - GameApp.boss_clock_offset_ms - Time.get_ticks_msec()
	if remaining <= 0: return "等待服务器更新"
	var sec := ceili(remaining / 1000.0)
	return "%s  %02d:%02d:%02d" % [phase, sec / 3600, sec / 60 % 60, sec % 60]

# Fixed UTC+8 matches the server's Shanghai schedule, including midnight crossings.
static func beijing(ms: int) -> String:
	var dt := Time.get_datetime_dict_from_unix_time(ms / 1000 + 8 * 3600)
	var stamp := "%02d-%02d %02d:%02d" % [dt.month, dt.day, dt.hour, dt.minute]
	return stamp if dt.second == 0 else stamp + ":%02d" % dt.second

static func spawn_hint(next_ms: int, now_ms: int, lead_sec: int, subscribed: bool, alive: bool) -> String:
	if next_ms <= now_ms: return "下次刷新时间待服务器确认"
	var result := "下次刷新  " + beijing(next_ms)
	if lead_sec <= 0: return result
	var warning := next_ms - lead_sec * 1000
	if warning <= now_ms:
		return result + ("    ·    已到提醒时段" if subscribed else "    ·    已到提醒时段，新订阅从下轮生效")
	var action := "已订阅" if subscribed else "现在订阅"
	var target := "下场" if alive else "本场"
	return result + "    ·    %s，%s预计 %s 提醒" % [action, target, beijing(warning)]

static func spoils(data: Dictionary) -> String:
	var slot: Dictionary = data.get("encounter", {})
	if not slot.get("loot") is Array: return ""
	if not data.live and data.killer.is_empty(): return "撤离无掉落"
	var earned := "未入档"
	var damage := int(data.me.damage)
	for tier in slot.get("loot", []):
		if damage < tier.damage:
			return "%s  ·  再打 %d 得 %s" % [earned, tier.damage - damage, tier.item] if data.live else earned
		earned = str(tier.item)
	return earned + "  ·  最高档"

static func band(low: int, high: int) -> String:
	if high == 0: return "参与奖"
	return "第 %d 名" % high if low == high else "第 %d–%d 名" % [low, high]

# Rank boundaries are inclusive; rank zero in rewards is the participation tier.
static func tier(data: Dictionary, rewards: Array) -> int:
	if data.is_empty() or (not data.live and data.killer.is_empty()): return -1
	if data.me.rank <= 0 or data.me.damage < data.minDamage: return -1
	for i in rewards.size():
		if rewards[i].rank == 0 or data.me.rank <= rewards[i].rank: return i
	return -1

static func contribution(data: Dictionary, rewards: Array) -> String:
	if not data.live and data.killer.is_empty(): return "首领撤离，本轮无奖励"
	var i := tier(data, rewards)
	if i < 0:
		if data.me.damage >= data.minDamage: return "伤害已达标，等待排名奖励信息"
		if not data.live: return "未达贡献奖励门槛"
		return "还差 %d 伤害入围" % maxi(0, int(data.minDamage - data.me.damage))
	var low := 1 if i == 0 else int(rewards[i - 1].rank) + 1
	var result := "%s %s · %d 金币" % ["预计" if data.live else "上轮", band(low, rewards[i].rank), rewards[i].gold]
	if data.live and i > 0:
		var cutoff := int(rewards[i - 1].rank)
		if cutoff > 0 and cutoff <= data.players.size():
			var gap := maxi(1, int(data.players[cutoff - 1].damage - data.me.damage) + 1)
			result += "   /   超第 %d 名还差 %d" % [cutoff, gap]
	return result
