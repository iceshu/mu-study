extends Node3D
class_name EntityView

## X3 飘字类型。颜色/文本/字号档由此区分；Miss/暴击仅在有服务端标记时使用。
enum DamagePopType {
	DAMAGE = 0,
	EXCELLENT = 1,
	HURT = 2,
	HEAL = 3,
	MISS = 4,
	CRIT = 5,
}

## Nameplate/HpBar sit just above the visible mesh AABB (entity-local), not a fixed Y.
const NAMEPLATE_PAD := 0.28
const HP_BAR_GAP := 0.27
const NAMEPLATE_MIN_Y := 1.55

var entity_id: int = 0
var kind: int = 0  ## 0 player, 1 monster, 2 npc
var display_name: String = ""
var tile: Vector2i = Vector2i.ZERO
var hp: int = 100
var max_hp: int = 100
var enhance_level: int = 13
var _net_has_target: bool = false
var _net_target: Vector3
var _net_speed: float = 8.0

# 「卓越装备」流光层：只做轮廓光 + 贴图亮部的流光，作为 next_pass 叠加在本体材质之上。
const TRIM_GLOW_SHADER = preload("res://shaders/equip_stream.gdshader")
# Wings use the GLB's opaque material, never an additive membrane pass.

## 暗黑场景（月光 0.38 能量 + 环境光 0.04）里，Tripo 贴图本身中位亮度只有 ~0.15，
## 不做处理角色几乎是纯黑的一块，所以要给一点点自发光把贴图"点亮"。
## 关键点：自发光用**中性冷白**并且由 albedo 贴图调制 —— 亮部自然更亮（像金属自反光），
## 暗部只抬一点点，绝不会像旧版那样把整个角色涂成金色。
const SELF_EMISSION_COLOR := Color(0.52, 0.58, 0.72)
const SELF_EMISSION_ENERGY := 0.55
const ALBEDO_BOOST := 1.45
## 角色自带的键光强度：没有环境反射的暗黑场景里，这盏灯才是角色真正有体积感的原因。
const KEY_LIGHT_ENERGY := 0.9
const KEY_LIGHT_RANGE := 2.4

var _mesh: MeshInstance3D
var _model: Node3D
var _label: Label3D
var _title_label: Label3D
var plate_title := ""
var plate_spouse := ""
var plate_rebirth := 0
var plate_pk := 0
const PK_COLORS := [Color("fff7dc"), Color("ffac43"), Color("ff4949"), Color("da72ff")]
var _hp_bar: Label3D
var _track: Sprite3D
var _fill: Sprite3D
var _shown_hp := -1.0
var _wanted_hp := 1.0
var _plate_width := 0.0
var _plate_level := -1
static var _track_texture: ImageTexture
static var _fill_texture: ImageTexture
var _foot_ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _move_tween: Tween
var _walk_tween_speed := 0.0
var _anim: AnimationPlayer
var _moving: bool = false
var _key_light: OmniLight3D
var _height_fn: Callable = Callable()
var _yaw_offset: float = 0.0
var _target_yaw: float = 0.0
var _class_id: int = 1
var weapon_prop: BoneAttachment3D
var _remote_wings_id := 0

## 装备部件按位挂载 + 染色（等价目标客户端 EquipMerger / ChangeEquipColor / SetAttachObjectColor）
## slot -> Node3D 容器（部位根节点，挂到对应骨骼或固定位置）
var _equip_parts: Dictionary = {}
## slot -> 染色颜色（null = 使用部件自带材质）
var _equip_colors: Dictionary = {}
## slot -> tpl_id（用于变更检测，避免重复加载）
var _equip_tpls: Dictionary = {}

## 装备资源路径（项目现有低模资源；缺失部位用程序化占位体，避免白模）
const EQUIP_RES := {
	"helmet": "res://assets/mu_lowpoly/helmet.glb",
	"shield": "res://assets/mu_lowpoly/shield.glb",
}

## 各部位默认挂载偏移（世界/模型单位，未找到骨骼时回退）
const EQUIP_ATTACH_OFFSET := {
	"helmet": Vector3(0.0, 0.32, 0.0),
	"armor":  Vector3(0.0, 0.02, 0.0),
	"pants":  Vector3(0.0, -0.28, 0.0),
	"gloves": Vector3(0.0, 0.10, 0.0),
	"boots":  Vector3(0.0, -0.62, 0.0),
	"shield": Vector3(0.0, 0.05, -0.10),
	"ring":   Vector3(0.0, 0.18, 0.0),
}

## 各部位骨骼名称提示（按包含匹配，兼容 mixamorig / 自定义绑骨）
const EQUIP_BONE_HINTS := {
	"helmet": ["Head", "头", "头部"],
	"armor":  ["Spine", "Chest", "UpperChest", "脊柱", "胸"],
	"pants":  ["Hips", "髋", "腰"],
	"gloves": ["Hand", "手", "手腕"],
	"boots":  ["Foot", "脚", "足"],
	"shield": ["Hand", "手", "手腕"],
	"ring":   ["Hand", "手", "手指"],
}

const DAMAGE_FRAME_FRACTION := 0.60
## Longest input lock one swing may impose (seconds); see play_attack_towards.
const MAX_SWING_LOCK := 1.0
var _attack_remaining := 0.0
var _attack_duration := 0.65
## When >= 0, clamp the playing attack clip at this time (Godot 4.2 section polyfill).
var _attack_section_to := -1.0
## When > 0, idle loops from this time instead of 0 (Godot 4.2 has no play_section).
var _idle_from := -1.0

func cancel_attack_recovery() -> bool:
	if _attack_remaining > _attack_duration * (1.0 - DAMAGE_FRAME_FRACTION):
		return false
	_attack_remaining = 0.0
	return true

func _weapon_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var skeleton := _weapon_skeleton(child)
		if skeleton:
			return skeleton
	return null

func _sync_weapon_prop() -> void:
	if not weapon_prop:
		return
	var item: Dictionary = GameApp.inventory.equip.get("weapon", {})
	var tpl := int(item.get("tplId", 0))
	weapon_prop.set_item(tpl)
	if _adventurer:
		for child in _weapon_skeleton(_model).get_children():
			if child is BoneAttachment3D and (child.name.begins_with("1H_") or child.name.begins_with("2H_")):
				child.visible = tpl <= 0

func _attach_inventory_weapon() -> void:
	if kind != 0 or entity_id != GameApp.my_entity_id or not _model:
		return
	var skeleton := _weapon_skeleton(_model)
	if not skeleton:
		return
	var hand := "mixamorig_RightHand"
	for i in range(skeleton.get_bone_count()):
		if str(skeleton.get_bone_name(i)).ends_with("RightHand"):
			hand = skeleton.get_bone_name(i)
			break
	weapon_prop = preload("res://scripts/game/weapon_prop.gd").new()
	weapon_prop.bone_name = "handslot.r" if skeleton.find_bone("handslot.r") >= 0 else hand
	skeleton.add_child(weapon_prop)
	GameApp.inventory.changed.connect(_sync_weapon_prop)
	_sync_weapon_prop()

const CHAR_DIR := "res://assets/models/characters/"
const MU_CHAR_DIR := CHAR_DIR + "mu_gen/"
const ADVENTURERS := CHAR_DIR + "adventurers/"
var _adventurer := false
# AOI may supply only the display name; include offline plaza aliases.
const NPC_OUTFIT := {
	"铁匠铺老板": "smith", "仓库管理员": "keeper", "酒吧老板": "innkeeper",
	"铁匠汉斯": "smith", "仓库使者": "keeper", "老板娘莉雅": "innkeeper",
	"传送使者": "portal", "混沌哥布林": "chaos", "大天使使者": "angel", "卡隆": "charon",
	"仙踪林传送员": "forest", "冰风谷传送员": "ice", "地下城传送员": "dungeon",
	"武器商人安菲": "anfi", "老板娘莉娜": "lina", "魔导士露茜": "lucy",
	"深海传送使者": "sea", "沙海传送使者": "sand",
}

func _preferred_character(filename: String) -> String:
	var generated := "mu_" + filename
	if filename == "npc_merchant.glb":
		generated = "mu_merchant.glb"
	elif filename == "wizard.glb":
		generated = "mu_mage.glb"
	if ResourceLoader.exists(MU_CHAR_DIR + generated):
		return MU_CHAR_DIR + generated
	return CHAR_DIR + filename

# 自动映射散落的 PNG 贴图，解决 GLB 白模/黑模问题
const FALLBACK_TEXTURES := {
	"warrior.glb": "res://assets/models/characters/warrior_Warrior_Texture.png",
	"mage.glb": "res://assets/models/characters/mage_Wizard_Texture.png",
	"wizard.glb": "res://assets/models/characters/mage_Wizard_Texture.png",
}

## Public alias for region monster row (level / boss / rank). Used by X2 target frame.
func monster_spec() -> Dictionary:
	return _icewind_spec()

const MonsterModels := preload("res://scripts/game/monster_models.gd")

func _icewind_spec() -> Dictionary:
	if kind != 1:
		return {}
	var data: Dictionary = {}
	if GameApp.map_id == "devias":
		data = preload("res://scripts/game/icewind_region.gd").read_data()
	elif GameApp.map_id == "raklion":
		data = preload("res://scripts/game/raklion_region.gd").read_data()
	elif GameApp.map_id == "kanturu_ruins":
		data = {"monsters": preload("res://scripts/game/kanturu_ruins_region.gd").MONSTERS}
	elif GameApp.map_id == "icarus":
		data = {"monsters": preload("res://scripts/game/icarus_region.gd").monsters()}
	elif GameApp.map_id == "tarkan":
		data = {"monsters": preload("res://scripts/game/tarkan_region.gd").monsters()}
	elif GameApp.map_id in ["calmness", "atlans"]:
		data = preload("res://scripts/game/calmness_region.gd").read_data()
	elif GameApp.map_id == "elbeland":
		data = preload("res://scripts/game/elbeland_region.gd").read_data()
	elif GameApp.map_id == "darkforest":
		data = preload("res://scripts/game/darkforest_region.gd").read_data()
	elif GameApp.map_id == "crywolf":
		data = preload("res://scripts/game/crywolf_region.gd").read_data()
	elif GameApp.map_id == "kanturu":
		data = preload("res://scripts/game/kanturu_region.gd").read_data()
	elif GameApp.map_id == "kalima":
		data = preload("res://scripts/game/kalima_region.gd").read_data()
	elif GameApp.map_id == "loren":
		data = preload("res://scripts/game/loren_region.gd").read_data()
	elif GameApp.map_id == "karutan":
		data = preload("res://scripts/game/karutan_region.gd").read_data()
	for spec in data.get("monsters", []):
		if str(spec.name) == display_name:
			return MonsterModels.local(GameApp.map_id, spec)
	return MonsterModels.field(display_name)

static var _animation_templates: Dictionary = {}
static var _material_templates: Dictionary = {}
static var _aura_mesh: TorusMesh
static var _contact_mesh: PlaneMesh
var _visual_stage := 0
var _model_builder: RefCounted
var _model_resource: PackedScene
var _model_load_requested := false
## After SceneState advance finishes: 1=take_root/add_child, 2=helpers, 3=find_anim, 4=materials.
var _attach_phase := 0
var _attach_path := ""
var _attach_fallback_tex: Texture2D
var _mat_stack: Array = []
var _mat_current_mi: MeshInstance3D
var _mat_surface_i := 0
var _trim_pending: Array = []
var visuals_ready := false
var _animation_jobs: Array = []
var _animation_libraries: Dictionary = {}
var _selected := false

