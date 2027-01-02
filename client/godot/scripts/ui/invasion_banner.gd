extends Control

const GOLD := Color("f7ce79")
const EDGE := Color("a67a39")

func _ready() -> void:
	name = "InvasionBanner"
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 4

func fit(safe: Rect2, occupied: bool) -> void:
	size = Vector2(320 if safe.size.x < 960 else 380, 56)
	# Leave the vitals plate clear; compact top-row controls start at y=68.
	var x := maxf(300, (safe.size.x - size.x) / 2)
	var y := 65 if occupied else 6
	if occupied and safe.size.x < 1220:
		x = 12
		y = 86
	position = (safe.position + Vector2(minf(x, safe.size.x - size.x), y)).floor()
	queue_redraw()

func _draw() -> void:
	# The local objective takes the lane until settlement, then resume the realm feed.
	if not GameApp.map_event.is_empty():
		_draw_event(GameApp.map_event)
		return
	var s: Dictionary = GameApp.invasion
	if s.is_empty(): return
	var w := size.x
	var font := MuTheme.body_font()
	var wave := int(s.wave)
	var boss := wave == int(s.waves)
	var seconds := int(s.seconds)
	var total := maxi(1, int(s.total))
	var cleared := total - int(s.left)
	var frame := PackedVector2Array([Vector2(10,0),Vector2(w-10,0),Vector2(w,10),Vector2(w,46),Vector2(w-10,56),Vector2(10,56),Vector2(0,46),Vector2(0,10),Vector2(10,0)])
	draw_colored_polygon(frame, Color("100e0af5"))
	draw_polyline(frame, EDGE, 2, true)
	draw_string(font, Vector2(w-61,21), "%02d:%02d" % [seconds/60,seconds%60], HORIZONTAL_ALIGNMENT_RIGHT, 48, 16, GOLD)
	if s.has("goal"):
		var chain := int(s.stage) > 0
		var accent := Color("ff9467") if chain else GOLD
		var title := str(s.boss) if chain else "南门入侵"
		var phase := "连战 %d/%d" % [s.stage,s.stages] if chain else "第 %d 波" % wave
		draw_string(font, Vector2(13,21), title, HORIZONTAL_ALIGNMENT_LEFT, 76, 17, accent)
		draw_string(font, Vector2(88,20), "%s   勇者大陆 %d,%d" % [phase,s.x,s.y], HORIZONTAL_ALIGNMENT_CENTER, w-150, 14, Color("fff2d3"))
		draw_rect(Rect2(14,26,w-28,4),Color("503520"))
		draw_rect(Rect2(14,26,(w-28)*clampf(float(cleared)/int(s.goal),0,1),4),accent)
		var prize := ("双倍 " if int(s.bonus) == 2 else "") + "%s×%d" % [s.reward,s.count]
		var mine: String = "贡献 %d" % int(s.mine) if int(s.mine) >= int(s.minimum) else "差 %d 达标" % (int(s.minimum)-int(s.mine))
		draw_string(font, Vector2(13,48), "全服 %d/%d" % [cleared,s.goal], HORIZONTAL_ALIGNMENT_LEFT, 78, 14, Color.WHITE)
		draw_string(font, Vector2(89,48), prize, HORIZONTAL_ALIGNMENT_CENTER,w-182,14, GOLD)
		draw_string(font, Vector2(w-99,48), mine, HORIZONTAL_ALIGNMENT_RIGHT,86,14,Color("84edc1") if int(s.mine) >= int(s.minimum) else accent)
		return
	var heading := "首领降临" if boss else "怪物入侵"
	draw_string(font, Vector2(13,21), heading, HORIZONTAL_ALIGNMENT_LEFT, 78, 17, Color("ff9356") if boss else GOLD)
	var place := "勇者大陆 (%d,%d) · %d/%d波" % [s.x,s.y,wave,s.waves]
	draw_string(font, Vector2(90,20), place, HORIZONTAL_ALIGNMENT_CENTER, w-155, 14, Color("fff2d3"))
	draw_rect(Rect2(14,26,w-28,5),Color("503520"))
	draw_rect(Rect2(14,26,(w-28)*clampf(float(cleared)/total,0,1),5),GOLD)
	var stats := "击退 %d/%d     全服 %d     我的贡献 %d" % [cleared,total,s.points,s.mine]
	draw_string(font, Vector2(10,48), stats, HORIZONTAL_ALIGNMENT_CENTER,w-20,14,Color("f5dfb9"))

func _draw_event(s: Dictionary) -> void:
	var w := size.x
	var font := MuTheme.body_font()
	var accent := Color("ff9064") if s.kind == "surge" else (Color("68e4bd") if s.kind == "goblin" else GOLD)
	var title: String = {"rain":"金币雨", "surge":"怪物狂潮", "goblin":"宝藏哥布林"}.get(s.kind, "地图事件")
	var seconds := int(s.seconds)
	var done := int(s.mine) >= int(s.goal)
	var frame := PackedVector2Array([Vector2(10,0),Vector2(w-10,0),Vector2(w,10),Vector2(w,46),Vector2(w-10,56),Vector2(10,56),Vector2(0,46),Vector2(0,10),Vector2(10,0)])
	draw_colored_polygon(frame,Color("10151df7"))
	draw_polyline(frame,accent.darkened(0.25),2,true)
	draw_string(font,Vector2(12,21),title,HORIZONTAL_ALIGNMENT_LEFT,96,17,accent)
	var location := "(%d,%d)  余 %d" % [s.x,s.y,s.left]
	if s.kind == "goblin" and int(s.left) == 0: location = "已击败"
	draw_string(font,Vector2(103,20),location,HORIZONTAL_ALIGNMENT_CENTER,w-170,14,Color("fff1d6"))
	draw_string(font,Vector2(w-61,21),"%02d:%02d" % [seconds/60,seconds%60],HORIZONTAL_ALIGNMENT_RIGHT,48,16,GOLD)
	draw_rect(Rect2(13,26,w-26,4),Color("423938"))
	draw_rect(Rect2(13,26,(w-26)*clampf(float(s.mine)/maxi(1,int(s.goal)),0,1),4),accent)
	var action := "拾取金堆" if s.kind == "rain" else "造成伤害"
	var status := "已达标" if done else action
	var detail := "%s %d/%d   ·   结束寄送 %d 金" % [status,s.mine,s.goal,s.reward]
	draw_string(font,Vector2(10,48),detail,HORIZONTAL_ALIGNMENT_CENTER,w-20,14,accent if done else Color("fff1d6"))
