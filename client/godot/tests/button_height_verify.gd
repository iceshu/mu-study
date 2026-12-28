extends SceneTree

# P2-1: 玩家主按钮高度 ≥44 + 主 CTA 走 primary 贴皮 + 金字验证。
# 只锁本批审计清单内的按钮，不把装饰性小按钮（关闭 ✕、步进 +/-）
# 拉进 44px。
#
# xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/button_height_verify.gd

var failures := 0
const OUT := "/home/hatch/workspace/verification/button-height"
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

# ---- helpers --------------------------------------------------------------

# 主 CTA = 走 primary 贴皮（贴皮 modulate 为暖色面）或 金字（font_color TEXT_GOLD/GOLD_HI/BTN_GOLD）。
# shop 的 _style_gold_cta 用 secondary 贴皮 + 金字，也视为 primary CTA。
func _is_primary_chrome(btn: Button) -> bool:
	if btn == null:
		return false
	var sb = btn.get_theme_stylebox("normal", "Button")
	if sb is StyleBoxTexture:
		var m: Color = sb.modulate_color
		if abs(m.r - 1.08) < 0.02 and abs(m.g - 1.02) < 0.02 and abs(m.b - 0.92) < 0.02:
			return true
	var c: Color = btn.get_theme_color("font_color", "Button")
	return c != null and (c == MuTheme.TEXT_GOLD or c == MuTheme.GOLD_HI or c == Color(0.62, 0.42, 0.14, 1))

func _check_btn(btn: Button, panel: String, name: String, min_h: float, want_primary: bool) -> void:
	var h: float = btn.custom_minimum_size.y if btn else -1.0
	var ok_h := btn != null and h >= min_h
	var ok_p := (not want_primary) or _is_primary_chrome(btn)
	check(ok_h and ok_p, "%s/%s: h=%.0f primary_chrome=%s want_primary=%s" % [panel, name, h, _is_primary_chrome(btn) if btn else false, want_primary])

# 在节点树中按文本递归查找第一个包含指定片段的 Button（用于动态生成的行内按钮）。
func _find_first(from: Node, fragment: String) -> Button:
	if from is Button and fragment in from.text:
		return from as Button
	for child in from.get_children():
		var found := _find_first(child, fragment)
		if found != null:
			return found
	return null

