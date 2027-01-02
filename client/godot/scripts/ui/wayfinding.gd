extends RefCounted
## Read-only snapshot, refreshed at the existing 8 Hz radar cadence.
const Terrain = preload("res://scripts/ui/radar_terrain.gd")
const NONE := Vector2i(-1, -1)
const GOLD := Color("ffda54")
const ROUTE := Color("a2faff")
const INK := Color("110e19")
const RANGE := 26.0
var terrain: Texture2D
var quest := NONE
var goal := NONE
var path: Array = []
var next_step := 0
var bearing := Vector2.ZERO
var arrow_origin := Vector2.ZERO
var arrow_dir := Vector2.ZERO
var _portal_map := ""
var _portal := NONE
var _map := ""
var arrived_until := 0
var route_text := ""
const MINT := Color("73ffd2")
var pins := {}
var projected := {}
var trail := PackedVector2Array()
var symbol := ""

func _quest_pins() -> void:
	var state: QuestState = GameApp.quest_state
	for key in ServerRules.QUESTS:
		var id := int(key)
		var npc: Dictionary = ServerRules.NPC_LOCATIONS.get(int(state.definition(id).get("npcId", 0)), {})
		if npc.get("map") != _map: continue
		var tile := Vector2i(npc.x, npc.y)
		if state.remote_ready(id): continue
		if state.complete_reason(id).is_empty(): pins[tile] = "?"
		elif not pins.has(tile) and state.available(id, GameApp.level): pins[tile] = "!"

func _project(world, cam: Camera3D) -> void:
	var bounds := cam.get_viewport().get_visible_rect()
	for tile in pins:
		var lift := 0.65 if pins[tile] == "" else 2.8
		var p := Vector3(tile.x * GameConfig.TILE, world.height_at(tile.x, tile.y) + lift, tile.y * GameConfig.TILE)
		if cam.is_position_behind(p): continue
		var screen := cam.unproject_position(p)
		if bounds.has_point(screen): projected[tile] = screen
	if path.is_empty(): return
	for i in range(next_step, mini(next_step + 22, path.size())):
		var step = path[i]
		var p := Vector3(step.x * GameConfig.TILE, world.height_at(step.x, step.y) + 0.12, step.y * GameConfig.TILE)
		if cam.is_position_behind(p): break
		var screen := cam.unproject_position(p)
		if not bounds.grow(12).has_point(screen): break
		trail.append(screen)

static func direction(delta: Vector2i) -> String:
	if delta == Vector2i.ZERO: return "已到达"
	var compass := ["东", "东南", "南", "西南", "西", "西北", "北", "东北"]
	var octant := posmod(roundi(Vector2(delta).angle() * 4.0 / PI), 8)
	return "%s · %d格" % [compass[octant], roundi(Vector2(delta).length())]

