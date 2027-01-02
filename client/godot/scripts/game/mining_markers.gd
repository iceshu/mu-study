extends Node3D

const COLORS := [Color("ff9560"), Color("6edfd7"), Color("ffc542")]
var markers := {}
var refresh := Timer.new()
var snapshot: Dictionary
var last_cell := Vector2i(-1,-1)

var received := 0
var elapsed := 0

static func distance_to_spot(cell: Vector2i, p: Dictionary) -> int:
	return maxi(absi(cell.x-int(p.x)), absi(cell.y-int(p.y)))

static func status(data: Dictionary, p: Dictionary, distance: int, seconds: int) -> String:
	var wait := int(p.wait) - seconds
	if wait > 0: return "%d 秒刷新" % wait
	if p.tier > data.pick: return "需 %d 阶镐" % p.tier
	if data.get("life",1) <= 0: return "请修理矿镐"
	if data.left <= 0: return "体力不足"
	if distance > 2: return "再走 %d 格" % (distance-2)
	return "采集"

func _process(_delta: float) -> void:
	var seconds := floori((Time.get_ticks_msec()-received)/1000.0)
	if last_cell != GameApp.my_pos or seconds != elapsed:
		elapsed = seconds
		_update_labels()

func _update_labels() -> void:
	last_cell = GameApp.my_pos
	for p in snapshot.get("nodes",[]):
		var marker: Node3D = markers[int(p.id)]
		var label: Label3D = marker.get_node("Guide")
		var distance := distance_to_spot(last_cell,p)
		var hint := status(snapshot,p,distance,elapsed)
		var ready := hint == "采集"
		var depleted := int(p.wait) > elapsed
		if ready: hint = "可采 · 日常 → 挖矿"
		label.text = "%s · %d阶\n%s" % [snapshot.recipes[int(p.tier)-1].name,p.tier,hint]
		label.modulate = Color("bbc2cc") if depleted else COLORS[int(p.tier)-1]
		if p.get("herb",false):
			label.text = "野生药草\n" + hint
			if not depleted: label.modulate = Color("80e5a0")
		marker.get_node("Crystals").visible = not depleted
		marker.get_node("ReadyRing").visible = ready

func _ready() -> void:
	name = "MiningMarkers"
	GameApp.mining_changed.connect(_sync)
	add_child(refresh)
	refresh.one_shot = true
	refresh.timeout.connect(_request)
	_request()

func _request() -> void:
	if GameApp.offline: return
	# Map _ready can precede the end of session bootstrap.
	if not GameApp.client.game_commands_enabled:
		refresh.start(1.0)
		return
	GameApp.mining_action("info")
	refresh.start(15.0)

func _sync(data: Dictionary) -> void:
	snapshot = data
	received = Time.get_ticks_msec()
	elapsed = 0
	for marker in markers.values(): marker.hide()
	if data.nodes.is_empty():
		refresh.stop()
		return
	var interval := 15.0
	for p in data.nodes:
		var id := int(p.id)
		if not markers.has(id):
			var marker := Node3D.new()
			add_child(marker)
			markers[id] = marker
			var x := float(p.x) + 0.5
			var z := float(p.y) + 0.5
			marker.position = Vector3(x, get_parent().height_at(x,z), z)
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("55d680") if p.get("herb",false) else COLORS[int(p.tier)-1]
			mat.emission_enabled = true
			mat.emission = mat.albedo_color * 0.55
			var crystals := Node3D.new()
			crystals.name = "Crystals"
			marker.add_child(crystals)
			for i in [-1,0,1]:
				var shard := MeshInstance3D.new()
				var crystal := PrismMesh.new()
				crystal.size = Vector3(0.36, 1.2 if i==0 else 0.76, 0.35)
				shard.mesh = crystal
				shard.material_override = mat
				shard.position = Vector3(i*0.29,crystal.size.y/2,absf(i)*0.14)
				shard.rotation.z = -0.45*i
				if p.get("herb",false):
					var leaf := SphereMesh.new()
					leaf.radius = 0.14
					leaf.height = 0.75
					shard.mesh = leaf
					shard.position = Vector3(i*0.23,0.31,absf(i)*0.1)
					shard.rotation.z = -0.8*i
				crystals.add_child(shard)
			var title := Label3D.new()
			title.name = "Guide"
			title.outline_size = 10
			title.font_size = 30
			title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			title.modulate = mat.albedo_color
			title.position.y = 1.8
			title.pixel_size = 0.009
			title.visibility_range_end = 22
			marker.add_child(title)
			var ring := MeshInstance3D.new()
			ring.name = "ReadyRing"
			var hoop := TorusMesh.new()
			hoop.inner_radius = 0.69
			hoop.outer_radius = 0.75
			ring.mesh = hoop
			ring.position.y = 0.08
			ring.material_override = mat
			marker.add_child(ring)
		markers[id].show()
		if p.wait > 0: interval = minf(interval,p.wait)
	_update_labels()
	refresh.start(interval)
