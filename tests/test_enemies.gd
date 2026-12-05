# 敵 6 種を tick の単位で確かめる(§9.6・D-4〜D-6・FR-9〜FR-13・AC-8): 種類ごとに「この並びでこう動き、こう倒せる」と、
# どの攻撃も予兆が TELEGRAPH_MIN_TICKS 以上あること。床と敵を手で置いた小さな場で見る(部屋の json は使わない)。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Kinds := preload("res://core/enemy_kinds.gd")
const Cut := preload("res://core/cut.gd")

const FLOOR_Y := 1000.0
const STAND_Y := FLOOR_Y - B.PLAYER_H / 2  # 床に立った自分の真ん中の高さ


## foes: [[kind, Vector2(真ん中)], ...]。床は y = FLOOR_Y。地面の敵は ground() で足元を床に合わせる。
func _world(foes: Array, start := Vector2(400, FLOOR_Y), extra := {}) -> World:
	var list: Array = []
	for i in foes.size():
		list.append({"id": i + 1, "kind": foes[i][0], "pos": foes[i][1]})
	var c := {"id": "test", "width": 4000.0, "height": 1440.0, "solids": [Rect2(-1000, FLOOR_Y, 6000, 200)],
		"anchors": [], "enemies": list, "start": start}
	c.merge(extra, true)
	return World.new(c, 1)


func _ground(kind: String, x: float) -> Vector2:
	return Vector2(x, FLOOR_Y - B.ENEMY[kind]["h"] / 2.0)


