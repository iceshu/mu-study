# res://scripts/ui/buff_bar.gd
extends Control

## X12-SERVER: buff icons + remaining seconds under the player portrait.
## Prefer AttrSync.buffs (authoritative remainMs). Local durationMs estimate is
## only a fallback when AttrSync omits the buffs field (old server / stale
## snapshot / offline before any sync).
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

const ICON_DIR := "res://assets/ui/skills/"
const ICON_SIZE := 32.0
const ICON_GAP := 4.0
const TIMER_WIDTH := 36.0
const ROW_H := ICON_SIZE

## skill_id -> { skill_id, name, remaining, duration_ms }
var _buffs: Dictionary = {}
var _chrome_visible := true
var _icon_cache: Dictionary = {}
var _icon_points := PackedVector2Array()
var _icon_uvs := PackedVector2Array()
var _timer_plate := MuTheme._flat_box(Color.BLACK, MuTheme.GOLD_DIM, 1, 5, 0, 0)
## True once an AttrSync carrying the buffs key has been applied.
var _authoritative := false

func _ready() -> void:
	for i in range(32):
		var axis := Vector2.from_angle(i * TAU / 32.0)
		_icon_points.append(axis * (ICON_SIZE * 0.5 - 3.0))
		_icon_uvs.append(Vector2.ONE * 0.5 + axis * 0.5)
	name = "BuffBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 11
	visible = false
	custom_minimum_size = Vector2(ICON_SIZE, ROW_H)
	set_process(true)
	if not GameApp.attr_sync.is_connected(_on_attr_sync):
		GameApp.attr_sync.connect(_on_attr_sync)

func set_chrome_visible(show_chrome: bool) -> void:
	_chrome_visible = show_chrome
	_apply_visibility()

## AttrSync 1024: when "buffs" is present, replace the bar from server remainMs.
## Missing key → leave / re-enter local-estimate fallback.
func _on_attr_sync(payload: Dictionary) -> void:
	if payload == null or not (payload is Dictionary):
		return
	if not payload.has("buffs"):
		_authoritative = false
		return
	_authoritative = true
	apply_server_buffs(payload.get("buffs", []))

## Replace active buffs from an AttrSync buffs array (skillId / remainMs).
func apply_server_buffs(buffs) -> void:
	var next: Dictionary = {}
	if buffs is Array:
		for raw in buffs:
			if not (raw is Dictionary):
				continue
			var row: Dictionary = raw
			var skill_id := int(row.get("skillId", 0))
			var remain_ms := int(row.get("remainMs", 0))
			if skill_id <= 0 or remain_ms <= 0:
				continue
			next[skill_id] = {
				"skill_id": skill_id,
				"name": ServerRules.skill_name(skill_id),
				"remaining": float(remain_ms) / 1000.0,
				"duration_ms": ServerRules.skill_duration_ms(skill_id),
			}
	_buffs = next
	_apply_visibility()
	queue_redraw()

## Called when the local player casts a skill (slot → server id resolved by caller).
## Only used as fallback when AttrSync has never supplied (or no longer supplies) buffs.
func on_skill_cast(skill_id: int) -> void:
	if _authoritative:
		return
	if skill_id <= 0:
		return
	if ServerRules.skill_kind(skill_id) != "buff":
		return
	var duration_ms := ServerRules.skill_duration_ms(skill_id)
	if duration_ms <= 0:
		return
	apply_local_buff(skill_id, duration_ms)

## Local estimation entry point (offline verify / old-server fallback).
func apply_local_buff(skill_id: int, duration_ms: int = -1) -> void:
	if skill_id <= 0:
		return
	var ms := duration_ms if duration_ms >= 0 else ServerRules.skill_duration_ms(skill_id)
	if ms <= 0:
		return
	_buffs[skill_id] = {
		"skill_id": skill_id,
		"name": ServerRules.skill_name(skill_id),
		"remaining": float(ms) / 1000.0,
		"duration_ms": ms,
	}
	_apply_visibility()
	queue_redraw()

func clear_buff(skill_id: int) -> void:
	if _buffs.erase(skill_id):
		_apply_visibility()
		queue_redraw()

func clear_all() -> void:
	if _buffs.is_empty():
		return
	_buffs.clear()
	_apply_visibility()
	queue_redraw()

func active_skill_ids() -> Array:
	var ids: Array = _buffs.keys()
	ids.sort()
	return ids

