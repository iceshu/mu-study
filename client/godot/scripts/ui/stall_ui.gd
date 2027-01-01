extends RefCounted

# Only offer whole stacks; never silently clamp or replace an edited price.
static func suggest(ui, line: HBoxContainer) -> void:
	for child in line.get_children():
		line.remove_child(child)
		child.queue_free()
	ui._text(line, "整组建议", ui.GOLD)
	var recent := 0 if ui.history.is_empty() else int(ui.history.back().unit)
	for source in [["跟最低", ui.floor_price], ["按最近成交", recent]]:
		var total := int(source[1]) * int(ui.chosen.count)
		if total > 0 and total <= int(ui.rules.maxPrice):
			var button: Button = ui._button(line, "%s  %s 金" % [source[0], ui._amount(total)], apply.bind(ui, total))
			button.name = source[0]
	if line.get_child_count() == 1:
		ui._text(line, "暂无限价内参考，请手动定价", ui.MUTED)
	else:
		ui._text(line, "点选填价，仍可修改", ui.MUTED, 14)

static func apply(ui, total: int) -> void:
	ui.price.text = str(total)
	ui._quote(ui.price.text)

static func ledger(ui, sales: Array) -> void:
	if not ui.message.is_empty():
		return
	var net := 0
	for sale in sales:
		net += int(sale.price) - int(sale.tax)
	var summary: HBoxContainer = ui._line(ui.rows)
	ui._text(summary, "最近 %d 笔   ·   税后合计  %s 金" % [sales.size(), ui._amount(net)], ui.JADE, 18, true)
	ui._text(summary, "含离线成交   /   金币请到邮箱领取", ui.GOLD)
	if sales.is_empty():
		ui._text(ui.rows, "\n暂无成交记录，已上架商品离线后仍可售出。", ui.MUTED, 16, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return
	var header: HBoxContainer = ui._line(ui.rows)
	for col in [["  成交时间（北京）",150], ["商品",0], ["成交价",120], ["税费",100], ["邮件净得",135]]:
		ui._text(header, col[0], ui.MUTED, 14, col[1] == 0).custom_minimum_size.x = col[1]
	for sale in sales:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", ui._box(Color("211e1a"), ui.LINE, 0, 10))
		ui.rows.add_child(card)
		var row: HBoxContainer = ui._line(card)
		var stamp := Time.get_datetime_string_from_unix_time(int(sale.sold) + 8 * 3600, true)
		ui._text(row, "  " + stamp.substr(5, 11), ui.MUTED).custom_minimum_size.x = 150
		var level: String = " +%d" % int(sale.level) if int(sale.level) else ""
		var item := "%s%s × %d" % [sale.name, level, sale.count]
		ui._text(row, item, ui.GOLD, 15, true).tooltip_text = item
		ui._text(row, ui._amount(int(sale.price))).custom_minimum_size.x = 120
		ui._text(row, ui._amount(int(sale.tax)), ui.MUTED).custom_minimum_size.x = 100
		ui._text(row, ui._amount(int(sale.price) - int(sale.tax)), ui.JADE).custom_minimum_size.x = 135
