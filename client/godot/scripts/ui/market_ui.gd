extends Control

const GOLD := Color("f6cf80")
const IVORY := Color("f5e9d1")
const MUTED := Color("b4a996")
const LINE := Color("584329")
const JADE := Color("82deae")
const CATEGORIES := ["全部", "武器", "防具", "宝石", "消耗", "其他"]
const SORTS := ["", "price", "expensive", "level", "ending"]
var initial_slot := -1
var panel: PanelContainer
var layout: VBoxContainer
var rows: VBoxContainer
var status: Label
var search: LineEdit
var page := 0
var category := 0
var sorting := 0
var query := ""
var tab := 0
var season_open := false
var season: Dictionary = {}
const StallUI = preload("res://scripts/ui/stall_ui.gd")
var suggestions: HBoxContainer
var receipts := []
var stall := false
var stall_id := 0
var stall_name := ""
var rules: Dictionary = {}
var listings: Array = []
var more := false
var offset := 0
var clocks: Array[Label] = []
var last_second := -1
var selected := -1
var chosen: Dictionary = {}
var price: LineEdit
var hours: OptionButton
var preview: Label
const PriceWatch = preload("res://scripts/ui/pricewatch_ui.gd")
var relist := {}
var reference: Label
var warning: Label
var floor_price := 0
var history := []
var confirmation: ConfirmationDialog
var request_seq := -1
var committing := false
var message := ""
var auction_sale := false
var buyout: LineEdit
var bid_overlay: ColorRect
var bid_input: LineEdit
var bid_panel: PanelContainer
const SCOPES := ["", "", "", "auction", "bids", "watch", "orders"]
var catalog := []
var batches := 1

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Theme.new()
	theme.default_font = MuTheme.body_font()
	theme.default_font_size = 15
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.016, 0.014, 0.76)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel = PanelContainer.new()
	add_child(panel)
	var frame := _box(Color("121213"), Color("ba8c43"), 14, 10)
	frame.shadow_size = 18
	frame.shadow_color = Color(0, 0, 0, 0.7)
	frame.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", frame)
	layout = VBoxContainer.new()
	panel.add_child(layout)
	layout.add_theme_constant_override("separation", 7)
	resized.connect(_fit)
	GameApp.market_reply.connect(_reply)
	GameApp.mail_notify.connect(_auction_alert)
	GameApp.pricewatch_reply.connect(_prices)
	if initial_slot >= 0:
		tab = 2
		_select(initial_slot)
	_refresh()
	_fit()

func _fit() -> void:
	panel.size = Vector2(minf(size.x - 24, 960), minf(size.y - 20, 600))
	panel.position = (size - panel.size) / 2

