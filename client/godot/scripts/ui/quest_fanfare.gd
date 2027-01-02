extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
var age := 0.0
var title := ""
var loot := ""
var travel := ""

func _init(id: int) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 90
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	title = "任务完成  ·  " + str(GameApp.quest_state.definition(id).get("name", id))
	travel = GameApp.quest_state.travel_reward(id)
	loot = GameApp.quest_state.rewards_text(id).replace("\n", "   ")

func _process(delta: float) -> void:
	age += delta
	if age >= 2.6:
		queue_free()
		return
	modulate.a = minf(age * 6, (2.6-age)*2.5)
	queue_redraw()

func _draw() -> void:
	var center := Vector2(size.x/2, size.y*0.24 + 14*exp(-age*9))
	var half := minf(224, size.x*0.45)
	var rect := Rect2(center-Vector2(half,36), Vector2(half*2,72))
	if not travel.is_empty(): rect.size.y += 24
	draw_style_box(MU._flat_box(Color("170f0af5"), MU.GOLD, 1, 7), rect)
	for side in [-1,1]:
		var edge := center + Vector2(side*half, 0)
		for i in range(10):
			var t := fmod(age*0.8+i*0.17, 1.0)
			var pos := edge + Vector2(side*(8+t*48), (i-5)*7-t*26)
			var r := 5*sin(PI*t)
			draw_line(pos-Vector2(0,r), pos+Vector2(0,r), MU.GOLD_HI, 1.8)
			draw_line(pos-Vector2(r,0), pos+Vector2(r,0), MU.GOLD, 1.4)
	draw_string(MU.body_font(), rect.position+Vector2(0,30), title, HORIZONTAL_ALIGNMENT_CENTER, half*2, 21, MU.GOLD_HI)
	if not travel.is_empty():
		draw_string(MU.body_font(), rect.position+Vector2(0,80), "已解锁 · " + travel, HORIZONTAL_ALIGNMENT_CENTER, half*2, 16, MU.GOLD_HI)
	draw_string(MU.body_font(), rect.position+Vector2(0,55), loot, HORIZONTAL_ALIGNMENT_CENTER, half*2, 15, MU.TEXT_MAIN)
