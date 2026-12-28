extends Node
## O12: idle-prefetch panel scripts / bag+skill icons, and warm CJK glyphs offscreen.

const PANEL_SCRIPTS := {
	"rank": "res://scripts/ui/rank_ui.gd",
	"mail": "res://scripts/ui/mail_ui.gd",
	"guild": "res://scripts/ui/guild_ui.gd",
	"settings": "res://scripts/ui/settings_ui.gd",
	"quest": "res://scripts/ui/quest_ui.gd",
}

const MAX_ACTIVE := 4
const FONT_BUDGET_USEC := 2500

## When false, take_* always sync-loads (used by cold-path benchmarks).
var enabled := true

var _hud: Control = null
var _cache: Dictionary = {} # path -> Resource
var _pending: Array[String] = []
var _active: Array[String] = []
var _icon_paths: Array[String] = []
var _font_queue: PackedStringArray = PackedStringArray()
var _font_index := 0
var _font_label: Label = null
var _font_serif: Label = null
var _font_done := false
var _started := false
var _font_budget_usec := FONT_BUDGET_USEC
var _prebuilt: Dictionary = {} # key -> Control (hidden, parented here)
var _settings_arg: Variant = null

func start(hud: Control) -> void:
	if _started:
		return
	_started = true
	_hud = hud
	_settings_arg = hud.get("_height_camera") if hud else null
	for path in PANEL_SCRIPTS.values():
		_enqueue(path)
	_collect_skill_icons()
	_collect_bag_icons()
	for path in _icon_paths:
		_enqueue(path)
	_prepare_font_queue()
	set_process(true)

func _enqueue(path: String) -> void:
	if path.is_empty() or _cache.has(path) or _pending.has(path) or _active.has(path):
		return
	if not ResourceLoader.exists(path):
		return
	_pending.append(path)

func _collect_skill_icons() -> void:
	_icon_paths.append("res://assets/ui/skills/skill_0.webp")
	_icon_paths.append("res://assets/ui/skills/potion_hp.webp")
	_icon_paths.append("res://assets/ui/skills/potion_mp.webp")
	for class_id in [1, 2, 3]:
		for slot in range(1, 5):
			var sid := int(ServerRules.slot_skill_id(class_id, slot))
			if sid != 0:
				_icon_paths.append("res://assets/ui/skills/skill_%d.webp" % sid)

func _collect_bag_icons() -> void:
	var seen: Dictionary = {}
	for item in GameApp.inventory.bag.values():
		var tpl := int(item.get("tplId", 0))
		if tpl <= 0 or seen.has(tpl):
			continue
		seen[tpl] = true
		_icon_paths.append("res://assets/ui/icons/item_%d.png" % tpl)
	for item in GameApp.inventory.equip.values():
		var tpl2 := int(item.get("tplId", 0))
		if tpl2 <= 0 or seen.has(tpl2):
			continue
		seen[tpl2] = true
		_icon_paths.append("res://assets/ui/icons/item_%d.png" % tpl2)

func _prepare_font_queue() -> void:
	var texts: Array[String] = [
		"等级排行", "邮件", "战盟", "设置", "任务日志",
		"操作", "画面", "声音", "挂机", "背包", "装备", "地图", "排行",
		"刷新", "加载中…", "名次", "角色", "等级", "经验", "职业",
		"暂无邮件", "可接任务", "已接受", "已完成", "选择任务查看详情",
		"创建战盟", "战盟名称", "战盟频道消息", "未加入战盟",
		"攻击", "防御", "魔攻", "实时属性", "强化", "关闭",
		"自动拾取", "攻击优先", "目标规则", "低", "中", "高",
		"勇士", "法师", "弓箭手", "商店", "任务", "接受", "提交",
	]
	var uniq: Dictionary = {}
	_font_queue = PackedStringArray()
	for t in texts:
		if uniq.has(t):
			continue
		uniq[t] = true
		_font_queue.append(t)
	_font_index = 0
	_font_done = _font_queue.is_empty()

func _process(_delta: float) -> void:
	if not enabled:
		set_process(false)
		return
	_pump_loads()
	_pump_font_warmup()
	_pump_prebuild()
	if _idle_done():
		set_process(false)

func _idle_done() -> bool:
	return _pending.is_empty() and _active.is_empty() and _font_done and _prebuilt.size() >= PANEL_SCRIPTS.size()

func _new_panel(key: String, ctor_arg: Variant = null) -> Control:
	var path: String = str(PANEL_SCRIPTS.get(key, ""))
	var script := take_script(path)
	if script == null:
		return null
	var arg = ctor_arg if ctor_arg != null else (_settings_arg if key == "settings" else null)
	if arg != null:
		return script.new(arg) as Control
	return script.new() as Control