func _exit_tree() -> void:
	# Stage-0 may hold a completed hierarchy detached until add_child; free it on despawn.
	if _model != null and is_instance_valid(_model) and _model.get_parent() == null:
		_model.free()
		_model = null
	_mat_stack.clear()
	_mat_current_mi = null

func setup(id: int, name_: String, x: int, y: int, entity_kind: int = 0, class_id: int = 1) -> void:
	setup_logical(id, name_, x, y, entity_kind, class_id)
	# Offline/map-load synchronous callers cannot poll threaded loading without
	# yielding the main loop. AOI uses setup_logical + the frame queue instead.
	_build_visual(_class_id)
	_visual_stage = 1
	while not build_visual_step():
		pass

func setup_logical(id: int, name_: String, x: int, y: int, entity_kind: int = 0, class_id: int = 1) -> void:
	entity_id = id
	display_name = name_
	kind = entity_kind
	if kind == 0 and not GameApp.title_changed.is_connected(_title_changed):
		GameApp.title_changed.connect(_title_changed)
		GameApp.appearance_changed.connect(_on_appearance)
		if id == GameApp.my_entity_id: set_appearance(GameApp.wardrobe.get("appearance", {}))
		GameApp.spouse_changed.connect(_spouse_changed)
		GameApp.rider_changed.connect(_on_rider)
		GameApp.merc_changed.connect(_on_merc)
		if id == GameApp.my_entity_id:
			set_merc(int(GameApp.latest_attrs.get("merc", {}).get("active", 0)))
		GameApp.companion_changed.connect(_on_companion)
		if id == GameApp.my_entity_id:
			set_companion(int(GameApp.sprites.get("active", 0)), int(GameApp.sprites.get("stage",0)))
			GameApp.sprites_changed.connect(_sync_pet)
			_sync_pet(GameApp.sprites)
		if id == GameApp.my_entity_id: set_mount(int(GameApp.mounts.get("mount", 0)), int(GameApp.mounts.get("star", 0)), str(GameApp.mounts.get("mountTint", "")))
	_class_id = class_id
	tile = Vector2i(x, y)
	position = Vector3(float(x) * GameConfig.TILE, _sample_height(float(x), float(y)), float(y) * GameConfig.TILE)
	visible = false

## Bound native model construction between individual SceneState properties.
## No pool limit or exhaustion: every waiting entity owns its detached builder;
## dropping the entity frees unfinished hierarchy through RefCounted cleanup.
func build_visual_step() -> bool:
	if visuals_ready:
		return true
	var ice_spec := _icewind_spec()
	if not ice_spec.is_empty() and not ResourceLoader.exists(str(ice_spec.model)):
		# 等待绑骨模型；不造胶囊/标签/光环，也不输出缺失资源错误。
		visible = false
		visuals_ready = true
		return true
	match _visual_stage:
		0:
			var path := _glb_path(_class_id)
			if ResourceLoader.exists(path):
				if _model_builder == null and _attach_phase == 0:
					if not _model_load_requested and ResourceLoader.has_cached(path):
						_model_resource = load(path) as PackedScene
					else:
						var status := ResourceLoader.load_threaded_get_status(path)
						if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
							ResourceLoader.load_threaded_request(path)
							_model_load_requested = true
							return false
						if status != ResourceLoader.THREAD_LOAD_LOADED:
							return false
						_model_resource = ResourceLoader.load_threaded_get(path) as PackedScene
					_model_builder = preload("res://scripts/game/staged_model.gd").new(_model_resource)
					_attach_path = path
				if _attach_phase == 0:
					if _model_builder != null and not _model_builder.advance():
						return false
					# Yield before the unbudgeted attach tail (take_root/materials).
					_attach_phase = 1
					return false
				if not _attach_model_tail_step():
					return false
			else:
				_build_visual(_class_id)
		1:
			if not _prepare_animation_step():
				return false
		2:
			_attach_inventory_weapon()
			_attach_mu_wings()
		3:
			_build_key_light()
		4:
			_build_foot_aura()
		5:
			_build_label()
		6:
			# Restore logical overlays first; first-play anim is the next frame.
			set_server_hp(hp, max_hp)
			set_selected(_selected)
		7:
			if _moving or _net_has_target:
				_play_walk()
			else:
				_play_idle()
			visible = true
			visuals_ready = true
			if not appearance.is_empty(): _paint_appearance()
			# 角色可视后同步当前穿戴的装备部件（武器/护甲/头盔/翅膀等）
			_sync_all_equip_parts()
			if not GameApp.inventory.changed.is_connected(_sync_all_equip_parts):
				GameApp.inventory.changed.connect(_sync_all_equip_parts)
	_visual_stage += 1
	return visuals_ready

func _process(delta: float) -> void:
	if _fill and _shown_hp != _wanted_hp:
		_set_fill(move_toward(_shown_hp, _wanted_hp, delta * 4.5))
	if _petrified:
		# Streamed model/equipment meshes can arrive during the debuff.
		_stone_recursive(self, _stone_material)
	if _idle_from > 0.0 and _anim and _anim.is_playing() and _anim.current_animation_position < _idle_from:
		# LOOP_LINEAR wraps to 0; re-seek so the still head of the clip is skipped.
		_anim.seek(_idle_from, true)
	if _attack_remaining > 0.0:
		if _attack_section_to >= 0.0 and _anim and _anim.is_playing() and _anim.current_animation_position >= _attack_section_to:
			_anim.seek(_attack_section_to, true)
			_anim.speed_scale = 0.0
		_attack_remaining = maxf(0.0, _attack_remaining - delta)
		if _attack_remaining == 0.0 and not _moving:
			_play_idle()
	if _net_has_target and not (_move_tween and _move_tween.is_running()):
		look_at_pos(_net_target)
		# Constant-speed chase (D2): exponential lerp made remotes "lunge then crawl"
		# each tile. Cap at MOVE_SPEED and catch up when more than 2 tiles behind.
		var flat := Vector3(_net_target.x - position.x, 0.0, _net_target.z - position.z)
		var dist := flat.length()
		var step := maxf(_net_speed, 1.0) * GameConfig.TILE * delta
		if dist > 2.0 * GameConfig.TILE:
			step = maxf(step, dist - 2.0 * GameConfig.TILE)
		if dist <= step or dist < 0.025:
			position = _net_target
			_net_has_target = false
			_play_idle()
		else:
			position += flat * (step / dist)
			position.y = _sample_height(position.x / GameConfig.TILE, position.z / GameConfig.TILE)
	# 丝滑插值转身，彻底解决原本在 for 循环里瞬间扭头的螃蟹步问题
	if _model:
		_model.rotation.y = lerp_angle(_model.rotation.y, _target_yaw + _yaw_offset, clampf(delta * 14.0, 0.0, 1.0))
	_update_region_grounding()
	if _merc:
		_follow_merc(delta)
	if _mount and _model:
		_mount.rotation.y = _model.rotation.y
		_mount.update_pose(_model, _moving, delta)
		_model.position.y = _mount.seat_height
	# 让脚底光环轻微呼吸旋转
	if _foot_ring:
		_foot_ring.rotation.y += delta * 1.2
	var inner_ring := get_node_or_null("FootInnerRing") as Node3D
	if inner_ring:
		inner_ring.rotation.y -= delta * 0.9
	_update_key_light(delta)

## 角色键光：放在角色与相机之间，保证朝向镜头的一面永远有光。
## 场景主光只有 0.38 能量，角色在暗处基本靠这盏灯才看得清轮廓和体积。
func _update_key_light(delta: float) -> void:
	if _key_light == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var flat := cam.global_position - global_position
	flat.y = 0.0
	if flat.length_squared() < 0.0001:
		return
	var want := global_position + Vector3(0.0, 1.55, 0.0) + flat.normalized() * 1.0
	_key_light.global_position = _key_light.global_position.lerp(want, clampf(delta * 10.0, 0.0, 1.0))

func _build_key_light() -> void:
	_key_light = OmniLight3D.new()
	_key_light.name = "KeyLight"
	_key_light.light_energy = KEY_LIGHT_ENERGY
	_key_light.omni_range = KEY_LIGHT_RANGE
	_key_light.light_specular = 0.3
	_key_light.shadow_enabled = false
	match kind:
		1:
			# 怪物：偏暖的暗红煞气，压到七成避免糊成红雾
			_key_light.light_color = Color(1.0, 0.62, 0.50)
			_key_light.light_energy = KEY_LIGHT_ENERGY * 0.65
		2:
			# NPC：只给"略微偏暖的白光"，不是金色。
			# 商人身份的金色由脚底金圈 + 极细的金色轮廓流光层表达；
			# 这里如果用饱和暖金 (1.0, 0.86, 0.62) + 满能量，整个商人会被涂成金色 ——
			# 用户明确抱怨过"什么都发金"，所以灯光必须保持中性。
			_key_light.light_color = Color(1.0, 0.94, 0.84)
			_key_light.light_energy = KEY_LIGHT_ENERGY * 0.5
		_:
			# 玩家：中性冷白，绝不用金色污染
			_key_light.light_color = Color(0.92, 0.95, 1.0)
			_key_light.light_energy = KEY_LIGHT_ENERGY
	if _adventurer:
		_key_light.light_energy *= 0.18
	_key_light.position = Vector3(0.0, 1.55, 1.0)
	add_child(_key_light)

func set_height_sampler(fn: Callable) -> void:
	_height_fn = fn
	position.y = _sample_height(float(tile.x), float(tile.y))

func _sample_height(x: float, z: float) -> float:
	if _height_fn.is_valid():
		return float(_height_fn.call(x, z))
	return 0.0

func _glb_path(class_id: int) -> String:
	if kind == 2 and get_meta("npc_tpl_id", 0) == -38:
		return "res://assets/models/env/mu_gen/mu_cart_wood.glb"
	if get_meta("npc_tpl_id", 0) == -9:
		return _preferred_character(ClassVisuals.model(class_id))
	var spec := _icewind_spec()
	if not spec.is_empty():
		return str(spec.model)
	var lower := display_name.to_lower()
	match kind:
		2:
			# 广场上的铠甲展示体与城门皇家卫兵走友方 NPC 通道，使用皇家重甲模型。
			if "铠甲" in display_name or "armor" in lower or "卫兵" in display_name or "士兵" in display_name or "guard" in lower:
				var armor_path := MU_CHAR_DIR + "mu_armor_imperial.glb"
				if ResourceLoader.exists(armor_path):
					return armor_path
			return ADVENTURERS + NPC_OUTFIT.get(display_name, "keeper") + ".glb"
		_:
			return _preferred_character(ClassVisuals.model(class_id))

func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var found := _find_anim(c)
		if found:
			return found
	return null