func _inp(over: Dictionary = {}) -> Dictionary:
	var i := {"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false, "slash": false}
	i.merge(over, true)
	return i


func _types(evs: Array) -> Array:
	return evs.map(func(e: Dictionary) -> String: return e["type"])


## 入力を毎 tick 同じにして n tick 回し、{tick: [出来事の種類]} と全部の出来事を返す。
func _run(w: World, n: int, inp := {}) -> Dictionary:
	var log := {}
	var all: Array = []
	for i in n:
		w.step(_inp(inp))
		var evs := w.events()
		if not evs.is_empty():
			log[w.tick] = _types(evs)
			all.append_array(evs)
	return {"log": log, "all": all}


func _first(log: Dictionary, type: String) -> int:
	for k: int in log:
		if type in log[k]:
			return k
	return -1


## 空中で自分に速さ v を与え、敵へ向けて流す(段は速さで決まる)。
func _fly_into(w: World, v: Vector2, ticks := 60) -> Array:
	var all: Array = []
	for i in ticks:
		if i == 0:
			w.mover.vel = v
		else:
			w.mover.vel.y = 0.0  # 重力で落ちないよう、真横に流し続ける
		w.step(_inp())
		all.append_array(w.events())
	return all


# --- grunt: 歩いて寄り、予兆の後に殴る。段 1 で触れて斬れる・斬るボタンでも斬れる ---

func test_grunt_walks_telegraphs_and_punches() -> bool:
	var w := _world([["grunt", _ground("grunt", 700)]])
	var r := _run(w, 400)
	var tele := _first(r["log"], "telegraph")
	var hurt := _first(r["log"], "hurt")
	ok(tele > 0 and hurt > 0, "予兆の後に殴られた: %s" % [r["log"]])
	ok(hurt - tele >= int(B.TUNING["TELEGRAPH_MIN_TICKS"]), "予兆から当たるまで %d tick" % (hurt - tele))
	ok(w.enemies[0].pos.x < 700.0, "自分の方へ歩いた: %s" % w.enemies[0].pos)
	ok(not w.enemies[0].box().intersects(w.mover.box()), "殴る間合いで止まり、体は触れていない")
	eq(w.hp, int(B.TUNING["PLAYER_HP"]) - 1, "体力が 1 減った")
	return true


func test_grunt_cut_by_touch_at_tier1() -> bool:
	var w := _world([["grunt", _ground("grunt", 520)]])
	var r := _run(w, 60, {"move_x": 1.0})
	var cut: Array = r["all"].filter(func(e: Dictionary) -> bool: return e["type"] == "cut")
	eq(cut.size(), 1, "走って触れると斬れる")
	eq([cut[0]["enemy"], cut[0]["tier"], cut[0]["by"]], [1, 1, "touch"], "段 1 で触れて斬った")
	ok(not "hurt" in _types(r["all"]), "斬ったので殴られない")
	eq(w.cuts, 1, "斬った数")
	return true


func test_grunt_cut_by_slash() -> bool:
	# 体の前の縁から SLASH_REACH の中に居る grunt を、触れずに斬るボタンで斬る。後ろの grunt は斬らない
	var front := 400.0 + B.PLAYER_W / 2 + 40.0 + B.ENEMY["grunt"]["w"] / 2
	var w := _world([["grunt", _ground("grunt", front)], ["grunt", _ground("grunt", 300.0)]])
	_run(w, 2, {"move_x": 1.0})
	w.step(_inp({"slash": true}))
	var evs := w.events()
	ok("slash" in _types(evs), "振った")
	var cut: Array = evs.filter(func(e: Dictionary) -> bool: return e["type"] == "cut")
	eq(cut.map(func(e: Dictionary) -> int: return e["enemy"]), [1], "前の 1 体だけ斬った")
	eq(cut[0]["by"], "slash", "斬るボタンで")
	return true


# --- flyer: 漂う。斬ると速さが FLYER_BOOST 倍(ほかは CUT_SPEED_KEEP 倍) ---

func test_flyer_drifts() -> bool:
	var home := Vector2(900, 600)
	var w := _world([["flyer", home]])
	var seen := {}
	for i in 300:
		w.step(_inp())
		var p: Vector2 = w.enemies[0].pos
		seen[p.round()] = true
		var s := Kinds.params("flyer", B.TUNING)
		ok(absf(p.x - home.x) <= s["amp_x"] + 0.01 and absf(p.y - home.y) <= s["amp_y"] + 0.01, "家のまわりから出ない")
	ok(seen.size() > 50, "動いている")
	return true


func test_flyer_boosts_speed() -> bool:
	var speeds := {}
	for kind in ["flyer", "grunt"]:
		var w := _world([[kind, Vector2(560, 500)]], Vector2(400, 500 + B.PLAYER_H / 2))
		var evs := _fly_into(w, Vector2(600, 0), 2)  # 斬る前に 1 tick 流す
		w.mover.vel = Vector2(600, 0)
		var all: Array = []
		var got := 0.0
		for i in 60:
			var before := w.mover.vel.length()
			w.step(_inp())
			var e := w.events()
			all.append_array(e)
			if "cut" in _types(e):
				got = w.mover.vel.length() / before
				break
			w.mover.vel = Vector2(600, 0)
		ok("cut" in _types(all), "%s を段 1 で斬った" % kind)
		speeds[kind] = got
	ok(absf(speeds["flyer"] - B.TUNING["FLYER_BOOST"]) < 0.02, "flyer は FLYER_BOOST 倍: %s" % speeds["flyer"])
	ok(absf(speeds["grunt"] - B.TUNING["CUT_SPEED_KEEP"]) < 0.02, "ほかは CUT_SPEED_KEEP 倍: %s" % speeds["grunt"])
	return true


# --- guard: 段 1 では跳ね返される(体力は減らない)、段 2 で斬れる(AC-8) ---

func test_guard_bounces_at_tier1_once_and_keeps_hp() -> bool:
	var w := _world([["guard", Vector2(560, 500)]], Vector2(400, 500 + B.PLAYER_H / 2))
	var evs := _fly_into(w, Vector2(B.TUNING["TIER_SPEED_2"] - 100.0, 0), 40)
	eq(_types(evs).count("bounce_off"), 1, "触れ始めの 1 回だけ跳ね返す")
	ok(not "cut" in _types(evs), "段 1 では斬れない")
	eq(w.hp, int(B.TUNING["PLAYER_HP"]), "体力は減らない(D-5)")
	ok(w.enemies[0].alive, "guard は残る")
	return true


func test_guard_bounce_speed() -> bool:
	var w := _world([["guard", Vector2(560, 500)]], Vector2(400, 500 + B.PLAYER_H / 2))
	for i in 60:
		w.mover.vel = Vector2(B.TUNING["TIER_SPEED_2"] - 100.0, 0)
		w.step(_inp())
		if "bounce_off" in _types(w.events()):
			break
	ok(w.mover.vel.x < 0.0, "押し返された: %s" % w.mover.vel)
	var want := maxf((B.TUNING["TIER_SPEED_2"] - 100.0) * B.TUNING["BOUNCE_SPEED_KEEP"], B.TUNING["BOUNCE_MIN_SPEED"])
	ok(absf(w.mover.vel.length() - want) < 25.0, "速さは BOUNCE_SPEED_KEEP 倍(下限 BOUNCE_MIN_SPEED): %s" % w.mover.vel.length())
	return true


func test_guard_cut_at_tier2_not_by_slash() -> bool:
	var w := _world([["guard", Vector2(560, 500)]], Vector2(400, 500 + B.PLAYER_H / 2))
	var evs := _fly_into(w, Vector2(B.TUNING["TIER_SPEED_2"] + 40.0, 0), 40)
	var cut: Array = evs.filter(func(e: Dictionary) -> bool: return e["type"] == "cut")
	eq(cut.size(), 1, "段 2 で触れると斬れる")
	eq(cut[0]["tier"], 2, "段 2")
	ok(not "bounce_off" in _types(evs), "跳ね返されない")
	# 斬るボタンは硬さ 1 だけ(D-6)
	var front := 400.0 + B.PLAYER_W / 2 + 40.0 + B.ENEMY["guard"]["w"] / 2
	w = _world([["guard", _ground("guard", front)]])
	_run(w, 2, {"move_x": 1.0})
	var r := _run(w, 20, {"slash": true})
	ok("slash" in _types(r["all"]) and not "cut" in _types(r["all"]), "斬るボタンでは guard を斬れない")
	return true


# --- gunner: 予兆の後に弾を撃つ。弾は当たると体力 −1、斬るボタンで消える。本体は段 1 で斬れる ---

func test_gunner_shoots_after_telegraph() -> bool:
	var w := _world([["gunner", _ground("gunner", 900)]])
	var r := _run(w, 400)
	var tele := _first(r["log"], "telegraph")
	var shot := _first(r["log"], "shot")
	var hurt := _first(r["log"], "hurt")
	ok(tele > 0 and shot - tele >= int(B.TUNING["TELEGRAPH_MIN_TICKS"]), "予兆から撃つまで %d tick" % (shot - tele))
	ok(hurt > shot, "弾が飛んで当たった")
	var first: Array = r["all"].filter(func(e: Dictionary) -> bool: return e["type"] == "hurt")
	eq(first[0]["hp"], int(B.TUNING["PLAYER_HP"]) - 1, "体力 −1")
	return true


func test_gunner_bullet_cut_by_slash() -> bool:
	var w := _world([["gunner", _ground("gunner", 900)]])
	var r := _run(w, 400)
	var shot := _first(r["log"], "shot")
	# 同じ場をもう一度、弾が近くまで来たら斬るボタンを押す
	w = _world([["gunner", _ground("gunner", 900)]])
	var cut_bullet := false
	for i in 400:
		var near := w.bullets.any(func(b: Dictionary) -> bool: return b["pos"].x < 400.0 + 60.0)
		w.step(_inp({"slash": near, "move_x": 1.0 if i == 0 else 0.0}))
		var t := _types(w.events())
		if "bullet_cut" in t:
			cut_bullet = true
		ok(not "hurt" in t, "斬った弾には当たらない")
		if cut_bullet:
			break
	ok(shot > 0 and cut_bullet, "弾を斬るボタンで消した")
	eq(w.bullets.size(), 0, "弾は残らない")
	return true


func test_gunner_cut_by_touch() -> bool:
	var w := _world([["gunner", _ground("gunner", 520)]])
	var r := _run(w, 60, {"move_x": 1.0})
	ok("cut" in _types(r["all"]), "段 1 で触れて斬れる")
	return true


# --- brute: 段 2 では跳ね返される。予兆の後に突進し、突進の体に当たると体力 −1。段 3 で斬れる ---

func test_brute_bounces_until_tier3() -> bool:
	for v: float in [B.TUNING["TIER_SPEED_2"] + 40.0, B.TUNING["TIER_SPEED_3"] + 40.0]:
		var w := _world([["brute", Vector2(580, 500)]], Vector2(400, 500 + B.PLAYER_H / 2))
		w.enemies[0].state = "rest"  # 突進させずに体だけを見る
		w.enemies[0].timer = 9999
		var evs := _fly_into(w, Vector2(v, 0), 40)
		if w.mover.tier < 3:
			ok("bounce_off" in _types(evs) and w.enemies[0].alive, "段 %d では跳ね返される" % w.mover.tier)
		else:
			ok("cut" in _types(evs) and not w.enemies[0].alive, "段 3 で斬れる")
	return true


func test_brute_charges_after_telegraph() -> bool:
	var w := _world([["brute", _ground("brute", 750)]])
	var r := _run(w, 300)
	var tele := _first(r["log"], "telegraph")
	var hurt := _first(r["log"], "hurt")
	ok(tele > 0 and hurt - tele >= int(B.TUNING["TELEGRAPH_MIN_TICKS"]), "予兆から当たるまで %d tick" % (hurt - tele))
	ok(w.enemies[0].pos.x < 750.0, "自分の方へ突進した: %s" % w.enemies[0].pos)
	ok(w.enemies[0].pos.x >= 750.0 - B.TUNING["BRUTE_PATROL"] - 0.01, "家から patrol より先へは出ない")
	return true


# --- spiker: 杭のそばに浮いて揺れる。予兆の後に棘を出す(円が攻撃)。段 1 では跳ね返され、段 2 で斬れる ---

func test_spiker_spikes_after_telegraph() -> bool:
	var w := _world([["spiker", Vector2(400 + 50, STAND_Y)]])
	var r := _run(w, 400)
	var tele := _first(r["log"], "telegraph")
	var hurt := _first(r["log"], "hurt")
	ok(tele > 0 and hurt - tele >= int(B.TUNING["TELEGRAPH_MIN_TICKS"]), "予兆から当たるまで %d tick" % (hurt - tele))
	ok(not "bounce_off" in _types(r["all"]), "体には触れていない(棘の円だけが届く)")
	return true


func test_spiker_bounce_then_cut() -> bool:
	for v: float in [600.0, B.TUNING["TIER_SPEED_2"] + 40.0]:
		var w := _world([["spiker", Vector2(560, 500)]], Vector2(400, 500 + B.PLAYER_H / 2))
		var evs := _fly_into(w, Vector2(v, 0), 40)
		var want := "bounce_off" if w.mover.tier < 2 else "cut"
		ok(want in _types(evs), "段 %d で %s" % [w.mover.tier, want])
	return true


# --- 全部の攻撃: 予兆は TELEGRAPH_MIN_TICKS 以上(FR-13)。つまみで延ばすと、それにも従う ---

func test_every_attack_telegraphs_at_least_min() -> bool:
	var setups := {
		"grunt": [["grunt", _ground("grunt", 700)]],
		"gunner": [["gunner", _ground("gunner", 900)]],
		"brute": [["brute", _ground("brute", 750)]],
		"spiker": [["spiker", Vector2(450, STAND_Y)]],
	}
	var attackers: Array = B.ENEMY.keys().filter(func(k: String) -> bool: return B.TUNING.has(k.to_upper() + "_TELE"))
	attackers.sort()
	var keys: Array = setups.keys()
	keys.sort()
	eq(keys, attackers, "攻撃する種類を全部見る")
	for min_ticks: float in [B.TUNING["TELEGRAPH_MIN_TICKS"], 150.0]:
		for kind: String in setups:
			var w := _world(setups[kind])
			w.set_tuning({"TELEGRAPH_MIN_TICKS": min_ticks})
			var r := _run(w, 900)
			var tele := _first(r["log"], "telegraph")
			var hurt := _first(r["log"], "hurt")
			ok(tele > 0 and hurt > 0, "%s: 予兆と当たりが出た" % kind)
			ok(hurt - tele >= int(min_ticks), "%s: 予兆から当たるまで %d tick(最短 %d)" % [kind, hurt - tele, int(min_ticks)])
			# 予兆の出来事の長さそのものも最短以上
			for e: Dictionary in r["all"]:
				if e["type"] == "telegraph":
					ok(int(e["ticks"]) >= int(min_ticks), "%s: 予兆の長さ %d" % [kind, e["ticks"]])
	return true
