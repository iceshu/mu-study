extends Node3D
## Presentation only. Never extrapolate a strike or retarget on movement.
var tiles: Array = []
var plate := PlaneMesh.new()

func _ready() -> void:
	plate.size = Vector2(0.97, 0.97)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
void fragment() {
	vec2 p = abs(UV - vec2(0.5));
	float edge = max(p.x, p.y);
	float rune = abs(p.x + p.y - 0.22);
	float pulse = 0.5 + 0.5 * sin(TIME * 9.0);
	float ink = max(step(0.448, edge), 1.0 - step(0.035, rune));
	ALBEDO = mix(vec3(1.0, 0.016, 0.014), vec3(1.0, 0.42 + pulse * 0.35, 0.08), ink);
	ALPHA = mix(0.42 + pulse * 0.25, 1.0, ink);
}
"""
	plate.material = mat
	GameApp.dungeon_changed.connect(sync)
	sync(GameApp.dungeon_state)

func sync(state: Dictionary) -> void:
	var next: Array = state.get("traps", []) if state.get("phase") == "run" else []
	if next == tiles: return
	tiles = next
	for child in get_children():
		child.queue_free()
	for tile in tiles:
		var marker := MeshInstance3D.new()
		marker.mesh = plate
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.position = Vector3(tile.x, get_parent().height_at(tile.x, tile.y) + 0.07, tile.y)
		add_child(marker)
