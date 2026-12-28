## Big-endian frame: [len u32][cmd u16][seq u32][payload JSON]
## len = cmd+seq+payload (excludes the 4-byte length itself).
extends Object
class_name Codec

const MAX_FRAME_SIZE := 1024 * 1024

static func encode(cmd: int, seq: int, payload: Variant = {}) -> PackedByteArray:
	# Godot JSON.stringify emits whole floats as "1.0"; Go int fields reject that.
	var json := JSON.stringify(_sanitize_for_json(payload if payload != null else {}))
	var payload_bytes := json.to_utf8_buffer()
	var body_len := 6 + payload_bytes.size()
	var total := 4 + body_len
	if total > MAX_FRAME_SIZE:
		push_error("frame too large")
		return PackedByteArray()
	var buf := PackedByteArray()
	buf.resize(total)
	_write_u32_be(buf, 0, body_len)
	_write_u16_be(buf, 4, cmd)
	_write_u32_be(buf, 6, seq)
	for i in payload_bytes.size():
		buf[10 + i] = payload_bytes[i]
	return buf

## Recursively coerce whole-number floats to int so outbound JSON stays Go-friendly.
## Non-whole floats (e.g. 1.5), ints, strings, bools, and null pass through unchanged.
static func _sanitize_for_json(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			if is_finite(v) and v == floor(v):
				return int(v)
			return v
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in v:
				out[k] = _sanitize_for_json(v[k])
			return out
		TYPE_ARRAY:
			var arr: Array = []
			arr.resize(v.size())
			for i in v.size():
				arr[i] = _sanitize_for_json(v[i])
			return arr
		_:
			return v

static func decode(buf: PackedByteArray) -> Dictionary:
	if buf.size() < 4:
		return {"ok": false, "error": "frame too short"}
	if buf.size() > MAX_FRAME_SIZE:
		return {"ok": false, "error": "frame too large"}
	var body_len := _read_u32_be(buf, 0)
	if body_len < 6:
		return {"ok": false, "error": "bad frame length"}
	if body_len + 4 != buf.size():
		return {"ok": false, "error": "frame length mismatch"}
	var cmd := _read_u16_be(buf, 4)
	var seq := _read_u32_be(buf, 6)
	var payload: Variant = {}
	if buf.size() > 10:
		var text := buf.slice(10).get_string_from_utf8()
		var parsed: Variant = JSON.parse_string(text)
		if parsed == null:
			return {"ok": false, "error": "invalid JSON payload", "cmd": cmd, "seq": seq, "payload": {}}
		payload = parsed
	return {"ok": true, "cmd": cmd, "seq": seq, "payload": payload}

static func _write_u32_be(buf: PackedByteArray, offset: int, v: int) -> void:
	buf[offset] = (v >> 24) & 0xff
	buf[offset + 1] = (v >> 16) & 0xff
	buf[offset + 2] = (v >> 8) & 0xff
	buf[offset + 3] = v & 0xff

static func _write_u16_be(buf: PackedByteArray, offset: int, v: int) -> void:
	buf[offset] = (v >> 8) & 0xff
	buf[offset + 1] = v & 0xff

static func _read_u32_be(buf: PackedByteArray, offset: int) -> int:
	return (buf[offset] << 24) | (buf[offset + 1] << 16) | (buf[offset + 2] << 8) | buf[offset + 3]

static func _read_u16_be(buf: PackedByteArray, offset: int) -> int:
	return (buf[offset] << 8) | buf[offset + 1]
