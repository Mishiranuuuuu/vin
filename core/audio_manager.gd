extends Node
## Handles Background Music (looping) and one-shot Sound Effects by short asset name.

var _bgm_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _current_bgm_name: String = ""
var _bgm_looping: bool = true

const AUDIO_DIRS := [
	"res://assets/audio/music",
	"res://assets/audio/sfx",
	"res://assets/audio",
]
const AUDIO_EXTS := [".ogg", ".wav", ".mp3"]


func _ready() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BGMPlayer"
	add_child(_bgm_player)
	_bgm_player.finished.connect(_on_bgm_finished)

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "SFXPlayer"
	add_child(_sfx_player)

	SettingsManager.settings_changed.connect(_apply_volumes)
	_apply_volumes()


func _exit_tree() -> void:
	stop_music()
	if is_instance_valid(_sfx_player):
		_sfx_player.stop()
		_sfx_player.stream = null


func _apply_volumes() -> void:
	_bgm_player.volume_db = linear_to_db(maxf(SettingsManager.music_volume, 0.0001))
	_bgm_player.stream_paused = SettingsManager.music_volume <= 0.001 and _bgm_player.playing
	_sfx_player.volume_db = linear_to_db(maxf(SettingsManager.sfx_volume, 0.0001))


func _on_bgm_finished() -> void:
	if _bgm_looping and _bgm_player.stream != null:
		_bgm_player.play()


func play_music(track_name: String, loop: bool = true) -> void:
	if track_name.is_empty():
		stop_music()
		return
	if track_name == _current_bgm_name and _bgm_player.playing:
		_bgm_looping = loop
		return
	var stream := _load_audio(track_name)
	if stream == null:
		push_warning("[AudioManager] Music not found: %s" % track_name)
		return
	_current_bgm_name = track_name
	_bgm_looping = loop
	_bgm_player.stream = stream
	_apply_volumes()
	_bgm_player.play()


func stop_music() -> void:
	_current_bgm_name = ""
	_bgm_player.stop()
	_bgm_player.stream = null


func play_sound(sfx_name: String) -> void:
	var stream := _load_audio(sfx_name)
	if stream == null:
		push_warning("[AudioManager] Sound not found: %s" % sfx_name)
		return
	_sfx_player.stream = stream
	_apply_volumes()
	_sfx_player.play()


func get_current_music() -> String:
	return _current_bgm_name


func _load_audio(short_name: String) -> AudioStream:
	if short_name.begins_with("res://") or short_name.begins_with("user://"):
		var direct := _try_load_audio_path(short_name)
		if direct != null:
			return direct

	for dir_path in AUDIO_DIRS:
		for ext in AUDIO_EXTS:
			var candidate := "%s/%s%s" % [dir_path, short_name, ext]
			var s := _try_load_audio_path(candidate)
			if s != null:
				return s
		var exact := "%s/%s" % [dir_path, short_name]
		var s2 := _try_load_audio_path(exact)
		if s2 != null:
			return s2
	return null


func _try_load_audio_path(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		var res := load(path) as AudioStream
		if res != null:
			return res

	# Raw audio fallback for WAV/OGG/MP3 packed directly via PCKPacker without Editor import
	if FileAccess.file_exists(path):
		var lower := path.to_lower()
		if lower.ends_with(".wav"):
			return AudioStreamWAV.load_from_file(path)
		elif lower.ends_with(".ogg"):
			return AudioStreamOggVorbis.load_from_file(path)
		elif lower.ends_with(".mp3"):
			var bytes := FileAccess.get_file_as_bytes(path)
			if not bytes.is_empty():
				var mp3 := AudioStreamMP3.new()
				mp3.data = bytes
				return mp3
	return null