func sample(world, safe: Array) -> void:
	route_text = ""
	pins.clear()
	projected.clear()
	trail.clear()
	symbol = ""
	quest = NONE
	goal = NONE
	path = []
	next_step = 0
	bearing = Vector2.ZERO
	arrow_dir = Vector2.ZERO
	if not is_instance_valid(world) or not is_instance_valid(world._me):
		return
	if _map != GameApp.map_id:
		_map = GameApp.map_id
		_portal_map = ""
		terrain = Terrain.bake(world, safe)
	_quest_pins()
	var adventure = world._adventure
	if not adventure.navigation_goal.is_empty():
		goal = adventure.navigation_goal.tile
		path = adventure.navigation_path
		for i in path.size():
			if Vector2i(path[i].x, path[i].y) == world._me.tile:
				next_step = i+1
				break
	var dest: Dictionary = adventure.quest_destination()
	if not dest.is_empty():
		if dest.map == _map:
			quest = dest.tile
		else:
			if _portal_map != dest.map:
				_portal_map = dest.map
				var p: Dictionary = adventure.first_portal(dest.map)
				_portal = NONE if p.is_empty() else Vector2i(p.x, p.y)
			quest = _portal
	if quest != NONE:
		var state: QuestState = GameApp.quest_state
		var id := state.tracked_id()
		var action := "前往目标"
		if dest.map != _map: action = "传送口"
		elif not state.quests.has(id): action = "接取"
		elif state.complete_reason(id).is_empty(): action = "交付"
		else:
			for obj in state.definition(id).get("objectives", []):
				var kind := str(obj.get("type", "kill"))
				if kind == "kill":
					var left := int(obj.count) - state.progress(id, int(obj.tplId))
					if left <= 0: continue
					action = "%s剩%d" % [str(obj.get("name", "目标")).left(4), left]
				elif state.guide_progress(id, kind) < int(obj.count):
					action = str(QuestState.GUIDE_VERBS.get(kind, action))
				else:
					continue
				break
		symbol = "?" if action == "交付" else ("!" if action == "接取" else "")
		pins[quest] = symbol
		var running: bool = adventure.navigation_id == id and goal == quest
		var cue := "寻路中" if running else "点寻路"
		var delta: Vector2i = quest - world._me.tile
		# Match the navigation stopping radius, including adjacent NPC tiles.
		var reach := 0 if dest.map != _map else (3 if dest.has("npc") else 1)
		if maxi(absi(delta.x), absi(delta.y)) <= reach: cue = "已到达"
		route_text = cue + " · " + action
		if cue != "已到达":
			route_text += "  " + direction(delta).replace(" · ", "")
	elif not dest.is_empty():
		route_text = "无直达路线 · 请先换图"
	elif GameApp.quest_state.remote_ready(GameApp.quest_state.tracked_id()):
		route_text = "点击原地交付 · 领取奖励"
	elif GameApp.quest_state.tracked_id():
		route_text = "暂无坐标 · 点击查看日志"
	var target := quest if quest != NONE else goal
	if target == NONE and is_instance_valid(world._selected_target):
		target = world._selected_target.tile
	var cam: Camera3D = world.get_viewport().get_camera_3d()
	if not cam: return
	_project(world, cam)
	if target == NONE or target == world._me.tile:
		return
	var point := Vector3(target.x * GameConfig.TILE, world.height_at(target.x, target.y), target.y * GameConfig.TILE)
	# Project a short ground-plane step, not the remote point behind the camera.
	if quest != NONE and not route_text.begins_with("已到达"):
		var origin: Vector3 = world._me.global_position
		var step := Vector3(point.x - origin.x, 0, point.z - origin.z).normalized()
		arrow_origin = cam.unproject_position(origin)
		arrow_dir = arrow_origin.direction_to(cam.unproject_position(origin + step))
	if not cam.is_position_behind(point) and cam.get_viewport().get_visible_rect().has_point(cam.unproject_position(point)):
		return
	# Camera-space XY stays oriented even for targets behind the eye.
	var local := cam.to_local(point)
	bearing = Vector2(local.x, -local.y).normalized()

func draw_edge(canvas: Control, safe: Rect2) -> void:
	if trail.size() >= 2:
		canvas.draw_polyline(trail, Color(INK, 0.68), 6, true)
		canvas.draw_polyline(trail, ROUTE, 2.5, true)
		for i in range(1, trail.size(), 2):
			var p := trail[i]
			var d := trail[i-1].direction_to(p)
			var wing := d.orthogonal() * 5
			canvas.draw_polyline(PackedVector2Array([p-d*6+wing,p,p-d*6-wing]), ROUTE, 3, true)
	for tile in projected:
		var pos: Vector2 = projected[tile]
		if safe.grow(-18).has_point(pos): _pin(canvas, pos, pins[tile], 13, tile == quest)
	if arrow_dir != Vector2.ZERO or bearing == Vector2.ZERO:
		return
	var half := safe.size * 0.5 - Vector2(30, 78)
	if half.y <= 0: return
	var length := minf(half.x / maxf(absf(bearing.x), 0.001), half.y / maxf(absf(bearing.y), 0.001))
	var tip := safe.get_center() + bearing * length
	var side := bearing.orthogonal() * 9.0
	var tail := tip - bearing * 19.0
	var col := GOLD if quest != NONE else (ROUTE if goal != NONE else Color("ff9283"))
	var pts := PackedVector2Array([tip, tail+side, tail+bearing*5, tail-side, tip])
	canvas.draw_polyline(pts, INK, 4.0, true)
	canvas.draw_colored_polygon(pts.slice(0,4), col)
	canvas.draw_line(tail+bearing*5, tip-bearing*3, Color.WHITE, 1.5, true)

