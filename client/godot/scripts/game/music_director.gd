extends Node
class_name MusicDirector
## Map / login BGM router. Missing streams are skipped (no hard fail).
## Drop CC0/original files at the paths below; never ship ripped commercial MU audio.

const FADE_SEC := 0.75
const LOGIN_PATH := "res://assets/audio/bgm_login.ogg"
const TOWN_PATH := "res://assets/audio/bgm_town_lorencia.ogg"
const BATTLE_PATH := "res://assets/audio/bgm_battle.ogg"
const BATTLE_FALLBACK := "res://assets/audio/battle_loop.wav"

const TOWN_MAPS := {
	"lorencia": true,
	"noria": true,
	"elbeland": true,
}

var _player: AudioStreamPlayer
var _current_kind := ""
var _fade_tween: Tween

func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.bus = "Music"
	_player.volume_db = -20.0
	add_child(_player)

func play_login() -> void:
	_play_kind("login", _load_stream(LOGIN_PATH, BATTLE_FALLBACK), -26.0)

func is_town_map(map_id: String) -> bool:
	return TOWN_MAPS.has(map_id.strip_edges().to_lower())

func play_town(map_id: String = "") -> void:
	var mid := map_id.strip_edges().to_lower()
	if mid != "" and not is_town_map(mid):
		# Non-town maps keep whatever battle bed the combat audio owns.
		return
	_play_kind("town", _load_stream(TOWN_PATH, BATTLE_FALLBACK), -24.0)

func play_battle() -> void:
	_play_kind("battle", _load_stream(BATTLE_PATH, BATTLE_FALLBACK), -22.0)

func stop_all() -> void:
	_current_kind = ""
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	if _player and _player.playing:
		_player.stop()

func _play_kind(kind: String, stream: AudioStream, volume_db: float) -> void:
	if stream == null or _player == null:
		return
	if _current_kind == kind and _player.playing:
		return
	_current_kind = kind
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()
	var was_playing := _player.playing
	if was_playing:
		_fade_tween = create_tween()
		_fade_tween.tween_property(_player, "volume_db", -40.0, FADE_SEC * 0.45)
		await _fade_tween.finished
	_player.stream = stream
	_player.volume_db = -40.0
	_player.play()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_player, "volume_db", volume_db, FADE_SEC)

func _load_stream(primary: String, fallback: String) -> AudioStream:
	var stream := _load_one(primary)
	if stream != null:
		return stream
	return _load_one(fallback)

func _load_one(path: String) -> AudioStream:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var stream := load(path) as AudioStream
	if stream is AudioStreamWAV:
		var loop := (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_begin = 0
		loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
		return loop
	if stream is AudioStreamOggVorbis:
		var ogg := (stream as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		ogg.loop = true
		return ogg
	return stream

## Optional helper for map scripts that do not own a MusicDirector child yet.
static func attach_to(host: Node) -> MusicDirector:
	if host == null:
		return null
	var existing := host.get_node_or_null("MusicDirector") as MusicDirector
	if existing:
		return existing
	var node := MusicDirector.new()
	node.name = "MusicDirector"
	host.add_child(node)
	return node
