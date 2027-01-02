extends VBoxContainer

signal request(payload: Dictionary)
const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
var received := 0
var page := 0
var data := {}
var officer := false
var clock: Label
var fight: Button
var aura: Label
var amount: LineEdit
var choice: OptionButton
var rows: VBoxContainer
var last_second := -1
var last_strike := -3000
var own_pending := false

func _ready() -> void:
	GameApp.attr_sync.connect(func(_a): _aura())
	GameApp.inventory.changed.connect(func():
		if visible and page == 1:
			_render_page(1)
	)

func _row(parent: Control) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	parent.add_child(line)
	return line

func _text(parent: Control, value: String, ink := MU.TEXT_MAIN, fs := 16) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_color_override("font_color", ink)
	label.add_theme_font_size_override("font_size", fs)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.clip_text = parent is HBoxContainer
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String, cb: Callable, active := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.x = 72
	b.add_theme_font_size_override("font_size", 16)
	PanelSkin.chip(b, active)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func render(tab: String, snapshot: Dictionary) -> void:
	if int(data.get("guildId", 0)) != int(snapshot.get("guildId", 0)):
		page = 0
	data = snapshot
	visible = tab == "ops" and data.get("ops") is Dictionary
	_render_page(page)

func _render_page(index: int) -> void:
	page = index
	clock = null
	aura = null
	fight = null
	last_second = -1
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if not visible:
		return
	officer = int(data.leaderId) == GameApp.my_account_id
	for m in data.members:
		if int(m.accountId) == GameApp.my_account_id and m.get("role") == "officer":
			officer = true
	var pending := 0
	own_pending = false
	for entry in data.ops.bank.entries:
		if entry.status == "pending":
			pending += 1
			own_pending = own_pending or int(entry.owner) == GameApp.my_account_id
	var nav := _row(self)
	var titles := ["召唤与领地", "共享盟库", "审批记录 · %d" % pending]
	for i in titles.size():
		var b := _button(nav, titles[i], _render_page.bind(i), i == index)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)
	match index:
		0: _summon(data.ops.boss)
		1: _bank(data.ops)
		2: _history(data.ops)

