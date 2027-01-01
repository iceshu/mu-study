extends RefCounted
## Class-line emblems; promotions retain their line's silhouette.
static func draw(canvas: Control, center: Vector2, job: int) -> void:
	var key := ServerRules.class_key(job)
	var color := Color("efbb70")
	var glyph := [-7,-7, 0,-9, 7,-7, 6,2, 0,9, -6,2, -7,-7]
	match key:
		"mage", "grand_master":
			color = Color("8edcff")
			glyph = [0,-10, 3,-3, 8,0, 3,3, 0,10, -3,3, -8,0, -3,-3, 0,-10]
		"elf", "high_elf":
			color = Color("91dfae")
			glyph = [-5,-9, 1,-6, 4,0, 1,6, -5,9, -5,-9, -5,0, 9,0, 6,-3, 9,0, 6,3]
		"gladiator", "duel_master":
			color = Color("d0a6ff")
			glyph = [-7,8, 7,-8, 5,-2, -5, -2, -7,-8, 7,8]
		"":
			color = Color("b2aba0")
			glyph = [0,-6, 6,0, 0,6, -6,0, 0,-6]
	canvas.draw_circle(center, 13, Color("100f12"))
	var path := PackedVector2Array()
	for i in range(0, glyph.size(), 2):
		path.append(center + Vector2(glyph[i], glyph[i+1]))
	canvas.draw_polyline(path, color, 1.8, true)