func _box(bg: Color, edge: Color, x: int, y: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left = x
	box.content_margin_right = x
	box.content_margin_top = y
	box.content_margin_bottom = y
	return box

func _line(parent: Node, gap := 8) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", gap)
	parent.add_child(line)
	return line

func _text(parent: Node, value: String, color := IVORY, font_size := 15, expand := false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	if expand:
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(label)
	return label

func _button(parent: Node, title: String, cb: Callable, active := false, width := 62) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(width, 38)
	b.focus_mode = FOCUS_NONE
	b.add_theme_stylebox_override("normal", _box(Color("d9ad60") if active else Color("25211d"), GOLD if active else LINE, 8, 4))
	b.add_theme_color_override("font_color", Color("221708") if active else GOLD)
	b.add_theme_stylebox_override("hover", _box(Color("52391c"), GOLD, 8, 4))
	b.add_theme_stylebox_override("pressed", _box(Color("735229"), GOLD, 8, 4))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _edit(parent: Node, hint: String) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = hint
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	field.add_theme_stylebox_override("normal", _box(Color("090909"), LINE, 10, 4))
	parent.add_child(field)
	return field

func _refresh() -> void:
	if committing:
		return
	listings = []
	more = false
	if season_open:
		season = {}
		request_seq = GameApp.send_market({"action":"season"})
		message = "查询中…" if request_seq >= 0 else "未连接服务器"
		_render()
		return
	if stall and tab == 3:
		receipts = []
		request_seq = GameApp.send_market({"scope":"stall", "action":"stallSales"})
		message = "查询中…" if request_seq >= 0 else "未连接服务器"
	elif tab != 2 or rules.is_empty():
		request_seq = GameApp.send_market({"action":"browse", "mine":tab == 1, "scope":"stall" if stall else SCOPES[tab], "stallId":stall_id, "page":page, "category":"" if category == 0 else CATEGORIES[category], "search":query, "sort":SORTS[sorting]})
		message = "查询中…" if request_seq >= 0 else "未连接服务器"
	_render()

func _reply(seq: int, data: Dictionary) -> void:
	if seq != request_seq:
		return
	request_seq = -1
	committing = false
	if not data.get("ok", false):
		message = str(data.get("msg", "交易失败"))
		status.text = message
		return
	if season_open:
		season = data.season
		message = ""
		_render()
		return
	rules = data.config
	if stall and data.action == "stallSales":
		receipts = data.get("sales", [])
		message = ""
		_render()
		return
	if data.action != "browse":
		GameApp.toast.emit(str(data.msg))
		if data.action == "order":
			_change_tab(6)
		elif data.action in ["list", "relist"]:
			_change_tab(1)
		else:
			_refresh()
		return
	catalog = data.get("catalog", [])
	listings = data.get("rows", [])
	more = data.get("more", false)
	offset = int(data.now) - int(Time.get_ticks_msec() / 1000)
	message = ""
	_render()

func _auction_alert(note: Dictionary) -> void:
	if tab < 3 or season_open or note.get("title") != "拍卖 · 出价被超越":
		return
	status.text = str(note.get("msg", "出价被超越，退款请查邮箱")) + "  ·  请刷新"
	status.add_theme_color_override("font_color", Color("ff9871"))

func _toggle_stall() -> void:
	if committing:
		return
	stall = not stall
	rules = {}
	_change_tab(0)

func _visit(l: Dictionary) -> void:
	if committing:
		return
	stall_id = int(l.stallId)
	stall_name = str(l.seller)
	page = 0
	category = 0
	query = ""
	_refresh()

func _change_tab(index: int) -> void:
	if committing:
		return
	stall_id = 0
	stall_name = ""
	sorting = 0
	auction_sale = not stall and index == 2 and tab in [3,4,5]
	tab = index
	page = 0
	category = 0
	query = ""
	selected = -1
	relist = {}
	message = ""
	_refresh()

func _filter(index: int) -> void:
	if committing:
		return
	category = index
	query = search.text.strip_edges()
	page = 0
	_refresh()

func _go(delta: int) -> void:
	if not committing:
		page += delta
		_refresh()

func _watch(id: int) -> void:
	if committing or not panel.visible:
		return
	var watch := PriceWatch.new()
	watch.selected = id
	panel.hide()
	watch.tree_exited.connect(func():
		panel.show()
		if tab == 2 and not chosen.is_empty():
			GameApp.request_pricewatch("info", int(chosen.tplId))
	)
	add_child(watch)

func _open_shop(script: Script) -> void:
	if committing or not panel.visible:
		return
	var shop: Control = script.new()
	panel.hide()
	shop.tree_exited.connect(func():
		panel.show()
		_refresh()
	)
	add_child(shop)

func _render() -> void:
	clocks.clear()
	last_second = -1
	for child in layout.get_children():
		layout.remove_child(child)
		child.queue_free()
	if season_open:
		_render_season()
		_fit.call_deferred()
		return
	var top := _line(layout, 4)
	var title := _text(top, " 玩家摆摊  " if stall else " 交易行 ", GOLD, 24)
	title.add_theme_font_override("font", MuTheme.title_font())
	if stall:
		for i in 4:
			_button(top, ["全部摊位", "我的摊位", "摆摊上架", "成交记录"][i], _change_tab.bind(i), tab == i and stall_id == 0, 92)
		_button(top, "返回交易行", _toggle_stall)
	else:
		for i in [0, 3, 4, 5, 1, 2]:
			_button(top, ["浏览", "我的上架", "出售", "拍卖", "我的竞价", "关注"][i], _change_tab.bind(i), tab == i, 48)
		_button(top, "摆摊", _toggle_stall, false, 50).name = "Stall"
		_button(top, "黑市", _open_shop.bind(preload("res://scripts/ui/blackmarket_ui.gd")), false, 50).name = "BlackMarket"
		_button(top, "价格监控", _watch.bind(0)).name = "PriceWatch"
	var wallet := _text(top, "持有金币   %s   " % _amount(GameApp.inventory.gold), GOLD, 16, true)
	wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_button(top, "✕", queue_free, false, 42)
	layout.add_child(HSeparator.new())
	var ledger := stall and tab == 3
	if tab != 2 and not ledger:
		var filters := _line(layout, 5)
		for i in CATEGORIES.size():
			_button(filters, CATEGORIES[i], _filter.bind(i), category == i, 55)
		search = _edit(filters, "输入物品名")
		search.max_length = 30
		search.text = query
		search.text_submitted.connect(func(_s): _filter(category))
		_button(filters, "搜索", _filter.bind(category))
		var sort := OptionButton.new()
		for s in ["按摊主排列" if stall else ("最高求购" if tab == 6 else "最新上架"), "价格从低到高", "价格从高到低", "强化从高到低"]:
			sort.add_item(s)
		if tab >= 3:
			sort.add_item("即将结束优先")
		sort.select(sorting)
		sort.item_selected.connect(func(i): sorting = i; _filter(category))
		filters.add_child(sort)
	if not stall and int(rules.get("goal",0)) > 0:
		_festival()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	layout.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 5)
	scroll.add_child(rows)
	if ledger:
		StallUI.ledger(self, receipts)
	elif tab == 2:
		_sell()
	else:
		if tab == 6 and not catalog.is_empty():
			_order_form()
		for listing in listings:
			_listing(listing)
		if listings.is_empty() and message.is_empty():
			_text(rows, "\n暂无求购" if tab == 6 else "\n暂无在售物品", MUTED, 18, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var foot := _line(layout)
	status = _text(foot, message, MUTED, 14, true)
	if message.is_empty() and not rules.is_empty():
		status.text = "上架费 %d%%   ·   成交税 %d%%   ·   每人限售 %d 件" % [rules.fee, rules.tax, rules.limit]
		if stall:
			var heading := stall_name + " 的摊位" if stall_id else "离线营业"
			status.text = "%s   ·   限 %d 组   ·   成交税 %d%%   ·   收款及退货请查邮件" % [heading, rules.limit, rules.tax]
	if not stall and tab >= 3 and message.is_empty() and rules.has("increment"):
		status.text = "加价 ≥ %d%%   ·   最后 %d 分钟出价延时 %d 分钟（限 %d 次）" % [rules.increment, rules.extensionMinutes, rules.extensionMinutes, rules.extensionCap]
	if not stall:
		if tab == 6 and message.is_empty():
			status.text = "同款同量自动撮合  ·  最优价优先，同价按时间"
		_button(foot, "求购", _change_tab.bind(6), tab == 6).name = "Orders"
		_button(foot, "赛季榜", _toggle_season, true, 86).name = "Season"
	if ledger:
		if message.is_empty():
			status.text = "仅保留本角色最近 20 笔摆摊成交   ·   不代表未领余额"
		_button(foot, "刷新", _refresh)
	elif tab != 2:
		_button(foot, "刷新", _refresh)
		_button(foot, "上一页", _go.bind(-1)).disabled = page == 0
		_text(foot, " 第 %d 页 " % (page + 1), GOLD)
		_button(foot, "下一页", _go.bind(1)).disabled = not more
	_fit.call_deferred()

func _festival() -> void:
	var track := _line(layout, 12)
	track.name = "Festival"
	var goal := int(rules.goal)
	var burned := int(rules.burned)
	var live := burned >= goal
	_text(track, "商会庆典", GOLD, 16)
	_text(track, "全服今日销毁  %s / %s 金" % [_amount(burned),_amount(goal)], IVORY, 14)
	var progress := ProgressBar.new()
	progress.max_value = goal
	progress.value = burned
	progress.show_percentage = false
	progress.size_flags_horizontal = SIZE_EXPAND_FILL
	progress.size_flags_vertical = SIZE_SHRINK_CENTER
	progress.custom_minimum_size.y = 10
	progress.add_theme_stylebox_override("background", _box(Color("110f0e"), Color("68512e"), 0, 0))
	progress.add_theme_stylebox_override("fill", _box(Color("69c8ae") if live else GOLD, Color("815529"), 0, 0))
	track.add_child(progress)
	_text(track, ("已开启 · 免上架费" if live else "成交税达标免上架费") + "  |  北京时间 08:00 重置", Color("89e4cb") if live else MUTED, 14)

func _toggle_season() -> void:
	if committing:
		return
	season_open = not season_open
	request_seq = -1
	message = ""
	_refresh()

func _render_season() -> void:
	var header := _line(layout)
	var title := _text(header, " 交易赛季   ·   " + str(season.get("month", "月榜")), GOLD, 24, true)
	title.add_theme_font_override("font", MuTheme.title_font())
	_button(header, "刷新", _refresh, false, 84).name = "Refresh"
	_button(header, "返回交易行", _toggle_season, false, 110).name = "Back"
	layout.add_child(HSeparator.new())
	status = _text(layout, message, MUTED, 15, true)
	if season.is_empty():
		return
	status.text = "北京时间自然月   ·   统计一口价和拍卖的税前成交额，不含摆摊   ·   月末前三名邮件领奖"
	var labels := _line(layout)
	for col in [["  名次",100],["卖家",0],["成交额 / 金币",225],["奖励 / 金币",150]]:
		_text(labels, col[0], MUTED, 15, col[1] == 0).custom_minimum_size.x = col[1]
	for i in 3:
		var entry: Dictionary = season.top[i] if i < season.top.size() else {}
		var card := PanelContainer.new()
		card.size_flags_vertical = SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _box(Color("302416") if i == 0 else Color("211e1a"), LINE, 0, 6))
		layout.add_child(card)
		var line := _line(card)
		_text(line, "  第 %d 名" % (i + 1), GOLD, 18).custom_minimum_size.x = 100
		_text(line, entry.get("name", "虚位以待"), IVORY, 18, true)
		_text(line, _amount(int(entry.sales)) if not entry.is_empty() else "—", JADE, 18).custom_minimum_size.x = 225
		_text(line, _amount(int(season.gold[i])), GOLD, 18).custom_minimum_size.x = 150
	var rank := int(season.me.rank)
	var place := "第 %d 名" % rank if rank > 0 else "未上榜"
	_text(layout, " 我的成交额   %s 金币      ·      %s" % [_amount(int(season.me.sales)), place], JADE, 18)

func _amount(n: int) -> String:
	var s := str(n)
	var pos := s.length() - 3
	while pos > 0:
		s = s.insert(pos, ",")
		pos -= 3
	return s

func _item_name(item: Dictionary) -> String:
	var s := ServerRules.item_name(int(item.tplId))
	var level := int(item.get("level", item.get("lvl", 0)))
	if level > 0:
		s += "  +%d" % level
	if int(item.count) > 1:
		s += "  ×%d" % item.count
	return s

func _options(item: Dictionary) -> String:
	var bits := PackedStringArray()
	if item.get("luck", false):
		bits.append("幸运")
	for opt in item.get("exc", []):
		var code := str(opt)
		if code.begins_with("add:"):
			bits.append("追加+%d" % (int(code.substr(4)) * 4))
		elif code.begins_with("socket:"):
			bits.append("孔%d" % int(code.substr(7)))
		else:
			bits.append(ItemAttrView.exc_short(code))
	return " · ".join(bits)

func _card(item: Dictionary) -> HBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(Color("201e1c") if rows.get_child_count() % 2 == 0 else Color("191818"), Color("393128"), 12, 7))
	rows.add_child(card)
	var line := _line(card, 14)
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(48, 48)
	var path := "res://assets/ui/icons/item_%d.png" % int(item.tplId)
	if ResourceLoader.exists(path):
		icon.texture = load(path)
	line.add_child(icon)
	var desc := VBoxContainer.new()
	desc.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(desc)
	var opts := _options(item)
	_text(desc, _item_name(item), JADE if not opts.is_empty() else IVORY, 17, true)
	_text(desc, opts if not opts.is_empty() else "普通物品", MUTED, 13, true)
	return line

