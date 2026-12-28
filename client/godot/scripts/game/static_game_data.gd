## Session JSON tables and bounded background world-resource cache.
class_name StaticGameData
extends Node

signal changed
signal resources_changed

const MANIFEST = preload("res://assets/transition_resources.gd").PATHS
const LAST_WORLD_FILE := "user://last_world.cfg"
const MAX_RESOURCE_REQUESTS := 4
var resource_pending: Array[String] = []
var resource_active: Array[String] = []
# Strong references: ResourceLoader's cache alone does not keep resources alive.
var resource_loaded: Dictionary = {}
var resource_errors: Dictionary = {}
var resource_request_count := 0
var peak_active := 0
var resource_world := ""
var _world_paths: Array[String] = []
static var wall_tables: Dictionary = {}

func world_paths(mid: String) -> Array[String]:
	var paths: Array[String] = []
	var region := mid if MANIFEST.has(mid) and mid != "common" else "lorencia"
	for path in MANIFEST["common"] + MANIFEST[region] + ["res://scenes/map.tscn", "res://scripts/ui/mu_hud.gd"]:
		if not paths.has(path):
			paths.append(path)
	return paths

func start_world_preload() -> void:
	if not resource_world.is_empty():
		return
	var config := ConfigFile.new()
	var mid := "lorencia"
	if config.load(LAST_WORLD_FILE) == OK:
		mid = str(config.get_value("world", "map", mid))
	request_world(mid)

func remember_world(mid: String) -> void:
	var config := ConfigFile.new()
	config.set_value("world", "map", mid)
	if config.save(LAST_WORLD_FILE) != OK:
		push_warning("Could not save last world preload preference")

func request_world(mid: String) -> void:
	resource_world = mid
	_world_paths = world_paths(mid)
	# Drop old queued work and strong references before scheduling another map.
	# In-flight requests cannot be cancelled: drain them within the same four slots.
	resource_pending.clear()
	for path in resource_loaded.keys():
		if not _world_paths.has(path):
			resource_loaded.erase(path)
	resource_errors.clear()
	for path in _world_paths:
		if not resource_loaded.has(path) and not resource_active.has(path):
			resource_pending.append(path)
	set_process(true)
	resources_changed.emit()

func resource_progress() -> float:
	if _world_paths.is_empty():
		return 0.0
	var done := float(resource_loaded.size())
	for path in resource_active:
		if not _world_paths.has(path):
			continue
		var progress: Array = []
		ResourceLoader.load_threaded_get_status(path, progress)
		if not progress.is_empty():
			done += float(progress[0])
	return done / _world_paths.size()

func world_resources_finished() -> bool:
	return resource_pending.is_empty() and resource_active.is_empty()

func _process(_delta: float) -> void:
	for path in resource_active.duplicate():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		resource_active.erase(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var resource := ResourceLoader.load_threaded_get(path)
			if _world_paths.has(path):
				if resource != null:
					resource_loaded[path] = resource
				else:
					resource_errors[path] = "Resource loader returned null"
		elif _world_paths.has(path):
			resource_errors[path] = "Resource load failed"
	while resource_active.size() < MAX_RESOURCE_REQUESTS and not resource_pending.is_empty():
		var path: String = resource_pending.pop_front()
		var err := ResourceLoader.load_threaded_request(path)
		resource_request_count += 1
		if err == OK:
			resource_active.append(path)
			peak_active = maxi(peak_active, resource_active.size())
		else:
			resource_errors[path] = error_string(err)
	resources_changed.emit()
	if world_resources_finished():
		set_process(false)

static func expand_walls(map: Dictionary) -> Dictionary:
	var walls: Dictionary = {}
	for rect in map.get("walls", []):
		if not rect is Array or rect.size() < 4:
			continue
		for y in range(int(rect[1]), int(rect[3]) + 1):
			for x in range(int(rect[0]), int(rect[2]) + 1):
				walls["%d,%d" % [x, y]] = true
	return walls

const PATHS := [
	"res://assets/map_data.json",
	"res://assets/icewind_region.json",
	"res://assets/raklion_region.json",
	"res://assets/calmness_region.json",
	"res://assets/elbeland_region.json",
	"res://assets/darkforest_region.json",
	"res://assets/crywolf_region.json",
	"res://assets/kanturu_region.json",
	"res://assets/kalima_region.json",
	"res://assets/karutan_region.json",
	"res://assets/loren_region.json",
]
static var tables: Dictionary = {}
static var is_ready := false
var loading := false
var completed := 0
var error := ""
var read_count := 0
## Test-only seams: pause BEFORE a real file read, or substitute a missing file.
## Defaults never pause or substitute in production. Tests release one step at a time.
var test_pause := false
var test_permits := 0
var test_fail_path := ""

func start() -> void:
	if is_ready or loading:
		return
	loading = true
	completed = 0
	error = ""
	changed.emit()
	var staged: Dictionary = {}
	var staged_walls: Dictionary = {}
	for path in PATHS:
		# Yield to input/rendering between bounded, actual table reads; no timers.
		await get_tree().process_frame
		while test_pause and test_permits == 0:
			await get_tree().process_frame
		if test_pause:
			test_permits -= 1
		var actual: String = path if path != test_fail_path else "res://missing-preload-test.json"
		var file := FileAccess.open(actual, FileAccess.READ)
		read_count += 1
		if file == null:
			_fail(path)
			return
		var json := JSON.new()
		if json.parse(file.get_as_text()) != OK or not json.data is Dictionary or json.data.is_empty():
			_fail(path)
			return
		staged[path] = json.data
		if path == "res://assets/map_data.json":
			for mid in json.data.get("maps", {}):
				staged_walls[mid] = expand_walls(json.data.maps[mid])
		completed += 1
		if completed == PATHS.size():
			# Atomic publication: no partially loaded table set is visible.
			tables = staged
			wall_tables = staged_walls
			is_ready = true
			loading = false
		changed.emit()

func _fail(path: String) -> void:
	loading = false
	error = "无法加载游戏数据：%s。请重试。" % path.get_file()
	changed.emit()

static func table(path: String) -> Dictionary:
	return tables.get(path, {})
