## 冰风谷表现层。地图 ID/进图/墙体仍由 map_world + map_data.json 管理。
extends RefCounted

static var _data: Dictionary = {}

static func height_at(x: float, z: float) -> float:
	var town := 1.0 - smoothstep(8.0, 20.0, Vector2(x - 40.0, z - 10.0).length())
	return (sin(x * 0.15) * cos(z * 0.12) * 0.4 + sin(z * 0.23) * 0.18) * (1.0 - town)

static func read_data() -> Dictionary:
	if StaticGameData.is_ready:
		return StaticGameData.table("res://assets/icewind_region.json")
	if not _data.is_empty():
		return _data
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/icewind_region.json"))
	_data = parsed if parsed is Dictionary else {}
	return _data

## Devias ground. Runtime ArrayMesh is dropped by gl_compatibility/llvmpipe
## (zero fragments); PlaneMesh draws. Ice-road weights stay the JSON polyline;
## snow / frost-grass / ice colours are Devias-only (not Lorencia grass/cobble).
static func build_ground(world: Node3D) -> void:
	var data := read_data()
	var map_w := float(world._map_w)
	var map_h := float(world._map_h)
	var plane := PlaneMesh.new()
	plane.size = Vector2(map_w, map_h)
	plane.subdivide_width = 50
	plane.subdivide_depth = 50
	world.ground.mesh = plane
	world.ground.position = Vector3(map_w * 0.5, 0.0, map_h * 0.5)
	world.ground.extra_cull_margin = 4.0

	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_back, diffuse_lambert;
uniform sampler2D tex_snow : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_frost : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_ice : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_splat : filter_linear, repeat_disable;
uniform vec2 map_size = vec2(80.0, 80.0);

varying vec3 world_pos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float town = 1.0 - smoothstep(8.0, 20.0, length(world_pos.xz - vec2(40.0, 10.0)));
	float h = (sin(world_pos.x * 0.15) * cos(world_pos.z * 0.12) * 0.4
		+ sin(world_pos.z * 0.23) * 0.18) * (1.0 - town);
	VERTEX.y += h;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Diamond snowfield; outside is sky/fog, not a rectangular white carpet.
	if (abs(world_pos.x - 40.0) + abs(world_pos.z - 40.0) > 39.0) discard;
	vec2 uv = world_pos.xz * 0.25;
	float n = noise(uv * 0.4);
	// Source PNGs are Lorencia grass/dirt/cobble; luma only (Devias keeps its own colours).
	vec3 snow_src = texture(tex_snow, uv).rgb;
	vec3 snow_src2 = texture(tex_snow, uv * 3.2).rgb;
	vec3 frost_src = texture(tex_frost, uv * 1.15).rgb;
	vec3 ice_src = texture(tex_ice, uv * 2.6).rgb;
	float snow_d = mix(
		clamp((luma(snow_src) - 0.28) * 4.5, 0.0, 1.0),
		clamp((luma(snow_src2) - 0.28) * 4.5, 0.0, 1.0), 0.40);
	float frost_d = clamp((luma(frost_src) - 0.22) * 3.2, 0.0, 1.0);
	float ice_d = clamp((luma(ice_src) - 0.18) * 2.2, 0.0, 1.0);
	float grain = fract(sin(dot(floor(world_pos.xz * 20.0), vec2(12.9898, 78.233))) * 43758.5453);

	vec3 snow = mix(vec3(0.77, 0.84, 0.92), vec3(0.98, 0.99, 1.0), snow_d);
	snow *= mix(0.94, 1.04, grain);
	vec3 frost = mix(vec3(0.54, 0.64, 0.77), vec3(0.79, 0.87, 0.95), frost_d);
	vec3 ice = mix(vec3(0.35, 0.55, 0.73), vec3(0.53, 0.70, 0.84), ice_d);

	vec3 wild = mix(snow, frost, smoothstep(0.38, 0.68, n) * 0.50);
	float ice_w = texture(tex_splat, world_pos.xz / map_size).r;
	// Reserve headroom for direct light on the formerly unlit snow palette.
	vec3 surface = mix(wild, ice, ice_w);
	ALBEDO = OUTPUT_IS_SRGB ? surface * vec3(0.56, 0.46, 0.44) : surface * surface;
	ROUGHNESS = mix(0.93, 0.52, ice_w);
	SPECULAR = 0.24;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("map_size", Vector2(map_w, map_h))
	mat.set_shader_parameter("tex_splat", _ice_splat_tex(data.get("road", []), map_w, map_h))
	if ResourceLoader.exists("res://assets/textures/grass.png"):
		mat.set_shader_parameter("tex_snow", load("res://assets/textures/grass.png"))
	if ResourceLoader.exists("res://assets/textures/dirt.png"):
		mat.set_shader_parameter("tex_frost", load("res://assets/textures/dirt.png"))
	elif ResourceLoader.exists("res://assets/textures/grass.png"):
		mat.set_shader_parameter("tex_frost", load("res://assets/textures/grass.png"))
	if ResourceLoader.exists("res://assets/textures/cobble.png"):
		mat.set_shader_parameter("tex_ice", load("res://assets/textures/cobble.png"))
	elif ResourceLoader.exists("res://assets/textures/stone_tiles.png"):
		mat.set_shader_parameter("tex_ice", load("res://assets/textures/stone_tiles.png"))
	world.ground.material_override = mat

