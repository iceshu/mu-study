extends Control
## Non-modal, oldest outstanding ballot first. Expiry is authoritative on the world.
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
var offers := {}
var caption := Label.new()
var item := Label.new()
var actions := HBoxContainer.new()

func _ready() -> void:
	name = "PartyLoot"
	z_index = 32
	theme = Theme.new()
	MU.apply_widget_theme(theme)
	set_anchors_preset(PRESET_CENTER_TOP)
	size = Vector2(346, 126)
	position = Vector2((get_viewport_rect().size.x - size.x) / 2, 58)
	draw.connect(func(): PanelSkin.draw_window(self, Rect2(Vector2.ZERO, size)))
	var col := VBoxContainer.new()
	add_child(col)
	col.position = Vector2(14, 10)
	col.size = size - Vector2(28, 20)
	caption.add_theme_color_override("font_color", MU.TEXT_SUB)
	col.add_child(caption)
	item.add_theme_color_override("font_color", MU.TEXT_GOLD)
	item.clip_text = true
	item.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(item)
	col.add_child(actions)
	for choice in ["need", "greed", "pass"]:
		var b := Button.new()
		b.text = {"need":"需求", "greed":"贪婪", "pass":"放弃"}[choice]
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		PanelSkin.chip(b, choice == "need")
		b.pressed.connect(_vote.bind(choice))
		actions.add_child(b)
	clear_offers()

func clear_offers() -> void:
	offers.clear()
	hide()
	set_process(false)

func receive(data: Dictionary) -> void:
	if data.has("closed"): offers.erase(int(data.closed))
	if data.has("dropId"):
		var offer := data.duplicate()
		offer.deadline = Time.get_ticks_msec() + int(data.seconds) * 1000
		offers[int(data.dropId)] = offer
	_refresh()

func _vote(choice: String) -> void:
	if offers.is_empty(): return
	var id := int(offers.keys()[0])
	if GameApp.request_loot({"dropId":id, "choice":choice}):
		offers.erase(id)
		_refresh()

func _refresh() -> void:
	if offers.is_empty():
		clear_offers()
		return
	var o: Dictionary = offers.values()[0]
	item.text = "%s%s  ×%d" % [ServerRules.item_name(int(o.tplId)), " +%d" % o.level if o.level else "", o.count]
	show()
	set_process(true)
	_process(0)

func _process(_delta: float) -> void:
	if offers.is_empty(): return
	var ms := int(offers.values()[0].deadline) - Time.get_ticks_msec()
	if ms <= 0:
		offers.erase(offers.keys()[0])
		_refresh()
		return
	caption.text = "分配 · %d 件     需求优先，同档随机    %d 秒" % [offers.size(), ceili(ms / 1000.0)]
