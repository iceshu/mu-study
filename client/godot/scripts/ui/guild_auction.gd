extends VBoxContainer

signal request(lot: int, price: int)

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin =  preload("res://scripts/ui/hud_panel_style.gd")
var received := 0
var clocks := []
var bids := []
var banner: HBoxContainer
var cards: VBoxContainer
var rules: Label

func _ready() -> void:
	add_theme_constant_override("separation", 9)
	resized.connect(_fit)

func _label(parent: Control, text: String, ink: Color, fs := 16) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", fs)
	label.add_theme_color_override("font_color", ink)
	parent.add_child(label)
	return label

func _icon(parent: Control, texture: Texture2D, width: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(width, width)
	parent.add_child(icon)
	return icon

func update_snapshot(tab: String, data: Dictionary) -> void:
	received = Time.get_ticks_msec()
	render(tab, data)

func render(tab: String, data: Dictionary) -> void:
	visible = tab == "auction"
	if not visible:
		return
	for child in get_children():
		remove_child(child)
		child.queue_free()
	clocks.clear()
	bids.clear()
	banner = null
	cards = null
	var names := {}
	var balance := -1
	for row in data.get("members", []):
		names[int(row.accountId)] = row.name
		if int(row.accountId) == GameApp.my_account_id:
			balance = int(row.get("balance", 0))
	if balance < 0:
		_label(self, "请先加入战盟", MU.TEXT_SUB)
		return
	banner = HBoxContainer.new()
	banner.add_theme_constant_override("separation", 12)
	add_child(banner)
	_icon(banner, preload("res://assets/ui/portraits/boss_32.png"), 44)
	var title := VBoxContainer.new()
	banner.add_child(title)
	_label(title, "远征战利品", MU.TEXT_GOLD, 20)
	_label(title, "击败每周远征首领后开启竞拍", MU.TEXT_SUB, 14)
	banner.add_spacer(false)
	_label(banner, "可用贡献   %d" % balance, MU.TEXT_GOLD, 17)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	cards = VBoxContainer.new()
	cards.size_flags_horizontal = SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 8)
	scroll.add_child(cards)
	for lot in data.get("lots", []):
		_card(lot, names, balance)
	if bids.is_empty():
		_label(cards, "暂无拍品   ·   前往远征，合力讨伐首领", MU.TEXT_SUB).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rules = _label(self, "领先时冻结贡献，不能退盟或解散；被超价即返还。成交后邮件发放。", MU.TEXT_SUB, 14)
	_fit()
	_process(0)

func _card(lot: Dictionary, names: Dictionary, balance: int) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MU._flat_box(Color("251e15"), Color("987539"), 1, 6, 12, 9))
	cards.add_child(card)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	card.add_child(line)
	var path := "res://assets/ui/icons/item_%d.png" % int(lot.tpl)
	var icon := _icon(line, load(path) if ResourceLoader.exists(path) else preload("res://assets/ui/portraits/boss_32.png"), 72)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(info)
	var bidder := int(lot.bidder)
	var mine := bidder == GameApp.my_account_id
	var title := _label(info, "%s  × %d" % [lot.name, lot.count], MU.TEXT_GOLD, 19)
	title.clip_text = true
	_label(info, ("当前  %d" % lot.price if bidder else "起拍  %d" % lot.next) + "  贡献    ·    加价  %d" % lot.step, MU.TEXT_MAIN, 15)
	var lead := _label(info, "领先者   %s" % names.get(bidder, "—") if bidder else "暂无出价", MU.TEXT_OK if mine else MU.TEXT_SUB, 14)
	lead.clip_text = true
	lead.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var action := VBoxContainer.new()
	action.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(action)
	var clock := _label(action, "", MU.TEXT_SUB, 14)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bid := Button.new()
	bid.custom_minimum_size = Vector2(142, 46)
	bid.disabled = mine or balance < int(lot.next)
	bid.text = "我已领先" if mine else ("贡献不足" if bid.disabled else "出价  %d" % lot.next)
	PanelSkin.chip(bid, not bid.disabled)
	bid.pressed.connect(func(): request.emit(int(lot.lot), int(lot.next)))
	action.add_child(bid)
	bids.append(bid)
	clocks.append({"end": received + int(lot.left) * 1000, "label": clock, "icon": icon})

func _fit() -> void:
	if not is_instance_valid(banner) or not is_instance_valid(cards):
		return
	var compact := size.y < 300
	banner.get_child(0).custom_minimum_size = Vector2.ONE * (44 if compact else 76)
	for row in clocks:
		row.icon.custom_minimum_size = Vector2.ONE * (72 if compact else 112)

func _process(_delta: float) -> void:
	if not visible:
		return
	for i in clocks.size():
		var row: Dictionary = clocks[i]
		var left := maxi(0, ceili((row.end - Time.get_ticks_msec()) / 1000.0))
		row.label.text = "剩余  %02d:%02d:%02d" % [left / 3600, left / 60 % 60, left % 60]
		if left == 0:
			bids[i].disabled = true
			bids[i].text = "结算中"
