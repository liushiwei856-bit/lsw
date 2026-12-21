extends Node

# 跨平台音效與音樂管線：1 軌 BGM（優先 .ogg，自動降級 .wav 循環）+ 8 軌 SFX 物件池
# 本機音量設定獨立儲存於 user://settings.cfg，嚴格與雲端存檔 save_01.dat 分離

const DEFAULT_SETTINGS_PATH := "user://settings.cfg"
const SFX_POOL_SIZE := 8

var settings_path: String = DEFAULT_SETTINGS_PATH
var bgm_volume: float = 0.70
var sfx_volume: float = 0.85
var is_muted: bool = false
var current_bgm_id: String = ""

var _bgm_player: AudioStreamPlayer = null
var _sfx_pool: Array = []
var _sfx_cursor: int = 0
var _stream_cache: Dictionary = {}
var _initialized: bool = false


func _ready() -> void:
	ensure_initialized()


func ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BgmPlayer"
	add_child(_bgm_player)

	for i in range(SFX_POOL_SIZE):
		var sp := AudioStreamPlayer.new()
		sp.name = "SfxChannel_%d" % i
		add_child(sp)
		_sfx_pool.append(sp)

	load_settings()
	_apply_volumes()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) == OK:
		bgm_volume = clampf(float(cfg.get_value("audio", "bgm_volume", 0.70)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.85)), 0.0, 1.0)
		is_muted = bool(cfg.get_value("audio", "muted", false))


func save_settings() -> int:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "bgm_volume", bgm_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "muted", is_muted)
	return cfg.save(settings_path)


func set_muted(flag: bool) -> void:
	ensure_initialized()
	is_muted = flag
	_apply_volumes()
	save_settings()


func toggle_mute() -> bool:
	set_muted(not is_muted)
	return is_muted


func set_volumes(new_bgm: float, new_sfx: float) -> void:
	ensure_initialized()
	bgm_volume = clampf(new_bgm, 0.0, 1.0)
	sfx_volume = clampf(new_sfx, 0.0, 1.0)
	_apply_volumes()
	save_settings()


func play_bgm(scene_id: String) -> bool:
	ensure_initialized()
	if scene_id == current_bgm_id and _bgm_player.playing:
		return true

	var ogg_path: String = "res://assets/audio/bgm/bgm_%s.ogg" % scene_id
	var wav_path: String = "res://assets/audio/bgm/bgm_%s.wav" % scene_id
	var stream: AudioStream = _load_stream(ogg_path)
	if stream == null:
		stream = _load_stream(wav_path)
	if stream == null:
		push_warning("[AudioPlayer] Missing BGM for scene '%s' (.ogg/.wav)" % scene_id)
		return false

	# Ensure WAV BGM loops seamlessly without custom editor .import tweaks
	if stream is AudioStreamWAV:
		var wav_stream: AudioStreamWAV = stream
		wav_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav_stream.loop_begin = 0
		var bytes_per_sample: int = 2 if wav_stream.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var channels: int = 2 if wav_stream.stereo else 1
		var denom: int = maxi(1, bytes_per_sample * channels)
		wav_stream.loop_end = wav_stream.data.size() / denom

	current_bgm_id = scene_id
	_bgm_player.stream = stream
	_apply_volumes()
	_bgm_player.play()
	return true


func stop_bgm() -> void:
	ensure_initialized()
	current_bgm_id = ""
	if _bgm_player != null:
		_bgm_player.stop()


func play_sfx(category: String, sfx_name: String) -> bool:
	ensure_initialized()
	var wav_path: String = "res://assets/audio/sfx/sfx_%s_%s.wav" % [category, sfx_name]
	var stream: AudioStream = _load_stream(wav_path)
	if stream == null:
		push_warning("[AudioPlayer] Missing SFX '%s'" % wav_path)
		return false

	var player: AudioStreamPlayer = _sfx_pool[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % SFX_POOL_SIZE
	player.stream = stream
	player.volume_db = _linear_to_safe_db(0.0 if is_muted else sfx_volume)
	player.play()
	return true


func get_sfx_pool_size() -> int:
	return _sfx_pool.size()


func _load_stream(res_path: String) -> AudioStream:
	if _stream_cache.has(res_path):
		return _stream_cache[res_path]
	if res_path != "" and ResourceLoader.exists(res_path):
		var res = ResourceLoader.load(res_path)
		if res is AudioStream:
			_stream_cache[res_path] = res
			return res
	return null


func _apply_volumes() -> void:
	if _bgm_player != null:
		_bgm_player.volume_db = _linear_to_safe_db(0.0 if is_muted else bgm_volume)
	for sp in _sfx_pool:
		sp.volume_db = _linear_to_safe_db(0.0 if is_muted else sfx_volume)


func _linear_to_safe_db(val: float) -> float:
	if val <= 0.001:
		return -80.0
	return linear_to_db(val)
