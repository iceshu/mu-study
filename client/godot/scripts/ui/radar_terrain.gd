extends RefCounted
## One north-up relief per map scene. The transparent border keeps clamped
## texture samples outside the playable grid dark when walking near an edge.
static func bake(world, safe: Array) -> Texture2D:
	var w: int = world._map_w
	var h: int = world._map_h
	var image := Image.create(w + 2, h + 2, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for y in range(h):
		for x in range(w):
			var key := "%d,%d" % [x,y]
			var altitude := clampf(0.5 + world.height_at(x,y) * 0.55, 0.0, 1.0)
			var ink := Color("10262c").lerp(Color("526047"), altitude)
			if GameApp.map_id == "lorencia" and world._road_mask.has(key):
				ink = Color("786346")
			if safe.size() >= 4 and x >= safe[0] and y >= safe[1] and x <= safe[2] and y <= safe[3]:
				ink = ink.lerp(Color("66cca1"), 0.45 if x == safe[0] or y == safe[1] or x == safe[2] or y == safe[3] else 0.13)
			if world._walls.has(key):
				ink = Color("15131b")
			image.set_pixel(x+1, y+1, ink)
	return ImageTexture.create_from_image(image)

static func paint(canvas: Control, texture: Texture2D, center: Vector2, radius: float, focus: Vector2, extent: Vector2) -> void:
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	points.resize(48)
	uv.resize(48)
	for i in range(48):
		var d := Vector2.from_angle(TAU*i/48.0)
		points[i] = center + d * radius
		uv[i] = (focus + Vector2.ONE * 1.5 + d * extent) / texture.get_size()
	canvas.draw_colored_polygon(points, Color.WHITE, uv, texture)