## 实体插值负责水平移动；保留正常竖直起伏，仅钉住循环类段中首尾断裂的 Y。
## 复制库和动画，避免修改 ResourceLoader 缓存中其他实例共享的导入资源。
func _prepare_animation_step() -> bool:
	if _anim == null:
		return true
	if _animation_libraries.is_empty() and _animation_jobs.is_empty():
		for name_ in _anim.get_animation_library_list():
			var source := _anim.get_animation_library(name_)
			if _animation_templates.has(source):
				_anim.remove_animation_library(name_)
				_anim.add_animation_library(name_, _animation_templates[source])
			else:
				var target := AnimationLibrary.new()
				_animation_libraries[str(name_)] = [source, target]
				for clip in source.get_animation_list():
					_animation_jobs.append([str(name_), clip])
	if not _animation_jobs.is_empty():
		var job: Array = _animation_jobs.pop_front()
		var pair: Array = _animation_libraries[job[0]]
		var animation := pair[0].get_animation(job[1]).duplicate(true) as Animation
		_patch_animation(animation, str(job[1]))
		pair[1].add_animation(job[1], animation)
		if not _animation_jobs.is_empty():
			return false
	for name_ in _animation_libraries:
		var pair: Array = _animation_libraries[name_]
		_animation_templates[pair[0]] = pair[1]
		_anim.remove_animation_library(name_)
		_anim.add_animation_library(name_, pair[1])
	_animation_libraries.clear()
	return true

func _patch_animation(animation: Animation, clip_name: String) -> void:
	var lower_name := clip_name.to_lower()
	var cyclic := "walk" in lower_name or "run" in lower_name or "idle" in lower_name
	var one_shot := "attack" in lower_name or "death" in lower_name or "die" in lower_name or "defeat" in lower_name
	for track in range(animation.get_track_count()):
		if animation.track_get_type(track) != Animation.TYPE_POSITION_3D or not "hips" in str(animation.track_get_path(track)).to_lower() or animation.track_get_key_count(track) == 0:
			continue
		var first: Vector3 = animation.track_get_key_value(track, 0)
		var last: Vector3 = animation.track_get_key_value(track, animation.track_get_key_count(track) - 1)
		var lock_y := cyclic and not one_shot and absf(last.y - first.y) > 0.25
		for key in range(animation.track_get_key_count(track)):
			var value: Vector3 = animation.track_get_key_value(track, key)
			value.x = first.x
			value.z = first.z
			if lock_y:
				value.y = first.y
			animation.track_set_key_value(track, key, value)

func _neutralize_hips_motion() -> void:
	# Compatibility entry point for animation tests and synchronous callers.
	while not _prepare_animation_step():
		pass

func _pick_clip(prefer: Array[String]) -> String:
	if _anim == null:
		return ""
	var names: PackedStringArray = _anim.get_animation_list()
	for want in prefer:
		for n in names:
			if String(n) == want:
				return String(n)
	for want in prefer:
		var wlow := want.to_lower()
		for n in names:
			var s := String(n)
			var low := s.to_lower()
			if wlow in low or low.ends_with(wlow) or low.begins_with(wlow):
				return s
	return ""

func _play_clip(prefer: Array[String], loop: bool, blend: float = 0.18, restart: bool = false) -> String:
	if _anim == null:
		return ""
	_attack_section_to = -1.0
	_idle_from = -1.0
	_anim.speed_scale = 1.0
	var clip := _pick_clip(prefer)
	if clip == "":
		return ""
	var anim := _anim.get_animation(clip)
	if anim:
		anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	if not restart and _anim.current_animation == clip and _anim.is_playing():
		return clip
	if restart:
		_anim.stop()
	# Default 0.18 keeps locomotion smooth; attack/hit pass a shorter blend.
	_anim.play(clip, blend)
	return clip

## 离线美术校准表：用预采样 idle 曲线补偿根骨漂移，不在每帧 CPU 蒙皮。
func _update_region_grounding() -> void:
	if not _model or not _anim:
		return
	var spec := _icewind_spec()
	var offset := float(spec.get("yOffset", 0.0))
	var curve: Array = spec.get("idleGrounding", [])
	if curve.size() > 1 and "idle" in _anim.current_animation.to_lower():
		var length := _anim.current_animation_length
		var phase := clampf(_anim.current_animation_position / maxf(length, 0.001), 0.0, 1.0) * (curve.size() - 1)
		var i := mini(int(phase), curve.size() - 2)
		offset += lerpf(float(curve[i]), float(curve[i + 1]), phase - i)
	_model.position.y = offset

func _play_idle() -> void:
	_moving = false
	var prev := ""
	if _anim:
		prev = _anim.current_animation
	# KayKit is already Y-up, facing +Z. On respawn discard the prone Death
	# pose rather than blending it into the first visible frame of Idle.
	var respawn := _adventurer and prev == "Death"
	var clip := _play_clip(["Idle", "idle", "Skeleton_Idle", "Idle_Loop", "Breathing_Idle"], true, 0.0 if respawn else 0.18)
	if respawn and clip != "":
		_anim.advance(0.0)
	if clip == "" or _anim == null:
		return
	# Godot 4.2 has no play_section; seek past the still head and re-seek on wrap.
	var from_t := 0.0
	var cfg := ClassVisuals.idle(_class_id) if kind != 1 and not _adventurer else {}
	if not cfg.is_empty():
		from_t = float(cfg.get("from", 0.0))
		if from_t > 0.0:
			_idle_from = from_t
	# Fresh clip (or still head) → per-monster phase; players keep legacy from_t seek.
	var fresh := prev != clip or _anim.current_animation_position < from_t + 0.001
	if fresh:
		_seek_loco_phase(from_t)
	elif from_t > 0.0 and _anim.current_animation_position < from_t:
		_anim.seek(from_t, true)

func _play_walk() -> void:
	if _mount:
		_play_idle()
		_moving = true
		return
	_moving = true
	var prev := ""
	if _anim:
		prev = _anim.current_animation
	var clip := _play_clip(["Run", "Walk", "Skeleton_Running", "Running_A", "Walking_A", "Walking", "walk"], true)
	# Match cycle rate to MOVE_SPEED so feet don't skate; clamp keeps extreme strides usable.
	if clip == "" or _anim == null:
		return
	var stride := ClassVisuals.walk_stride(_class_id) if kind != 1 else 0.0
	if stride > 0.0:
		var length := _anim.current_animation_length
		if length > 0.0:
			_anim.speed_scale = clampf(GameConfig.MOVE_SPEED * length / stride, 0.5, 3.0)
	if prev != clip:
		_seek_loco_phase(0.0)

## Stable per-monster clip phase so packmates do not breathe/walk in lockstep.
func _seek_loco_phase(from_t: float = 0.0) -> void:
	if _anim == null:
		return
	var length := _anim.current_animation_length
	if length <= 0.0:
		return
	from_t = maxf(from_t, 0.0)
	if from_t >= length:
		return
	if kind != 1:
		if from_t > 0.0 and _anim.current_animation_position < from_t:
			_anim.seek(from_t, true)
		return
	var span := length - from_t
	var phase := fmod(float(absi(entity_id)) * 0.173 + 0.07, 1.0)
	_anim.seek(from_t + phase * span, true)

# 死亡动作：优先 Death，其次 defeat_02 / defeat / Die，播放一次不循环
func _play_death() -> void:
	_attack_remaining = 0.0
	_moving = false
	_play_clip(["Death", "defeat_02", "defeat", "Die"], false)

func look_at_pos(world_target: Vector3) -> void:
	var dir := world_target - position
	dir.y = 0.0
	if dir.length_squared() > 0.001:
		_target_yaw = atan2(dir.x, dir.z)

func play_attack_towards(world_target: Vector3, skill_id := 0) -> void:
	look_at_pos(world_target)
	if kind != 1 and _try_play_attack_section(skill_id):
		return
	var spec := _icewind_spec()
	if spec.has("attackClip"):
		_play_clip([str(spec.attackClip)], false, 0.05)
	else:
		_play_clip(["SwordSlash", "Punch", "Bite_Front", "Attack", "Shoot_OneHanded", "slash", "box_01", "fire"], false, 0.05)
	_attack_duration = 0.65
	if _anim and _anim.is_playing():
		_attack_duration = _anim.current_animation_length / maxf(absf(_anim.speed_scale), 0.001)
	# The input lock follows the swing timing, not the clip: some imported attack
	# clips run 6-9 s, which would hold movement through every auto-attack.
	_attack_duration = minf(_attack_duration, MAX_SWING_LOCK)
	_attack_remaining = _attack_duration

## Godot 4.2 has no AnimationPlayer.play_section (4.3+). Replay a configured
## [from, to] window scaled into `duration`, forcing a fresh start each swing.
func _try_play_attack_section(skill_id := 0) -> bool:
	if _anim == null:
		return false
	var cfg := ClassVisuals.attack(_class_id)
	if _adventurer:
		# KayKit uses complete clips, not the long legacy Tripo sections.
		var visuals := ClassVisuals.of(_class_id)
		cfg = visuals.get("combat", {"clip": "Attack", "to": 1.0})
		if visuals.has("cast") and ServerRules.skill_kind(skill_id) in ["magic", "buff", "heal"]:
			cfg = visuals.cast
	if cfg.is_empty():
		return false
	var clip := str(cfg.get("clip", ""))
	if clip == "" or not _anim.has_animation(clip):
		return false
	var from_t := float(cfg.get("from", 0.0))
	var to_t := float(cfg.get("to", from_t))
	var duration := float(cfg.get("duration", 0.6))
	if to_t <= from_t or duration <= 0.0:
		return false
	var anim := _anim.get_animation(clip)
	if anim:
		anim.loop_mode = Animation.LOOP_NONE
	# Must restart every swing; restart=true bypasses same-clip early return.
	if _play_clip([clip], false, 0.05, true) == "":
		return false
	_attack_section_to = to_t
	_anim.speed_scale = (to_t - from_t) / duration
	_anim.seek(from_t, true)
	_attack_duration = minf(duration, MAX_SWING_LOCK)
	_attack_remaining = _attack_duration
	return true

func _scale_for(path: String) -> float:
	var spec := _icewind_spec()
	if not spec.is_empty():
		return float(spec.get("modelScale", spec.scale))
	if path.begins_with(ADVENTURERS):
		return 0.78 if display_name == "混沌哥布林" else 1.0
	if path.get_file().begins_with("mu_"):
		match path.get_file():
			"mu_cart_wood.glb": return 2.5
			"mu_warrior.glb": return 2.4
			"mu_mage.glb": return 2.9
			"mu_merchant.glb": return 3.1
			# 铠甲展示体：目标世界高 2.35u / GLB bbox 高 0.9786 = 2.4014（沿用角色系 2.4 惯例）
			"mu_armor_imperial.glb": return 2.4014
			"mu_wings.glb": return 1.0
			_: return 1.05
	if "spider" in path:
		return 1.35
	if "giant" in path:
		return 2.1
	if "skeleton" in path:
		return 1.55
	if "hound" in path:
		return 2.4
	if "npc_merchant" in path:
		return 1.2
	if "elf" in path:
		return 2.4
	return 2.4

# Tripo 绑骨导出自带一个 2 米 Icosphere 杂物网格，进游戏会显示为大球；按名隐藏。
func _hide_tripo_helpers(node: Node) -> void:
	for c in node.get_children():
		if c is Node3D and c.name == "Icosphere":
			(c as Node3D).visible = false
		_hide_tripo_helpers(c)

## 递归按名称查找子节点（Godot 4 Node3D 没有 find_node）。
func _find_node_recursive(from_node: Node, name: String) -> Node:
	if from_node.name == name:
		return from_node
	for c in from_node.get_children():
		var found: Node = _find_node_recursive(c, name)
		if found != null:
			return found
	return null

