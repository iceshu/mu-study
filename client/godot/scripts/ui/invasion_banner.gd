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
	var heading := "首领降临" if boss else "怪物入侵"
	draw_string(font, Vector2(13,21), heading, HORIZONTAL_ALIGNMENT_LEFT, 78, 17, Color("ff9356") if boss else GOLD)
	var place := "勇者大陆 (%d,%d) · %d/%d波" % [s.x,s.y,wave,s.waves]
	draw_string(font, Vector2(90,20), place, HORIZONTAL_ALIGNMENT_CENTER, w-155, 14, Color("fff2d3"))
	draw_string(font, Vector2(w-61,21), "%02d:%02d" % [seconds/60,seconds%60], HORIZONTAL_ALIGNMENT_RIGHT, 48, 16, GOLD)
	draw_rect(Rect2(14,26,w-28,5),Color("503520"))
	draw_rect(Rect2(14,26,(w-28)*clampf(float(cleared)/total,0,1),5),GOLD)
	var stats := "击退 %d/%d     全服 %d     我的贡献 %d" % [cleared,total,s.points,s.mine]
	draw_string(font, Vector2(10,48), stats, HORIZONTAL_ALIGNMENT_CENTER,w-20,14,Color("f5dfb9"))
