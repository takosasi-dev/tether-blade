# すれ違いの斬り・跳ね返し(D-4・D-5)と斬るボタン(D-6)の判定(§9.6)。決めるのはここ、速さを変えるのは mover のメソッド(INV-2)。
# 触れて斬れる: 段 ≥ 硬さ。足りなければ触れ始めの 1 回だけ跳ね返す。斬るボタン: 体の前の箱に入った硬さ 1 の敵と弾を斬る。
# 返すのはこの tick のヒットストップ(複数斬っても長い方 1 回、§10)。
extends RefCounted

const B := preload("res://core/balance.gd")
const Kinds := preload("res://core/enemy_kinds.gd")


## 体が触れた敵。斬ったら倒し、足りなければ跳ね返す。
static func touch(mover: RefCounted, enemies: Array, t: Dictionary, out: Array) -> int:
	var me: Rect2 = mover.box()
	var stop := 0
	for e: Kinds.Enemy in enemies:
		if not e.alive:
			continue
		var now := e.box().intersects(me)
		if now and mover.tier >= int(e.spec()["hard"]):
			stop = maxi(stop, _kill(e, mover, t, "touch", out))
		elif now and not e.touching:
			mover.bounce(me.get_center() - e.pos, t)
			out.append({"type": "bounce_off", "enemy": e.id, "pos": e.pos})
		e.touching = now
	return stop


## 斬るボタンの当たり(体の前の縁から SLASH_REACH、高さは体の 1.5 倍)。
static func slash_box(mover: RefCounted, t: Dictionary) -> Rect2:
	var b: Rect2 = mover.box()
	var reach: float = t["SLASH_REACH"]
	var h := b.size.y * 1.5
	var x := b.end.x if mover.facing > 0 else b.position.x - reach
	return Rect2(x, b.get_center().y - h / 2, reach, h)


## 斬るボタンの当たりに入った物を斬る。硬さ 1 の敵だけ(D-6)と、弾。返すのはヒットストップ。
static func slash(mover: RefCounted, enemies: Array, bullets: Array, t: Dictionary, out: Array) -> Dictionary:
	var area := slash_box(mover, t)
	var stop := 0
	for e: Kinds.Enemy in enemies:
		if e.alive and int(e.spec()["hard"]) <= 1 and e.box().intersects(area):
			stop = maxi(stop, _kill(e, mover, t, "slash", out))
	var kept: Array = []
	for b: Dictionary in bullets:
		if Kinds.bullet_hits(b, area, t):
			out.append({"type": "bullet_cut", "pos": b["pos"]})
		else:
			kept.append(b)
	return {"hitstop": stop, "bullets": kept}


static func _kill(e: Kinds.Enemy, mover: RefCounted, t: Dictionary, by: String, out: Array) -> int:
	e.alive = false
	mover.scale_speed(t["FLYER_BOOST"] if e.kind == "flyer" else t["CUT_SPEED_KEEP"], t)
	out.append({"type": "cut", "enemy": e.id, "tier": mover.tier, "by": by, "pos": e.pos, "dir": mover.vel.normalized()})
	return int(t["HITSTOP_CUT_T3"] if mover.tier == 3 else t["HITSTOP_CUT"])
