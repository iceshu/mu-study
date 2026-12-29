extends Control

const GOLD := Color("ffd387")
const MINT := Color("78e3da")
var world: Node3D
var state: Dictionary
var origin: int
var target := Label3D.new()
var ghost := Label3D.new()

func _ready() -> void:
	name = "RaceHUD"
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 15
	for marker in [target,ghost]:
		marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		marker.no_depth_test = true
		marker.font = MuTheme.body_font()
		marker.font_size = 44
		marker.outline_size = 12
		marker.modulate = GOLD if marker == target else MINT
		world.add_child.call_deferred(marker)
	ghost.text = "最佳\n◆"
	GameApp.mounts_changed.connect(_sync)
	_sync(GameApp.mounts)

func _sync(data: Dictionary) -> void:
	state = data.get("race", {})
	visible = int(state.get("next",0)) > 0
	set_process(visible)
	target.visible = visible
	ghost.visible = visible and int(state.get("best",0)) > 0
	if not visible: return
	origin = Time.get_ticks_msec() - int(state.elapsed)
	var i := int(state.next)
	target.text = ("终点" if i == state.rules.route.size()-1 else "检查点 %02d" % i) + "\n▼"
	_place(target, _point(i), 2.7)

func _point(i: int) -> Vector2:
	var p: Array = state.rules.route[i]
	return Vector2(p[0], p[1])

func _place(marker: Label3D, p: Vector2, height: float) -> void:
	marker.position = Vector3(p.x, 0, p.y)*GameConfig.TILE
	marker.position.y = world.height_at(marker.position.x,marker.position.z)+height

func _pace(ms: int) -> Vector2:
	for i in range(1,state.rules.route.size()):
		var end := int(state.splits[i])
		var begin := int(state.splits[i-1])
		if end > ms:
			return _point(i-1).lerp(_point(i),float(ms-begin)/(end-begin))
	return _point(-1)

func _process(_delta: float) -> void:
	position = Vector2((get_parent().size.x-254)/2,60)
	if ghost.visible: _place(ghost,_pace(Time.get_ticks_msec()-origin),1.7)
	queue_redraw()

func _draw() -> void:
	if not visible: return
	var i := int(state.next)
	var p := _point(i)
	var ms := Time.get_ticks_msec()-origin
	var font := MuTheme.body_font()
	draw_rect(Rect2(0,0,254,67),Color("120f0ceb"))
	draw_rect(Rect2(0,0,254,67),Color("b68744"),false)
	draw_string(font,Vector2(10,26),"%.2f s    %d/%d   (%d,%d)" % [ms/1000.0,i,state.rules.route.size()-1,p.x,p.y],HORIZONTAL_ALIGNMENT_LEFT,-1,17,GOLD)
	draw_string(font,Vector2(10,52),"最佳  %.2f s" % (state.best/1000.0) if ghost.visible else "首轮挑战",HORIZONTAL_ALIGNMENT_LEFT,-1,15,MINT)
	var center := Vector2(219,34)
	var line := PackedVector2Array()
	for j in state.rules.route.size(): line.append(center+(_point(j)-_point(0))*2.6)
	draw_polyline(line,Color("b69568"),2)
	draw_circle(line[i],4,GOLD)
	if ghost.visible: draw_circle(center+(_pace(ms)-_point(0))*2.6,4,MINT)
	var rider: Vector3 = world._me.position/GameConfig.TILE
	draw_circle(center+((Vector2(rider.x,rider.z)-_point(0))*2.6).limit_length(31),3,Color.WHITE)