# Draw with the world feedback layer, above compact HUD strips.
func draw_pointer(canvas: Control) -> void:
	if arrow_dir == Vector2.ZERO: return
	var height := canvas.get_viewport_rect().size.y
	var radius := minf(94, height * 0.19) + 3*sin(Time.get_ticks_msec()*0.006)
	# Keep the tip above the compact chat preview at center + 52px.
	if height < 520 and arrow_dir.y > 0:
		radius = minf(radius, maxf(32, (height * 0.5 + 40 - arrow_origin.y) / arrow_dir.y))
	var wing := arrow_dir.orthogonal() * 12
	for i in 2:
		var head := arrow_origin + arrow_dir * (radius - i*12)
		var base := head - arrow_dir * 9
		var chevron := PackedVector2Array([base+wing, head, base-wing])
		canvas.draw_polyline(chevron, INK, 8, true)
		canvas.draw_polyline(chevron, GOLD if i == 0 else Color("ff962d"), 4, true)

func draw_route(canvas: Control, center: Vector2, radius: float, focus: Vector2, scale: Vector2) -> void:
	if goal == NONE: return
	var last := Vector2.INF
	# Bound draw calls even on long cross-map walks.
	for i in range(next_step, path.size(), maxi(1, ceili(path.size()/80.0))):
		var step = path[i]
		var pos := center + (Vector2(step.x, step.y) - focus) * scale
		if pos.distance_to(center) >= radius-3:
			last = Vector2.INF
			continue
		if last != Vector2.INF:
			canvas.draw_line(last, pos, INK, 4, true)
			canvas.draw_line(last, pos, ROUTE, 2, true)
		last = pos

func draw_pins(canvas: Control, center: Vector2, radius: float, focus: Vector2, scale: Vector2) -> void:
	for tile in pins:
		if tile == quest: continue
		var offset := (Vector2(tile)-focus)*scale
		if offset.length() < radius-8: _pin(canvas, center+offset, pins[tile], 7, false)
	if goal != NONE and goal != quest:
		var pin := center + ((Vector2(goal)-focus)*scale).limit_length(radius-14)
		var head := pin - Vector2(0,8)
		canvas.draw_line(pin, head, INK, 4.0)
		canvas.draw_line(pin, head, ROUTE, 2.0)
		canvas.draw_circle(head, 5, INK)
		canvas.draw_circle(head, 4, ROUTE)
		canvas.draw_circle(head, 2, INK)
	if quest != NONE:
		var pos := center + ((Vector2(quest)-focus)*scale).limit_length(radius-10)
		_pin(canvas, pos, symbol, 8, true)

func _pin(canvas: Control, pos: Vector2, glyph: String, r: float, tracked: bool) -> void:
	var tint := MINT if glyph == "?" else GOLD
	if tracked:
		var pulse := 0.5 + 0.5*sin(Time.get_ticks_msec()*0.005)
		canvas.draw_arc(pos, r+2+2*pulse, 0, TAU, 24, Color(tint, 1.0-0.55*pulse), 1.6, true)
	canvas.draw_circle(pos, r+1, INK)
	canvas.draw_circle(pos, r, tint)
	if glyph.is_empty():
		canvas.draw_circle(pos, r*0.76, INK)
		canvas.draw_circle(pos, r*0.38, tint)
	else:
		canvas.draw_string(ThemeDB.fallback_font, pos+Vector2(-r,r*0.62), glyph, HORIZONTAL_ALIGNMENT_CENTER, r*2, int(r*1.8), INK)
