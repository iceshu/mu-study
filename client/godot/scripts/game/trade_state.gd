## Server-authoritative trade model. Never owns or writes inventory.
extends RefCounted
signal changed
var open := false
var partner_id := 0
var partner_name := ""
var mine: Dictionary = {}
var theirs: Dictionary = {}
var incoming: Dictionary = {}
var incoming_seconds := 0.0
var outgoing_seconds := 0.0
var message := ""
var result_visible := false

func reset() -> void:
	open = false
	partner_id = 0
	partner_name = ""
	mine = {}
	theirs = {}
	incoming = {}
	incoming_seconds = 0.0
	outgoing_seconds = 0.0
	message = ""
	result_visible = false
	changed.emit()

func receive_request(p: Dictionary) -> void:
	incoming = p.duplicate(true)
	incoming_seconds = 19.0 # conservative: server TTL is 20 seconds from send
	result_visible = false
	changed.emit()

func apply_state(p: Dictionary) -> void:
	open = bool(p.get("open", false))
	incoming = {}
	outgoing_seconds = 0.0
	if open:
		partner_id = int(p.get("partnerId", 0))
		partner_name = str(p.get("partnerName", ""))
		mine = p.get("mine", {}).duplicate(true)
		theirs = p.get("theirs", {}).duplicate(true)
		message = "服务器已更新报价；请重新核对后锁定"
		result_visible = false
	# Preserve the exact final offers for the receipt after open=false.
	changed.emit()

func apply_result(p: Dictionary) -> void:
	var msg := str(p.get("msg", ""))
	message = "交易完成（背包以服务器同步为准）" if bool(p.get("ok", false)) and msg == "ok" else reason(msg)
	if msg == "asked":
		mine = {}
		theirs = {}
		partner_name = "等待回应"
		outgoing_seconds = 20.0
	elif not open:
		outgoing_seconds = 0.0
	result_visible = true
	# Offer/lock refusals also use 1070: they do NOT close a live trade.
	changed.emit()

static func reason(msg: String) -> String:
	return str({"asked": "交易请求已发送，等待对方（20秒）", "declined": "对方拒绝了交易", "cancelled": "交易已取消（对方取消、离线、死亡或换图）", "no request": "请求已过期或被替换", "too far": "距离过远，请靠近至3格内", "offer changed": "物品或金币已变化，交易未完成", "bag full": "背包空间不足", "partner bag full": "对方背包空间不足", "trading": "已有交易进行中", "bad slot": "报价无效，请检查物品和金币", "dead": "死亡状态无法交易"}.get(msg, msg))
