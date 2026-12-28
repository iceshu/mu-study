extends SceneTree

## N9: Codec.encode sanitizes whole floats to JSON ints (path / skillId / nested).
## Run: godot --headless --path client/godot --script res://tests/n9_codec_int_sanitize_verify.gd

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _payload_json(buf: PackedByteArray) -> String:
	return buf.slice(10).get_string_from_utf8()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# Whole-number floats must become JSON ints (no trailing .0).
	var move_payload := {
		"path": [{"x": 1.0, "y": 2.0}, {"x": 3.0, "y": 4.0}],
		"skillId": 101.0,
		"nested": {"targetId": 9.0, "opts": [1.0, 2.0]},
		"speed": 1.5,
		"ok": true,
		"name": "hero",
	}
	var buf := Codec.encode(1001, 7, move_payload)
	check(not buf.is_empty(), "encode returns non-empty frame")
	var json := _payload_json(buf)
	print("N9 outbound JSON: ", json)

	check(json.contains('"skillId":101'), "skillId encoded as int 101")
	check(not json.contains('"skillId":101.0'), "skillId not encoded as 101.0")
	check(json.contains('"x":1') and json.contains('"y":2'), "path[0] coords are ints")
	check(not json.contains('"x":1.0') and not json.contains('"y":2.0'), "path coords lack .0")
	check(json.contains('"targetId":9'), "nested targetId is int")
	check(json.contains("[1,2]") or (json.contains("1,2")), "nested opts array ints")
	check(json.contains("1.5"), "non-whole float 1.5 preserved")
	check(not json.contains("1.50"), "1.5 not rewritten oddly")

	# Native ints still encode cleanly.
	var int_payload := {"path": [{"x": 5, "y": 6}], "skillId": 3}
	var json_int := _payload_json(Codec.encode(1002, 1, int_payload))
	check(json_int.contains('"skillId":3'), "native int skillId stays int")
	check(json_int.contains('"x":5') and json_int.contains('"y":6'), "native int path stays int")

	# Round-trip decode still works; parsed numbers may be float again inbound.
	var decoded := Codec.decode(buf)
	check(bool(decoded.get("ok", false)), "decode ok")
	check(int(decoded.get("cmd", -1)) == 1001, "decode cmd")
	check(int(decoded.get("seq", -1)) == 7, "decode seq")
	var p: Dictionary = decoded.get("payload", {})
	check(int(p.get("skillId", -1)) == 101, "decoded skillId == 101")
	check(is_equal_approx(float(p.get("speed", 0.0)), 1.5), "decoded speed == 1.5")

	# Null / empty payload safety.
	var empty_json := _payload_json(Codec.encode(1, 1, null))
	check(empty_json == "{}" or empty_json == "{\n}", "null payload -> {}")

	print("n9_codec_int_sanitize_verify: failures=%d" % failures)
	quit(0 if failures == 0 else 1)
