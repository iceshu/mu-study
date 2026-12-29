extends Node3D

const COLORS := [Color("ff9560"), Color("6edfd7"), Color("ffc542")]
var markers := {}
var refresh := Timer.new()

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
			title.text = "%s · %d阶" % [data.recipes[int(p.tier)-1].name,p.tier]
			title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			title.modulate = mat.albedo_color
			title.position.y = 1.55
			title.pixel_size = 0.009
			title.visibility_range_end = 22
			marker.add_child(title)
		markers[id].visible = p.wait <= 0
		if p.wait > 0: interval = minf(interval,p.wait)
	refresh.start(interval)
