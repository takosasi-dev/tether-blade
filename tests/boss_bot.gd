# ボスのコースを自動で遊ぶ bot(テストと --smoke 用)。snapshot を見て入力を返す。人の手の代わりの決まりで、上手さは見ない。
# 段 3 でない間: 近い固定の杭の下へ走って跳んで刺し、振れる向きに漕いで段 3 まで速くする。
# 段 3 の間: 届くボスの体の杭に刺し直し、糸を「体の杭から弱点まで」の長さに巻いて/伸ばして漕ぎ、振りで弱点を通る。
extends RefCounted

const B := preload("res://core/balance.gd")

var fixed: Array = []  # 固定の杭 [{id, pos}]
var boss_ids: Array = []
var _prev_tether := false
var _want := -1  # 刺そうとしている杭


func _init(course: Dictionary) -> void:
	fixed = course["anchors"]
	boss_ids = course["boss"]["anchor_ids"]


func input_for(s: Dictionary, t: Dictionary) -> Dictionary:
	var p: Dictionary = s["player"]
	var pos: Vector2 = p["pos"]
	var vel: Vector2 = p["vel"]
	var inp := {"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false}
	var rope: Dictionary = s["rope"]
	var bs: Variant = s["boss"]
	var pump := signf(vel.x) if absf(vel.x) > 30.0 else 1.0
	if rope["attached"]:
		var on_boss: bool = rope["anchor_id"] in boss_ids
		inp["tether"] = true
		inp["move_x"] = pump
		if on_boss and bs != null:
			var horn := _pos(s, rope["anchor_id"])
			var want: float = horn.distance_to(bs["core"])
			if rope["length"] > want + 4.0:
				inp["move_y"] = -1.0
			elif rope["length"] < want - 4.0:
				inp["move_y"] = 1.0
			else:
				inp["move_y"] = 0.0
		elif p["tier"] >= 3 and bs != null:
			# 届くボスの杭へ刺し直す: 離した次の tick に押す
			var best := -1
			for id: int in boss_ids:
				var hp_ := _pos(s, id)
				if hp_ != Vector2.INF and pos.distance_to(hp_) < t["TETHER_RANGE"] * 0.9:
					best = id
			if best >= 0:
				_want = best
				inp["tether"] = false
	else:
		var target := _want
		if target < 0 or _pos(s, target) == Vector2.INF:
			target = _nearest_fixed(pos)
		var tp := _pos(s, target)
		inp["aim_dir"] = (tp - pos).normalized()
		if p["grounded"]:
			inp["move_x"] = clampf((tp.x - pos.x) / 60.0, -1.0, 1.0)
			inp["jump"] = absf(tp.x - pos.x) < 80.0
		else:
			inp["jump"] = vel.y < 0.0
			if s["aim_target"] == target and not _prev_tether:
				inp["tether"] = true
				_want = -1
	_prev_tether = inp["tether"]
	return inp


func _nearest_fixed(pos: Vector2) -> int:
	var best := -1
	var d := INF
	for a: Dictionary in fixed:
		var dd: float = absf(a["pos"].x - pos.x)
		if dd < d:
			d = dd
			best = a["id"]
	return best


static func _pos(s: Dictionary, id: int) -> Vector2:
	for a: Dictionary in s["anchors"]:
		if a["id"] == id:
			return a["pos"]
	return Vector2.INF
