extends RefCounted
## Opt-in with MU_FRAME_SAMPLE=1. Bounded data, no per-frame console output.
static var enabled := OS.get_environment("MU_FRAME_SAMPLE") == "1"
static var frames: Array[float] = []
static var events: Array = []
static var cursor := 0
static var last_usec := 0

static func sample() -> void:
	if not enabled:
		return
	var now := Time.get_ticks_usec()
	if last_usec > 0:
		var ms := (now - last_usec) / 1000.0
		if frames.size() < 600:
			frames.append(ms)
		else:
			frames[cursor] = ms
			cursor = (cursor + 1) % 600
	last_usec = now

static func event(kind: String, started: int, detail: Dictionary = {}) -> void:
	if not enabled:
		return
	if events.size() >= 256:
		events.pop_front()
	events.append({"event": kind, "at_ms": started / 1000.0, "cost_ms": (Time.get_ticks_usec() - started) / 1000.0, "detail": detail})

static func snapshot(viewport: Viewport) -> Dictionary:
	var sorted := frames.duplicate()
	sorted.sort()
	var drawable := DisplayServer.window_get_size()
	return {"at_ms": Time.get_ticks_msec(), "p95_ms": sorted[mini(sorted.size() - 1, floori(sorted.size() * 0.95))] if not sorted.is_empty() else 0.0,
		"p99_ms": sorted[mini(sorted.size() - 1, floori(sorted.size() * 0.99))] if not sorted.is_empty() else 0.0,
		"renderer": str(ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method")) + "/" + DisplayServer.get_name() + "/" + RenderingServer.get_video_adapter_api_version(), "driver": ProjectSettings.get_setting("rendering/rendering_device/driver", "default"),
		"drawable": [drawable.x, drawable.y], "viewport": [viewport.get_visible_rect().size.x, viewport.get_visible_rect().size.y], "events": events.duplicate()}

static func flush(viewport: Viewport) -> void:
	if not enabled:
		return
	var file := FileAccess.open("user://frame-samples.json", FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(snapshot(viewport)))