func _listing(l: Dictionary) -> void:
	var row := _card(l.item)
	var info := VBoxContainer.new()
	info.custom_minimum_size.x = 144
	row.add_child(info)
	if stall and tab == 0 and stall_id == 0:
		var visit := _button(info, str(l.seller) + " 的摊位", _visit.bind(l), false, 144)
		visit.clip_text = true
	else:
		_text(info, ("求购  " if tab == 6 else "卖家  ") + str(l.seller), IVORY, 14, true)
	if l.has("reserve"):
		_text(info, "自动补货 × %d" % l.reserve, JADE, 13)
	var remaining := _text(info, "", MUTED, 13)
	remaining.set_meta("expires", int(l.expires))
	clocks.append(remaining)
	if l.get("increment", 0) > 0:
		row.add_theme_constant_override("separation", 8)
		info.custom_minimum_size.x = 136
		var amounts := VBoxContainer.new()
		amounts.custom_minimum_size.x = 176
		row.add_child(amounts)
		var leading := bool(l.get("leading", false))
		var outbid := l.has("myBid") and not leading
		var caption := "领先" if leading else ("被超越" if outbid else "当前")
		var tint := Color("ff9871") if outbid else (JADE if leading else GOLD)
		_text(amounts, caption + "  " + _amount(int(l.price)), tint, 16)
		var detail := "一口价  " + _amount(int(l.buyout)) if l.has("buyout") else "无一口价"
		if outbid:
			detail = "我出 %s · 已退邮箱 · 可重新出价" % _amount(int(l.myBid))
		elif leading and not l.has("buyout"):
			detail = "金币已托管"
		elif not leading and not l.mine and not l.has("buyout") and l.has("minimum"):
			detail = "最低出价  " + _amount(int(l.minimum))
		_text(amounts, detail, MUTED, 13)
		var watched := bool(l.get("watching", false))
		_button(row, "已关注" if watched else "关注", _submit.bind({"action":"watch", "id":int(l.id), "watching":not watched}), false, 72)
		if l.mine:
			var locked := int(l.get("minimum", 0)) != int(l.price)
			_button(row, "竞拍中" if locked else "下架", _confirm_listing.bind(l), false, 78).disabled = locked
		else:
			var locked := (leading and not l.has("buyout")) or not l.has("minimum")
			var action := "一口价" if leading else ("再出价" if outbid else "出价")
			if locked:
				action = "领先中" if leading else "已封顶"
			var bid := _button(row, action, _bid_dialog.bind(l), not locked, 78)
			bid.disabled = locked
			remaining.set_meta("bid", bid)
		return
	var prices := VBoxContainer.new()
	prices.custom_minimum_size.x = 132
	row.add_child(prices)
	_text(prices, _amount(int(l.price)) + " 金", GOLD, 17).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var unit := ceili(float(l.price) / int(l.item.count))
	_text(prices, _amount(unit) + " 金 / 件", MUTED, 13).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if tab == 6:
		var rate := int(l.rate)
		var net := int(l.price) - int(l.price) * rate / 100
		_text(row, "已托管" if l.mine else "税 %d%%\n实收 %s" % [rate,_amount(net)], JADE, 14).custom_minimum_size.x = 106
		_button(row, "行情", _watch.bind(int(l.item.tplId)))
		_button(row, "撤单" if l.mine else "供货", _order_confirm.bind(l,net), not l.mine, 84)
		return
	_button(row, "行情提醒", _watch.bind(int(l.item.tplId)))
	if l.mine:
		_button(row, "重挂", _relist.bind(l))
	_button(row, "下架" if l.mine else "购买", _confirm_listing.bind(l), not l.mine, 84)

