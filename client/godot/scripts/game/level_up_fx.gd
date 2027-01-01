extends Node3D
## One short-lived canvas burst anchored to the player. Project the ground circle
## in world space, but keep the sparkles and type crisp on phone-sized screens.
const GOLD := Color("ffbb27")
const LIGHT := Color("fff8b0")
const PAPER := [Color("ff7566"), GOLD, Color("61f9dd"), LIGHT]
const TITLE := "LEVEL UP"
var age := 0.0
var glow := OmniLight3D.new()
var canvas := Node2D.new()
var font := FontVariation.new()

func _ready() -> void:
	glow.light_color = Color("ffd46b")
	glow.omni_range = 2.4
	glow.position.y = 1.25
	add_child(glow)
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 1.1
	canvas.draw.connect(_draw_burst)
	add_child(canvas)

func _process(delta: float) -> void:
	age += delta
	if age >= 1.55:
		queue_free()
		return
	glow.light_energy = 3.0 * (1.0 - smoothstep(0.08, 0.78, age))
	canvas.queue_redraw()

func _star(p: Vector2, size: float, alpha: float) -> void:
	var shape := PackedVector2Array()
	for i in 8:
		shape.append(Vector2.UP.rotated(i*PI/4) * (1.0 if i%2 == 0 else 0.34) * Vector2(0.78, 1.0))
	canvas.draw_set_transform(p, 0, Vector2.ONE * size)
	canvas.draw_colored_polygon(shape, Color(GOLD, alpha))
	canvas.draw_set_transform(p, 0, Vector2.ONE * size * 0.63)
	canvas.draw_colored_polygon(shape, Color(LIGHT, alpha))
	canvas.draw_set_transform(Vector2.ZERO)

func _draw_burst() -> void:
	var cam := get_viewport().get_camera_3d()
	if not cam or cam.is_position_behind(global_position):
		return
	var foot := cam.unproject_position(global_position)
	var unit := foot.distance_to(cam.unproject_position(global_position + cam.global_basis.x))
	var fade := 1.0 - smoothstep(0.36, 0.95, age)
	if fade > 0:
		var circle := PackedVector2Array()
		var radius := 0.32 + 1.28 * (1.0 - pow(1.0 - age, 3))
		for i in 65:
			var v := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 64.0)
			circle.append(cam.unproject_position(global_position + v * radius))
		canvas.draw_polyline(circle, Color(GOLD, fade * 0.36), unit * 0.075, true)
		canvas.draw_polyline(circle, Color(LIGHT, fade), maxf(1, unit * 0.022), true)
		# Slim tapered shafts flank the silhouette instead of tinting the body.
		for side in [-1, 1]:
			var base := foot + Vector2(side * 0.64, 0) * unit
			var w := Vector2.RIGHT * unit * 0.052
			canvas.draw_polygon(PackedVector2Array([base-w, base+w, base+Vector2.UP*unit*3.3]),
				PackedColorArray([Color(GOLD, fade), Color(LIGHT, fade), Color(LIGHT, 0)]))
	for i in 26:
		var t := age - (i%7)*0.032
		if t <= 0 or t >= 1.1: continue
		var a := i * 2.4 + t * 4.8
		var pos := Vector2(cos(a) * (0.78 + 0.34*t), -2.65*t + sin(a)*0.3 - (i%5)*0.2)
		_star(foot + pos*unit, unit*(0.04+0.026*(i%4)), sin(PI*t/1.1))
	if age < 1.12:
		for i in 32:
			var drift := (0.62 + (i%8)*0.19) * (1 if i%2 else -1)
			var offset := Vector2(drift*(1-exp(-4*age)), age*(5.5*age-4.5-i%5*0.52)-0.45)
			var tip := Vector2.from_angle(i+age*9) * unit * 0.075
			canvas.draw_line(foot+offset*unit, foot+offset*unit+tip, Color(PAPER[i%4], 1-smoothstep(0.65, 1.12, age)), unit*0.034, true)
	var alpha := smoothstep(0, 0.12, age) * (1-smoothstep(1.02, 1.5, age))
	var fs := clampi(roundi(unit*0.4), 22, 42)
	var width := font.get_string_size(TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var center := foot - Vector2(0, unit*(2.45 + 0.32*age))
	# Clear the two-row mobile top bar and its PK controls.
	center.y = maxf(110.0 + fs * 0.65, center.y)
	var origin := (center + Vector2(-width*0.5, fs*0.35)).round()
	canvas.draw_string_outline(font, origin, TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color("512817", alpha))
	canvas.draw_string(font, origin, TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("ffe467", alpha))
	for side in [-1, 1]:
		_star(center + Vector2(side*(width*0.5+fs*0.53), 0), fs*0.42, alpha)
