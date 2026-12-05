# 敵 6 種の動き(§9.6): 1 tick ぶん動かし、予兆 → 攻撃 → 休みを進め、攻撃が自分の当たりの箱に重なるかを答える。
# 斬れる・跳ね返すの判定は cut.gd、体力は world.gd。形は balance.gd の ENEMY、動きの値は調整値の <種類>_<値>(params が小文字の名前で返す)。
# 乱数は使わない(漂う・揺れるは tick の sin)。弾は {pos, vel, life} の辞書で、world が持つ配列へ足す。
extends RefCounted

const B := preload("res://core/balance.gd")


class Enemy:
	var id: int
	var kind: String
	var home: Vector2  # json の位置(当たりの箱の真ん中)
	var pos: Vector2
	var alive := true
	var state := "idle"  # idle・tele(予兆)・attack・rest
	var timer := 0  # 今の state の残りの tick
	var dir := 1  # 向き(grunt・gunner・brute)
	var aim := Vector2.RIGHT  # gunner が撃つ向き(予兆の始めに決める)
	var touching := false  # 前の tick に自分と体が重なっていた(跳ね返しを触れ始めの 1 回にする)
	var still := false  # 動かず攻撃しない(コースの json の "still"。§1 の区間 3)

	func spec() -> Dictionary:
		return B.ENEMY[kind]

	func box() -> Rect2:
		var s := spec()
		return Rect2(pos - Vector2(s["w"], s["h"]) / 2, Vector2(s["w"], s["h"]))


## 種類の形(hard・w・h)と、調整値 t の <種類>_<値> を、小文字の名前の 1 つの辞書にする(GRUNT_SPEED → speed)。
static func params(kind: String, t: Dictionary) -> Dictionary:
	var s: Dictionary = B.ENEMY[kind].duplicate()
	var prefix := kind.to_upper() + "_"
	for key: String in t:
		if key.begins_with(prefix):
			s[key.trim_prefix(prefix).to_lower()] = t[key]
	return s


static func make(id: int, kind: String, pos: Vector2, t: Dictionary, still := false) -> Enemy:
	var e := Enemy.new()
	e.still = still
	e.id = id
	e.kind = kind
	e.home = pos
	e.pos = pos
	if kind == "spiker":
		e.timer = int(t["SPIKER_IDLE"])
	return e


static func tele_ticks(e: Enemy, t: Dictionary) -> int:
	return maxi(int(t.get(e.kind.to_upper() + "_TELE", 0.0)), int(t["TELEGRAPH_MIN_TICKS"]))


