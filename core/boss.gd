# ボス(§9.6 の boss_1・FR-12): 体に杭(動くと杭も動く)と弱点。弱点に段 3 で触れると削れ、足りなければ跳ね返す(D-5)。
# 攻撃は全部 予兆(最短 TELEGRAPH_MIN_TICKS)→ 攻撃 → 休み。形・動き・攻撃の値は balance.gd の BOSS[種類]。乱数は使わない(自分の時計の sin)。
# 自分の位置と速さは mover のメソッドだけで変える(INV-2)。杭は毎 tick 新しい配列で返す(world が固定の杭と合わせて使う)。
extends RefCounted

const B := preload("res://core/balance.gd")
const Kinds := preload("res://core/enemy_kinds.gd")

var kind: String
var home: Vector2  # json の位置(体の真ん中)
var pos: Vector2
var hp: int
var anchor_ids: Array  # 体の杭の id(json。固定の杭と重ならない)
var state := "idle"  # idle(動いて休む)・tele(予兆)・attack・stagger(削られてひるむ)・down(倒れた)
var attack := ""  # 今の攻撃: fan(弾の扇)・beam(弱点から真下への柱)
var timer := 0  # 今の state の残りの tick
var clock := 0.0  # 動きの時計(止まっている間は進めない)
var turn := 0  # 攻撃した回数(fan と beam を交互に)
var aim := Vector2.DOWN  # fan の真ん中の向き(予兆の始めに決める)
var core_shut := 0  # 削った後、弱点が閉じている残りの tick
var touching := false  # 前の tick に弱点と体が重なっていた(跳ね返しを触れ始めの 1 回にする)


## data: course の boss {kind, pos, anchor_ids}。
func _init(data: Dictionary) -> void:
	kind = data["kind"]
	home = data["pos"]
	pos = home
	anchor_ids = data["anchor_ids"]
	hp = int(spec()["hp"])
	timer = int(spec()["first_rest"])


func spec() -> Dictionary:
	return B.BOSS[kind]


func alive() -> bool:
	return state != "down"


## 体の杭 [{id, pos}]。倒れたら無い。
func anchors() -> Array:
	var out: Array = []
	if not alive():
		return out
	var offs: Array = spec()["anchors"]
	for i in offs.size():
		out.append({"id": int(anchor_ids[i]), "pos": pos + Vector2(offs[i][0], offs[i][1])})
	return out


func core_pos() -> Vector2:
	return pos + Vector2(spec()["core"][0], spec()["core"][1])


func core_open() -> bool:
	return alive() and state != "stagger" and core_shut == 0


## 体力が angry_hp 以下なら、速く動いて休みが短い。
func angry() -> bool:
	return hp <= int(spec()["angry_hp"])


static func tele_ticks(c: Dictionary, which: String, t: Dictionary) -> int:
	return maxi(int(c[which + "_tele"]), int(t["TELEGRAPH_MIN_TICKS"]))


## 1 tick 進める。me は自分の当たりの箱。fan の弾は world の bullets へ足す。
func step(me: Rect2, t: Dictionary, bullets: Array, out: Array) -> void:
	if not alive():
		return
	var c := spec()
	core_shut = maxi(0, core_shut - 1)
	if state == "idle" or (state != "stagger" and attack == "fan"):  # 柱の予兆と柱の間・ひるみの間は止まる
		clock += float(c["angry_speed"]) if angry() else 1.0
		pos = home + Vector2(c["amp_x"] * sin(TAU * clock / float(c["period_x"])), c["amp_y"] * sin(TAU * clock / float(c["period_y"])))
	timer -= 1
	if timer > 0:
		return
	match state:
		"idle":
			attack = "fan" if turn % 2 == 0 else "beam"
			turn += 1
			aim = (me.get_center() - core_pos()).normalized()
			_go("tele", tele_ticks(c, attack, t))
			out.append({"type": "telegraph", "enemy": B.BOSS_ID, "ticks": timer, "attack": attack})
		"tele":
			_go("attack", int(c[attack + "_ticks"]))
			if attack == "fan":
				var n: int = c["fan_count"]
				for i in n:
					var a := deg_to_rad(c["fan_spread_deg"]) * (i - (n - 1) / 2.0) / maxf(1.0, (n - 1) / 2.0)
					bullets.append({"pos": core_pos(), "vel": aim.rotated(a) * c["fan_speed"], "life": int(c["fan_life"])})
				out.append({"type": "shot", "enemy": B.BOSS_ID})
		"attack", "stagger":
			attack = ""
			_go("idle", int(c["rest_angry"] if angry() else c["rest"]))


func _go(s: String, ticks: int) -> void:
	state = s
	timer = ticks


## 柱の当たり(弱点から下へ、部屋の下の端まで)。
func beam_rect(height: float) -> Rect2:
	var c := spec()
	var core := core_pos()
	return Rect2(core.x - c["beam_w"] / 2.0, core.y, c["beam_w"], height - core.y)


func attack_hits(me: Rect2, height: float) -> bool:
	return alive() and state == "attack" and attack == "beam" and beam_rect(height).intersects(me)


## 弱点に触れた時。段 3 なら削り(倒れたら down)、足りなければ触れ始めの 1 回だけ跳ね返す。閉じている間は素通り。返すのはヒットストップ。
func touch(mover: RefCounted, t: Dictionary, out: Array) -> int:
	if not core_open():
		touching = false
		return 0
	var me: Rect2 = mover.box()
	var c := spec()
	var now := Kinds._circle_hits(core_pos(), c["core_r"], me)
	var stop := 0
	if now and mover.tier >= int(c["hard"]):
		hp -= 1
		out.append({"type": "boss_hit", "hp": hp, "pos": core_pos(), "dir": mover.vel.normalized()})
		attack = ""
		if hp <= 0:
			_go("down", 0)
			out.append({"type": "boss_down", "pos": pos})
		else:
			_go("stagger", int(c["stagger"]))
			core_shut = int(c["stagger"]) + int(c["core_shut"])
		stop = int(t["HITSTOP_CUT_T3"])
	elif now and not touching:
		mover.bounce(me.get_center() - core_pos(), t)
		out.append({"type": "bounce_off", "enemy": B.BOSS_ID, "pos": core_pos()})
	touching = now
	return stop


func snap() -> Dictionary:
	return {"kind": kind, "pos": pos, "hp": hp, "state": state, "attack": attack, "timer": timer, "aim": aim,
		"core": core_pos(), "core_open": core_open()}