func _try_instance_glb(path: String) -> bool:
	if not ResourceLoader.exists(path):
		return false
	var packed: Resource = load(path)
	if packed == null or not (packed is PackedScene):
		return false
	var inst: Node = _model_builder.take_root() if _model_builder != null else (packed as PackedScene).instantiate()
	_model_builder = null
	_model_resource = null
	if inst == null:
		return false
	_model = inst as Node3D
	if _model == null:
		inst.queue_free()
		return false
	add_child(_model)
	_hide_tripo_helpers(_model)
	var s := _scale_for(path)
	_adventurer = path.begins_with(ADVENTURERS)
	_model.scale = Vector3(s, s, s)
	_model.position = Vector3(0, float(_icewind_spec().get("yOffset", 0.0)), 0)
	_yaw_offset = 0.0
	_model.rotation.y = _yaw_offset
	_anim = _find_anim(_model)
	# Animation preprocessing is advanced separately by the visual queue.
	var fname := path.get_file()
	var tex: Texture2D = null
	if FALLBACK_TEXTURES.has(fname) and ResourceLoader.exists(FALLBACK_TEXTURES[fname]):
		tex = load(FALLBACK_TEXTURES[fname])
	if path.begins_with(MU_CHAR_DIR):
		_model.set_meta("mu_generated", true)
	_enhance_materials_recursive(_model, tex)
	_flush_trim_glow()
	return true

## Budgeted stage-0 tail after SceneState advance: one phase per visual-queue tick,
## materials sliced to ~1.5ms; add_child is deferred until after materials so tree
## entry cost is not stacked with ShaderMaterial generation.
func _attach_model_tail_step() -> bool:
	match _attach_phase:
		1:
			var inst: Node = _model_builder.take_root() if _model_builder != null else null
			_model_builder = null
			_model_resource = null
			if inst == null:
				_build_capsule_fallback()
				_attach_phase = 6
				return true
			_model = inst as Node3D
			if _model == null:
				inst.queue_free()
				_build_capsule_fallback()
				_attach_phase = 6
				return true
			# Keep detached while helpers/materials run; enter tree in phase 5.
			_adventurer = _attach_path.begins_with(ADVENTURERS)
			var s := _scale_for(_attach_path)
			_model.scale = Vector3(s, s, s)
			_model.position = Vector3(0, float(_icewind_spec().get("yOffset", 0.0)), 0)
			_yaw_offset = 0.0
			_model.rotation.y = _yaw_offset
			if _attach_path.begins_with(MU_CHAR_DIR):
				_model.set_meta("mu_generated", true)
			var fname := _attach_path.get_file()
			_attach_fallback_tex = null
			if FALLBACK_TEXTURES.has(fname) and ResourceLoader.exists(FALLBACK_TEXTURES[fname]):
				_attach_fallback_tex = load(FALLBACK_TEXTURES[fname])
			_attach_phase = 2
			return false
		2:
			if _model != null:
				_hide_tripo_helpers(_model)
			_attach_phase = 3
			return false
		3:
			if _model != null:
				_anim = _find_anim(_model)
				_mat_stack = [_model]
				_mat_current_mi = null
				_mat_surface_i = 0
			else:
				_mat_stack.clear()
			_attach_phase = 4
			return false
		4:
			if not _enhance_materials_budgeted():
				return false
			_attach_phase = 5
			return false
		5:
			if _model != null and _model.get_parent() == null:
				add_child(_model)
			_attach_phase = 6
			return false
		6:
			if not _apply_trim_glow_budgeted():
				return false
			_attach_phase = 7
			return true
		_:
			return true

func _build_capsule_fallback() -> void:
	if _mesh != null:
		return
	_mesh = MeshInstance3D.new()
	add_child(_mesh)
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.4
	mat.metallic = 0.6
	var body := CapsuleMesh.new()
	body.radius = 0.35
	body.height = 1.6
	_mesh.mesh = body
	_mesh.position.y = 0.8
	mat.albedo_color = Color(0.4, 0.75, 0.95)
	_mesh.material_override = mat

func _enhance_materials_budgeted(budget_usec: int = 1000) -> bool:
	# At most one surface (or one non-mesh walk hop) per call so a contended
	# wall-clock preemption cannot amplify a multi-surface burst.
	var started := Time.get_ticks_usec()
	var did_work := false
	while true:
		if _mat_current_mi != null:
			var mi := _mat_current_mi
			if mi.mesh == null or _mat_surface_i >= mi.mesh.get_surface_count():
				_mat_current_mi = null
				_mat_surface_i = 0
			else:
				_enhance_mesh_surface(mi, _mat_surface_i, _attach_fallback_tex)
				_mat_surface_i += 1
				return false
		if _mat_stack.is_empty():
			return true
		var node: Node = _mat_stack.pop_back()
		var children := node.get_children()
		for i in range(children.size() - 1, -1, -1):
			_mat_stack.append(children[i])
		if node is MeshInstance3D:
			_mat_current_mi = node as MeshInstance3D
			_mat_current_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_mat_surface_i = 0
			did_work = true
		elif did_work or Time.get_ticks_usec() - started >= budget_usec:
			return false
	return true

func _enhance_materials_recursive(node: Node, fallback_tex: Texture2D) -> void:
	if node is MeshInstance3D:
		_enhance_mesh_instance(node as MeshInstance3D, fallback_tex)
	for c in node.get_children():
		_enhance_materials_recursive(c, fallback_tex)

func _flush_trim_glow() -> void:
	while not _apply_trim_glow_budgeted(999999):
		pass

func _apply_trim_glow_budgeted(budget_usec: int = 1000) -> bool:
	var started := Time.get_ticks_usec()
	while not _trim_pending.is_empty():
		var job: Array = _trim_pending.pop_front()
		var mi: MeshInstance3D = job[0]
		var mat: StandardMaterial3D = job[2]
		var cache_key = job[3]
		if not is_instance_valid(mi):
			continue
		var trim := _trim_glow_material(mat)
		if trim != null:
			mat.next_pass = trim
			# Keep template in sync for warm spawns.
			_material_templates[cache_key] = mat
		if Time.get_ticks_usec() - started >= budget_usec:
			return false
	return true

func _enhance_mesh_instance(mi: MeshInstance3D, fallback_tex: Texture2D) -> void:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if mi.mesh == null:
		return
	for i in range(mi.mesh.get_surface_count()):
		_enhance_mesh_surface(mi, i, fallback_tex)

func _enhance_mesh_surface(mi: MeshInstance3D, i: int, fallback_tex: Texture2D) -> void:
	var orig_mat := mi.get_active_material(i)
	var golden := kind == 1 and display_name == "黄金哥布林"
	var tint := Color(str(_icewind_spec().get("tint", "ffffff"))) if kind == 1 else Color.WHITE
	var cache_key := [orig_mat, fallback_tex, kind, _class_id, enhance_level, _model.has_meta("mu_generated"), golden, tint]
	if _material_templates.has(cache_key):
		mi.set_surface_override_material(i, _material_templates[cache_key])
		return
	var mat := StandardMaterial3D.new()
	if orig_mat is StandardMaterial3D:
		mat = orig_mat.duplicate()

	# 1. 自动补全丢失的 PNG 贴图
	if fallback_tex != null and mat.albedo_texture == null:
		mat.albedo_texture = fallback_tex
		mat.albedo_color = Color.WHITE
	# 2. 修复 elf.glb 等导出时颜色接近纯黑 [0.013, 0.013, 0.013] 的问题
	elif kind != 1 and mat.albedo_texture == null and mat.albedo_color.v < 0.18 and not _model.has_meta("mu_generated"):
		if "Skin" in mat.resource_name:
			mat.albedo_color = Color(0.92, 0.76, 0.65) # 还原精灵肤色
		else:
			mat.albedo_color = mat.albedo_color.lightened(0.42)

	# 3. 烘焙自发光：旧版本直接按 1.0 还原，模型自带的金色描边会整片发光。
	#    现在夹到很低的强度再并入自发光颜色，只保留一点点"金属在发光"的提示。
	var baked := Color.BLACK
	if mat.emission_enabled:
		baked = (mat.emission * mat.emission_energy_multiplier).clamp(Color.BLACK, Color(0.2, 0.2, 0.2))
		mat.emission_enabled = false

	# 4. 保留导入的法线/粗糙度贴图，但去掉金属度贴图。
	#    暗黑场景没有环境反射，金属度只会把角色压成死黑（贴图再细也看不见），
	#    所以改成很低的金属度，让 albedo 主导明暗。
	mat.metallic_texture = null
	mat.metallic = 0.12
	mat.roughness = 0.9

	# 5. 提亮贴图：Tripo 贴图很暗（月光场景里几乎不可见）
	mat.albedo_color = mat.albedo_color * ALBEDO_BOOST

	# 6. 自发光：中性冷光 + 由 albedo 贴图调制。
	#    亮部（金饰/金属高光）自然更亮 -> MU「卓越装备」的既视感；
	#    暗部只抬一点点，不会糊成一片金色。
	mat.emission_enabled = true
	mat.emission = SELF_EMISSION_COLOR + baked
	mat.emission_energy_multiplier = SELF_EMISSION_ENERGY
	if mat.albedo_texture != null:
		mat.emission_texture = mat.albedo_texture
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		# Godot 4.2 里 albedo / emission 共用同一套 uv1_scale / uv1_offset，
		# 所以自发光贴图天然和 albedo 对齐，不需要（也没有）per-texture 的 uv 覆盖。
	else:
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		mat.emission_energy_multiplier = SELF_EMISSION_ENERGY * 0.3

	# 7. 边缘光只勾轮廓，不糊表面
	mat.rim_enabled = true
	mat.rim = 0.45
	mat.rim_tint = 0.3
	# The bright KayKit gradient atlases clip to white under the Tripo lift.
	if _adventurer:
		mat.albedo_color = Color(0.82, 0.82, 0.82)
		mat.emission_enabled = false
		mat.rim_enabled = false
	mat.albedo_color *= tint
	if golden:
		mat.albedo_color *= Color(1.8, 1.15, 0.18)
		mat.emission = Color("ffae22")
		mat.emission_energy_multiplier = 1.2

	mi.set_surface_override_material(i, mat)
	_material_templates[cache_key] = mat
	# Trim-glow ShaderMaterial creation is deferred (phase 6) so GL contention
	# during AOI cold attach does not sit inside the base-material slice.
	_trim_pending.append([mi, i, mat, cache_key])

## 生成流光叠加层材质（每个 surface 一份，因为要绑定各自的 albedo 贴图）
func _trim_glow_material(base_mat: StandardMaterial3D) -> ShaderMaterial:
	var glow := ShaderMaterial.new()
	glow.shader = TRIM_GLOW_SHADER
	glow.set_shader_parameter("has_albedo_tex", base_mat.albedo_texture != null)
	if base_mat.albedo_texture != null:
		glow.set_shader_parameter("albedo_tex", base_mat.albedo_texture)
	var colour := Color(0.95, 0.55, 0.12)
	match kind:
		1: colour = Color(0.95, 0.25, 0.15) # 怪物：暗红煞气
		2: colour = Color(1.0, 0.82, 0.35) # NPC：商人金
		_:
			colour = ClassVisuals.color(_class_id, "trimColor", colour)
	glow.set_shader_parameter("trim_color", colour)
	glow.set_shader_parameter("enhance_level", enhance_level)
	return glow

func _build_visual(class_id: int) -> void:
	var path := _glb_path(class_id)
	if _try_instance_glb(path):
		return
	_build_capsule_fallback()

## 新增：脚底奇迹风职业/阵营光环