# ---- run ------------------------------------------------------------------

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app: Node = root.get_node("GameApp")
	app.offline = true

	# ---------------------------------------------------------------- login
	var login: Control = load("res://scenes/mu_activity_login.tscn").instantiate() as Control
	root.add_child(login)
	await process_frame
	var login_btn: Button = login.get_node_or_null("Center/Panel/Margin/VBox/BtnRow/LoginBtn") as Button
	_check_btn(login_btn, "login", "登录", 44.0, true)
	# 次要：关闭（已 44，secondary，不升 primary）
	var retry: Button = login.get_node_or_null("Center/Panel/Margin/VBox/CloseBtn") as Button
	_check_btn(retry, "login", "关闭", 44.0, false)
	login.queue_free()

	# ---------------------------------------------------------------- register
	var reg: Control = load("res://scenes/mu_register_dialog.tscn").instantiate() as Control
	root.add_child(reg)
	await process_frame
	var reg_btn: Button = reg.get_node_or_null("Center/Panel/Margin/VBox/BtnRow/RegisterBtn") as Button
	var reg_cancel: Button = reg.get_node_or_null("Center/Panel/Margin/VBox/BtnRow/CancelBtn") as Button
	_check_btn(reg_btn, "register", "註冊", 44.0, true)
	_check_btn(reg_cancel, "register", "取消", 44.0, false)
	reg.queue_free()

	# ---------------------------------------------------------------- shop
	var shop: Control = load("res://scripts/ui/shop_ui.gd").new() as Control
	root.add_child(shop)
	await process_frame
	shop.open_shop(1)
	var shop_action: Button = _find_first(shop, "购买")
	_check_btn(shop_action, "shop", "购买(action)", 44.0, true)
	var shop_confirm: Button = _find_first(shop, "确认交易")
	_check_btn(shop_confirm, "shop", "确认交易(confirm)", 44.0, true)
	shop.queue_free()

	# ---------------------------------------------------------------- skills
	var skills: Control = load("res://scripts/ui/skills_panel.gd").new() as Control
	root.add_child(skills)
	await process_frame
	var first_learn: Button = _find_first(skills, "学习")
	_check_btn(first_learn, "skills", "学习", 44.0, true)
	var first_up: Button = _find_first(skills, "升至")
	_check_btn(first_up, "skills", "升至", 44.0, true)
	skills.queue_free()

	# ---------------------------------------------------------------- item_detail
	var hud: Control = load("res://scripts/ui/mu_hud.gd").new() as Control
	root.add_child(hud)
	await process_frame
	app.inventory.apply_sync({"slots": [{"slot": 0, "tplId": 1, "count": 1}], "equip": [], "gold": 9999})
	hud._on_item_pressed(0)
	var detail: Control = hud.item_detail
	if detail != null:
		var action: Button = detail.action as Button
		_check_btn(action, "item_detail", "装备/使用(action)", 44.0, true)
	hud.queue_free()

	# ---------------------------------------------------------------- mail
	var mail: Control = load("res://scripts/ui/mail_ui.gd").new() as Control
	root.add_child(mail)
	await process_frame
	var mails: Array = [{"id": 1, "sender": "系统", "title": "测试", "body": "", "isClaimed": false, "attachments": [{"tplId": 1, "count": 1}]}]
	mail._on_mail_list({"ok": true, "mails": mails})
	await process_frame
	var claim_btn: Button = _find_first(mail, "领取")
	_check_btn(claim_btn, "mail", "领取", 44.0, true)
	mail.queue_free()

	# ---------------------------------------------------------------- quest
	var quest: Control = load("res://scripts/ui/quest_ui.gd").new() as Control
	# The catalog defaults to navigation; only an NPC offer shows Accept.
	app.quest_state.set_npc_quests([1])
	root.add_child(quest)
	quest.open_quest(1)
	await process_frame
	var accept_btn: Button = _find_first(quest, "接受")
	check(accept_btn != null and accept_btn.is_visible_in_tree(), "quest/接受: visible NPC offer")
	_check_btn(accept_btn, "quest", "接受", 44.0, true)
	quest.queue_free()

	# ---------------------------------------------------------------- trade
	var trade: Control = load("res://scripts/ui/trade_ui.gd").new() as Control
	root.add_child(trade)
	await process_frame
	trade.show_player_menu(2, "测试玩家")
	await process_frame
	var invite_btn: Button = _find_first(trade, "邀请交易")
	_check_btn(invite_btn, "trade", "邀请交易", 44.0, false)
	trade.queue_free()
	# lock/submit 需双方进入交易（在线）：离线下模拟 open 态并刷新。
	var trade2: Control = load("res://scripts/ui/trade_ui.gd").new() as Control
	root.add_child(trade2)
	await process_frame
	var ts = app.trade_state as Object
	ts.open = true
	ts.partner_name = "测试玩家"
	ts.mine = {"items": [], "gold": 0, "locked": false}
	ts.changed.emit()
	await process_frame
	var lock_btn: Button = _find_first(trade2, "锁定并确认成交")
	_check_btn(lock_btn, "trade", "锁定并确认成交", 44.0, true)
	var submit_btn: Button = _find_first(trade2, "提交完整报价")
	_check_btn(submit_btn, "trade", "提交完整报价", 44.0, true)
	trade2.queue_free()

	# ---------------------------------------------------------------- guild
	var guild: Control = load("res://scripts/ui/guild_ui.gd").new() as Control
	root.add_child(guild)
	await process_frame
	var create_btn: Button = _find_first(guild, "创建")
	_check_btn(create_btn, "guild", "创建战盟", 44.0, true)
	guild.queue_free()

	# ---------------------------------------------------------------- gear/chaos (confirm)
	var gear: Control = load("res://scripts/ui/gear_panel.gd").new() as Control
	root.add_child(gear)
	await process_frame
	gear.build("合成测试")
	await process_frame
	var confirm_btn: Button = _find_first(gear, "确认")
	_check_btn(confirm_btn, "gear", "确认(compose)", 44.0, true)
	gear.queue_free()

	# ---------------------------------------------------------------- confirm dialog (36→44)
	var dlg: Control = load("res://scenes/mu_confirm_dialog.tscn").instantiate() as Control
	root.add_child(dlg)
	await process_frame
	var dlg_confirm: Button = dlg.get_node_or_null("Panel/Margin/VBox/BtnRow/ConfirmBtn") as Button
	var dlg_secondary: Button = dlg.get_node_or_null("Panel/Margin/VBox/BtnRow/SecondaryBtn") as Button
	_check_btn(dlg_confirm, "confirm_dialog", "确定", 44.0, true)
	_check_btn(dlg_secondary, "confirm_dialog", "取消", 44.0, false)
	dlg.queue_free()

	# ---------------------------------------------------------------- 装饰性小按钮不纳入 44 锁定
	var deco: Control = load("res://scripts/ui/settings_ui.gd").new() as Control
	root.add_child(deco)
	await process_frame
	# settings 的 tab / choice / toggle 本批只统一高度（已 44），不升 primary
	var tab_ops: Button = _find_first(deco, "操作")
	if tab_ops != null:
		check(tab_ops.custom_minimum_size.y >= 44, "settings: tab 操作 ≥44 (高度仅，非 primary)")
	deco.queue_free()

	print("BUTTON_HEIGHT_VERIFY %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
