extends Node3D
## One shared pair of meshes per appearance. No per-drop particles, lights or timers.
const LIGHT := preload("res://scripts/game/loot_light.gdshader")
enum Style { PLAIN, MAGIC, EXCELLENT, JEWEL, WINGS, ENHANCED }
const HEIGHT := [1.05, 2.05, 3.95, 2.65, 3.15, 2.95]
# Base radius (including sprite) comes from the server. Mirror World.reachBonus.
const BONUS := [0, 1, 3, 2, 2, 2]
var style := Style.PLAIN
var reach_bonus: int
var junk: bool
const LIGHT_COLOR := [Color("cbd5df96"), Color("288aff"), Color("20ff72"), Color("ffc329"), Color("ff681b"), Color("b753ff")]
const INK := [Color("eff3ff"), Color("84caff"), Color("70ff9c"), Color("ffdf72"), Color("ffa558"), Color("e1aaff")]
static var shafts: Dictionary = {}
static var seals: Dictionary = {}
var label := Label3D.new()
var text_width: float
var seal_radius: float
var tpl_id: int
var plain_gear := false
var caption: String
var marker: String

func _init(tpl: int, count: int, level: int, excellent: bool, luck: bool) -> void:
	# 1019 has no rarity/legendary field. Special families use catalogue identity,
	# not inferred price or stats. Unclassified loot (including gold) stays neutral.
	tpl_id = tpl
	var item := ServerRules.item_data(tpl)
	if excellent:
		style = Style.EXCELLENT
	elif item.get("slot") == "wings":
		style = Style.WINGS
	elif item.get("type") == "jewel":
		style = Style.JEWEL
	elif level >= 7:
		style = Style.ENHANCED
	elif luck or level > 0:
		style = Style.MAGIC
	reach_bonus = BONUS[style]
	junk = tpl != 0 and style == Style.PLAIN
	plain_gear = style == Style.PLAIN and item.get("type") == "equip"
	var height: float = HEIGHT[style]
	if not shafts.has(style):
		var shaft := QuadMesh.new()
		shaft.size = Vector2(0.70 + height * 0.14, height)
		shaft.material = light_material(style, false)
		shafts[style] = shaft
		var seal := PlaneMesh.new()
		seal.size = Vector2.ONE * (0.70 + height * 0.2)
		seal.material = light_material(style, true)
		seals[style] = seal
	seal_radius = seals[style].size.x * 0.4
	add_light(shafts[style], height * 0.5 + 0.035)
	add_light(seals[style], 0.035)
	var prefix := "[卓越] " if excellent else ""
	var plus := "+%d" % level if level > 0 else ""
	var stack := " ×%d" % count if count > 1 else ""
	caption = prefix + ServerRules.item_name(tpl) + plus + stack
	marker = ["[普] ", "[魔] ", "", "[宝石] ", "[翅膀] ", "[强化] "][style]
	label.font_size = 36
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 10
	label.outline_modulate = Color("080d19")
	label.modulate = INK[style]
	label.no_depth_test = true
	label.render_priority = 4
	label.outline_render_priority = 3
	label.visible = false
	add_child(label)
	GameApp.accessibility_changed.connect(_refresh_caption)
	_refresh_caption()

func _refresh_caption() -> void:
	label.text = (marker if GameApp.rarity_markers else "") + caption
	text_width = ThemeDB.fallback_font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x

static func light_material(style: Style, floor_seal: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = LIGHT
	mat.set_shader_parameter("tint", LIGHT_COLOR[style])
	mat.set_shader_parameter("floor_seal", floor_seal)
	return mat

func add_light(mesh: Mesh, y: float) -> void:
	var light := MeshInstance3D.new()
	light.mesh = mesh
	light.position.y = y
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(light)

# Share the nameplate pass's screen-space budget. Try up to three lines below
# the seal for stacked drops, never covering higher-priority actor plates.
func layout(cam: Camera3D, px: float, font_px: float, player: Vector3, occupied: Array[Rect2], used: int) -> bool:
	var alpha := 1.0 - smoothstep(8.0, 15.0, position.distance_to(player))
	if used < occupied.size() and alpha > 0.04 and not cam.is_position_behind(global_position):
		var view := cam.get_viewport().get_visible_rect()
		var anchor := cam.unproject_position(global_position)
		var size := Vector2(text_width * font_px / label.font_size + 8.0, font_px * 1.45) / px
		var toward_eye := cam.global_basis.z.slide(Vector3.UP).normalized()
		var edge := cam.unproject_position(global_position + toward_eye * seal_radius)
		var rect := Rect2(Vector2(anchor.x - size.x * 0.5, edge.y + 3.0 / px), size)
		for row in 3:
			var clear := true
			for i in used:
				if occupied[i].intersects(rect):
					clear = false
					break
			if clear and rect.intersects(view):
				occupied[used] = rect
				var depth := cam.global_basis.z.dot(cam.global_position - global_position)
				label.pixel_size = 2.0 * depth * font_px / (cam.get_camera_projection().y.y * view.size.y * px * label.font_size)
				label.offset.y = -(rect.get_center().y - anchor.y) * px * label.font_size / font_px
				label.modulate.a = alpha
				label.outline_modulate.a = alpha
				label.visible = true
				return true
			rect.position.y += size.y + 1.0 / px
	label.visible = false
	return false
