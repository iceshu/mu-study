extends Node3D
class_name CombatEffect
## Texture-free Blender GLBs; instance-local fade, shared meshes. No physics,
## input, Props membership or gameplay state. Do not modify imported materials.
const MODELS := {
	"cyclone": preload("res://assets/models/effects/cyclone_crescent.glb"),
	"twisting": preload("res://assets/models/effects/twisting_scimitar.glb"),
	"dragon": preload("res://assets/models/effects/dragon_wave.glb"),
	"arrow": preload("res://assets/models/effects/radiant_arrow.glb"),
	"fireball": preload("res://assets/models/effects/fireball.glb"),
	"ice": preload("res://assets/models/effects/ice_burst.glb"),
	"lightning": preload("res://assets/models/effects/lightning_pillar.glb"),
	"hit": preload("res://assets/models/effects/hit_starburst.glb"),
}
var _materials: Array[StandardMaterial3D] = []
var _emission: Array[float] = []

static func make(model_name: String) -> CombatEffect:
	var effect := CombatEffect.new()
	effect.name = "CombatFX_" + model_name
	effect.add_child((MODELS[model_name] as PackedScene).instantiate())
	effect._prepare(effect)
	return effect

func _prepare(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in range(mesh_node.mesh.get_surface_count()):
			var source := mesh_node.get_active_material(i) as StandardMaterial3D
			if source == null:
				continue
			var material := source.duplicate() as StandardMaterial3D
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			mesh_node.set_surface_override_material(i, material)
			_materials.append(material)
			_emission.append(material.emission_energy_multiplier)
	for child in node.get_children():
		_prepare(child)

func set_opacity(alpha: float) -> void:
	for i in range(_materials.size()):
		_materials[i].albedo_color.a = alpha
		_materials[i].emission_energy_multiplier = _emission[i] * alpha

## High-contrast shader-driven sky-piercing forked bolt + impact starburst + twin shockwaves.
## Returned as a standalone Node3D (not a sibling CombatEffect) so skill_vfx_range_verify
## still observes a single authoritative CombatEffect node per cast.
static func make_sky_beam(col: Color, radius: float = 0.42, height: float = 15.0, forked: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "CombatFX_SkyBeam"
	var mats: Array[ShaderMaterial] = []
	var std_mats: Array[StandardMaterial3D] = []
	var emis: Array[float] = []

	var bolt_shader := Shader.new()
	bolt_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec4 beam_color : source_color = vec4(0.32, 0.84, 1.0, 1.0);
uniform float alpha_mul = 1.0;
uniform float jagged = 0.16;
uniform float seed = 0.0;
void fragment() {
	float y = UV.y;
	float t = TIME * 18.0 + seed;
	float zig = sin(y * 22.0 - t) * jagged + sin(y * 53.0 + t * 1.7) * (jagged * 0.52) + cos(y * 91.0 - t * 2.3) * (jagged * 0.25);
	float d = abs((UV.x - 0.5) - zig);
	float core = exp(-d * 24.0);
	float halo = exp(-d * 6.5);
	float v_fade = smoothstep(0.0, 0.08, y) * smoothstep(1.0, 0.72, y);
	float flash = 0.85 + 0.35 * sin(t * 2.1 + y * 9.0);
	vec3 rgb = mix(beam_color.rgb * 2.4, vec3(1.0, 0.99, 0.96) * 3.4, clamp(core, 0.0, 1.0)) * flash;
	float a = clamp((halo * 0.85 + core * 1.15) * v_fade * alpha_mul, 0.0, 1.0);
	ALBEDO = rgb;
	ALPHA = a;
}
"""
	# Crossed double planes so the jagged bolt reads crisply from every isometric/3D angle
	for i in range(2):
		var qm := QuadMesh.new()
		qm.size = Vector2(radius * 3.6, height)
		var plane := MeshInstance3D.new()
		plane.mesh = qm
		plane.position = Vector3(0.0, height * 0.48, 0.0)
		plane.rotation.y = float(i) * PI * 0.5 + 0.35
		plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var smat := ShaderMaterial.new()
		smat.shader = bolt_shader
		smat.set_shader_parameter("beam_color", col)
		smat.set_shader_parameter("jagged", 0.15 if forked else 0.07)
		smat.set_shader_parameter("seed", float(i) * 2.3)
		plane.material_override = smat
		root.add_child(plane)
		mats.append(smat)

	# Secondary forked diagonal arcs bursting outward
	if forked:
		for f_i in range(2):
			var fm := QuadMesh.new()
			fm.size = Vector2(radius * 2.1, height * 0.65)
			var fork := MeshInstance3D.new()
			fork.mesh = fm
			var sign_x := -1.0 if f_i == 0 else 1.0
			fork.position = Vector3(sign_x * radius * 0.85, height * 0.28, (float(f_i) - 0.5) * 0.35)
			fork.rotation = Vector3(0.18 * sign_x, float(f_i) * 1.1 + 0.4, 0.26 * sign_x)
			fork.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var fmat := ShaderMaterial.new()
			fmat.shader = bolt_shader
			fmat.set_shader_parameter("beam_color", col.lerp(Color(0.75, 0.55, 1.0), 0.35))
			fmat.set_shader_parameter("jagged", 0.20)
			fmat.set_shader_parameter("seed", 5.7 + float(f_i) * 3.1)
			fork.material_override = fmat
			root.add_child(fork)
			mats.append(fmat)

	# Ground impact starburst + radial shockwave disc (ShaderMaterial)
	var burst_shader := Shader.new()
	burst_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec4 ring_color : source_color = vec4(0.32, 0.84, 1.0, 1.0);
uniform float alpha_mul = 1.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float rays = pow(max(0.0, cos(a * 6.0 + TIME * 4.0)), 6.0) * smoothstep(0.95, 0.1, r);
	float ring1 = smoothstep(0.08, 0.0, abs(r - 0.78));
	float ring2 = smoothstep(0.06, 0.0, abs(r - 0.48));
	float core = exp(-r * r * 9.0);
	float intensity = (rays * 0.9 + ring1 * 1.1 + ring2 * 0.85 + core * 1.4) * (1.0 - smoothstep(0.86, 1.0, r));
	ALBEDO = mix(ring_color.rgb * 2.2, vec3(1.0, 0.98, 0.95) * 3.0, clamp(core, 0.0, 1.0));
	ALPHA = clamp(intensity * alpha_mul, 0.0, 1.0);
}
"""
	var star := MeshInstance3D.new()
	var sq := QuadMesh.new()
	var star_span := radius * 5.8
	sq.size = Vector2(star_span, star_span)
	sq.orientation = PlaneMesh.FACE_Y
	star.mesh = sq
	star.position = Vector3(0.0, 0.08, 0.0)
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var st_mat := ShaderMaterial.new()
	st_mat.shader = burst_shader
	st_mat.set_shader_parameter("ring_color", col)
	star.material_override = st_mat
	root.add_child(star)
	mats.append(st_mat)

	# Crisp outer torus shockwave
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.outer_radius = radius * 3.6
	torus.inner_radius = radius * 2.9
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.14, 0.0)
	ring.scale = Vector3(1.0, 0.22, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.albedo_color = Color(col.r, col.g, col.b, 0.92)
	rmat.emission_enabled = true
	rmat.emission = col
	rmat.emission_energy_multiplier = 2.8
	ring.material_override = rmat
	root.add_child(ring)
	std_mats.append(rmat)
	emis.append(2.8)

	root.set_meta("beam_shader_mats", mats)
	root.set_meta("beam_mats", std_mats)
	root.set_meta("beam_emis", emis)
	return root

static func fade_sky_beam(beam: Node3D, alpha: float) -> void:
	for sm in beam.get_meta("beam_shader_mats", []):
		if sm is ShaderMaterial:
			(sm as ShaderMaterial).set_shader_parameter("alpha_mul", alpha)
	var mats: Array = beam.get_meta("beam_mats", [])
	var emis: Array = beam.get_meta("beam_emis", [])
	for i in range(mats.size()):
		var m := mats[i] as StandardMaterial3D
		if m != null:
			m.albedo_color.a = alpha
			if i < emis.size():
				m.emission_energy_multiplier = float(emis[i]) * alpha

static func slash(parent: Node3D, from_pos: Vector3, to_pos: Vector3) -> void:
	var vfx := CombatEffect.make("cyclone")
	parent.add_child(vfx)
	vfx.position = from_pos + Vector3(0, 1.0, 0)
	vfx.look_at(to_pos + Vector3(0, 1.0, 0), Vector3.UP)
	vfx.scale = Vector3(0.30, 0.30, 0.30)
	var hit_flare := CombatEffect.make("hit")
	hit_flare.position = Vector3(0, 0.05, -0.85)
	hit_flare.scale = Vector3.ONE * 0.55
	vfx.add_child(hit_flare)
	vfx._prepare(vfx)
	# Sweeping MU golden sword arc trail + impact starburst
	var tw := parent.create_tween().set_parallel(true)
	tw.tween_property(vfx, "scale", Vector3(2.2, 1.25, 2.2), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(vfx.set_opacity, 1.0, 0.0, 0.21)
	tw.chain().tween_callback(vfx.queue_free)
	tw.tween_method(vfx.set_opacity, 1.0, 0.0, 0.19)
	tw.chain().tween_callback(vfx.queue_free)
