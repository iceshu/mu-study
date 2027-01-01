extends Node3D
## G159 Quaternius exports share +Z forward, ground origin and Idle/Walk.
var player: AnimationPlayer

func _init(asset: String) -> void:
	var path := "res://assets/models/monsters/%s.glb" % asset
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("Missing animal import: %s" % path)
		return
	var body := scene.instantiate()
	add_child(body)
	var players := body.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		push_error("Missing animal rig: %s" % path)
		return
	player = players[0]
	for clip in ["Idle", "Walk"]:
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	player.play("Idle")
	player.advance(0)

func walk(moving: bool) -> void:
	if player == null:
		return
	var clip := "Walk" if moving else "Idle"
	if player.current_animation != clip:
		player.play(clip, .15)