func _process(_dt: float) -> void:
	var second := int(Time.get_ticks_msec() / 1000)
	if second == last_second:
		return
	last_second = second
	for label in clocks:
		var secs := maxi(0, int(label.get_meta("expires")) - offset - second)
		if label.has_meta("bid") and secs == 0:
			label.get_meta("bid").disabled = true
			label.text = "已到期 · 请刷新"
			continue
		if secs < 300:
			label.add_theme_color_override("font_color", Color("ff9871"))
			if tab >= 3 and secs > 0:
				label.text = "剩余 %02d:%02d · 即将结束" % [secs / 60, secs % 60]
				continue
		label.text = "剩余 %02d 时 %02d 分" % [secs / 3600, secs / 60 % 60] if secs >= 60 else "剩余 %d 秒" % secs

func _relist(listing: Dictionary) -> void:
	if committing:
		return
	tab = 2
	batches = 1
	auction_sale = false
	selected = -1
	relist = listing
	chosen = listing.item
	_request_prices()
	_render()

func _request_prices() -> void:
	floor_price = 0
	history = []
	if not chosen.is_empty():
		GameApp.request_pricewatch("info", int(chosen.tplId))

func _prices(data: Dictionary) -> void:
	if tab != 2 or chosen.is_empty() or int(data.get("id", -1)) != int(chosen.tplId):
		return
	floor_price = int(data.get("floor", 0))
	history = data.get("history", [])
	if is_instance_valid(reference) and reference.is_visible_in_tree():
		if stall:
			StallUI.suggest(self, suggestions)
		_quote(price.text)

