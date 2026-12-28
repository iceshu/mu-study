extends Node
## Map-owned, presentation-only audio. One voice per SFX prevents same-sound pileup.
## Layering (hok-feel §7): swing (slash) + hit (impact) + material; hit is +8 dB over swing.
const SFX_VOLUME_DB := -12.0
const MUSIC_VOLUME_DB := -22.0
## Hit layer vs swing — batch1 already set +8 dB (inside the 6–10 dB guide). Do not stack again.
const IMPACT_BONUS_DB := 8.0
## Material texture sits under the hit; quieter than impact, slightly above bare swing.
const MATERIAL_BONUS_DB := 2.0
const STREAMS := {
	"slash": preload("res://assets/audio/slash.wav"),
	"impact": preload("res://assets/audio/impact.wav"),
	"material": preload("res://assets/audio/material.wav"),
	"magic_zap": preload("res://assets/audio/magic_zap.wav"),
	"death_sting": preload("res://assets/audio/death_sting.wav"),
	"heal_chime": preload("res://assets/audio/heal_chime.wav"),
}
const BATTLE_STREAM = preload("res://assets/audio/battle_loop.wav")
var _voices: Dictionary = {}
var _music: AudioStreamPlayer

func _ready() -> void:
	for key in STREAMS:
		var voice := AudioStreamPlayer.new()
		voice.stream = STREAMS[key]
		voice.volume_db = SFX_VOLUME_DB + _layer_bonus_db(key)
		voice.bus = "SFX" # X1: player-adjustable via GameApp.set_sfx_volume
		add_child(voice)
		_voices[key] = voice
	_music = AudioStreamPlayer.new()
	# Set looping on a private resource, independent of uncommitted .import settings.
	var loop := BATTLE_STREAM.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	_music.stream = loop
	_music.volume_db = MUSIC_VOLUME_DB
	_music.bus = "Music" # X1: player-adjustable via GameApp.set_music_volume
	add_child(_music)

func _layer_bonus_db(key: String) -> float:
	match key:
		"impact":
			return IMPACT_BONUS_DB
		"material":
			return MATERIAL_BONUS_DB
		_:
			return 0.0

func play_sfx(sfx_name: String) -> void:
	var voice := _voices.get(sfx_name) as AudioStreamPlayer
	if voice != null and not voice.playing:
		voice.play()

## Contact layers at the swing impact frame (impact + material). Swing whoosh is separate.
func play_contact_layers() -> void:
	play_sfx("impact")
	play_sfx("material")

func stop_battle_music() -> void:
	if _music != null:
		_music.stop()

func _exit_tree() -> void:
	stop_battle_music()
