extends RefCounted

const LIMIT := 5
var servers := PackedStringArray()
var account := ""
var _path: String

# Only store endpoints, never userinfo, query tokens or fragments.
static func valid(url: String) -> bool:
	var pattern := RegEx.create_from_string(r"^wss?://(\[[0-9a-fA-F:]+\]|[a-zA-Z0-9.-]+)(?::([0-9]{1,5}))?(/[^\s?#\\]*)?$")
	var parts := pattern.search(url)
	if not parts:
		return false
	var port := parts.get_string(2)
	if port != "" and (port.to_int() < 1 or port.to_int() > 65535):
		return false
	var host := parts.get_string(1)
	if host.begins_with("["):
		return host.contains(":") and host.substr(1, host.length() - 2).is_valid_ip_address()
	if host.length() > 253:
		return false
	for label in host.split("."):
		if label.is_empty() or label.length() > 63 or label.begins_with("-") or label.ends_with("-"):
			return false
	return not host.replace(".", "").is_valid_int() or host.is_valid_ip_address()

func _init(path := "user://login_history.cfg") -> void:
	_path = path
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	account = str(cfg.get_value("login", "account", ""))
	for url in cfg.get_value("login", "servers", PackedStringArray()):
		if valid(url) and not servers.has(url) and servers.size() < LIMIT:
			servers.append(url)

func remember(url: String, username: String) -> void:
	if not valid(url):
		return
	account = username
	var index := servers.find(url)
	if index >= 0:
		servers.remove_at(index)
	servers.insert(0, url)
	if servers.size() > LIMIT:
		servers.resize(LIMIT)
	var cfg := ConfigFile.new()
	cfg.set_value("login", "account", account)
	cfg.set_value("login", "servers", servers)
	if cfg.save(_path) != OK:
		push_warning("无法保存最近登录记录")