func _select(slot: int) -> void:
	batches = 1
	relist = {}
	chosen = GameApp.inventory.bag.get(slot, {}).duplicate(true)
	selected = slot if not chosen.is_empty() else -1
	_request_prices()
	if is_instance_valid(rows):
		_render()

func _sell() -> void:
	if selected < 0 and relist.is_empty():
		_text(rows, "从背包选择物品  ·  整组出售", GOLD, 17)
		for slot in GameApp.inventory.bag:
			var line := _card(GameApp.inventory.bag[slot])
			_button(line, "选择", _select.bind(slot), true, 88)
		if GameApp.inventory.bag.is_empty():
			_text(rows, "背包暂无物品", MUTED)
		return
	var line := _card(chosen)
	_button(line, "行情提醒", _watch.bind(int(chosen.tplId)))
	if relist.is_empty():
		_button(line, "重新选择", _select.bind(-1))
	else:
		_text(line, "原价 %s 金" % _amount(int(relist.price)), GOLD)
		_button(line, "取消重挂", _change_tab.bind(1))
	if rules.is_empty():
		return
	if relist.is_empty() and not stall and rules.has("auctionHours"):
		_button(line, "一口价", _sale_mode.bind(false), not auction_sale)
		_button(line, "拍卖", _sale_mode.bind(true), auction_sale)
	reference = _text(rows, "", JADE, 15, true)
	if stall:
		suggestions = _line(rows)
		StallUI.suggest(self, suggestions)
	if stall and relist.is_empty() and int(chosen.count) > 1:
		var batch := OptionButton.new()
		for n in range(1, int(chosen.count)+1):
			if int(chosen.count) % n == 0:
				batch.add_item("整组出售" if n == 1 else "每批 %d 件 · 自动补 %d 次" % [int(chosen.count)/n,n-1],n)
				if batches == n:
					batch.select(batch.item_count-1)
		batch.item_selected.connect(func(i): batches = batch.get_item_id(i); _render())
		line.add_child(batch)
	var form := _line(rows)
	_text(form, "起拍价" if auction_sale else ("每批售价" if batches > 1 else "整组一口价"), GOLD)
	price = _edit(form, "输入金币数量")
	price.max_length = 10
	if auction_sale:
		buyout = _edit(form, "一口价（选填）")
		buyout.max_length = 10
	hours = OptionButton.new()
	for h in (rules.auctionHours if auction_sale else rules.hours):
		hours.add_item("%d 小时" % h, int(h))
	hours.item_selected.connect(func(_index): _quote(price.text))
	form.add_child(hours)
	_button(form, "确认上架" if relist.is_empty() else "确认重挂", _confirm_sale, true, 106)
	warning = _text(rows, "", Color("ff9871"), 15, true)
	preview = _text(rows, "", IVORY)
	price.text_changed.connect(_quote)
	if auction_sale:
		buyout.text_changed.connect(func(_v): _quote(price.text))
	if not relist.is_empty():
		price.text = str(int(relist.price))
	_quote(price.text)
	_text(rows, ("下线后仍可出售，倒计时不停。" if stall else "上架费不退；到期未售出的物品通过系统邮件退回。") + " 成交金币及到期物品通过系统邮件发放。", MUTED, 14)