func _pump_prebuild() -> void:
	# One hidden instance per idle frame after its script is cached.
	for key in PANEL_SCRIPTS.keys():
		if _prebuilt.has(key):
			continue
		var path: String = PANEL_SCRIPTS[key]
		if not _cache.has(path):
			return
		var ui := _new_panel(key)
		if ui == null:
			return
		ui.visible = false
		ui.modulate = Color(1, 1, 1, 0)
		add_child(ui)
		_prebuilt[key] = ui
		return

func _pump_loads() -> void:
	for path in _active.duplicate():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_active.erase(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var res := ResourceLoader.load_threaded_get(path)
			if res != null:
				_cache[path] = res
				_apply_icon_to_hud(path, res)
	while _active.size() < MAX_ACTIVE and not _pending.is_empty():
		var path: String = _pending.pop_front()
		if _cache.has(path):
			continue
		var err := ResourceLoader.load_threaded_request(path)
		if err == OK:
			_active.append(path)
		else:
			var res2 = load(path)
			if res2 != null:
				_cache[path] = res2
				_apply_icon_to_hud(path, res2)

func _apply_icon_to_hud(path: String, res: Resource) -> void:
	if res == null or not (res is Texture2D):
		return
	if _hud == null or not is_instance_valid(_hud):
		return
	if _hud.get("_icon_cache") != null:
		_hud._icon_cache[path] = res
	var detail = _hud.get("item_detail")
	if detail != null and detail.get("cache") != null and path.begins_with("res://assets/ui/icons/item_"):
		var base := path.get_file().trim_suffix(".png")
		var tpl := int(base.trim_prefix("item_"))
		if tpl > 0:
			detail.cache[tpl] = res

func _ensure_font_labels() -> void:
	if _font_label != null:
		return
	_font_label = Label.new()
	_font_label.name = "UiPrefetchFontWarmup"
	_font_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font_label.modulate = Color(1, 1, 1, 0)
	_font_label.position = Vector2(-4096, -4096)
	_font_label.size = Vector2(8, 8)
	var sans: Font = MuTheme.body_font()
	if sans:
		_font_label.add_theme_font_override("font", sans)
	_font_serif = Label.new()
	_font_serif.name = "UiPrefetchFontWarmupSerif"
	_font_serif.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font_serif.modulate = Color(1, 1, 1, 0)
	_font_serif.position = Vector2(-4096, -4080)
	var serif: Font = MuTheme.title_font()
	if serif:
		_font_serif.add_theme_font_override("font", serif)
	var host: Node = _hud if _hud != null and is_instance_valid(_hud) else get_parent()
	if host:
		host.add_child(_font_label)
		host.add_child(_font_serif)

func _pump_font_warmup() -> void:
	if _font_done:
		return
	_ensure_font_labels()
	var started := Time.get_ticks_usec()
	while _font_index < _font_queue.size():
		var text: String = _font_queue[_font_index]
		_font_index += 1
		_font_label.text = text
		_font_label.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		_font_label.get_minimum_size()
		if _font_serif:
			_font_serif.text = text
			_font_serif.add_theme_font_size_override("font_size", MuTheme.FS_H2)
			_font_serif.get_minimum_size()
		if Time.get_ticks_usec() - started >= _font_budget_usec:
			break
	if _font_index >= _font_queue.size():
		_font_done = true

func take_script(path: String) -> Script:
	if enabled and _cache.has(path) and _cache[path] is Script:
		return _cache[path] as Script
	if enabled and path in _active:
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var res := ResourceLoader.load_threaded_get(path)
			_active.erase(path)
			if res != null:
				_cache[path] = res
				if res is Script:
					return res as Script
	var script: Script = load(path) as Script
	if script != null:
		_cache[path] = script
	return script

func take_panel(key: String, ctor_arg: Variant = null) -> Control:
	if enabled and _prebuilt.has(key):
		var ui: Control = _prebuilt[key]
		_prebuilt.erase(key)
		if ui.get_parent() == self:
			remove_child(ui)
		ui.visible = true
		ui.modulate = Color(1, 1, 1, 1)
		# Rebuild a fresh hidden spare on later idle ticks.
		set_process(true)
		return ui
	return _new_panel(key, ctor_arg)

func take_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if enabled and _cache.has(path) and _cache[path] is Texture2D:
		return _cache[path] as Texture2D
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	if tex != null:
		_cache[path] = tex
	return tex

func has_cached(path: String) -> bool:
	return _cache.has(path)

func flush_for_tests(max_iters: int = 2000) -> void:
	var prev_budget := _font_budget_usec
	_font_budget_usec = 20000
	var i := 0
	while i < max_iters and not _idle_done():
		_pump_loads()
		_pump_font_warmup()
		_pump_prebuild()
		i += 1
	_font_budget_usec = prev_budget
	set_process(not _idle_done())
