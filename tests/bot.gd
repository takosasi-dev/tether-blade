# 部屋を自動で遊ぶ bot(テスト用)。snapshot を見て入力を返す: 右へ走って跳び、次の杭に刺し、速さの向きに漕ぎ、
# 次の杭が届く所で離して刺し直す。最後の杭では前上へ振り上がった所で離す。reel を真にすると、振りの下の方で巻いて高さを稼ぐ。
# 人の手の代わりの決まりで、手触りの良し悪しは見ない(それは依頼者の調整の会)。
extends RefCounted

var reel := false
var pump := true  # 偽なら刺さっている間は漕がない(部屋 4 の試験で、巻くだけで届くかを見る)
var release_up := 0.45  # 最後の杭: 杭からこの割合(糸の長さに対して)より上へ振り上がったら離す
var _order: Array = []  # 杭を x の順に
var _next := 0  # 次に刺す杭(_order の番号)
var _prev_tether := false


func _init(course: Dictionary) -> void:
	_order = course["anchors"].duplicate()
	_order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].x < b["pos"].x)


func input_for(s: Dictionary, t: Dictionary) -> Dictionary:
	var p: Dictionary = s["player"]
	var pos: Vector2 = p["pos"]
	var vel: Vector2 = p["vel"]
	var inp := {"move_x": 1.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false}
	if s["rope"]["attached"]:
		var cur: Vector2 = _order[_next - 1]["pos"]
		var length: float = s["rope"]["length"]
		inp["move_x"] = (signf(vel.x) if absf(vel.x) > 30.0 else 1.0) if pump else 0.0
		if reel and pos.y > cur.y + 0.7 * length and length > t["ROPE_MIN"] + 10.0:
			inp["move_y"] = -1.0
		# 前上へ振り上がったら離して飛ぶ。次の杭が届く所に来ていれば、そこで離して刺し直す
		var hold := not (vel.x > 0.0 and vel.y < 0.0 and pos.y < cur.y + release_up * length)
		if _next < _order.size():
			var nxt: Vector2 = _order[_next]["pos"]
			inp["aim_dir"] = (nxt - pos).normalized()
			if vel.x > 0.0 and pos.distance_to(nxt) <= t["TETHER_RANGE"] * 0.95 and pos.x > cur.x:
				hold = false
		inp["tether"] = hold
	elif _next < _order.size():
		var target: Dictionary = _order[_next]
		inp["aim_dir"] = (target["pos"] - pos).normalized()
		if p["grounded"]:
			inp["jump"] = target["pos"].x - pos.x < 380.0
		else:
			inp["jump"] = vel.y < 0.0
			if s["aim_target"] == target["id"] and not _prev_tether:
				inp["tether"] = true
				_next += 1
	_prev_tether = inp["tether"]
	return inp
