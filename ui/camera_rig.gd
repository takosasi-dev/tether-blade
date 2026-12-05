# カメラの寄り引き(D-8・FR-16)の計算。ノードを使わないので、テストが bot を走らせて毎フレームの倍率を見られる(AC-10)。
# 進む向きの先を映し(速さの上限で画面の幅の CAMERA_LOOKAHEAD)、速さに応じて CAMERA_ZOOM_MIN まで引く。
# 引きの強さ CAMERA_ZOOM_STRENGTH が 0 なら倍率はいつも 1(INV-6)。core の速さを見るだけで、位置は決めない(§0)。
extends RefCounted

const B := preload("res://core/balance.gd")

var center := Vector2.ZERO  # カメラが映す真ん中(px)
var zoom := 1.0  # 1 で等倍、小さいほど引く


func snap_to(snap: Dictionary, t: Dictionary, view: Vector2) -> void:
	center = target_center(snap, t, view)
	zoom = target_zoom(snap, t)


## dt 秒ぶん狙いへ寄せる。
func update(snap: Dictionary, t: Dictionary, view: Vector2, dt: float) -> void:
	var k := 1.0 - exp(-B.CAMERA_SMOOTH * dt)
	center = center.lerp(target_center(snap, t, view), k)
	if t["CAMERA_ZOOM_STRENGTH"] <= 0.0:
		zoom = 1.0  # 遊んでいる途中で 0 にしても、その場で 1(INV-6)
	else:
		zoom += (target_zoom(snap, t) - zoom) * k


static func target_zoom(snap: Dictionary, t: Dictionary) -> float:
	var strength := clampf(t["CAMERA_ZOOM_STRENGTH"], 0.0, 1.0)
	if strength <= 0.0:
		return 1.0
	var speed: float = snap["player"]["vel"].length()
	var u := clampf((speed - t["RUN_SPEED"]) / maxf(1.0, t["MAX_SPEED"] - t["RUN_SPEED"]), 0.0, 1.0)
	return lerpf(1.0, t["CAMERA_ZOOM_MIN"], u * strength)


static func target_center(snap: Dictionary, t: Dictionary, view: Vector2) -> Vector2:
	var vel: Vector2 = snap["player"]["vel"]
	var ahead: Vector2 = vel / maxf(1.0, t["MAX_SPEED"]) * t["CAMERA_LOOKAHEAD"]
	return snap["player"]["pos"] + Vector2(ahead.x * view.x, ahead.y * view.y * 0.5)
