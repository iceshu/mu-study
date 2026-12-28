extends "res://scripts/game/entity_view.gd"

## Diagnostic subclass: times expensive sub-calls inside stage 0 / 6 / 7.
var diag_index := -1
var last_parts: Dictionary = {}

func build_visual_step() -> bool:
	if visuals_ready:
		return true
	var ice_spec := _icewind_spec()
	if not ice_spec.is_empty() and not ResourceLoader.exists(str(ice_spec.model)):
		visible = false
		visuals_ready = true
		return true
	last_parts = {
		"idx": diag_index,
		"stage": _visual_stage,
		"phase": _attach_phase,
		"warmup": diag_index >= 0 and diag_index < 2,
	}
	match _visual_stage:
		0:
			var path := _glb_path(_class_id)
			if ResourceLoader.exists(path):
				if _model_builder == null and _attach_phase == 0:
					var t0 := Time.get_ticks_usec()
					if not _model_load_requested and ResourceLoader.has_cached(path):
						_model_resource = load(path) as PackedScene
						last_parts["sync_load"] = (Time.get_ticks_usec() - t0) / 1000.0
					else:
						var status := ResourceLoader.load_threaded_get_status(path)
						if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
							ResourceLoader.load_threaded_request(path)
							_model_load_requested = true
							last_parts["thread_request"] = (Time.get_ticks_usec() - t0) / 1000.0
							return false
						if status != ResourceLoader.THREAD_LOAD_LOADED:
							last_parts["thread_wait"] = (Time.get_ticks_usec() - t0) / 1000.0
							return false
						_model_resource = ResourceLoader.load_threaded_get(path) as PackedScene
						last_parts["thread_get"] = (Time.get_ticks_usec() - t0) / 1000.0
					var t1 := Time.get_ticks_usec()
					_model_builder = preload("res://scripts/game/staged_model.gd").new(_model_resource)
					_attach_path = path
					last_parts["builder_new"] = (Time.get_ticks_usec() - t1) / 1000.0
				if _attach_phase == 0:
					var t2 := Time.get_ticks_usec()
					var advanced := true
					if _model_builder != null:
						advanced = _model_builder.advance()
					last_parts["advance"] = (Time.get_ticks_usec() - t2) / 1000.0
					if not advanced:
						return false
					_attach_phase = 1
					return false
				if not _attach_model_tail_step_diag():
					return false
			else:
				var t3 := Time.get_ticks_usec()
				_build_visual(_class_id)
				last_parts["capsule_build"] = (Time.get_ticks_usec() - t3) / 1000.0
		1:
			var t := Time.get_ticks_usec()
			if not _prepare_animation_step():
				last_parts["prepare_anim"] = (Time.get_ticks_usec() - t) / 1000.0
				return false
			last_parts["prepare_anim"] = (Time.get_ticks_usec() - t) / 1000.0
		2:
			var t := Time.get_ticks_usec()
			_attach_inventory_weapon()
			_attach_mu_wings()
			last_parts["weapon_wings"] = (Time.get_ticks_usec() - t) / 1000.0
		3:
			var t := Time.get_ticks_usec()
			_build_key_light()
			last_parts["key_light"] = (Time.get_ticks_usec() - t) / 1000.0
		4:
			var t := Time.get_ticks_usec()
			_build_foot_aura()
			last_parts["foot_aura"] = (Time.get_ticks_usec() - t) / 1000.0
		5:
			var t := Time.get_ticks_usec()
			_build_label()
			last_parts["label"] = (Time.get_ticks_usec() - t) / 1000.0
		6:
			var t := Time.get_ticks_usec()
			set_server_hp(hp, max_hp)
			set_selected(_selected)
			last_parts["overlays"] = (Time.get_ticks_usec() - t) / 1000.0
		7:
			var t := Time.get_ticks_usec()
			if _moving or _net_has_target:
				_play_walk()
				last_parts["play_walk"] = (Time.get_ticks_usec() - t) / 1000.0
			else:
				_play_idle()
				last_parts["play_idle"] = (Time.get_ticks_usec() - t) / 1000.0
			visible = true
			visuals_ready = true
	_visual_stage += 1
	return visuals_ready

func _attach_model_tail_step_diag() -> bool:
	match _attach_phase:
		1:
			var t_root := Time.get_ticks_usec()
			var inst: Node = _model_builder.take_root() if _model_builder != null else null
			_model_builder = null
			_model_resource = null
			last_parts["take_root"] = (Time.get_ticks_usec() - t_root) / 1000.0
			if inst == null:
				_build_capsule_fallback()
				_attach_phase = 6
				return true
			_model = inst as Node3D
			if _model == null:
				inst.queue_free()
				_build_capsule_fallback()
				_attach_phase = 6
				return true
			var s := _scale_for(_attach_path)
			_model.scale = Vector3(s, s, s)
			_model.position = Vector3(0, float(_icewind_spec().get("yOffset", 0.0)), 0)
			_yaw_offset = 0.0
			_model.rotation.y = _yaw_offset
			if _attach_path.begins_with(MU_CHAR_DIR):
				_model.set_meta("mu_generated", true)
			var fname := _attach_path.get_file()
			_attach_fallback_tex = null
			var t_fb := Time.get_ticks_usec()
			if FALLBACK_TEXTURES.has(fname) and ResourceLoader.exists(FALLBACK_TEXTURES[fname]):
				_attach_fallback_tex = load(FALLBACK_TEXTURES[fname])
			last_parts["fallback_load"] = (Time.get_ticks_usec() - t_fb) / 1000.0
			_attach_phase = 2
			return false
		2:
			var t := Time.get_ticks_usec()
			if _model != null:
				_hide_tripo_helpers(_model)
			last_parts["hide_helpers"] = (Time.get_ticks_usec() - t) / 1000.0
			_attach_phase = 3
			return false
		3:
			var t := Time.get_ticks_usec()
			if _model != null:
				_anim = _find_anim(_model)
				_mat_stack = [_model]
				_mat_current_mi = null
				_mat_surface_i = 0
			else:
				_mat_stack.clear()
			last_parts["find_anim"] = (Time.get_ticks_usec() - t) / 1000.0
			_attach_phase = 4
			return false
		4:
			var t := Time.get_ticks_usec()
			var done := _enhance_materials_budgeted()
			last_parts["materials"] = (Time.get_ticks_usec() - t) / 1000.0
			if not done:
				return false
			_attach_phase = 5
			return false
		5:
			var t := Time.get_ticks_usec()
			if _model != null and _model.get_parent() == null:
				add_child(_model)
			last_parts["add_child"] = (Time.get_ticks_usec() - t) / 1000.0
			_attach_phase = 6
			return false
		6:
			var t := Time.get_ticks_usec()
			var done := _apply_trim_glow_budgeted()
			last_parts["trim_glow"] = (Time.get_ticks_usec() - t) / 1000.0
			if not done:
				return false
			_attach_phase = 7
			return true
		_:
			return true