func has_buff(skill_id: int) -> bool:
	return _buffs.has(skill_id)

func remaining_sec(skill_id: int) -> float:
	if not _buffs.has(skill_id):
		return 0.0
	return maxf(0.0, float(_buffs[skill_id].get("remaining", 0.0)))

func is_local_estimate() -> bool:
	return not _authoritative

func _process(delta: float) -> void:
	_layout_under_portrait()
	if _buffs.is_empty():
		return
	var stale: Array = []
	for skill_id in _buffs.keys():
		var left := float(_buffs[skill_id].get("remaining", 0.0)) - delta
		if left <= 0.0:
			stale.append(skill_id)
		else:
			_buffs[skill_id]["remaining"] = left
	for skill_id in stale:
		_buffs.erase(skill_id)
	if not stale.is_empty():
		_apply_visibility()
	queue_redraw()

func _apply_visibility() -> void:
	visible = _chrome_visible and not _buffs.is_empty()

func _layout_under_portrait() -> void:
	var hud := get_parent()
	if hud == null:
		return
	var origin := Vector2(12, 12)
	var portrait_d := 64.0
	if hud.has_method("_portrait_origin"):
		origin = hud._portrait_origin()
	if "PORTRAIT_D" in hud:
		portrait_d = float(hud.PORTRAIT_D)
	var count := maxi(_buffs.size(), 1)
	var width := float(count) * (ICON_SIZE + TIMER_WIDTH) + float(maxi(count - 1, 0)) * ICON_GAP
	position = Vector2(origin.x, origin.y + portrait_d + 4.0)
	size = Vector2(width, ROW_H)

func _sorted_buffs() -> Array:
	var rows: Array = []
	for skill_id in _buffs.keys():
		rows.append(_buffs[skill_id])
	rows.sort_custom(func(a, b): return int(a.get("skill_id", 0)) < int(b.get("skill_id", 0)))
	return rows

func _icon_path(skill_id: int) -> String:
	return ICON_DIR + "skill_%d.webp" % skill_id

func _icon_tex(skill_id: int) -> Texture2D:
	var path := _icon_path(skill_id)
	if _icon_cache.has(path):
		return _icon_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_icon_cache[path] = tex
	return tex

func _abbrev(name: String) -> String:
	if name == "石化":
		return "石"
	if name.is_empty():
		return "?"
	return name.substr(0, mini(2, name.length()))

func _draw() -> void:
	if _buffs.is_empty():
		return
	var font := MuTheme.body_font()
	var x := 0.0
	for row in _sorted_buffs():
		var skill_id := int(row.get("skill_id", 0))
		var radius := ICON_SIZE * 0.5
		var center := Vector2(x + radius, radius)
		var rem := remaining_sec(skill_id)
		var duration := float(row.duration_ms) / 1000.0
		var accent := Color.SALMON if rem <= 3.0 else MuTheme.GOLD_HI
		# Sit the timer beside the medallion, clear of the ring and quest tabs.
		var timer_x := x + ICON_SIZE
		draw_style_box(_timer_plate, Rect2(timer_x - 6, 6, TIMER_WIDTH + 6, 20))
		draw_circle(center, radius, Color.BLACK)
		draw_arc(center, radius - 1, 0, TAU, 40, MuTheme.GOLD_DIM.darkened(0.55), 2, true)
		if duration > 0.0:
			var end := -PI * 0.5 + TAU * clampf(rem / duration, 0, 1)
			draw_arc(center, radius - 1, -PI * 0.5, end, 40, accent, 2, true)
		var tex := _icon_tex(skill_id)
		if tex != null:
			draw_set_transform(center, 0.0)
			draw_colored_polygon(_icon_points, Color.WHITE, _icon_uvs, tex)
			draw_set_transform(Vector2.ZERO, 0.0)
		elif font:
			var abbr := _abbrev(str(row.get("name", "")))
			draw_string(font, Vector2(x, 18.0), abbr, HORIZONTAL_ALIGNMENT_CENTER, ICON_SIZE, MuTheme.FS_TINY, MuTheme.TEXT_GOLD)
		if font:
			var text := "%ds" % maxi(1, ceili(rem))
			draw_string(font, Vector2(timer_x, radius + 5), text, HORIZONTAL_ALIGNMENT_CENTER, TIMER_WIDTH, 15, accent)
		x += ICON_SIZE + TIMER_WIDTH + ICON_GAP