func _summon(boss: Dictionary) -> void:
	var banner := _row(rows)
	var icon := TextureRect.new()
	icon.texture = preload("res://assets/ui/portraits/boss_32.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(60, 60)
	banner.add_child(icon)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	banner.add_child(info)
	_text(info, "%s    %d / %d" % [boss.name, boss.left, boss.hp], MU.TEXT_GOLD, 19)
	clock = _text(info, "", MU.TEXT_SUB, 15)
	fight = _button(banner, "出击" if boss.status == "active" else "召唤", _fight, true)
	var damage := 0
	if boss.damage is Dictionary:
		damage = int(boss.damage.get(str(GameApp.my_account_id), 0))
	_text(rows, "我的贡献  %d    每 %d 伤害寄送 %s ×1，达标击杀再加 1" % [damage,boss.minimum,boss.reward], MU.TEXT_MAIN, 15)
	aura = _text(rows, "", MU.TEXT_OK)
	_aura()
	for zone in data.ops.zones:
		var location := QuestState.map_label(str(zone.map))
		_text(rows, "%s  ·  %s (%d, %d)   半径 %d   双攻 +%d" % ["已占领" if zone.owned else "战图据点 %d" % zone.node,location,zone.x,zone.y,zone.radius,zone.attack], MU.TEXT_SUB if zone.owned else MU.TEXT_MUTED, 15)
	_process(0)

func _aura() -> void:
	if not is_instance_valid(aura):
		return
	var boost := int(GameApp.latest_attrs.get("territoryAttack", 0))
	aura.text = "领地守护    双攻 +%d · 生效中" % boost if boost > 0 else "领地守护    进入已占领区域生效"

func _process(_dt: float) -> void:
	if not visible or not is_instance_valid(clock):
		return
	var now := Time.get_ticks_msec()
	var elapsed := int((now - received) / 1000.0)
	if last_second == elapsed:
		return
	last_second = elapsed
	var boss: Dictionary = data.ops.boss
	var active: bool = boss.status == "active"
	var left := maxi(0, int(boss.seconds if active else boss.cooldown) - elapsed)
	var state := str({"killed":"已击杀", "expired":"已超时", "idle":"待召唤"}.get(boss.status, "剩余"))
	if active:
		clock.text = "剩余 %02d:%02d   ·   每 2 秒可出击" % [left / 60, left % 60]
		fight.disabled = left == 0 or now - last_strike < 2000
	else:
		clock.text = "%s  ·  %s  ·  %d 资金" % [state,"冷却 %d 秒" % left if left > 0 else "盟主 / 副盟主",boss.cost]
		fight.disabled = left > 0 or not officer

func _fight() -> void:
	var boss: Dictionary = data.ops.boss
	if boss.status == "active":
		last_strike = Time.get_ticks_msec()
		fight.disabled = true
	request.emit({"guildId":data.guildId,"rev":int(boss.rev),"action":"strike" if boss.status == "active" else "summon"})

func _bank(ops: Dictionary) -> void:
	var bank: Dictionary = ops.bank
	var used := 0
	for count in bank.items.values():
		used += int(count)
	_text(rows, "盟库   金币 %d / %d     宝石 %d / %d" % [bank.gold,ops.goldCap,used,ops.capacity], MU.TEXT_GOLD, 17)
	var inputs := _row(rows)
	choice = OptionButton.new()
	choice.size_flags_horizontal = SIZE_EXPAND_FILL
	choice.custom_minimum_size.y = 44
	choice.add_theme_font_size_override("font_size", 15)
	inputs.add_child(choice)
	_option("金币", 0, -1, GameApp.inventory.gold, int(bank.gold))
	for key in ops.names:
		var found := false
		for slot in GameApp.inventory.bag:
			var it: Dictionary = GameApp.inventory.bag[slot]
			if int(it.tplId) == int(key):
				found = true
				_option("%s #%d" % [ops.names[key],int(slot)+1], int(key), int(slot), int(it.count), int(bank.items.get(key,0)))
		if not found:
			_option(ops.names[key], int(key), -1, 0, int(bank.items.get(key,0)))
	amount = LineEdit.new()
	amount.placeholder_text = "数量"
	amount.max_length = 10
	amount.custom_minimum_size.x = 118
	amount.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	inputs.add_child(amount)
	var actions := _row(rows)
	for key in ["deposit","withdraw"]:
		var b := _button(actions, "申请存入" if key == "deposit" else "申请提取", _apply.bind(key), key == "deposit")
		b.disabled = own_pending
		b.size_flags_horizontal = SIZE_EXPAND_FILL
	_text(rows, "已有申请，请到审批记录查看或撤回" if own_pending else "存入立即托管 · 盟主或副盟主审批 · 提取与退回通过邮件送达", MU.TEXT_SUB, 15)

func _option(title: String, tpl: int, slot: int, bag: int, stock: int) -> void:
	choice.add_item("%s   身上 %d   库存 %d" % [title,bag,stock])
	choice.set_item_metadata(choice.item_count-1, {"tpl":tpl,"slot":slot,"bag":bag,"stock":stock})

func _apply(action: String) -> void:
	var v: Dictionary = choice.get_selected_metadata()
	var n := int(amount.text)
	if not amount.text.is_valid_int() or n < 1 or n > int(v.bag if action == "deposit" else v.stock) or (v.tpl > 0 and n > 99):
		GameApp.toast.emit("请检查数量与库存，宝石单次最多 99")
		return
	request.emit({"guildId":data.guildId,"rev":int(data.ops.bank.rev),"action":action,"count":n,"kind":"gold" if v.tpl == 0 else "item","tpl":v.tpl,"slot":v.slot,"token":GameApp.inventory.bag_token})

func _history(ops: Dictionary) -> void:
	if ops.bank.entries.is_empty():
		_text(rows, "暂无申请", MU.TEXT_MUTED)
	for v in ops.bank.entries:
		var row := _row(rows)
		row.custom_minimum_size.y = 44
		var item: String = ops.names.get(str(int(v.tpl)), "金币")
		_text(row, "#%d  %s  ·  %s %s ×%d" % [v.id,v.name,"存" if v.action == "deposit" else "取",item,v.count], MU.TEXT_MAIN, 15)
		if v.status == "pending":
			if officer:
				_button(row, "批准", _review.bind("approve",v.id), true)
				_button(row, "拒绝", _review.bind("reject",v.id))
			elif int(v.owner) == GameApp.my_account_id:
				_button(row, "撤回", _review.bind("cancel",v.id))
			else:
				_text(row, "待审", MU.TEXT_SUB).size_flags_horizontal = SIZE_SHRINK_END
		else:
			var verdict: String = {"approve":"已批准","reject":"已拒绝","cancel":"已撤回"}.get(v.status, "")
			_text(row, verdict, MU.TEXT_OK if v.status == "approve" else MU.TEXT_MUTED).size_flags_horizontal = SIZE_SHRINK_END

func _review(action: String, id: int) -> void:
	request.emit({"guildId":data.guildId,"action":action,"request":id,"rev":int(data.ops.bank.rev)})
