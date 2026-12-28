extends SceneTree

# G7 floating-stick test.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/floating_stick_verify.gd
#
# Touch events go through root.push_input so the viewport's GUI hit-test decides
# which Control receives them.
#
# Before G7 (base 375f5ea) the stick was a fixed 156x156 area at (24,400); a press at
# (W*0.3,H*0.7) emitted nothing (reproduction, all 5 checks passed with check 1 = "no emit").
# G7 implemented: the stick is now a background input zone over the safe area's bottom-left
# 45% x 60%; the press point becomes the stick center, release snaps back to the default
# well and fades out (modulate.a tween to IDLE_ALPHA).
# Expected now (1280x720, no notch):
#   1. press+drag at (384,504): non-zero stick_moved
#   2. press+drag in right half (960,504): no non-zero stick_moved
#   3. press+drag inside the old fixed 156x156 well: non-zero stick_moved
#   4. after release: stick center back at the default well center, modulate.a < 1
#   5. a STOP control layered above the zone (stand-in for chat box) eats the touch
# Measured result: see the G7 entry in docs/GAP_ROADMAP.md.

var failures := 0
var _emitted: Array[Vector2] = []

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _on_stick(v: Vector2) -> void:
	_emitted.append(v)

func _nonzero_count() -> int:
	var n := 0
	for v in _emitted:
		if v.length() > 0.001:
			n += 1
	return n

## Press at `at`, drag 48px right in 4 steps, release. Returns non-zero emissions seen.
func _press_drag(at: Vector2, idx: int) -> int:
	var n: int = await _press_drag_hold(at, idx)
	await _release(at + Vector2(48, 0), idx)
	return n

func _release(at: Vector2, idx: int) -> void:
	var up := InputEventScreenTouch.new()
	up.index = idx
	up.position = at
	up.pressed = false
	root.push_input(up)
	await process_frame

## Press at `at` and drag 48px right in 4 steps without releasing.
func _press_drag_hold(at: Vector2, idx: int) -> int:
	_emitted.clear()
	var down := InputEventScreenTouch.new()
	down.index = idx
	down.position = at
	down.pressed = true
	root.push_input(down)
	await process_frame
	for i in range(1, 5):
		var drag := InputEventScreenDrag.new()
		drag.index = idx
		drag.position = at + Vector2(12.0 * i, 0)
		drag.relative = Vector2(12, 0)
		root.push_input(drag)
		await process_frame
	return _nonzero_count()

func run() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame

	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(layer)
	layer.size = Vector2(root.size)

	var stick = load("res://scripts/ui/virtual_stick.gd").new()
	# Deterministic safe area = whole window (no notch).
	stick._safe_area_override = Rect2i(DisplayServer.window_get_position(), root.size)
	layer.add_child(stick)
	stick.stick_moved.connect(_on_stick)
	await process_frame
	stick._layout_to_safe_area()
	await process_frame

	var vp := Vector2(root.size)
	var rect: Rect2 = stick.get_global_rect()
	var well: Rect2 = stick.default_stick_rect()
	print("INFO: viewport=%s zone_rect=%s default_well=%s" % [vp, rect, well])
	check(well == Rect2(24, 400, 156, 156), "default stick well is still the fixed 156x156 at (24,400) (got %s)" % well)
	check(is_equal_approx(rect.size.x, vp.x * 0.45) and is_equal_approx(rect.size.y, vp.y * 0.6) and rect.position.x == 0.0 and rect.end.y == vp.y,
		"input zone is bottom-left 45%% x 60%% of the safe area (got %s)" % rect)
	var default_center: Vector2 = stick._center

	# 1. Floating press point outside the old fixed well.
	var p1 := Vector2(vp.x * 0.3, vp.y * 0.7)
	check(not well.has_point(p1), "press point %s lies outside the old fixed well" % p1)
	var n1: int = await _press_drag_hold(p1, 0)
	var active_center: Vector2 = stick._center + stick.get_global_rect().position
	check(n1 > 0, "floating: press+drag at (W*0.3,H*0.7) emits non-zero stick_moved (got %d)" % n1)
	check(active_center.distance_to(p1) < 0.5, "stick center moves to the press point while held (got %s)" % active_center)
	check(is_equal_approx(stick.modulate.a, 1.0), "stick fully opaque while held (a=%.2f)" % stick.modulate.a)
	await _release(p1 + Vector2(48, 0), 0)
	for i in range(30):
		await physics_frame
	check(stick._center == default_center, "after release stick center returns to default (got %s, want %s)" % [stick._center, default_center])
	check(stick.modulate.a < 1.0, "after release stick fades out (a=%.2f)" % stick.modulate.a)
	check(_emitted.size() > 0 and _emitted[-1] == Vector2.ZERO, "release emits zero stick_moved")

	# 2. Right half must never trigger.
	var p2 := Vector2(vp.x * 0.75, vp.y * 0.7)
	var n2: int = await _press_drag(p2, 1)
	check(n2 == 0, "right-half press %s emits no non-zero stick_moved (got %d)" % [p2, n2])

	# 3. Regression: inside the old fixed well still drives the stick.
	var p3 := well.position + well.size * 0.5 - Vector2(30, 0)
	var n3: int = await _press_drag(p3, 2)
	check(n3 > 0, "press+drag inside old fixed well %s emits non-zero stick_moved (got %d)" % [p3, n3])

	# 4. Top area (above the zone) never triggers.
	var p4 := Vector2(vp.x * 0.2, vp.y * 0.2)
	var n4: int = await _press_drag(p4, 3)
	check(n4 == 0, "top-left press %s (top bar area) emits no non-zero stick_moved (got %d)" % [p4, n4])

	# 5. A GUI control layered above the zone (chat-box stand-in) takes the touch first.
	var chat := Panel.new()
	chat.mouse_filter = Control.MOUSE_FILTER_STOP
	chat.position = Vector2(vp.x * 0.25, vp.y * 0.6)
	chat.size = Vector2(160, 120)
	layer.add_child(chat)
	await process_frame
	var p5 := chat.get_global_rect().get_center()
	check(rect.has_point(p5), "chat stand-in %s overlaps the stick zone" % p5)
	var n5: int = await _press_drag(p5, 4)
	check(n5 == 0, "press on overlapping GUI control emits no non-zero stick_moved (got %d)" % n5)
	chat.queue_free()

	print("FLOATING_STICK failures=%d" % failures)
	quit(1 if failures > 0 else 0)
