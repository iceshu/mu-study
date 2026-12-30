extends VBoxContainer

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const Gold = Color("ffda87")
const Muted = Color("c2b598")
const Medals = [Color("ffce60"), Color("cee1ef"), Color("e8a77c")]

func _ready() -> void:
	add_theme_constant_override("separation", 4)

func _cell(parent: Control, text: String, weight: float, tint: Color, font_size := 16) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.size_flags_stretch_ratio = weight
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)

func _row(values: Array, index: int, own: bool) -> void:
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", PanelSkin.face(own))
	if index >= 0:
		plate.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(plate)
	var line := HBoxContainer.new()
	plate.add_child(line)
	var widths := [0.55, 1.55, 1.12, 1.1, 1.1]
	for col in 5:
		var tint: Color = Muted if index < 0 else (Medals[index] if col < 2 else Gold)
		_cell(line, str(values[col]), widths[col], tint, 14 if index < 0 else 16)

func render(tab: String, payload: Dictionary) -> void:
	visible = tab == "season" and payload.get("season") is Dictionary
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if not visible:
		return
	var s: Dictionary = payload.season
	var rank := int(s.me.rank)
	var place := "第 %d 名" % rank if rank > 0 else "未上榜"
	_cell(self, "%s  战盟赛季     ·     本盟 %s    /    贡献 %d" % [s.month, place, int(s.me.points)], 1, Gold, 18)
	_row(["名次", "战盟", "月贡献", "盟主金币", "成员金币"], -1, false)
	for i in 3:
		var entry: Dictionary = s.top[i] if i < s.top.size() else {}
		var score := str(int(entry.points)) if not entry.is_empty() else "—"
		_row(["%02d" % (i+1), entry.get("name", "虚位以待"), score, int(s.leader[i]), int(s.member[i])], i, rank == i+1)
	_cell(self, "按捐献贡献排名 · 北京时间每月结算，前三盟全员邮件领奖", 1, Muted, 14)
