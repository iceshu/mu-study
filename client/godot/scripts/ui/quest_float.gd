extends Control
## One short-lived, world-anchored progress stack; rapid kills replace their row.
const MU = preload("res://scripts/ui/mu_theme.gd")
var rows := {}

func _ready() -> void:
	z_index = 13
	mouse_filter = MOUSE_FILTER_IGNORE
	GameApp.quest_state.advanced.connect(_show_progress)
	set_process(false)

func _show_progress(id: int, text: String) -> void:
	var world = get_parent()._map_world()
	if not world or not is_instance_valid(world._me): return
	rows[id] = {"text": text, "age": 0.0, "point": world._me.global_position + Vector3.UP * 2.4}
	if rows.size() > 3: rows.erase(rows.keys()[0])
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	for id in rows.keys():
		rows[id].age += delta
		if rows[id].age >= 2.0: rows.erase(id)
	set_process(not rows.is_empty())
	queue_redraw()

func _draw() -> void:
	var cam := get_viewport().get_camera_3d()
	if not cam or get_parent()._panel != "": return
	var hud = get_parent()
	if not hud.chat_expanded() and not hud._has_blocking_overlay():
		hud._top_bar.guide.draw_pointer(self)
	var font := MU.body_font()
	var line := 0
	for row in rows.values():
		if cam.is_position_behind(row.point): continue
		var lift := 80 if get_viewport_rect().size.y < 520 else 28
		var p := cam.unproject_position(row.point) - Vector2(0, lift + line * 25 + 18 * row.age)
		var alpha := clampf((2.0 - row.age) * 2.5, 0, 1)
		p.x -= font.get_string_size(row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x / 2
		draw_string_outline(font, p, row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 5, Color(Color.BLACK, alpha))
		draw_string(font, p, row.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(MU.GOLD_HI, alpha))
		line += 1
