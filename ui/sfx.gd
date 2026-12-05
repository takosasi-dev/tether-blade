# 効果音の再生。audio/*.wav を読み、プレイヤーを順繰りに使って重ねて鳴らす。同じ音は同じフレームに 1 回だけ(共通 §4)。
# 知らない名前・読めないファイルは音なしで続ける。音量 0 なら鳴らさない(設定の画面は Phase 3)。
# 写し元: parry-duel の audio/sfx.gd(コミット df8197f)。unlock(Web 用)を外し、同じフレームの重ねを止める形を足した。
extends Node

const NAMES: Array = ["attach", "detach", "whiff", "tier_up", "tier_down", "fall", "cut", "bounce_off", "hurt", "slash", "shot",
	"checkpoint", "course_clear"]
const VOICES := 8  # 1 つのプレイヤーで重ねると pitch_scale が鳴っている音まで動くので、分けて持つ

var dir := "res://audio/"
var volume := 75  # 0〜100
var played := 0  # 再生を始めた回数(テストが読む)

var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _this_frame := {}  # このフレームに鳴らした名前
var _frame := -1


func _ready() -> void:
	for sound_name: String in NAMES:
		var path := dir + sound_name + ".wav"
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream != null:
				_streams[sound_name] = stream
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	set_volume(volume)


# 2 乗で dB に直す(100 → 0 dB、75 → −5 dB、50 → −12 dB)。0 は play が鳴らさない。
func set_volume(percent: int) -> void:
	volume = clampi(percent, 0, 100)
	var db := linear_to_db(pow(volume / 100.0, 2.0)) if volume > 0 else -80.0
	for voice in _voices:
		voice.volume_db = db


func play(sound_name: String, semitones: int = 0) -> void:
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_this_frame.clear()
	if volume <= 0 or not _streams.has(sound_name) or _this_frame.has(sound_name):
		return
	_this_frame[sound_name] = true
	var voice := _voices[_next]
	_next = (_next + 1) % VOICES
	voice.stream = _streams[sound_name]
	voice.pitch_scale = pow(2.0, semitones / 12.0)
	voice.play()
	played += 1
