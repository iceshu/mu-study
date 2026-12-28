extends SceneTree

# P1-3：音乐音量覆盖全部 BGM 层。
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/music_volume_verify.gd
#
# 断言只锁行为（Music bus 音量、双路挂在 Music、滑条回调、切图后保持），
# 不锁具体分贝换算（线性→分贝按 _apply_bus_volume 为准）。

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _wait(sec: float) -> void:
	await create_timer(sec).timeout

func run() -> void:
	var app := root.get_node("GameApp")

	# 1) 启动时 apply_runtime_settings 已把 Music/SFX bus 建好并落音量。
	app.load_pickup_settings()
	app.apply_runtime_settings()
	var music_idx := AudioServer.get_bus_index("Music")
	var sfx_idx := AudioServer.get_bus_index("SFX")
	check(music_idx != -1 and sfx_idx != -1, "Music/SFX buses exist after apply_runtime_settings")

	# 2) set_music_volume(0.5) → Music bus 音量与设定一致（线性→分贝由 _apply_bus_volume 定）
	app.set_music_volume(0.5)
	var music_db := AudioServer.get_bus_volume_db(music_idx)
	check(is_equal_approx(app.music_volume, 0.5), "app.music_volume == 0.5")
	check(absf(music_db - linear_to_db(0.5)) < 0.01, "Music bus volume_db matches linear 0.5 (db=%.2f)" % [music_db])
	check(not AudioServer.is_bus_mute(music_idx), "Music bus not muted at 0.5")

	# 静音边界：0 触发 mute
	app.set_music_volume(0.0)
	check(AudioServer.is_bus_mute(music_idx), "Music bus muted at 0.0")
	app.set_music_volume(0.5)  # 恢复，供后续断言

	# 3) 两路 BGM 播放器都挂在 Music bus 上
	var md := MusicDirector.attach_to(app)  # MusicDirector._player.bus == "Music"
	await process_frame
	var md_player := md.get_node_or_null("AudioStreamPlayer") if md.has_node("AudioStreamPlayer") else null
	# MusicDirector._player 是匿名子节点；按 class_name + 类型兜底取第一个 AudioStreamPlayer
	if md_player == null:
		for child in md.get_children():
			if child is AudioStreamPlayer:
				md_player = child
				break
	check(md_player != null and md_player.bus == "Music", "MusicDirector player on Music bus (bus=%s)" % [md_player.bus if md_player else "N/A"])

	var combat := preload("res://scripts/game/combat_audio.gd").new()
	root.add_child(combat)
	await process_frame
	var combat_music = null
	for child in combat.get_children():
		if child is AudioStreamPlayer:
			# combat_audio 里 _music 是 AudioStreamPlayer；SFX 声音也在子节点里，区分用 bus/stream
			if child.bus == "Music":
				combat_music = child
	check(combat_music != null, "combat_audio has an AudioStreamPlayer on Music bus")
	combat.queue_free()

	# 4) 滑条回调已接线：调一次 set_music_volume（设置面板音滑条回调所走的路径）即改 bus 音量
	app.set_music_volume(0.7)
	music_db = AudioServer.get_bus_volume_db(music_idx)
	check(absf(music_db - linear_to_db(0.7)) < 0.01 and is_equal_approx(app.music_volume, 0.7), "slider path set_music_volume(0.7) moves Music bus (db=%.2f)" % [music_db])
	app.set_music_volume(0.5)  # 恢复

	# 5) 切图/重进后音量仍保持（bus 不被重置）：再次 apply_runtime_settings 相当于重进/重设
	app.apply_runtime_settings()
	music_db = AudioServer.get_bus_volume_db(music_idx)
	check(is_equal_approx(app.music_volume, 0.5) and absf(music_db - linear_to_db(0.5)) < 0.01, "Music bus still 0.5 after re-apply (db=%.2f)" % [music_db])

	# 登录 fallback bed 也走 Music bus：MusicDirector.play_login 用同一 _player（bus=Music）
	# (_player 复用，无独立 bus，故同上一条已覆盖；此处显式再确认)
	check(md_player != null and md_player.bus == "Music", "login fallback bed (same _player) stays on Music bus")

	print("music_volume_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
