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
var bearing := Vector2.ZERO
var _portal_map := ""
var _portal := NONE
var _map := ""
var arrived_until := 0
var route_text := ""
var marker := Vector2.INF

static func direction(delta: Vector2i) -> String:
	if delta == Vector2i.ZERO: return "已到达"
	var compass := ["东", "东南", "南", "西南", "西", "西北", "北", "东北"]
	var octant := posmod(roundi(Vector2(delta).angle() * 4.0 / PI), 8)
	return "%s · %d格" % [compass[octant], roundi(Vector2(delta).length())]

func sample(world, safe: Array) -> void:
	route_text = ""
	marker = Vector2.INF
	quest = NONE
	goal = NONE
	path = []
	bearing = Vector2.ZERO
	if not is_instance_valid(world) or not is_instance_valid(world._me):
		return
	if _map != GameApp.map_id:
		_map = GameApp.map_id
		_portal_map = ""
		terrain = Terrain.bake(world, safe)
	var adventure = world._adventure
	if not adventure.navigation_goal.is_empty():
		goal = adventure.navigation_goal.tile
		path = adventure.navigation_path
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
		route_text = ("传送口 · " if dest.map != _map else "点击寻路 · ") + direction(quest - world._me.tile)
	var target := quest if quest != NONE else goal
	if target == NONE and is_instance_valid(world._selected_target):
		target = world._selected_target.tile
	var cam: Camera3D = world.get_viewport().get_camera_3d()
	if target == NONE or not cam or target == world._me.tile:
		return
	var point := Vector3(target.x * GameConfig.TILE, world.height_at(target.x, target.y), target.y * GameConfig.TILE)
	if not cam.is_position_behind(point) and cam.get_viewport().get_visible_rect().has_point(cam.unproject_position(point)):
		if quest != NONE and GameApp.quest_state.guide_offer:
			marker = cam.unproject_position(point + Vector3.UP * 2.2)
		return
	# Camera-space XY stays oriented even for targets behind the eye.
	var local := cam.to_local(point)
	bearing = Vector2(local.x, -local.y).normalized()

func draw_edge(canvas: Control, safe: Rect2) -> void:
	if safe.grow(-18).has_point(marker):
		var chevron := PackedVector2Array([marker + Vector2(-10,-9), marker, marker + Vector2(10,-9)])
		canvas.draw_polyline(chevron, INK, 9, true)
		canvas.draw_polyline(chevron, GOLD, 5, true)
	if bearing == Vector2.ZERO:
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

func draw_route(canvas: Control, center: Vector2, radius: float, focus: Vector2, scale: Vector2) -> void:
	if goal == NONE: return
	var last := Vector2.INF
	# Sample the actual path, never copy it or issue a draw per grid cell.
	for i in range(0, path.size(), maxi(1, ceili(path.size()/80.0))):
		var step = path[i]
		var pos := center + (Vector2(step.x, step.y) - focus) * scale
		if pos.distance_to(center) < radius-3 and pos.distance_to(last) >= 4.5:
			canvas.draw_circle(pos, 2.0, INK)
			canvas.draw_circle(pos, 1.35, ROUTE)
			last = pos

func draw_pins(canvas: Control, center: Vector2, radius: float, focus: Vector2, scale: Vector2) -> void:
	if goal != NONE:
		var pin := center + ((Vector2(goal)-focus)*scale).limit_length(radius-14)
		var head := pin - Vector2(0,8)
		canvas.draw_line(pin, head, INK, 4.0)
		canvas.draw_line(pin, head, ROUTE, 2.0)
		canvas.draw_circle(head, 5, INK)
		canvas.draw_circle(head, 4, ROUTE)
		canvas.draw_circle(head, 2, INK)
	if quest != NONE:
		var pos := center + ((Vector2(quest)-focus)*scale).limit_length(radius-10)
		var pulse := 0.5 + 0.5*sin(Time.get_ticks_msec()*0.005)
		canvas.draw_arc(pos, 7+2*pulse, 0, TAU, 24, Color(GOLD, 1.0-0.55*pulse), 1.6, true)
		canvas.draw_circle(pos, 6, GOLD)
		canvas.draw_circle(pos, 5, INK)
		canvas.draw_line(pos-Vector2(0,3.5), pos+Vector2(0,0.5), GOLD, 2.0)
		canvas.draw_circle(pos+Vector2(0,2.7), 1.1, GOLD)
