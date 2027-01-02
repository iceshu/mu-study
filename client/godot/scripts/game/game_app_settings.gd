## GameApp settings persistence + runtime apply (extracted for O5 line budget).
extends RefCounted
var app: Node

func _init(owner: Node) -> void:
	app = owner

func set_attack_priority(players_first: bool) -> void:
	app.attack_players_first = players_first
	app.attack_priority_changed.emit(players_first)
	var config := ConfigFile.new()
	var err := config.load(app.SETTINGS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		return
	config.set_value("gameplay", "attack_players_first", players_first)
	if config.save(app.SETTINGS_PATH) != OK:
		push_warning("Cannot save attack priority")

func set_target_lowest_hp_first(enabled: bool) -> void:
	app.target_lowest_hp_first = enabled
	var config := ConfigFile.new()
	var err := config.load(app.SETTINGS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		return
	config.set_value("gameplay", "target_lowest_hp_first", enabled)
	if config.save(app.SETTINGS_PATH) != OK:
		push_warning("Cannot save target rule")
func load_pickup_settings() -> void:
	var config := ConfigFile.new()
	if config.load(app.SETTINGS_PATH) == OK:
		app.boss_reminders = bool(config.get_value("gameplay", "boss_reminders", true))
		app.recycle_include_blue = bool(config.get_value("gameplay", "recycle_include_blue", false))
		app.auto_pickup_enabled = bool(config.get_value("gameplay", "auto_pickup", true))
		app.attack_players_first = bool(config.get_value("gameplay", "attack_players_first", false))
		app.target_lowest_hp_first = bool(config.get_value("gameplay", "target_lowest_hp_first", false))
		app.tip_intro_seen = bool(config.get_value("gameplay", "tip_intro_seen", false))
		app.tip_dialog_seen = bool(config.get_value("gameplay", "tip_dialog_seen", false))
		app.show_fps = bool(config.get_value("gameplay", "show_fps", false))
		app.haptics_enabled = bool(config.get_value("audio", "haptics", true))
		app.battery_saver = config.get_value("graphics", "battery_saver", false) == true
		app.rarity_markers = config.get_value("accessibility", "rarity_markers", false) == true
		var percent = config.get_value("accessibility", "font_percent", 100)
		app.font_percent = percent if percent in app.FONT_CHOICES else 100
		var fps := int(config.get_value("graphics", "max_fps", 60))
		app.max_fps = fps if fps in app.MAX_FPS_CHOICES else 60
		var quality := str(config.get_value("graphics", "quality", "high"))
		app.graphics_quality = quality if quality in app.QUALITY_LEVELS else "high"
		app.music_volume = clampf(float(config.get_value("audio", "music", 1.0)), 0.0, 1.0)
		app.sfx_volume = clampf(float(config.get_value("audio", "sfx", 1.0)), 0.0, 1.0)
		var radius := int(config.get_value("auto", "radius", 8))
		app.auto_radius = radius if radius in app.AUTO_RADIUS_CHOICES else 8
		app.afk_loot = clampi(int(config.get_value("auto", "loot", 0)), 0, 2)
		app.auto_hp_pct = clampf(float(config.get_value("auto", "hp_pct", 0.4)), 0.1, 0.9)
		app.auto_mp_pct = clampf(float(config.get_value("auto", "mp_pct", 0.4)), 0.1, 0.9)
		app.auto_use_skills = bool(config.get_value("auto", "use_skills", true))
		app.skill_pad_scale = _match_skill_pad_scale(float(config.get_value("control", "skill_pad_scale", 1.0)))
		var off := int(config.get_value("control", "skill_pad_offset", 0))
		app.skill_pad_offset = off if off in app.SKILL_PAD_OFFSET_CHOICES else 0
		var button_scale := float(config.get_value("control", "touch_button_scale", 1.0))
		app.touch_button_scale = _match_touch_button_scale(button_scale)

## Read-modify-write one key so settings owned by other features are preserved.
func reset_settings_to_defaults() -> void:
	var config := ConfigFile.new()
	var err := config.load(app.SETTINGS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		return
	for section in ["gameplay", "graphics", "audio", "accessibility", "auto", "control"]:
		if config.has_section(section):
			config.erase_section(section)
	if config.save(app.SETTINGS_PATH) != OK:
		return
	# Keep role/camera and other feature-owned sections, while restoring the
	# shipped defaults for every setting represented by this panel.
	app.boss_reminders = true
	app.recycle_include_blue = false
	app.auto_pickup_enabled = true
	app.attack_players_first = false
	app.target_lowest_hp_first = false
	app.show_fps = false
	app.haptics_enabled = true
	app.battery_saver = false
	app.rarity_markers = false
	app.font_percent = 100
	app.max_fps = 60
	app.graphics_quality = "high"
	app.music_volume = 1.0
	app.sfx_volume = 1.0
	app.auto_radius = 8
	app.afk_loot = app.AfkLoot.ALL
	app.auto_hp_pct = 0.4
	app.auto_mp_pct = 0.4
	app.auto_use_skills = true
	app.skill_pad_scale = 1.0
	app.skill_pad_offset = 0
	app.touch_button_scale = 1.0
	app.apply_runtime_settings()
	app.graphics_quality_changed.emit(app.effective_quality())
	app.accessibility_changed.emit()
	app.auto_params_changed.emit()
	app.skill_pad_layout_changed.emit()

func save_setting(section: String, key: String, value: Variant) -> bool:
	var config := ConfigFile.new()
	var err := config.load(app.SETTINGS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		push_warning("Cannot read settings for %s/%s: %s" % [section, key, error_string(err)])
		return false
	config.set_value(section, key, value)
	err = config.save(app.SETTINGS_PATH)
	if err != OK:
		push_warning("Cannot save %s/%s: %s" % [section, key, error_string(err)])
		return false
	return true

## Push loaded values into the engine (frame cap, bus volumes). Quality is applied by map_world.
func apply_frame_cap() -> void:
	Engine.max_fps = 30 if app.battery_saver else app.max_fps

func apply_runtime_settings() -> void:
	apply_frame_cap()
	_ensure_audio_buses()
	_apply_bus_volume(app.MUSIC_BUS, app.music_volume)
	_apply_bus_volume(app.SFX_BUS, app.sfx_volume)

## The project ships no bus layout (only Master), so create Music/SFX at runtime.
func _ensure_audio_buses() -> void:
	for bus_name in [app.MUSIC_BUS, app.SFX_BUS]:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")
		if bus_name == app.SFX_BUS:
			# Reserve headroom for music even on simultaneous AoE/kill/loot bursts.
			var limiter := AudioEffectLimiter.new()
			limiter.ceiling_db = -3.0
			AudioServer.add_bus_effect(idx, limiter)

func _apply_bus_volume(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(idx, linear <= 0.001)

func set_haptics_enabled(enabled: bool) -> void:
	app.haptics_enabled = enabled
	save_setting("audio", "haptics", enabled)

func set_max_fps(fps: int) -> void:
	if not (fps in app.MAX_FPS_CHOICES):
		return
	app.max_fps = fps
	apply_frame_cap()
	save_setting("graphics", "max_fps", fps)

func set_graphics_quality(quality: String) -> void:
	if not (quality in app.QUALITY_LEVELS):
		return
	app.graphics_quality = quality
	app.graphics_quality_changed.emit(app.effective_quality())
	save_setting("graphics", "quality", quality)

func set_music_volume(linear: float) -> void:
	app.music_volume = clampf(linear, 0.0, 1.0)
	_ensure_audio_buses()
	_apply_bus_volume(app.MUSIC_BUS, app.music_volume)
	save_setting("audio", "music", app.music_volume)

func set_sfx_volume(linear: float) -> void:
	app.sfx_volume = clampf(linear, 0.0, 1.0)
	_ensure_audio_buses()
	_apply_bus_volume(app.SFX_BUS, app.sfx_volume)
	save_setting("audio", "sfx", app.sfx_volume)

func set_auto_radius(radius: int) -> void:
	if not (radius in app.AUTO_RADIUS_CHOICES):
		return
	app.auto_radius = radius
	save_setting("auto", "radius", radius)
	app.auto_params_changed.emit()

func set_auto_hp_pct(pct: float) -> void:
	app.auto_hp_pct = clampf(pct, 0.1, 0.9)
	save_setting("auto", "hp_pct", app.auto_hp_pct)
	app.auto_params_changed.emit()

func set_auto_mp_pct(pct: float) -> void:
	app.auto_mp_pct = clampf(pct, 0.1, 0.9)
	save_setting("auto", "mp_pct", app.auto_mp_pct)
	app.auto_params_changed.emit()

func set_auto_use_skills(enabled: bool) -> void:
	app.auto_use_skills = enabled
	save_setting("auto", "use_skills", enabled)
	app.auto_params_changed.emit()

func _match_skill_pad_scale(value: float) -> float:
	for choice in app.SKILL_PAD_SCALE_CHOICES:
		if is_equal_approx(float(choice), value):
			return float(choice)
	return 1.0

func set_skill_pad_scale(scale: float) -> void:
	var matched := _match_skill_pad_scale(scale)
	if is_equal_approx(app.skill_pad_scale, matched):
		return
	app.skill_pad_scale = matched
	save_setting("control", "skill_pad_scale", app.skill_pad_scale)
	app.skill_pad_layout_changed.emit()

func set_skill_pad_offset(offset: int) -> void:
	var matched := offset if offset in app.SKILL_PAD_OFFSET_CHOICES else 0
	if app.skill_pad_offset == matched:
		return
	app.skill_pad_offset = matched
	save_setting("control", "skill_pad_offset", app.skill_pad_offset)
	app.skill_pad_layout_changed.emit()

func _match_touch_button_scale(value: float) -> float:
	for choice in app.TOUCH_BUTTON_SCALE_CHOICES:
		if is_equal_approx(float(choice), value):
			return float(choice)
	return 1.0

func set_touch_button_scale(scale: float) -> void:
	var matched := _match_touch_button_scale(scale)
	if is_equal_approx(app.touch_button_scale, matched):
		return
	app.touch_button_scale = matched
	save_setting("control", "touch_button_scale", matched)
	app.skill_pad_layout_changed.emit()

func set_show_fps(enabled: bool) -> void:
	app.show_fps = enabled
	var config := ConfigFile.new()
	var err := config.load(app.SETTINGS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		push_warning("Cannot read settings for show_fps: %s" % error_string(err))
		return
	config.set_value("gameplay", "show_fps", enabled)
	err = config.save(app.SETTINGS_PATH)
	if err != OK:
		push_warning("Cannot save show_fps: %s" % error_string(err))

func mark_tip_intro_seen() -> void:
	app.tip_intro_seen = true
	var config := ConfigFile.new()
	var err := config.load(app.SETTINGS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		push_warning("Cannot read settings for tip intro: %s" % error_string(err))
		return
	config.set_value("gameplay", "tip_intro_seen", true)
	err = config.save(app.SETTINGS_PATH)
	if err != OK:
		push_warning("Cannot save tip intro flag: %s" % error_string(err))

func set_auto_pickup(enabled: bool) -> void:
	app.auto_pickup_enabled = enabled
	app.auto_pickup_changed.emit(enabled)
	var config := ConfigFile.new()
	var err := config.load(app.SETTINGS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		push_warning("Cannot read pickup settings: %s" % error_string(err))
		return
	config.set_value("gameplay", "auto_pickup", enabled)
	err = config.save(app.SETTINGS_PATH)
	if err != OK:
		push_warning("Cannot save pickup settings: %s" % error_string(err))




func mark_tip_dialog_seen() -> void:
	app.tip_dialog_seen = true
	var config := ConfigFile.new()
	var err := config.load(app.SETTINGS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		return
	config.set_value("gameplay", "tip_dialog_seen", true)
	if config.save(app.SETTINGS_PATH) != OK:
		push_warning("Cannot save tip_dialog_seen")
