# 手応えの演出(共通 §4): world.events() を受けて、画面の揺れ(カメラのずれ)と、白く光る敵(斬った・跳ね返された)を持つ。
# 判定はしない(INV-2)。時間は画面の時計(ms)。揺れ 0 ならずれは常に (0, 0)、光を切ったら光る敵を持たない。
# 写し元: knock-chain の ui/fx.gd(コミット acc40f8)。揺れと光の部分だけを写し、出来事の名前をこのゲームの物にした。
extends RefCounted

const B := preload("res://core/balance.gd")

var shake_scale := 1.0  # 0・0.5・1(B.SHAKE_LEVELS)
var flash_on := true
var flashes := {}  # 敵の id → 光り始めた ms
var _shake_at := -100000
var _shake_amp := 0.0


func on_event(e: Dictionary, now: int) -> void:
	match e["type"]:
		"cut":
			_flash(int(e["enemy"]), now)
			_shake(B.SHAKE_CUT_T3 if int(e["tier"]) == 3 else B.SHAKE_CUT, now)
		"bounce_off":
			_flash(int(e["enemy"]), now)
			_shake(B.SHAKE_BOUNCE, now)
		"boss_hit", "boss_down":
			_flash(B.BOSS_ID, now)
			_shake(B.SHAKE_CUT_T3, now)
		"hurt":
			_shake(B.SHAKE_HURT, now)


func _flash(id: int, now: int) -> void:
	if flash_on:
		flashes[id] = now


func _shake(amp: float, now: int) -> void:
	if amp >= _remaining(now):
		_shake_amp = amp
		_shake_at = now


func _remaining(now: int) -> float:
	var t := float(now - _shake_at) / B.SHAKE_MS
	return 0.0 if t >= 1.0 or t < 0.0 else _shake_amp * (1.0 - t)


## カメラのずれ(px)。揺れ 0 なら必ず (0, 0)。
func offset(now: int) -> Vector2:
	if shake_scale <= 0.0:
		return Vector2.ZERO
	var a := _remaining(now) * shake_scale
	if a <= 0.0:
		return Vector2.ZERO
	return Vector2(sin(now * 0.091) * a, cos(now * 0.127) * a).round()


## いま白く光らせる敵の id。光を切っていれば空。
func flash_ids(now: int) -> Array:
	if not flash_on:
		return []
	return flashes.keys().filter(func(id: int) -> bool: return now - int(flashes[id]) < B.FLASH_MS)