## 1 tick 進める。me は自分の当たりの箱。予兆を始めたら out に telegraph を足す(画面と試験が見る)。
static func step(e: Enemy, me: Rect2, t: Dictionary, tick: int, bullets: Array, out: Array) -> void:
	if e.still:
		return
	var s := params(e.kind, t)
	var to_me := me.get_center() - e.pos
	match e.kind:
		"flyer":
			e.pos = e.home + Vector2(s["amp_x"] * sin(TAU * tick / float(s["period_x"])),
				s["amp_y"] * sin(TAU * tick / float(s["period_y"])))
		"spiker":
			e.pos = e.home + Vector2(0, s["bob"] * sin(TAU * tick / float(s["bob_period"])))
			e.timer -= 1
			if e.timer <= 0:
				_next(e, {"idle": ["tele", tele_ticks(e, t)], "tele": ["attack", s["spike"]], "attack": ["idle", s["idle"]]}, out)
		"grunt":
			if e.state == "idle":
				if absf(to_me.x) <= s["sight"] and absf(to_me.y) <= s["h"]:
					e.dir = 1 if to_me.x >= 0.0 else -1
					if punch_box(e, t).intersects(me):
						_start(e, "tele", tele_ticks(e, t), out)
					else:
						var x: float = e.pos.x + e.dir * s["speed"] * B.DT
						e.pos.x = clampf(x, e.home.x - s["patrol"], e.home.x + s["patrol"])
			else:
				e.timer -= 1
				if e.timer <= 0:
					_next(e, {"tele": ["attack", s["attack"]], "attack": ["rest", s["rest"]], "rest": ["idle", 0]}, out)
		"gunner":
			if e.state == "idle":
				if to_me.length() <= s["range"]:
					e.dir = 1 if to_me.x >= 0.0 else -1
					e.aim = to_me.normalized()
					_start(e, "tele", tele_ticks(e, t), out)
			else:
				e.timer -= 1
				if e.timer <= 0:
					if e.state == "tele":
						bullets.append({"pos": e.pos, "vel": e.aim * s["bullet_speed"], "life": int(s["bullet_life"])})
						out.append({"type": "shot", "enemy": e.id})
						_start(e, "rest", s["rest"], out)
					else:
						_start(e, "idle", 0, out)
		"brute":
			if e.state == "idle":
				if absf(to_me.x) <= s["sight"] and absf(to_me.y) <= s["h"]:
					e.dir = 1 if to_me.x >= 0.0 else -1
					_start(e, "tele", tele_ticks(e, t), out)
			else:
				if e.state == "attack":
					var x: float = e.pos.x + e.dir * s["charge_speed"] * B.DT
					var held := clampf(x, e.home.x - s["patrol"], e.home.x + s["patrol"])
					e.pos.x = held
					if held != x:
						e.timer = 1  # 家から patrol の端に着いたら突進をやめる(pos は 32 bit なので、比べるのは clamp の前後)
				e.timer -= 1
				if e.timer <= 0:
					_next(e, {"tele": ["attack", s["charge"]], "attack": ["rest", s["rest"]], "rest": ["idle", 0]}, out)


## 今の攻撃が自分の当たりの箱に重なるか。
static func attack_hits(e: Enemy, me: Rect2, t: Dictionary) -> bool:
	if not e.alive or e.state != "attack":
		return false
	match e.kind:
		"grunt":
			return punch_box(e, t).intersects(me)
		"brute":
			return e.box().intersects(me)
		"spiker":
			return _circle_hits(e.pos, t["SPIKER_SPIKE_R"], me)
	return false


## grunt の拳の箱: 体の前の縁から punch の幅、高さは体と同じ。
static func punch_box(e: Enemy, t: Dictionary) -> Rect2:
	var b := e.box()
	var w: float = t["GRUNT_PUNCH"]
	return Rect2(b.end.x if e.dir > 0 else b.position.x - w, b.position.y, w, b.size.y)


## 弾を 1 tick 進める。壁に当たった・時間が切れた・部屋の外へ出た弾を除く。
static func step_bullets(bullets: Array, solids: Array, bounds: Rect2) -> Array:
	var kept: Array = []
	for b: Dictionary in bullets:
		b["pos"] += b["vel"] * B.DT
		b["life"] -= 1
		if b["life"] <= 0 or not bounds.has_point(b["pos"]) or solids.any(func(r: Rect2) -> bool: return r.has_point(b["pos"])):
			continue
		kept.append(b)
	return kept


static func bullet_hits(b: Dictionary, me: Rect2, t: Dictionary) -> bool:
	return _circle_hits(b["pos"], t["GUNNER_BULLET_R"], me)


static func _circle_hits(c: Vector2, r: float, box: Rect2) -> bool:
	var nearest := Vector2(clampf(c.x, box.position.x, box.end.x), clampf(c.y, box.position.y, box.end.y))
	return nearest.distance_to(c) <= r


static func _start(e: Enemy, state: String, ticks: int, out: Array) -> void:
	e.state = state
	e.timer = ticks
	if state == "tele":
		out.append({"type": "telegraph", "enemy": e.id, "ticks": ticks})


static func _next(e: Enemy, table: Dictionary, out: Array) -> void:
	var nxt: Array = table[e.state]
	_start(e, nxt[0], int(nxt[1]), out)