func _sale_mode(enabled: bool) -> void:
	auction_sale = enabled
	_render()

func _quote(value: String) -> void:
	var recent := "暂无成交" if history.is_empty() else "最近成交 %s 金   ·   近 %d 笔%s" % [_amount(int(history.back().unit)), history.size(), PriceWatch.trend(history)]
	var lowest := "—" if floor_price == 0 else _amount(floor_price) + " 金"
	reference.text = "同款单价（含不同强化）   %s   ·   他人在售最低 %s" % [recent, lowest]
	warning.text = ""
	warning.hide()
	var n := int(value)
	if not value.is_valid_int() or n <= 0 or n > int(rules.maxPrice):
		preview.text = "请输入 1 至 %s 的整数" % _amount(int(rules.maxPrice))
		return
	var fee := (n * int(rules.fee) + 99) / 100
	var unit := ceili(float(n) * batches / int(chosen.count))
	var baseline := floor_price if floor_price else (0 if history.is_empty() else int(history.back().unit))
	if unit < baseline:
		warning.text = "低价提醒：单价 %s 金低于%s %s 金，请核对整组价格。" % [_amount(unit), "在售最低" if floor_price else "最近成交", _amount(baseline)]
		warning.show()
	var duration := hours.get_selected_id() if is_instance_valid(hours) else 0
	var expiry := _expiry_preview(duration)
	preview.text = "现在扣上架费 %s 金（%d%%）   ·   售出后扣税   ·   单价 %s 金 / 件" % [_amount(fee), rules.fee, _amount(unit)]
	preview.text += "\n" + _proceeds("起拍成交" if auction_sale else "成交", n, fee)
	if batches > 1:
		preview.text += "\n共 %d 批 · 每批 %d 件 · 售完补下一批，原到期时间不变" % [batches,int(chosen.count)/batches]
	if not expiry.is_empty():
		preview.text += "\n" + expiry
	if auction_sale and buyout.text.is_valid_int() and int(buyout.text) > n and int(buyout.text) <= int(rules.maxPrice):
		preview.text += "\n" + _proceeds("一口价", int(buyout.text), fee)

