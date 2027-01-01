extends Node3D
## G159 Quaternius exports share +Z forward, ground origin and Idle/Walk.
var player: AnimationPlayer

func _init(asset: String) -> void:
	var body: Node3D = load("res://assets/models/monsters/%s.glb" % asset).instantiate()
	add_child(body)
	player = body.find_children("*", "AnimationPlayer", true, false)[0]
	for clip in ["Idle", "Walk"]:
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	player.play("Idle")
	player.advance(0)

func walk(moving: bool) -> void:
	var clip := "Walk" if moving else "Idle"
	if player.current_animation != clip:
		player.play(clip, .15)
