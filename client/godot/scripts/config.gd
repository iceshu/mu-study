extends Object
class_name GameConfig

## Default: local development server. For a deployed server, paste its
## ws:// URL into the login screen server field.
const SERVER_WS_URL := "ws://127.0.0.1:18080/ws"
## Local development server (explicit; not an alias of SERVER_WS_URL).
const SERVER_WS_URL_LOCAL := "ws://127.0.0.1:18080/ws"
## Placeholder remote endpoint; replace with your own server URL.
const SERVER_WS_URL_REMOTE := "ws://127.0.0.1:18080/ws"

## Web: derive ws/wss from the page origin so HTTPS pages avoid mixed-content blocks.
## Native (desktop/mobile): always SERVER_WS_URL. Never call JavaScriptBridge off-web.
static func get_default_ws_url() -> String:
	if not OS.has_feature("web"):
		return SERVER_WS_URL
	var raw: Variant = JavaScriptBridge.eval(
		"window.location.protocol + '//' + window.location.host + '/ws'"
	)
	if typeof(raw) != TYPE_STRING:
		return SERVER_WS_URL
	var origin := String(raw).strip_edges()
	if origin.is_empty():
		return SERVER_WS_URL
	if origin.begins_with("https:"):
		return "wss:" + origin.substr("https:".length())
	if origin.begins_with("http:"):
		return "ws:" + origin.substr("http:".length())
	return SERVER_WS_URL

const TILE := 1.0
const MOVE_SPEED := 8.0  ## tiles per second (matches server)
const MOVE_INTERVAL := 0.125
const HEARTBEAT_SEC := 15.0
const PING_SEC := 2.0
