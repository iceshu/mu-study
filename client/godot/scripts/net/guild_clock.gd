extends RefCounted
## Server-relative deadlines survive panel closes. No reliance on the phone clock.
var guild := -1
var welcome := false
var deadlines := {}
var warned := {}
var next_tick := 0

func sync(data: Dictionary, now: int, notify: Callable) -> void:
	var id := int(data.guildId)
	if id != guild:
		welcome = guild == 0 and id > 0
		if welcome:
			notify.call("欢迎加入%s！打开战盟日常，向盟友问好" % data.name)
		guild = id
		warned.clear()
	deadlines.clear()
	if id <= 0:
		return
	var times := {"日常": int(data.get("dailyResetIn", 0)), "首领": int(data.get("raidResetIn", 0))}
	for lot in data.get("lots", []):
		if lot.left > 0:
			times["拍卖"] = mini(int(times.get("拍卖", lot.left)), int(lot.left))
	for key in times:
		if times[key] > 0:
			deadlines[key] = now + times[key] * 1000
			if times[key] > 300:
				warned.erase(key)
		else:
			warned.erase(key)

func tick(now: int, notify: Callable, refresh: Callable) -> void:
	if deadlines.is_empty() or now < next_tick:
		return
	next_tick = now + 1000
	var expired := false
	var alerts := PackedStringArray()
	for key in deadlines.keys():
		var seconds := ceili((deadlines[key] - now) / 1000.0)
		if seconds <= 0:
			deadlines.erase(key)
			warned.erase(key)
			expired = true
		elif seconds <= 300 and not warned.has(key):
			warned[key] = true
			alerts.append("%s %s 后%s" % [key, duration(seconds), "结束" if key == "拍卖" else "重置"])
	if alerts.size():
		notify.call("战盟 · " + "，".join(alerts))
	if expired:
		refresh.call()

static func duration(seconds: int) -> String:
	return ("%d天 " % (seconds / 86400) if seconds >= 86400 else "") + "%02d:%02d:%02d" % [seconds / 3600 % 24, seconds / 60 % 60, seconds % 60]
