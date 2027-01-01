extends Node3D

const COLORS := [Color("ff9560"), Color("6edfd7"), Color("ffc542")]
var markers := {}
var refresh := Timer.new()
var snapshot: Dictionary
var last_cell := Vector2i(-1,-1)

func _process(_delta: float) -> void:
	if last_cell!=GameApp.my_pos:
		_update_labels()

func _update_labels() -> void:
	last_cell = GameApp.my_pos
	for p in snapshot.get("nodes",[]):
		var marker: Node3D = markers[int(p.id)]
		var label: Label3D = marker.get_node("Guide")
		var distance := maxi(absi(last_cell.x-int(p.x)),absi(last_cell.y-int(p.y)))
		var hint := "可采 · 日常 → 挖矿" if distance<=2 else "%d 格" % distance
		if int(p.wait) > 0: hint = "不可用 · %d秒后刷新" % int(p.wait)
		elif p.tier>snapshot.pick: hint = "不可用 · 需 %d 阶镐" % p.tier
		elif snapshot.left<=0: hint = "不可用 · 体力不足"
		label.text = "%s · %d阶\n%s" % [snapshot.recipes[int(p.tier)-1].name,p.tier,hint]
		marker.get_node("ReadyRing").visible = int(p.wait)<=0 and distance<=2 and p.tier<=snapshot.pick and snapshot.left>0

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
			mat.albedo_color = COLORS[int(p.tier)-1]
			mat.emission_enabled = true
			mat.emission = mat.albedo_color * 0.55
			for i in [-1,0,1]:
				var shard := MeshInstance3D.new()
				var crystal := PrismMesh.new()
				crystal.size = Vector3(0.36, 1.2 if i==0 else 0.76, 0.35)
				shard.mesh = crystal
				shard.material_override = mat
				shard.position = Vector3(i*0.29,crystal.size.y/2,absf(i)*0.14)
				shard.rotation.z = -0.45*i
				marker.add_child(shard)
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
		# Preserve the established hidden depleted-crystal presentation; the UI and
		# nearby marker label still carry the exact respawn hint when visible.
		markers[id].visible = p.wait <= 0
		if p.wait > 0: interval = minf(interval,p.wait)
	_update_labels()
	refresh.start(interval)
