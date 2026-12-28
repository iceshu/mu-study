extends SceneTree

# G9 skill button availability states.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/skill_availability_verify.gd
#
# DK (class 1) slot 0 = server skill with mp>0. Checks:
#   1. MP below cost -> grey + blue "cur/need" text in the drawn state
#   2. MP refilled -> grey cleared, text gone
#   3. locked monster beyond skill range -> red border; moved into range -> cleared
#   4. no target -> no red border; button stays clickable (not disabled)

class CtrlProbe extends Node:
	var map_world = null
	var player = null  ## skill_range_indicator preview reads ctrl.player
	var slots: Array[int] = []
	func trigger_mu_skill(slot: int) -> void:
		slots.append(slot)

var failures := 0

func check(ok: bool, text: String) -> void:
	print(('PASS: ' if ok else 'FAIL: ') + text)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred('run')

func _redraw(hud) -> void:
	hud.queue_redraw()
	await process_frame
	await process_frame

func _state(hud, i: int) -> Dictionary:
	return hud._skill_visual_state.get(i, {})

func run() -> void:
	var app = root.get_node('GameApp')
	var old_class: int = app.my_class
	app.my_class = 1
	app.map_id = 'lorencia'
	app.pk_mode = false
	# Learning module: mark class skills learned so cast path still exercises MP/range UX.
	app.skill_levels[ServerRules.slot_skill_id(1, 1)] = 1
	app.skill_levels[ServerRules.slot_skill_id(1, 2)] = 1
	app.skill_levels_version += 1
	var slot := 0
	var sid := ServerRules.slot_skill_id(1, slot + 1)
	var cost := ServerRules.skill_mp(sid)
	var rng := ServerRules.skill_range(sid)
	print('slot0 skill=%d mp=%d range=%d kind=%s' % [sid, cost, rng, ServerRules.skill_kind(sid)])
	check(sid != 0 and cost > 0, 'DK slot 0 has a skill with MP cost from server table')

	var EV = load('res://scripts/game/entity_view.gd')
	var world = load('res://scripts/game/map_world.gd').new()
	world._me = EV.new()
	world._me.tile = Vector2i(20, 20)
	var mob = EV.new()
	mob.entity_id = 201; mob.kind = 1; mob.max_hp = 100; mob.hp = 100; mob.display_name = 'mob'
	mob.tile = Vector2i(20 + rng + 3, 20)
	world._entities[201] = mob

	var probe := CtrlProbe.new()
	probe.map_world = world
	root.add_child(probe)
	var hud = load('res://scripts/ui/mu_hud.gd').new()
	root.add_child(hud)
	hud._controller = probe
	await process_frame

	# 1. low MP
	hud.set_vitals(100, 100, cost - 1, 200, 0.0)
	await _redraw(hud)
	var st := _state(hud, slot)
	check(hud.skill_shows_low_mana(slot), 'low MP flagged')
	check(bool(st.get('grey', false)), 'drawn state grey under low MP')
	check(str(st.get('mp_text', '')) == '%d/%d' % [cost - 1, cost], 'blue MP text "%s"' % str(st.get('mp_text', '')))
	check(hud.SKILL_LOW_MANA_TEXT.b > 0.8 and hud.SKILL_LOW_MANA_TEXT.r < 0.4, 'MP text colour is blue')
	check(not hud._skill_buttons[slot].disabled, 'button still clickable under low MP')
	# Slots 0-3 cast via skill_aim tap (begin + finish without drag), same as a real touch.
	hud._skill_aim.begin(slot, -1, Vector2.ZERO)
	hud._skill_aim.finish()
	check(probe.slots.size() == 1, 'tap still forwards to trigger_mu_skill (server validates)')

	# 2. refill MP (AttrSync path -> set_vitals)
	hud.set_vitals(100, 100, cost, 200, 0.0)
	await _redraw(hud)
	st = _state(hud, slot)
	check(not bool(st.get('grey', true)), 'grey cleared after refill')
	check(str(st.get('mp_text', 'x')) == '', 'MP text gone after refill')

	# 3. no target -> no red; far target -> red; near -> cleared
	check(not bool(st.get('red_border', true)), 'no target -> no red border')
	world._selected_target = mob
	await _redraw(hud)
	check(bool(_state(hud, slot).get('red_border', false)), 'target %d tiles away (range %d) -> red border' % [rng + 3, rng])
	mob.tile = Vector2i(20 + rng, 20)
	await _redraw(hud)
	check(not bool(_state(hud, slot).get('red_border', true)), 'target moved into range -> red cleared')
	mob.tile = Vector2i(20 + rng + 1, 20)
	await _redraw(hud)
	check(bool(_state(hud, slot).get('red_border', false)), 'one tile past range -> red again')
	mob.hp = 0
	await _redraw(hud)
	check(not bool(_state(hud, slot).get('red_border', true)), 'dead target -> no red border')

	# Buff skills never out of range (DK has none; check API directly via any buff id).
	for k in ServerRules.SKILLS.keys():
		if ServerRules.skill_kind(int(k)) == 'buff':
			mob.hp = 100
			check(not world.skill_target_out_of_range(int(k)), 'buff skill %d never out of range' % int(k))
			break

	hud.queue_free(); probe.queue_free()
	await process_frame
	world._entities.clear()
	mob.free(); world._me.free(); world.free()
	app.my_class = old_class
	print('SKILL_AVAILABILITY failures=%d' % failures)
	quit(failures)
