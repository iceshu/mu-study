extends SceneTree

# X12-SERVER buff bar (AttrSync.buffs authoritative remainMs).
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/buff_bar_verify.gd
#
# Covers: mage casts buff (魔法盾) → local fallback icon; AttrSync.buffs drives
# countdown from server remainMs (<1s error); empty buffs clears icon; dual-res shots.
const OUT_DEFAULT := "/home/hatch/workspace/verification/ux-followup/x12-server"
const SIZES := [Vector2i(1280, 720), Vector2i(844, 390)]

var OUT: String = OUT_DEFAULT
var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _wait(sec: float) -> void:
	var elapsed := 0.0
	while elapsed < sec:
		await process_frame
		var d := root.get_process_delta_time()
		if d <= 0.0:
			d = 1.0 / 60.0
		elapsed += d

func _buff_bar(hud) -> Control:
	if hud == null:
		return null
	return hud.get_node_or_null("BuffBar")

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path) == OK, "screenshot " + path)

func run() -> void:
	var env_out := OS.get_environment("MU_VERIFY_OUT")
	if not env_out.is_empty():
		OUT = env_out
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.max_hp = 100
	app.mp = 100
	app.max_mp = 100
	# Buff skill 203 魔法盾 is mage-only in skills.yaml / catalog.
	app.my_class = 2
	app.pk_mode = false

	var world = load("res://scenes/map.tscn").instantiate()
	world.name = "MapWorld"
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	check(hud != null, "MuHud mounted")
	var bar: Control = _buff_bar(hud)
	check(bar != null, "BuffBar mounted on HUD")
	check(not bar.visible and bar.active_skill_ids().is_empty(), "hidden with no buff")
	check(bar.is_local_estimate(), "local estimate mode before AttrSync.buffs")

	var buff_id := 0
	for sid in ServerRules.SKILLS.keys():
		if ServerRules.skill_kind(int(sid)) == "buff":
			buff_id = int(sid)
			break
	check(buff_id == 203, "catalog buff skill is 魔法盾 203 (got %d)" % buff_id)
	var duration_ms := ServerRules.skill_duration_ms(buff_id)
	check(duration_ms == 30000, "skills.yaml durationMs=30000 (got %d)" % duration_ms)

	# Non-buff skill must not open the bar.
	var thunder := ServerRules.slot_skill_id(2, 1)
	check(ServerRules.skill_kind(thunder) != "buff", "slot1 is not buff")
	bar.on_skill_cast(thunder)
	await process_frame
	check(bar.active_skill_ids().is_empty() and not bar.visible, "non-buff cast leaves bar empty")

	# Cast via HUD notify path — local fallback until AttrSync carries buffs.
	var buff_slot := 0
	for slot in range(1, 5):
		if ServerRules.slot_skill_id(2, slot) == buff_id:
			buff_slot = slot
			break
	check(buff_slot == 3, "魔法盾 is HUD slot 3 for mage")
	hud.notify_skill(buff_slot)
	await process_frame
	await process_frame
	bar = _buff_bar(hud)
	check(bar != null and bar.visible and bar.has_buff(buff_id), "buff icon shown after cast (local fallback)")
	var rem: float = bar.remaining_sec(buff_id)
	check(rem > 29.0 and rem <= 30.0, "local countdown starts near durationMs/1000 (got %.3f)" % rem)
	check(bar.position.y >= hud._portrait_origin().y + hud.PORTRAIT_D, "bar sits under portrait")

	# Authoritative AttrSync.buffs: server remainMs wins (simulate mid-duration sync).
	var server_remain_ms := 18_750
	var attrs: Dictionary = {
		"entityId": 1,
		"hp": 100,
		"maxHp": 100,
		"mp": 75,
		"maxMp": 100,
		"level": 1,
		"exp": 0,
		"atk": 1,
		"def": 1,
		"matk": 1,
		"mdef": 1,
		"str": 1,
		"agi": 1,
		"vit": 1,
		"ene": 1,
		"freePoints": 0,
		# JSON numbers may arrive as float — coerce path must tolerate both.
		"buffs": [{"skillId": float(buff_id), "remainMs": float(server_remain_ms)}],
	}
	app.latest_attrs = attrs.duplicate(true)
	app.attr_sync.emit(attrs)
	await process_frame
	await process_frame
	bar = _buff_bar(hud)
	check(bar != null and not bar.is_local_estimate(), "AttrSync.buffs enters authoritative mode")
	check(bar.visible and bar.has_buff(buff_id), "buff icon shown from AttrSync")
	rem = bar.remaining_sec(buff_id)
	var expect_sec := float(server_remain_ms) / 1000.0
	check(absf(rem - expect_sec) < 1.0, "countdown follows server remainMs (got %.3f want ~%.3f)" % [rem, expect_sec])
	# Authoritative mode ignores local cast estimates.
	bar.on_skill_cast(buff_id)
	check(absf(bar.remaining_sec(buff_id) - rem) < 0.05, "authoritative mode ignores local cast estimate")

	# Dual-res screenshots while server-driven buff is active.
	for sz in SIZES:
		root.get_window().size = sz
		await process_frame
		await process_frame
		await _shot("%s/buff_active_%dx%d.png" % [OUT, sz.x, sz.y])

	# Expiry: empty buffs list clears the icon (server expireShields path).
	attrs["buffs"] = []
	app.latest_attrs = attrs.duplicate(true)
	app.attr_sync.emit(attrs)
	await process_frame
	await process_frame
	bar = _buff_bar(hud)
	check(bar != null and not bar.has_buff(buff_id) and not bar.visible, "icon clears when AttrSync buffs=[]")
	check(not bar.is_local_estimate(), "stays authoritative after empty buffs")

	for sz in SIZES:
		root.get_window().size = sz
		await process_frame
		await process_frame
		await _shot("%s/buff_clear_%dx%d.png" % [OUT, sz.x, sz.y])

	# Fallback: AttrSync without buffs key re-enables local estimate (old server).
	var legacy: Dictionary = attrs.duplicate(true)
	legacy.erase("buffs")
	app.latest_attrs = legacy
	app.attr_sync.emit(legacy)
	await process_frame
	check(bar.is_local_estimate(), "missing buffs key falls back to local estimate")
	bar.apply_local_buff(buff_id, 150)
	check(bar.has_buff(buff_id) and bar.remaining_sec(buff_id) <= 0.2, "short local override armed")
	bar._process(0.2)
	await process_frame
	check(not bar.has_buff(buff_id) and not bar.visible, "local timer still clears icon")

	print("buff_bar_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