func _order_form() -> void:
	var bar := _line(rows)
	_text(bar, "发布求购", GOLD, 18)
	var pick := OptionButton.new()
	for id in catalog:
		pick.add_item(ServerRules.item_name(int(id)),int(id))
	bar.add_child(pick)
	var qty := _edit(bar, "数量 1–99")
	qty.max_length = 2
	var total := _edit(bar, "整单金币")
	total.max_length = 10
	var duration := OptionButton.new()
	for h in rules.auctionHours:
		duration.add_item("%d 小时" % h,int(h))
	bar.add_child(duration)
	_button(bar, "托管发布", func():
		var n := int(qty.text)
		var cost := int(total.text)
		if not qty.text.is_valid_int() or not total.text.is_valid_int() or n < 1 or n > 99 or cost < 1 or cost > mini(int(rules.maxPrice),GameApp.inventory.gold):
			status.text = "请核对数量、总价与金币余额"
			return
		var item := {"tplId":pick.get_selected_id(),"count":n}
		_confirm("发布求购", "%s · 托管 %s 金 · %d 小时\n同量一口价按最低卖价自动成交，差价与物品寄至邮箱。\n未成交可撤单，到期自动退款。" % [_item_name(item),_amount(cost),duration.get_selected_id()], {"action":"order","price":cost,"item":item,"hours":duration.get_selected_id()})
	, true, 104)
	_text(rows, "跨图成交加税  ·  不足 1 万 +1%   /   1 万起 +2%   /   10 万起 +3%", MUTED, 14)

func _order_confirm(l: Dictionary, net: int) -> void:
	if l.mine:
		_confirm("撤销求购", "撤单后 %s 金退至邮箱。" % _amount(int(l.price)), {"action":"cancel","id":int(l.id)})
	else:
		_confirm("确认供货", "从背包交付 %s\n成交税 %d%% · 邮件实收 %s 金" % [_item_name(l.item),l.rate,_amount(net)], {"action":"fill","id":int(l.id),"rate":int(l.rate)})

func _proceeds(basis: String, n: int, fee: int) -> String:
	var tax := n * int(rules.tax) / 100
	return "%s（同图）   ·   成交税 %s 金（%d%%）   ·   到账 %s 金   ·   扣费后净得 %s 金" % [basis, _amount(tax), rules.tax, _amount(n-tax), _amount(n-tax-fee)]

func _expiry_preview(duration: int) -> String:
	if duration <= 0:
		return ""
	var end := Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_system()) + duration * 3600)
	return "到期预览：%d 小时后（%04d-%02d-%02d %02d:%02d）自动下架" % [duration, end.year, end.month, end.day, end.hour, end.minute]

func _confirm_sale() -> void:
	var n := int(price.text)
	if not price.text.is_valid_int() or n <= 0 or n > int(rules.maxPrice):
		return
	var item := {"tplId":int(chosen.tplId), "count":int(chosen.count), "level":int(chosen.get("lvl", 0)), "exc":chosen.get("exc", []), "luck":chosen.get("luck", false)}
	var request := {"action":"list", "slot":selected, "item":item, "hours":hours.get_selected_id(), "price":n}
	var note := preview.text
	if stall and batches > 1:
		request.batches = batches
	if not relist.is_empty():
		request = {"action":"relist", "id":int(relist.id), "hours":hours.get_selected_id(), "price":n}
		note = ("替换原挂单，免费重新计时。\n" if stall else "替换原挂单，重新计时并扣费。\n") + note
	if auction_sale:
		request.auction = true
		note = "起拍 · 加价 %d%% · 无一口价" % rules.increment
		if not buyout.text.is_empty():
			var cap := int(buyout.text)
			if not buyout.text.is_valid_int() or cap <= n or cap > int(rules.maxPrice):
				status.text = "一口价须高于起拍价且不超过上限"
				return
			request.buyout = cap
			note = "起拍 · 加价 %d%% · 一口价 %s 金" % [rules.increment, _amount(cap)]
		note += "\n" + preview.text
	if not stall:
		request.freeOnly = int(rules.fee) == 0
		if not auction_sale:
			note += "\n同款同量按最高求购价自动成交，跨图加税 1–3%，货款寄至邮箱。"
	if not warning.text.is_empty():
		note += "\n" + warning.text
	var title := "确认上架" if relist.is_empty() else "确认重挂"
	_confirm("确认拍卖" if auction_sale else title, "%s  ·  %d 小时  ·  %s 金\n%s" % [_item_name(item), hours.get_selected_id(), _amount(n), note], request)

func _confirm_listing(l: Dictionary) -> void:
	var note := ("退回物品。" if stall else "退回物品，上架费不退。") if l.mine else "支付 %s 金，卖家承担 %d%% 成交税。" % [_amount(int(l.price)), l.get("rate",rules.tax)]
	_confirm("确认下架" if l.mine else "确认购买", "%s  %s\n%s\n背包满时，物品将寄至邮箱。" % [_item_name(l.item), _options(l.item), note], {"action":"cancel" if l.mine else "buy", "id":int(l.id)})

