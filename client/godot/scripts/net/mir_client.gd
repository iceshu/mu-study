## WebSocket binary client for mirserver.
extends RefCounted
class_name MirClient

signal connected
signal disconnected
signal frame_received(cmd: int, seq: int, payload: Variant)
signal error(msg: String)

## ---- 自动重连参数（指数退避） ----
const RECONNECT_BASE_DELAY_MS := 1000
const RECONNECT_MAX_DELAY_MS := 30000

var _ws: WebSocketPeer = WebSocketPeer.new()
var _url: String = ""
var _alive: bool = false
var _seq: int = 1

## 掉线后自动重连（指数退避）；close() 主动断开时不重连。
var auto_reconnect: bool = true
var reconnect_base_delay_ms: int = RECONNECT_BASE_DELAY_MS
var reconnect_max_delay_ms: int = RECONNECT_MAX_DELAY_MS
var _reconnect_attempt: int = 0
var _reconnect_at_ms: int = 0
var _closed_by_user: bool = false
var _was_open: bool = false

const PONG_STALE_MS := 3000
const RECEIVE_TIMEOUT_MS := 10000
var receive_timeout_ms: int = RECEIVE_TIMEOUT_MS  ## tests may raise under llvmpipe hitch
var last_receive_ms: int = 0
var last_pong_ms: int = 0
var game_commands_enabled: bool = false

func connect_to(url: String) -> void:
	_url = url
	_closed_by_user = false
	_reconnect_at_ms = 0
	_open_socket()

## 打开一个新的 socket。已关闭的 WebSocketPeer 不复用，避免残留旧会话状态。
func _open_socket() -> void:
	game_commands_enabled = false
	_ws = WebSocketPeer.new()
	var err := _ws.connect_to_url(_url)
	if err != OK:
		_alive = false
		error.emit("connect failed: %s" % error_string(err))
		_schedule_reconnect()
		return
	_alive = true
	_was_open = false

func close() -> void:
	# 用户主动断开：不触发自动重连。
	_closed_by_user = true
	_reconnect_at_ms = 0
	_alive = false
	game_commands_enabled = false
	_ws.close()

func is_open() -> bool:
	return _alive and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN

func is_connecting() -> bool:
	return _alive and _ws.get_ready_state() == WebSocketPeer.STATE_CONNECTING

## 当前是否在等待自动重连（UI 可用于提示“正在重连…”）。
func is_reconnecting() -> bool:
	return _reconnect_at_ms > 0

func poll() -> void:
	# 到点重连（MirClient 是 RefCounted，没有 _process，用时钟判断）。
	if _reconnect_at_ms > 0 and Time.get_ticks_msec() >= _reconnect_at_ms:
		_reconnect_at_ms = 0
		_attempt_reconnect()
	if not _alive:
		return
	_ws.poll()
	var state := _ws.get_ready_state()
	match state:
		WebSocketPeer.STATE_OPEN:
			if not _was_open:
				_was_open = true
				last_receive_ms = Time.get_ticks_msec()
				last_pong_ms = last_receive_ms
				# 连接恢复后重置退避，下次掉线从最小间隔重新开始。
				_reconnect_attempt = 0
			while _ws.get_available_packet_count() > 0:
				var pkt := _ws.get_packet()
				var decoded := Codec.decode(pkt)
				if not decoded.get("ok", false):
					error.emit(str(decoded.get("error", "decode failed")))
					continue
				last_receive_ms = Time.get_ticks_msec()
				if int(decoded["cmd"]) == Proto.S2C_PONG:
					last_pong_ms = last_receive_ms
				frame_received.emit(int(decoded["cmd"]), int(decoded["seq"]), decoded["payload"])
				if not _alive:
					return
			var now := Time.get_ticks_msec()
			if now - last_receive_ms >= receive_timeout_ms or now - last_pong_ms >= receive_timeout_ms:
				_drop_transport()
		WebSocketPeer.STATE_CLOSING:
			pass
		WebSocketPeer.STATE_CLOSED:
			if _alive:
				_drop_transport()

## Also handles half-open sockets: do not wait for the TCP close handshake.
func _drop_transport() -> void:
	_alive = false
	_was_open = false
	game_commands_enabled = false
	_ws.close()
	disconnected.emit()
	if auto_reconnect and not _closed_by_user:
		_schedule_reconnect()

## 安排一次重连：1s → 2s → 4s … 上限 reconnect_max_delay_ms。
func _schedule_reconnect() -> void:
	if _url == "" or not auto_reconnect or _closed_by_user:
		return
	_reconnect_attempt += 1
	var delay := float(reconnect_base_delay_ms) * pow(2.0, float(_reconnect_attempt - 1))
	delay = minf(delay, float(reconnect_max_delay_ms))
	_reconnect_at_ms = Time.get_ticks_msec() + int(delay)
	error.emit("连接断开，%.1fs 后重连 (第 %d 次)" % [delay / 1000.0, _reconnect_attempt])

func _attempt_reconnect() -> void:
	if _url == "" or _closed_by_user:
		return
	_open_socket()

func next_seq() -> int:
	var s := _seq
	_seq += 1
	if _seq > 0xffffffff:
		_seq = 1
	return s

func send_cmd(cmd: int, payload: Variant = {}, seq: int = -1) -> int:
	if cmd not in [Proto.HEARTBEAT, Proto.C2S_PING, Proto.C2S_REGISTER, Proto.C2S_LOGIN, Proto.C2S_ENTER_GAME, Proto.C2S_CHARACTERS] and not game_commands_enabled:
		return -1
	if not is_open():
		error.emit("not connected")
		return -1
	var use_seq := seq if seq >= 0 else next_seq()
	var buf := Codec.encode(cmd, use_seq, payload)
	if buf.is_empty():
		return -1
	var err := _ws.put_packet(buf)
	if err != OK:
		error.emit("send failed: %s" % error_string(err))
		return -1
	return use_seq

func notify_connected() -> void:
	_reconnect_attempt = 0
	connected.emit()