func _foot_rune_color() -> Color:
	if entity_id == GameApp.my_entity_id:
		return Color(0.32, 0.88, 1.0, 0.85)
	if "传送" in display_name or "恶魔" in display_name or "血色" in display_name:
		return Color(0.55, 0.72, 1.0, 0.88)
	if "铁匠" in display_name or "武器" in display_name or "合成" in display_name:
		return Color(1.0, 0.52, 0.16, 0.88)
	if "仓库" in display_name or "老板" in display_name or "商人" in display_name:
		return Color(1.0, 0.82, 0.28, 0.85)
	return Color(0.95, 0.78, 0.26, 0.75)

func _build_foot_rune_disc(col: Color, radius: float) -> MeshInstance3D:
	var disc := MeshInstance3D.new()
	disc.name = "FootRuneDisc"
	var quad := QuadMesh.new()
	quad.size = Vector2(radius * 2.0, radius * 2.0)
	quad.orientation = PlaneMesh.FACE_Y
	disc.mesh = quad
	disc.position = Vector3(0, 0.028, 0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec4 rune_color : source_color = vec4(1.0, 0.8, 0.25, 0.85);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float outer = smoothstep(0.045, 0.0, abs(r - 0.88));
	float mid = smoothstep(0.032, 0.0, abs(r - 0.64));
	float ticks = pow(max(0.0, cos(a * 8.0 + TIME * 0.9)), 6.0) * smoothstep(0.12, 0.0, abs(r - 0.76));
	float star = pow(max(0.0, cos(a * 4.0 - TIME * 0.6)), 8.0) * smoothstep(0.18, 0.0, abs(r - 0.45));
	float core = smoothstep(0.55, 0.0, r) * 0.14;
	float alpha = (outer + mid * 0.8 + ticks * 0.9 + star * 0.7 + core) * rune_color.a * (1.0 - smoothstep(0.90, 1.0, r));
	ALBEDO = rune_color.rgb * 1.45;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = shader
	smat.set_shader_parameter("rune_color", col)
	disc.material_override = smat
	return disc

func _build_foot_aura() -> void:
	_foot_ring = MeshInstance3D.new()
	if _aura_mesh == null:
		_aura_mesh = TorusMesh.new()
		_aura_mesh.inner_radius = 0.58
		_aura_mesh.outer_radius = 0.72
	_foot_ring.mesh = _aura_mesh
	_foot_ring.position = Vector3(0, 0.04, 0)
	_foot_ring.scale = Vector3(1.0, 0.15, 1.0)
	
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if entity_id == GameApp.my_entity_id:
		_ring_mat.albedo_color = Color(0.2, 0.85, 1.0, 0.75) # 自己：醒目天蓝光环
	elif kind == 1:
		_ring_mat.albedo_color = Color(0.95, 0.2, 0.15, 0.42) # 怪物：暗红威胁圈
	elif kind == 2:
		_ring_mat.albedo_color = _foot_rune_color() # NPC：角色定位对应的炫光交互圈
	else:
		_ring_mat.albedo_color = Color(0.3, 0.9, 0.5, 0.45)
	_base_aura = _ring_mat.albedo_color
	_foot_ring.material_override = _ring_mat
	add_child(_foot_ring)
	# Soft grounded contact shadow disc (named Foot* so camera probes ignore it).
	var shadow := MeshInstance3D.new()
	shadow.name = "FootShadow"
	if _contact_mesh == null:
		var shader := Shader.new()
		shader.code = """shader_type spatial;
render_mode unshaded, depth_draw_never;
void fragment() {
	float radius = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.015, 0.018, 0.028);
	ALPHA = 0.78 * (1.0 - smoothstep(0.23, 1.0, radius));
}
"""
		var contact := ShaderMaterial.new()
		contact.shader = shader
		contact.render_priority = -2 # Before transparent rune and target rings.
		_contact_mesh = PlaneMesh.new()
		_contact_mesh.size = Vector2(1.46, 1.46)
		_contact_mesh.material = contact
	shadow.mesh = _contact_mesh
	shadow.position = Vector3(0, 0.014, 0)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	# Enchanted rotating rune seal beneath hero & town NPCs (excluding display dummy/guards).
	if (kind == 0 and entity_id == GameApp.my_entity_id) or (kind == 2 and entity_id != 9001 and not ("卫兵" in display_name)):
		add_child(_build_foot_rune_disc(_foot_rune_color(), 1.18 if kind == 2 else 0.95))
	# Inner rune halo for self / NPCs so foot aura feels like an enchanted MU seal.
	if (kind == 0 and entity_id == GameApp.my_entity_id) or kind == 2:
		var inner := MeshInstance3D.new()
		inner.name = "FootInnerRing"
		var itorus := TorusMesh.new()
		itorus.inner_radius = 0.38
		itorus.outer_radius = 0.45
		inner.mesh = itorus
		inner.position = Vector3(0, 0.032, 0)
		inner.scale = Vector3(1.0, 0.14, 1.0)
		inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var imat := StandardMaterial3D.new()
		imat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		imat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		imat.albedo_color = Color(0.45, 0.92, 1.0, 0.48) if kind == 0 else Color(1.0, 0.86, 0.38, 0.45)
		inner.material_override = imat
		add_child(inner)

func set_selected(sel: bool) -> void:
	_selected = sel
	if _ring_mat == null or _foot_ring == null:
		return
	if sel:
		_foot_ring.scale = Vector3(1.35, 0.25, 1.35)
		_ring_mat.albedo_color.a = 0.95
	else:
		_foot_ring.scale = Vector3(1.0, 0.15, 1.0)
		_ring_mat.albedo_color.a = 0.45

func _sync_all_equip_parts() -> void:
	if kind != 0 or entity_id != GameApp.my_entity_id:
		return
	for slot in GameApp.inventory.equip.keys():
		if slot == "weapon":
			continue
		var item: Dictionary = GameApp.inventory.equip.get(slot, {})
		var tpl_id := int(item.get("tplId", 0))
		var color: Variant = null
		if item.has("color"):
			color = item.get("color")
		if _equip_tpls.get(slot, 0) != tpl_id or _equip_colors.get(slot) != color:
			set_equip_part(slot, tpl_id, color if color is Color else null)
	# 清除已脱下的部位
	var to_clear: Array[String] = []
	for slot in _equip_tpls.keys():
		if not GameApp.inventory.equip.has(slot):
			to_clear.append(slot)
	for slot in to_clear:
		set_equip_part(slot, 0)
		_equip_tpls.erase(slot)
		_equip_colors.erase(slot)

func set_equip_part(slot: String, tpl_id: int, color: Variant = null) -> void:
	if _equip_tpls.get(slot, 0) == tpl_id and _equip_colors.get(slot) == color:
		return
	_equip_tpls[slot] = tpl_id
	_equip_colors[slot] = color
	_clear_equip_part(slot)
	if _adventurer and slot in ["armor", "pants", "boots", "gloves"]:
		_dye_outfit(slot, tpl_id, color)
		return
	if tpl_id <= 0 or _model == null:
		return
	_create_equip_part(slot, tpl_id, color)

# build_adventurers.py splits cuffs and boots into surface 1 on the bound limbs.
# Store the original per instance, beneath any temporary wardrobe overlay.
func _dye_outfit(slot: String, tpl: int, dye: Variant) -> void:
	var part: String = {"armor": "_Body", "pants": "_Leg", "boots": "_Leg", "gloves": "_Arm"}[slot]
	var surface := 1 if slot in ["boots", "gloves"] else 0
	for mesh in _model.find_children("*" + part + "*", "MeshInstance3D", true, false):
		if mesh.mesh.get_surface_count() <= surface:
			continue
		var key := "outfit_base_%d" % surface
		var overlay := "wardrobe_base_%d" % surface
		if not mesh.has_meta(key):
			var current = mesh.get_meta(overlay)[0] if mesh.has_meta(overlay) else mesh.get_active_material(surface)
			mesh.set_meta(key, current)
		var mat := mesh.get_meta(key) as StandardMaterial3D
		if not mat:
			continue
		if tpl > 0:
			mat = mat.duplicate()
			mat.albedo_color *= dye if dye is Color else ClassVisuals.color(_class_id, "trimColor", Color.WHITE).lightened(0.25)
			mat.metallic = 0.42
		mesh.set_surface_override_material(surface, mat)
		mesh.remove_meta(overlay)
		if not appearance.is_empty():
			_apply_equip_color_recursive(mesh, Color(appearance.tint), true)

func _clear_equip_part(slot: String) -> void:
	var container: Variant = _equip_parts.get(slot, null)
	if container != null and is_instance_valid(container):
		container.queue_free()
	_equip_parts.erase(slot)

func _create_equip_part(slot: String, tpl_id: int, color: Variant = null) -> void:
	if _model == null:
		return
	var container := Node3D.new()
	container.name = "Equip_" + slot
	_equip_parts[slot] = container

	# 查找挂载骨骼
	var bone_name := ""
	var hints: Variant = EQUIP_BONE_HINTS.get(slot, [])
	var skeleton: Variant = _weapon_skeleton(_model)
	if skeleton:
		for hint in hints:
			for i in range(skeleton.get_bone_count()):
				if str(skeleton.get_bone_name(i)).contains(hint):
					bone_name = skeleton.get_bone_name(i)
					break
			if bone_name != "":
				break
	# 没有找到骨骼时，挂到模型根节点（避免空引用崩溃）

	var attach_node: Node3D = _model
	if bone_name != "":
		var bone_node: Variant = _find_node_recursive(_model, bone_name)
		if bone_node is Node3D:
			attach_node = bone_node

	attach_node.add_child(container)
	container.position = EQUIP_ATTACH_OFFSET.get(slot, Vector3.ZERO)

	var res_path := _get_equip_res_path(slot, tpl_id)
	if ResourceLoader.exists(res_path):
		var packed: Resource = load(res_path)
		if packed is PackedScene:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				container.add_child(inst)
				_apply_equip_color_recursive(inst, color)
				if not appearance.is_empty(): _apply_equip_color_recursive(inst, Color(appearance.tint), true)
	else:
		# Non-GLB slots (armor/pants/gloves/boots/ring) no longer attach grey BlockMesh cubes;
		# clean up empty placeholder container so the character silhouette stays sleek.
		_clear_equip_part(slot)

func _get_equip_res_path(slot: String, tpl_id: int) -> String:
	## 按部位取模型；缺少 .glb 的部位返回 ""，由 _create_equip_part 降级为程序化占位体（避免白模）。
	## tpl_id 预留：后续按模板区分同部位不同模型（如 皮盔 vs 钢盔）。
	var base := {
		"helmet": "res://assets/mu_lowpoly/helmet.glb",
		"shield": "res://assets/mu_lowpoly/shield.glb",
	}
	return base.get(slot, "")
var appearance: Dictionary = {}
var _base_aura: Color

func _on_appearance(id: int, look: Dictionary) -> void:
	if id == entity_id: set_appearance(look)

func set_appearance(look: Dictionary) -> void:
	if appearance == look: return
	appearance = look
	if visuals_ready: _paint_appearance()

func _paint_appearance() -> void:
	var worn := not appearance.is_empty()
	_ring_mat.albedo_color = Color(Color(appearance.aura), 0.9) if worn else _base_aura
	_title_label.modulate = Color(appearance.frame) if worn else Color("ffcf69")
	if _model:
		_apply_equip_color_recursive(_model, Color(appearance.tint) if worn else null, true)

# Keep shared templates untouched and restore the original dye on removal.
func _apply_equip_color_recursive(node: Node, color: Variant = null, costume := false) -> void:
	if color == null and not costume: return
	if node is MeshInstance3D and node.mesh:
		for i in node.mesh.get_surface_count():
			var key: String = "wardrobe_base_%d" % i
			if node.has_meta(key):
				node.set_surface_override_material(i, node.get_meta(key)[0])
				node.remove_meta(key)
			if color == null: continue
			var base := node.get_surface_override_material(i) as StandardMaterial3D
			if not base: base = node.mesh.surface_get_material(i) as StandardMaterial3D
			if not base: continue
			if costume: node.set_meta(key, [node.get_surface_override_material(i)])
			var mat := base.duplicate() as StandardMaterial3D
			mat.albedo_color = base.albedo_color * color if costume else color
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 0.48 if costume else 0.35
			node.set_surface_override_material(i, mat)
	for c in node.get_children():
		_apply_equip_color_recursive(c, color, costume)

func get_equip_part(slot: String) -> Dictionary:
	return {
		"tpl_id": _equip_tpls.get(slot, 0),
		"color": _equip_colors.get(slot, null),
	}

## Entity-local top of visible MeshInstance3D AABB under the model (includes scale / yOffset).
func _merged_visual_aabb() -> AABB:
	var root: Node3D = null
	if is_instance_valid(_model):
		root = _model
	elif is_instance_valid(_mesh):
		root = _mesh
	if root == null:
		return AABB(Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 2.0, 0.6))
	var out: Array = [false, AABB()]
	_accum_visible_mesh_aabb(root, Transform3D.IDENTITY, out)
	if not out[0]:
		var s := root.scale.y if root.scale.y > 0.0 else 1.0
		return AABB(Vector3(-0.3, root.position.y, -0.3), Vector3(0.6, 2.0 * s, 0.6))
	return out[1]