func _confirm(title: String, body: String, request: Dictionary) -> void:
	if committing:
		return
	if is_instance_valid(confirmation):
		confirmation.queue_free()
	confirmation = ConfirmationDialog.new()
	confirmation.title = title
	confirmation.dialog_text = body
	confirmation.ok_button_text = "确认"
	confirmation.cancel_button_text = "取消"
	confirmation.confirmed.connect(_submit.bind(request), CONNECT_ONE_SHOT)
	add_child(confirmation)
	confirmation.popup_centered(Vector2i(460, 180))

func _bid_dialog(l: Dictionary) -> void:
	if committing:
		return
	bid_overlay = ColorRect.new()
	bid_overlay.color = Color(0, 0, 0, 0.72)
	add_child(bid_overlay)
	bid_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	bid_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bid_panel = PanelContainer.new()
	bid_panel.custom_minimum_size.x = 470
	bid_panel.add_theme_stylebox_override("panel", _box(Color("181614"), GOLD, 22, 16))
	center.add_child(bid_panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	bid_panel.add_child(body)
	_text(body, "竞价  ·  " + _item_name(l.item), GOLD, 21)
	var leading := bool(l.get("leading", false))
	var floor_bid := int(l.buyout if leading else l.minimum)
	_text(body, "%s %s 金    ·    %s %s 金" % ["已托管" if leading else "当前成交价", _amount(l.price), "一口价" if leading else "最低出价", _amount(floor_bid)], IVORY, 16)
	_text(body, "成交结算预览", GOLD, 15)
	var line := _line(body)
	_text(line, "出价", GOLD)
	bid_input = _edit(line, "输入金币")
	bid_input.max_length = 10
	bid_input.text = str(floor_bid)
	bid_input.editable = not leading
	if not leading and l.has("buyout"):
		_button(line, "一口价  " + _amount(l.buyout), func():
			bid_input.text = str(int(l.buyout))
			bid_input.text_changed.emit(bid_input.text)
		)
	var hint := _text(body, "", MUTED, 14)
	hint.name = "BidQuote"
	hint.custom_minimum_size.y = 48
	var actions := _line(body)
	actions.alignment = BoxContainer.ALIGNMENT_END
	_button(actions, "取消", bid_overlay.queue_free, false, 90)
	var confirm := _button(actions, "确认出价", func():
		var cost := _bid_quote(l, hint)
		if cost > 0:
			bid_overlay.queue_free()
			_submit({"action":"bid", "id":int(l.id), "price":int(bid_input.text), "maxDebit":cost})
	, true, 110)
	confirm.name = "ConfirmBid"
	var update := func(_value):
		confirm.disabled = _bid_quote(l, hint) <= 0
		confirm.text = "确认买断" if int(bid_input.text) == int(l.get("buyout", -1)) else "确认出价"
	bid_input.text_changed.connect(update)
	update.call(bid_input.text)
	var timer := Timer.new()
	bid_overlay.add_child(timer)
	timer.timeout.connect(func(): update.call(bid_input.text))
	timer.start(1.0)

func _bid_quote(l: Dictionary, hint: Label) -> int:
	var value := int(bid_input.text)
	var upper := int(l.get("buyout", rules.maxPrice))
	var leading := bool(l.get("leading", false))
	var lower := upper if leading else int(l.minimum)
	var cost := value - (int(l.price) if leading else 0)
	var balance := int(GameApp.inventory.gold) - cost
	hint.add_theme_color_override("font_color", Color("ff9871"))
	if int(l.expires) <= offset + int(Time.get_ticks_msec() / 1000):
		hint.text = "拍卖时间已到，请刷新核对结果。"
	elif not bid_input.text.is_valid_int() or value < lower or value > upper:
		hint.text = "可出价 %s 至 %s 金" % [_amount(lower), _amount(upper)]
	elif balance < 0:
		hint.text = "需支付 %s 金  ·  还差 %s 金" % [_amount(cost), _amount(-balance)]
	else:
		var instant := value == int(l.get("buyout", -1))
		var verb := "补差额" if leading else ("支付" if instant else "托管")
		hint.add_theme_color_override("font_color", JADE)
		hint.text = "%s %s 金    ·    出价后余额 %s 金\n" % [verb, _amount(cost), _amount(balance)]
		hint.text += "立即成交，物品寄至邮箱。" if instant else "若被超越，托管金币将全额退至邮箱。"
		return cost
	return 0

func _submit(request: Dictionary) -> void:
	if committing:
		return
	if stall:
		request.scope = "stall"
	request_seq = GameApp.send_market(request)
	committing = request_seq >= 0
	status.text = "处理中…" if committing else "未连接服务器"