static func _ice_splat_tex(road: Array, map_w: float, map_h: float) -> ImageTexture:
	const RES := 256
	var img := Image.create(RES, RES, false, Image.FORMAT_RGBA8)
	for iz in range(RES):
		for ix in range(RES):
			var p := Vector2((float(ix) + 0.5) / float(RES) * map_w, (float(iz) + 0.5) / float(RES) * map_h)
			var dist := 999.0
			for i in range(road.size() - 1):
				var a := Vector2(float(road[i][0]), float(road[i][1]))
				var b := Vector2(float(road[i + 1][0]), float(road[i + 1][1]))
				dist = minf(dist, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
			var ice := 1.0 - smoothstep(1.0, 2.7, dist)
			img.set_pixel(ix, iz, Color(ice, 0.0, 0.0))
	return ImageTexture.create_from_image(img)

static func place_props(world: Node3D, _map: Dictionary) -> void:
	var data := read_data()
	for p in data.get("pines", []):
		world._instance_env("mu_gen/mu_icepine.glb", p[0], p[1], float(p[0] * 17), p[2])
	for p in data.get("rocks", []):
		var rock := MeshInstance3D.new()
		rock.name = "IceRock_%d_%d" % [p[0], p[1]]
		var mesh := SphereMesh.new()
		mesh.radius = 1.0
		mesh.height = 2.0
		mesh.radial_segments = 7
		mesh.rings = 3
		rock.mesh = mesh
		rock.position = Vector3(p[0], height_at(p[0], p[1]) + 0.5, p[1])
		rock.scale = Vector3(p[2], p[2] * 0.8, p[2] * 0.7)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.48, 0.77, 0.91)
		mat.roughness = 0.28
		rock.material_override = mat
		world._props_root.add_child(rock)
	for zone in data.get("settlements", []):
		world._instance_env("house_b.glb", zone.x, zone.y, zone.yaw, 2.0)
		var cx := float(zone.x)
		var cz := float(zone.y)
		for i in range(-3, 4):
			world._instance_env("fence_simple.glb", cx + i * 1.6, cz - 5, 0.0, 1.6)
			if absi(i) > 1: # 南侧留宽门，不封死 NPC 通路
				world._instance_env("fence_simple.glb", cx + i * 1.6, cz + 5, 0.0, 1.6)
		for i in range(-2, 3):
			for side in [-1, 1]:
				world._instance_env("fence_simple.glb", cx + side * 5.5, cz + i * 1.8, 90.0, 1.6)

# One two-sided sheet for the rim and veil avoids transparent layer sorting.
static func _gate_mesh() -> QuadMesh:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = max(fwidth(r), 0.002);
	float angle = atan(p.y, p.x + 0.00001);
	float phase = 3.0 * angle + 11.0 * r - TIME * 1.4;
	float wave = sin(phase + 0.6 * sin(phase + r * 14.0));
	float flow = 0.5 + 0.5 * sin(p.y * 18.0 + TIME * 2.1 + wave * 2.0);
	float veil = (0.32 + 0.16 * flow + 0.12 * wave) * (1.0 - smoothstep(0.76, 0.89, r));
	float edge = abs(r - 0.87);
	float rim = 1.0 - smoothstep(0.013, 0.013 + aa, edge);
	float halo = 1.0 - smoothstep(0.0, 0.11, edge);
	float arcs = (1.0 - smoothstep(0.005, 0.005 + aa, abs(r - 0.95)))
		* smoothstep(-0.4, 0.1, cos(12.0 * angle + TIME * 0.65));
	vec3 deep = vec3(0.008, 0.14, 0.42);
	vec3 cyan = vec3(0.035, 0.69, 0.94);
	ALBEDO = mix(deep, cyan, 0.32 * flow + 0.23 * halo);
	ALBEDO = mix(ALBEDO, cyan, max(rim, arcs) * (0.78 + 0.2 * wave));
	ALPHA = min(0.97, veil + 0.38 * halo + rim + 0.76 * arcs);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2.7, 2.7)
	sheet.material = mat
	return sheet

static func place_portals(world: Node3D, portals: Array) -> void:
	if portals.is_empty():
		return
	var gate := _gate_mesh()
	for p in portals:
		var holder := Node3D.new()
		holder.name = "Portal_" + str(p.target)
		holder.position = Vector3(p.x, world.height_at(p.x, p.y), p.y)
		world._props_root.add_child(holder)
		var ring := MeshInstance3D.new()
		ring.mesh = gate
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position.y = 1.8
		holder.add_child(ring)
		var label := Label3D.new()
		label.text = str(p.name) + "\n走入光环传送"
		label.font_size = 28
		label.modulate = Color(0.76, 0.93, 1.0)
		label.outline_size = 7
		label.outline_modulate = Color(0.025, 0.06, 0.13, 0.95)
		label.pixel_size = 0.008
		label.position.y = 3.6
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		holder.add_child(label)
		var light := OmniLight3D.new()
		# Low, short-range light doubles as a pool on uneven ground.
		light.position.y = 0.85
		light.light_color = Color(0.12, 0.61, 1.0)
		light.light_energy = 0.72
		light.omni_range = 2.8
		holder.add_child(light)

static func spawn_preview(world: Node3D, _map: Dictionary) -> void:
	var data := read_data()
	for npc in data.get("npcs", []):
		world._add_entity(npc.id, npc.name, npc.x, npc.y, 2, 1)
	for monster in data.get("monsters", []):
		for i in range(int(monster.count)):
			var id := int(monster.previewId) + i
			world._add_entity(id, monster.name, int(monster.x) + i * 2, monster.y, 1, 1)
			var ev: EntityView = world._entities[id]
			ev.set_server_hp(monster.hp, monster.hp)
			ev.set_meta("placeholder_stats", monster)