func _accum_visible_mesh_aabb(node: Node3D, parent_xf: Transform3D, out: Array) -> void:
	if not node.visible:
		return
	var xf := parent_xf * node.transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var boxed: AABB = xf * mi.get_aabb()
			if out[0]:
				out[1] = (out[1] as AABB).merge(boxed)
			else:
				out[0] = true
				out[1] = boxed
	for c in node.get_children():
		if c is Node3D:
			_accum_visible_mesh_aabb(c as Node3D, xf, out)

func _visual_top_y() -> float:
	var aabb := _merged_visual_aabb()
	return aabb.position.y + aabb.size.y

func _nameplate_label_y() -> float:
	return maxf(_visual_top_y() + NAMEPLATE_PAD, NAMEPLATE_MIN_Y)

# A cosmetic child, not another target or inventory owner. Reuse class clips.
var _merc: EntityView
var merc_tier := 0

func set_merc(tier: int) -> void:
	if kind != 0 or tier == merc_tier or tier < 0 or tier > 3: return
	if _merc:
		_merc.queue_free()
		_merc = null
	merc_tier = tier
	if not tier: return
	_merc = EntityView.new()
	_merc.name = "Mercenary"
	_merc.entity_id = -1
	_merc._class_id = tier
	add_child(_merc)
	_merc.scale = Vector3.ONE * 0.76
	_merc.position = Vector3(-1.2, 0, -0.9)
	if _merc._try_instance_glb(_merc._glb_path(tier)):
		while not _merc._prepare_animation_step():
			pass
		_merc._play_idle()

func _on_merc(p: Dictionary) -> void:
	if int(p.id) != entity_id: return
	set_merc(int(p.tier))
	if _merc and p.has("x"):
		_merc.play_attack_towards(Vector3(p.x * GameConfig.TILE, 0, p.y * GameConfig.TILE) - position)

func _follow_merc(delta: float) -> void:
	var offset := Vector3(-1.2, 0, -0.9).rotated(Vector3.UP, _target_yaw)
	_merc.position = _merc.position.lerp(offset, minf(1.0, 6.0 * delta))
	var pos := position + _merc.position
	_merc.position.y = _sample_height(pos.x / GameConfig.TILE, pos.z / GameConfig.TILE) - position.y
	if _merc._attack_remaining > 0:
		_merc._moving = false
		return
	_merc._target_yaw = _target_yaw
	var walking := _moving or _net_has_target
	if walking != _merc._moving:
		if walking: _merc._play_walk()
		else: _merc._play_idle()

var mount_tier := 0
const WarWolf = preload("res://scripts/game/war_wolf.gd")
const Companion := preload("res://scripts/game/companion.gd")
var companion: Companion
var pet: Companion

func _sync_pet(data: Dictionary) -> void:
	var tier := int(data.get("pets", {}).get("collection", {}).get("active", 0))
	var stage := clampi(int(data.get("pets", {}).get("stage", 0)), 0, 3)
	if pet:
		if pet.tier == tier and pet.stage == stage: return
		pet.queue_free()
		pet = null
	if tier in [1, 2, 3, 4]:
		pet = Companion.new(tier, stage, true)
		add_child(pet)

func _on_companion(id: int, tier: int, stage: int) -> void:
	if entity_id == id: set_companion(tier, stage)

func set_companion(tier: int, stage := 0) -> void:
	if companion:
		if companion.tier == tier and companion.stage == stage: return
		companion.queue_free()
		companion = null
	if tier >= 1 and tier <= 4:
		companion = Companion.new(tier, stage)
		add_child(companion)

var _mount: WarWolf

var mount_star := 0
var mount_tint := ""

func _on_rider(id: int, tier: int, star: int, dye: String) -> void:
	if entity_id != id: return
	set_mount(tier, star, dye)
	# A sprint can begin or expire halfway through a predicted click path.
	if id == GameApp.my_entity_id and _walk_tween_speed > 0 and _move_tween and _move_tween.is_running():
		_move_tween.set_speed_scale(GameApp.walk_speed() / _walk_tween_speed)

func set_mount(tier: int, star := 0, dye := "") -> void:
	if kind != 0 or (tier == mount_tier and star == mount_star and dye == mount_tint) or tier < 0 or tier > 4: return
	mount_tint = dye
	if _mount and tier == mount_tier and star == mount_star:
		_apply_mount_tint()
		return
	mount_star = clampi(star, 0, 10)
	mount_tier = tier
	if _mount:
		_mount.queue_free()
		_mount = null
		var skeleton := _weapon_skeleton(_model) if _model else null
		if skeleton: skeleton.clear_bones_global_pose_override()
	if tier:
		_mount = WarWolf.new(tier, ceili(mount_star / 3.0))
		add_child(_mount)
		_apply_mount_tint()
	if _model: _model.position.y = _mount.seat_height if _mount else 0.0
	if _anim:
		if _moving: _play_walk()
		else: _play_idle()

func _apply_mount_tint() -> void:
	var band := ceili(mount_star / 3.0)
	var tint: Color = [Color("d39a76"), Color("92deff"), Color("cf94ff"), Color("ffbd4d")][mount_tier - 1]
	var aura: Color = [tint, Color("97ffdc"), Color("80ceff"), Color("ec9eff"), Color("ffbd45")][band]
	if not mount_tint.is_empty():
		tint = Color.from_string(mount_tint, tint)
		aura = tint
	for mesh in _mount.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			# Dye the coat, not eyes, horns, mane or hooves. Stag has two meshes
			# and its unnamed body material is the second surface of the larger one.
			var coat: bool = (i == 1 and mesh.mesh.get_surface_count() > 1) if mount_tier == 2 else i == 0
			if not coat: continue
			var original := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if not original: continue
			var mat := mesh.get_surface_override_material(i) as StandardMaterial3D
			if not mat:
				mat = original.duplicate()
				mesh.set_surface_override_material(i, mat)
			mat.albedo_color = original.albedo_color if mount_tint.is_empty() else tint
			mat.emission_enabled = true
			mat.emission = aura * (0.055 + band * 0.065)

func _spouse_changed(id: int, line: String) -> void:
	if id == entity_id:
		plate_spouse = line

func _title_changed(id: int, title: String, rebirth: int) -> void:
	if id == entity_id:
		plate_title = title
		plate_rebirth = rebirth

func _build_label() -> void:
	_label = Label3D.new()
	_label.font_size = 36
	_label.pixel_size = 0.012
	var spec := monster_spec() if kind == 1 else {}
	var level := int(get_meta("level", spec.get("level", -1)))
	if kind == 0 and entity_id == GameApp.my_entity_id:
		level = GameApp.level
	_set_plate_text(level)
	var label_y := _nameplate_label_y()
	_label.position = Vector3(0, label_y, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.outline_size = 9
	_label.outline_modulate = Color("362134")
	_label.modulate = Color("fff7dc")
	if kind == 2:
		_label.modulate = Color("ffe591")
	elif kind == 1:
		_label.modulate = Color("ff9984")
		var rank := str(get_meta("rank", spec.get("rank", "")))
		if rank == "boss" or get_meta("boss", spec.get("boss", false)):
			_label.modulate = Color("ffad46")
		elif rank == "elite" or get_meta("elite", spec.get("elite", false)):
			_label.modulate = Color("efabff")
	add_child(_label)
	if kind == 0:
		_title_label = Label3D.new()
		_title_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_title_label.no_depth_test = true
		_title_label.position = _label.position
		_title_label.font_size = 32
		_title_label.modulate = Color("ffcf69")
		_title_label.outline_size = 9
		_label.add_child(_title_label)
		_title_label.position = Vector3.ZERO

	if kind == 1 or kind == 0:
		# Keep the original AABB-relative HpBar anchor; draw both layers in billboard space.
		_hp_bar = Label3D.new()
		_hp_bar.name = "HpBar"
		_hp_bar.position.y = label_y - HP_BAR_GAP
		_hp_bar.no_depth_test = true
		add_child(_hp_bar)
		if not _track_texture:
			var img := Image.create(76, 9, false, Image.FORMAT_RGBA8)
			img.fill(Color("100b0c"))
			img.fill_rect(Rect2i(1, 1, 74, 7), Color("c99a54"))
			img.fill_rect(Rect2i(2, 2, 72, 5), Color("28171c"))
			_track_texture = ImageTexture.create_from_image(img)
			img = Image.create(72, 5, false, Image.FORMAT_RGBA8)
			img.fill(Color.WHITE)
			img.fill_rect(Rect2i(0, 2, 72, 3), Color("cacaca"))
			_fill_texture = ImageTexture.create_from_image(img)
		_track = _bar_layer(_track_texture, 2)
		_fill = _bar_layer(_fill_texture, 3)
		_fill.modulate = Color("63ed98") if kind == 0 else Color("ff5043")
		_fill.region_enabled = true
		_update_hp_bar()

func _bar_layer(tex: Texture2D, priority: int) -> Sprite3D:
	var layer := Sprite3D.new()
	layer.texture = tex
	layer.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	layer.no_depth_test = _hp_bar.no_depth_test
	layer.render_priority = priority
	_hp_bar.add_child(layer)
	return layer

func _set_plate_text(level: int) -> void:
	_plate_level = level
	var prefix := "★ " if kind == 0 else ""
	if level > 0:
		prefix += "Lv.%d " % level
	_label.text = prefix + (display_name if display_name != "" else str(entity_id))
	_plate_width = ThemeDB.fallback_font.get_string_size(_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _label.font_size).x

func _party_plate() -> bool:
	if kind == 0:
		for member in GameApp.party_members:
			if member.get("name", "") == display_name:
				return true
	return false

func hide_plate() -> void:
	_label.visible = false
	if _hp_bar:
		_hp_bar.visible = false

# Screen-space sizing without a second overlay canvas. Pixel pitch comes from the
# camera projection so zoom and the phone's canvas stretch don't shrink the type.
func place_plate(cam: Camera3D, px: float, font_px: float, alpha: float, occupied: Array[Rect2], count: int) -> bool:
	if kind == 0 and entity_id == GameApp.my_entity_id and _plate_level != GameApp.level:
		_set_plate_text(GameApp.level)
	var bar := _hp_bar != null and (_selected or hp < max_hp or _party_plate())
	var anchor := cam.unproject_position(_label.global_position)
	var gap := 0.0
	if bar:
		gap = (anchor.y - cam.unproject_position(_hp_bar.global_position).y) * px
	var lift := maxf(0.0, font_px * 0.94 + gap) if bar else 0.0
	var width := maxf(76.0 if bar else 0.0, _plate_width * font_px / _label.font_size) + 8.0
	var rect := Rect2(anchor - Vector2(width * 0.5, font_px * 0.66 + lift) / px, Vector2(width, font_px * (1.96 if bar else 1.32)) / px)
	if _title_label:
		if entity_id == GameApp.my_entity_id:
			var lord_id := int(GameApp.war_state.get("lord", {}).get("id", 0))
			plate_title = "罗兰城主" if lord_id > 0 and GameApp.guild_id == lord_id else str(GameApp.achievements.get("title", ""))
			var badge := str(GameApp.latest_attrs.get("advance", {}).get("badge", ""))
			if badge: plate_title = badge + (" · " + plate_title if plate_title else "")
			plate_rebirth = int(GameApp.latest_attrs.get("rebirth", 0))
			plate_spouse = str(GameApp.marriage_state.get("line", ""))
		var lines := int(plate_rebirth > 0 or not plate_title.is_empty()) + int(not plate_spouse.is_empty())
		_title_label.visible = lines > 0
		if lines > 0:
			rect = rect.grow_individual(0, lines * font_px * 1.2 / px, 0, 0)
	if not rect.intersects(cam.get_viewport().get_visible_rect()):
		return false
	for i in count:
		if occupied[i].intersects(rect):
			return false
	occupied[count] = rect
	var depth := cam.global_basis.z.dot(cam.global_position - _label.global_position)
	var pitch := 2.0 * depth / (cam.get_camera_projection().y.y * cam.get_viewport().get_visible_rect().size.y * px)
	_label.pixel_size = pitch * font_px / _label.font_size
	_label.offset.y = lift * _label.font_size / font_px
	if kind == 0:
		var tier := GameApp.pk_level if entity_id == GameApp.my_entity_id else plate_pk
		_label.modulate = PK_COLORS[clampi(tier, 0, 3)]
	_label.modulate.a = alpha
	_label.outline_modulate.a = alpha
	_label.visible = true
	if _title_label and _title_label.visible:
		_title_label.text = ("转生%d" % plate_rebirth if plate_rebirth > 0 else "") + ("〈%s〉" % plate_title if plate_title else "")
		if not appearance.is_empty() and _title_label.text:
			_title_label.text = "✦  %s  ✦" % _title_label.text
		if not plate_spouse.is_empty():
			_title_label.text = plate_spouse + ("\n" + _title_label.text if _title_label.text else "")
		_title_label.pixel_size = _label.pixel_size
		_title_label.offset.y = _label.offset.y + (65 if "\n" in _title_label.text else 43)
		_title_label.modulate.a = alpha
		_title_label.outline_modulate.a = alpha
	if _hp_bar:
		_hp_bar.visible = bar
		if bar:
			_track.pixel_size = pitch
			_fill.pixel_size = pitch
			_track.modulate.a = alpha
			_fill.modulate.a = alpha
	return true

var _pops: DamagePopFx
var _damage_pop_active: int:
	get: return _pops.count() if _pops else 0

## 新增：受击闪红白光 + 奇迹标志性“卓越一击”伤害飘字
## 伤害值一律来自服务端 S2C_Damage(1016)，客户端不再自己 roll 伤害。
func take_damage_visual(dmg: int, is_excellent: bool = false) -> void:
	hp = maxi(0, hp - dmg)
	_update_hp_bar()
	_play_hit_reaction()
	_spawn_damage_pop(dmg, _resolve_damage_pop_type(is_excellent))

## 服务端伤害结算：HP 直接采用服务端下发的 targetHp / targetMaxHp，
## 飘字用服务端给的真实伤害值（exc = 卓越一击）。
func apply_server_damage(amount: int, is_excellent: bool, target_hp: int, target_max_hp: int, is_crit: bool = false, is_miss: bool = false, skill_id: int = 0, element: String = "", compact := false) -> void:
	if target_max_hp > 0:
		max_hp = target_max_hp
	hp = clampi(target_hp, 0, maxi(max_hp, 1))
	_update_hp_bar()
	if is_miss:
		_spawn_damage_pop(0, DamagePopType.MISS)
		return
	_play_hit_reaction(skill_id, is_excellent or is_crit)
	_spawn_damage_pop(amount, _resolve_damage_pop_type(is_excellent, is_crit), element, compact)

## 治疗回血飘字（1016 amount=0 的治愈术 / AttrSync HP 上涨）。
func apply_server_heal(amount: int, target_hp: int, target_max_hp: int) -> void:
	if target_max_hp > 0:
		max_hp = target_max_hp
	hp = clampi(target_hp, 0, maxi(max_hp, 1))
	_update_hp_bar()
	if amount > 0:
		_spawn_damage_pop(amount, DamagePopType.HEAL)

func _resolve_damage_pop_type(is_excellent: bool, is_crit: bool = false) -> int:
	# 自己挨打一律红色小一档；卓越优先于暴击；暴击仅服务端 crit 标记。
	if entity_id != 0 and entity_id == GameApp.my_entity_id:
		return DamagePopType.HURT
	if is_excellent:
		return DamagePopType.EXCELLENT
	if is_crit:
		return DamagePopType.CRIT
	return DamagePopType.DAMAGE

## 同步服务端下发的血量（不进 AOI 快照时使用）。
func set_server_hp(new_hp: int, new_max_hp: int) -> void:
	if new_max_hp > 0:
		max_hp = new_max_hp
	hp = clampi(new_hp, 0, maxi(max_hp, 1))
	_update_hp_bar()

func _update_hp_bar() -> void:
	_wanted_hp = clampf(float(hp) / maxi(max_hp, 1), 0.0, 1.0)
	if _fill and _shown_hp < 0.0:
		_set_fill(_wanted_hp)

func _set_fill(ratio: float) -> void:
	_shown_hp = ratio
	_fill.visible = ratio > 0.0
	_fill.region_rect = Rect2(0, 0, 72.0 * ratio, 5)
	_fill.offset.x = 36.0 * (ratio - 1.0)

var _flash_id := 0
var _flash_meshes: Dictionary = {}

## Private unshaded white override: textures/emission/next-pass are restored exactly.
var _stone_materials: Dictionary = {}
var _petrified := false
var _stone_material: Material

func set_petrified(active: bool) -> void:
	if active == _petrified:
		return
	_petrified = active
	_flash_id += 1
	for mesh in _flash_meshes:
		if is_instance_valid(mesh):
			mesh.material_override = _flash_meshes[mesh]
	_flash_meshes.clear()
	if active:
		stop_movement()
		var stone := StandardMaterial3D.new()
		stone.albedo_color = Color(0.52, 0.57, 0.53)
		stone.roughness = 0.95
		_stone_material = stone
		_stone_recursive(self, stone)
		var label := Label3D.new()
		label.text = "石化"
		label.position.y = 2.5
		label.modulate = Color(0.75, 1.0, 0.72)
		add_child(label)
		var tween := create_tween()
		tween.tween_property(label, "position:y", 3.2, 0.7)
		tween.tween_callback(label.queue_free)
	else:
		for mesh in _stone_materials:
			if is_instance_valid(mesh):
				mesh.material_override = _stone_materials[mesh]
		_stone_materials.clear()

func _stone_recursive(node: Node, stone: Material) -> void:
	if node is MeshInstance3D and not _stone_materials.has(node):
		_stone_materials[node] = node.material_override
		node.material_override = stone
	for child in node.get_children():
		_stone_recursive(child, stone)

# Recoil only the monster render child. Leave tile, root, grounding Y and
# chase/attack state untouched, even when another hit interrupts the return.
var _recoil: Tween
var _recoil_rest: Vector2

func recoil_from(source: Vector3, heavy: bool) -> void:
	var body := _model if is_instance_valid(_model) else _mesh
	if kind != 1 or hp <= 0 or _petrified or not is_instance_valid(body) or not body.is_inside_tree():
		return
	var away := Vector2(position.x - source.x, position.z - source.z).normalized()
	if _recoil and _recoil.is_valid():
		_recoil.kill()
	else:
		_recoil_rest = Vector2(body.position.x, body.position.z)
	var kick := _recoil_rest + away * (0.21 if heavy else 0.11) * GameConfig.TILE
	_recoil = body.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_recoil.tween_property(body, "position:x", kick.x, 0.055)
	_recoil.parallel().tween_property(body, "position:z", kick.y, 0.055)
	_recoil.tween_property(body, "position:x", _recoil_rest.x, 0.15)
	_recoil.parallel().tween_property(body, "position:z", _recoil_rest.y, 0.15)

static var _flash_white: StandardMaterial3D
static var _flash_gold: StandardMaterial3D

func flash_hit(heavy := false, skill_id := 0) -> void:
	if _petrified:
		return
	_flash_id += 1
	var token := _flash_id
	if not _flash_white:
		_flash_white = StandardMaterial3D.new()
		_flash_white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_white.albedo_color = Color.WHITE
		_flash_gold = _flash_white.duplicate()
		_flash_gold.albedo_color = Color("ffdb85")
	_flash_recursive(_model if is_instance_valid(_model) else _mesh, _flash_gold if heavy else _flash_white)
	# Heavy flash stays readable through the large tier's 90 ms stop.
	var deadline := Time.get_ticks_usec() + (125000 if heavy else int(GameFeel.impact(skill_id).flash))
	while token == _flash_id and Time.get_ticks_usec() < deadline:
		await get_tree().process_frame
	if token == _flash_id:
		for mesh in _flash_meshes:
			if is_instance_valid(mesh):
				mesh.material_override = _flash_meshes[mesh]
		_flash_meshes.clear()

func _flash_recursive(node: Node, white: Material) -> void:
	if not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		if not _flash_meshes.has(node):
			_flash_meshes[node] = node.material_override
		node.material_override = white
	for child in node.get_children():
		_flash_recursive(child, white)

func _play_hit_reaction(skill_id: int = 0, heavy := false) -> void:
	flash_hit(heavy, skill_id)
	var burst := CombatEffect.make("hit")
	if skill_id > 0:
		PlayerController._tint_fx(burst, PlayerController._skill_fx_color(skill_id))
	add_child(burst)
	burst.position = Vector3(0, 1.15, 0)
	# Start outside the torso silhouette so the star is visible during hit-stop.
	burst.scale = Vector3.ONE * (0.85 if heavy else 0.55)
	var fx_tween := create_tween().set_parallel(true)
	fx_tween.tween_property(burst, "scale", Vector3.ONE * (1.3 if heavy else 0.95), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fx_tween.tween_method(burst.set_opacity, 1.0, 0.0, 0.24)
	fx_tween.chain().tween_callback(burst.queue_free)
	# A3: mid-swing hits keep the attack clip — flash + FX only, no hit segment.
	if _attack_remaining <= 0.0:
		_play_clip(["HitRecieve", "RecieveHit", "Hit"], false, 0.08)
	get_tree().create_timer(0.45).timeout.connect(func() -> void:
		if hp <= 0 or is_in_group("mu_dying_entities") or _attack_remaining > 0.0 or _moving:
			return
		_play_idle()
	)

func _spawn_damage_pop(dmg: int, pop_type: int = DamagePopType.DAMAGE, element: String = "", compact := false) -> void:
	if not _pops:
		_pops = DamagePopFx.new()
	_pops.spawn(self, dmg, pop_type, element, compact)

## 公开的死亡动作入口（S2C_EntityDie 1017 使用）。
func play_death_anim() -> bool:
	if _anim == null:
		return false
	var prefer: Array[String] = ["Death", "defeat_02", "defeat", "Die"]
	if _pick_clip(prefer) == "":
		return false
	stop_movement()
	_play_death()
	# _play_death() 会把 _moving 置回 false，这里再置为 true：
	# entity_view 里“受击/攻击结束后回到待机”的延时回调都带 if not _moving 判断，
	# 置 true 可以避免这些已排队的回调把死亡动画切成待机动作。
	_moving = true
	return true

## Only for retired AOI actors. The local hero remains present under the
## countdown and can return to idle on the very next server spawn.
func play_final_fall() -> void:
	if _label:
		hide_plate()
	if _foot_ring:
		_foot_ring.hide()
	for child in get_children():
		if child is Node3D and child.name.begins_with("Foot"):
			child.hide()
	var animated := play_death_anim()
	var fall := create_tween()
	if not animated:
		stop_movement(false)
	# The long defeat_02 take recoils and stands back up. Tilt through its
	# opening recoil, as for a missing clip; short authored falls play as-is.
	if not animated or (_anim.current_animation == "defeat_02" and _anim.current_animation_length > 4.0):
		fall.tween_property(self, "rotation:z", -1.42, 0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		_anim.speed_scale = maxf(1.0, _anim.current_animation_length / 0.95)
		fall.tween_interval(clampf(_anim.current_animation_length, 0.55, 0.95))
	fall.tween_callback(_fade_corpse)

func _fade_corpse() -> void:
	# GeometryInstance3D.transparency is unavailable in GL Compatibility.
	# Only copy the fading surfaces; never mutate the live actors' templates.
	var fade := create_tween().set_parallel()
	fade.tween_property(self, "position:y", position.y - 0.52, 0.55).set_trans(Tween.TRANS_SINE)
	if _key_light:
		fade.tween_property(_key_light, "light_energy", 0.0, 0.55)
	var copies := {}
	for node in find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if not part.is_visible_in_tree() or not part.mesh:
			continue
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in part.mesh.get_surface_count():
			var source := part.get_active_material(i) as BaseMaterial3D
			if not source:
				continue
			if not copies.has(source):
				var mat := source.duplicate() as BaseMaterial3D
				mat.next_pass = null
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				copies[source] = mat
				fade.tween_property(mat, "albedo_color:a", 0.0, 0.55)
			if part.material_override:
				part.material_override = copies[source]
				break
			part.set_surface_override_material(i, copies[source])
	fade.chain().tween_callback(queue_free)

func play_revive_pulse() -> void:
	var halo := get_node_or_null("FootInnerRing") as MeshInstance3D
	if not halo:
		return
	var mat := halo.material_override as StandardMaterial3D
	var pulse := create_tween()
	pulse.tween_property(mat, "albedo_color", Color(0.86, 1.0, 1.0, 0.94), 0.09)
	pulse.tween_property(mat, "albedo_color", mat.albedo_color, 0.38)

var _movement_generation: int = 0

func stop_movement(play_idle: bool = true) -> void:
	walk_recovering = false
	if _move_tween and _move_tween.is_valid():
		_move_tween.kill()
	_movement_generation += 1
	_net_has_target = false
	tile = Vector2i(roundi(position.x / GameConfig.TILE), roundi(position.z / GameConfig.TILE))
	if play_idle:
		_play_idle()

func apply_network_tile(x: int, y: int, speed: float) -> void:
	stop_movement(false)
	tile = Vector2i(x, y)
	_net_target = Vector3(x * GameConfig.TILE, _sample_height(x, y), y * GameConfig.TILE)
	_net_speed = maxf(speed, 0.1)
	_net_has_target = true
	_play_walk()

func set_tile_instant(x: int, y: int) -> void:
	stop_movement()
	tile = Vector2i(x, y)
	position = Vector3(float(x) * GameConfig.TILE, _sample_height(float(x), float(y)), float(y) * GameConfig.TILE)

var walk_recovering := false

# Only 1008 rejection recovery calls this; follow_path remains the shared
# geometric walker for prediction/remote interpolation, never self echoes.
func reconcile_walk(anchor: Dictionary, remaining: Array, speed: float) -> void:
	var target := Vector3(float(anchor.x) * GameConfig.TILE, _sample_height(float(anchor.x), float(anchor.y)), float(anchor.y) * GameConfig.TILE)
	var path := remaining.duplicate(true)
	if position.distance_to(target) > GameConfig.TILE * 0.5:
		set_tile_instant(int(round(float(anchor.x))), int(round(float(anchor.y))))
		position = target
	else:
		# Small corrections use the same bounded-speed tween rather than a snap.
		path.push_front(anchor)
	if path.is_empty():
		stop_movement()
		walk_recovering = false
		return
	follow_path(path, speed)
	walk_recovering = true
	_move_tween.tween_callback(func() -> void: walk_recovering = false)

## 核心修复：按每一步动态更新 _target_yaw，彻底解决原地瞬移转身和滑步
func follow_path(path: Array, speed: float, idle_delay: float = 0.0, jumping := false) -> void:
	if _petrified:
		return
	walk_recovering = false
	if path.is_empty():
		return
	_net_has_target = false
	if _move_tween and _move_tween.is_valid():
		_move_tween.kill()
	_movement_generation += 1
	var generation := _movement_generation
	_play_walk()
	# The controller renews steps on the physics clock. Use that same clock
	# for movement and its idle grace period: render-frame catch-up can otherwise
	# expire a valid generation before the next physics input renewal.
	_walk_tween_speed = 0.0 if jumping else speed
	_move_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var from := position
	for step in path:
		var sx: float
		var sy: float
		if step is Dictionary:
			sx = float(step.get("x", tile.x))
			sy = float(step.get("y", tile.y))
		else:
			continue
		var hy := _sample_height(float(sx), float(sy))
		var to := Vector3(float(sx) * GameConfig.TILE, hy, float(sy) * GameConfig.TILE)
		var dir := to - from
		dir.y = 0.0
		var step_yaw := _target_yaw
		if dir.length_squared() > 0.001:
			step_yaw = atan2(dir.x, dir.z)
		var dist := from.distance_to(to)
		var dur: float = dist / maxf(speed, 0.1)
		# 在踏出这一步的瞬间才通过回调设置目标朝向，由 _process 平滑转向
		_move_tween.tween_callback(func() -> void: _target_yaw = step_yaw)
		if jumping:
			var apex := from.lerp(to, 0.5) + Vector3.UP * 1.15
			_move_tween.tween_property(self, "position", apex, dur * 0.5)
			_move_tween.tween_property(self, "position", to, dur * 0.5)
		else:
			_move_tween.tween_property(self, "position", to, dur)
		from = to
		_move_tween.tween_callback(func() -> void: tile = Vector2i(sx, sy))
	# A new step invalidates this completion, including any grace interval.
	if idle_delay > 0.0:
		_move_tween.tween_interval(idle_delay)
	_move_tween.tween_callback(func() -> void:
		if generation == _movement_generation:
			_play_idle()
	)


func set_wings_item(tpl_id: int) -> void:
	_remote_wings_id = tpl_id
	_sync_wings()

func _sync_wings() -> void:
	if _model == null:
		return
	var tpl_id := _remote_wings_id
	if entity_id == GameApp.my_entity_id:
		var item: Dictionary = GameApp.inventory.equip.get("wings", {})
		tpl_id = int(item.get("tplId", 0))
	var equipped: bool = (kind == 0 or get_meta("npc_tpl_id", 0) == -9) and tpl_id in [401, 402, 403, 411, 412, 413]
	var current := _model.get_node_or_null("MuWings")
	var second := tpl_id >= 411
	if current and (not equipped or current.get_meta("second", false) != second):
		_model.remove_child(current)
		current.queue_free()
		current = null
	if equipped and current == null:
		_create_mu_wings(second)

func _apply_wing_material(node: Node, second: bool) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh:
			for i in range(mesh_instance.mesh.get_surface_count()):
				var original := mesh_instance.get_active_material(i)
				# Keep the imported albedo colors and any textures. An opaque,
				# lit base material works in Compatibility/llvmpipe as well.
				var material := original.duplicate() as StandardMaterial3D if original is StandardMaterial3D else StandardMaterial3D.new()
				material.next_pass = null
				material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				material.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
				material.cull_mode = BaseMaterial3D.CULL_DISABLED
				material.emission_enabled = true
				if second: material.albedo_color = Color("a9caff")
				material.emission = Color("609aff") if second else SELF_EMISSION_COLOR
				material.emission_texture = material.albedo_texture
				material.emission_energy_multiplier = 0.3
				mesh_instance.set_surface_override_material(i, material)
	for child in node.get_children():
		_apply_wing_material(child, second)

func _attach_mu_wings() -> void:
	if kind != 0 or _model == null:
		return
	if entity_id == GameApp.my_entity_id and not GameApp.inventory.changed.is_connected(_sync_wings):
		GameApp.inventory.changed.connect(_sync_wings)
	_sync_wings()

func _create_mu_wings(second: bool) -> void:
	# Disabled in b2e0bbc because additive membranes became white panels on
	# software rendering. Restore only the existing GLB, with ordinary materials.
	# _model is scaled per class (warrior 2.4, mage 2.9) but the tuned mount
	# and wing size below are world units: counter-scale them so the wings sit
	# on the back instead of floating metres above the head.
	var s := _model.scale.x if _model.scale.x > 0.0 else 1.0
	var wing_root := Node3D.new()
	wing_root.name = "MuWings"
	wing_root.position = Vector3(0.0, 1.35, -0.20) / s # 挂载在角色后背肩胛骨位置
	wing_root.set_meta("second", second)
	wing_root.scale = Vector3.ONE * (1.16 if second else 1.0) / s
	_model.add_child(wing_root)

	var wings_path := MU_CHAR_DIR + "mu_wings.glb"
	if ResourceLoader.exists(wings_path):
		var packed := load(wings_path) as PackedScene
		if packed:
			var wings := packed.instantiate() as Node3D
			if wings:
				wing_root.add_child(wings)
				# New gold-warrior silhouette: larger bat wings at scapula.
				wings.position = Vector3(0.0, 0.05, -0.22)
				wings.scale = Vector3(1.22, 1.22, 1.22)
				_apply_wing_material(wings, second)
				return

	# No generated prism fallback: a missing asset must not produce white panels.
	_model.remove_child(wing_root)
	wing_root.queue_free()
