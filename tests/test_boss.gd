# ボス 1〜4 の試験(§9.6・FR-12・FR-13): bot が実際の入力でどれも倒せる・弱点は段 3 でだけ削れる(足りなければ跳ね返し、体力は減らない)・
# どのボスのどの攻撃も予兆が最短以上・柱と帯は予兆の後にだけ当たる・全方向の弾は斬るボタンで消える・体の杭は体と一緒に動き・回り、
# 刺さったまま糸の長さを守る(INV-3)・倒れたら体の杭の糸は切れる・体力 0 でやり直してもボスの体力は戻らない。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Store := preload("res://core/course_store.gd")
const Boss := preload("res://core/boss.gd")
const Area := preload("res://tests/test_area1.gd")

const IDLE := {"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false}


func _world(area := 1) -> World:
	return World.new(Store.load_course(area, 7)["course"], 1)


func test_bot_defeats_boss_with_real_inputs() -> bool:
	for a in range(1, B.AREAS + 1):
		var r := Area.play(7, a)
		var w: World = r["world"]
		eq(w.state(), "clear", "ボス %d: 倒してゴール" % a)
		eq(Area.types(r["events"], "boss_hit").size(), int(B.BOSS["boss_%d" % a]["hp"]), "ボス %d: 体力の数だけ削った" % a)
		eq(Area.types(r["events"], "boss_down").size(), 1, "ボス %d: 倒れた" % a)
		eq(Area.types(r["events"], "course_clear").size(), 1, "ボス %d: コースが済んだ" % a)
		ok(not w.snapshot()["rope"]["attached"] or not w.mover.anchor_id in w.boss.anchor_ids, "ボス %d: 倒れた後に体の杭に刺さっていない" % a)
	return true


func test_core_needs_tier3() -> bool:
	for a in range(1, B.AREAS + 1):
		_core_needs_tier3(_world(a))
	return true


func _core_needs_tier3(w: World) -> void:
	w.boss.timer = 100000  # 攻撃させない
	for tier in [1, 2, 3]:
		w.mover.pos = w.boss.core_pos()
		w.mover.vel = Vector2.ZERO
		w.mover.tier = tier
		var hp_before: int = w.boss.hp
		w.boss.touching = false
		w.step(IDLE)
		var evs := w.events()
		if tier < 3:
			eq(w.boss.hp, hp_before, "段 %d では削れない" % tier)
			eq(Area.types(evs, "bounce_off").size(), 1, "段 %d では跳ね返される" % tier)
			eq(w.hp, int(B.TUNING["PLAYER_HP"]), "跳ね返されても体力は減らない")
		else:
			eq(w.boss.hp, hp_before - 1, "段 3 で削れる")
			eq(w.boss.state, "stagger", "ひるむ")
			ok(not w.boss.core_open(), "削った後は弱点が閉じる")
	# 閉じている間は触れても何も起きない
	w.mover.pos = w.boss.core_pos()
	w.mover.tier = 3
	var hp_now: int = w.boss.hp
	w.step(IDLE)
	eq(w.boss.hp, hp_now, "閉じている間は削れない")
	eq(Area.types(w.events(), "bounce_off"), [], "閉じている間は跳ね返さない")


func test_every_attack_has_min_telegraph() -> bool:
	# 予兆の最短を種類の値より長くしても、最短が守られる(FR-13)。攻撃の state へ入るまでの tele の長さを数える
	for a in range(1, B.AREAS + 1):
		for min_ticks in [int(B.TUNING["TELEGRAPH_MIN_TICKS"]), 150]:
			_min_telegraph(a, min_ticks)
	return true


func _min_telegraph(a: int, min_ticks: int) -> void:
	var t: Dictionary = B.TUNING.duplicate()
	t["TELEGRAPH_MIN_TICKS"] = float(min_ticks)
	var boss := Boss.new(Store.load_course(a, 7)["course"]["boss"])
	var me := Rect2(1200, 860, 28, 84)
	var tele := 0
	var attacks := {}
	var prev := boss.state
	for i in 6000:
		boss.step(me, t, [], [])
		if boss.state == "tele":
			tele += 1
		if boss.state == "attack" and prev != "attack":
			ok(tele >= min_ticks, "ボス %d の %s の予兆 %d tick(最短 %d)" % [a, boss.attack, tele, min_ticks])
			attacks[boss.attack] = true
			tele = 0
		prev = boss.state
	var want: Array = boss.spec()["attacks"].duplicate()
	var got: Array = attacks.keys()
	want.sort()
	got.sort()
	eq(got, want, "ボス %d の攻撃が全部出た" % a)


func test_beam_hurts_after_telegraph_and_fan_bullets_can_be_slashed() -> bool:
	var w := _world()
	var evs: Array = []
	var beam_tele := -1
	var hurt := -1
	for i in 2400:
		w.mover.pos = Vector2(w.boss.core_pos().x, 960 - B.PLAYER_H / 2)  # 柱の下の床に立たせ続ける
		w.mover.vel = Vector2.ZERO
		w.step(IDLE)
		for e: Dictionary in w.events():
			evs.append(e)
			if e["type"] == "telegraph" and e.get("attack") == "beam" and beam_tele < 0:
				beam_tele = w.tick
			if e["type"] == "hurt" and beam_tele >= 0 and hurt < 0:
				hurt = w.tick
	ok(beam_tele > 0 and hurt > 0, "柱の予兆の後に当たった")
	ok(hurt - beam_tele >= int(B.TUNING["TELEGRAPH_MIN_TICKS"]), "予兆から当たるまで %d tick" % (hurt - beam_tele))
	ok(Area.types(evs, "shot").size() > 0, "扇の弾を撃った")
	# 扇の弾は斬るボタンで消える(弾の決まりは gunner と同じ)
	var w2 := _world()
	w2.bullets = [{"pos": Vector2(460, 900), "vel": Vector2.ZERO, "life": 100}]
	w2.mover.pos = Vector2(400, 960 - B.PLAYER_H / 2)
	w2.mover.facing = 1
	w2.step(IDLE)
	w2.step({"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false, "slash": true})
	ok(Area.types(w2.events(), "bullet_cut").size() == 1, "斬るボタンで弾が消える")
	return true


func test_horn_moves_with_body_and_rope_holds() -> bool:
	var w := _world()
	var horn_id: int = w.boss.anchor_ids[0]
	var horn: Vector2 = w.boss.anchors()[0]["pos"]
	w.mover.pos = horn + Vector2(0, 200)
	w.mover.vel = Vector2.ZERO
	w.step({"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.UP, "jump": false, "tether": true})
	eq(w.mover.anchor_id, horn_id, "体の杭に刺さった")
	var moved := 0.0
	var worst := 0.0
	for i in 2000:
		var mx := signf(w.mover.vel.x) if absf(w.mover.vel.x) > 30.0 else 1.0
		w.step({"move_x": mx, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": true})
		w.events()
		if w.mover.anchor_id != horn_id:
			break
		var now: Vector2 = w.boss.anchors()[0]["pos"]
		moved = maxf(moved, now.distance_to(horn))
		worst = maxf(worst, w.mover.pos.distance_to(now) - w.mover.rope_length)
	ok(moved > 100.0, "体の杭が体と一緒に動いた: %d px" % moved)
	ok(worst <= B.ROPE_SLACK_EPS, "刺さったまま糸の長さを守る(INV-3): 超えた最大 %.3f px" % worst)
	return true


func test_down_cuts_rope_and_removes_horns() -> bool:
	var w := _world()
	w.boss.hp = 1
	w.boss.timer = 100000
	var horn: Vector2 = w.boss.anchors()[0]["pos"]
	w.mover._prev_tether = true  # 刺さったまま押し続けている(押し直しで刺し直さない)
	var core: Vector2 = w.boss.core_pos()
	w.mover.pos = core
	w.mover.vel = Vector2.ZERO
	w.mover.anchor_id = w.boss.anchor_ids[0]
	w.mover.rope_length = core.distance_to(horn)
	w.mover.tier = 3
	w.step({"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": true})
	var evs := w.events()
	eq(Area.types(evs, "boss_down").size(), 1, "倒れた")
	eq(Area.types(evs, "detach").size(), 1, "体の杭の糸が切れた")
	eq(w.mover.anchor_id, -1, "刺さっていない")
	eq(w.snapshot()["anchors"].size(), w.course["anchors"].size(), "体の杭は消えた")
	eq(w.state(), "clear", "倒したらゴール")
	return true


func test_retry_keeps_boss_damage() -> bool:
	var w := _world()
	w.boss.hp = 2
	w.hp = 1
	w.boss.timer = 100000
	w.bullets = [{"pos": w.mover.pos, "vel": Vector2.ZERO, "life": 10}]
	w.step(IDLE)
	ok(Area.types(w.events(), "retry").size() == 1, "体力 0 でやり直し")
	eq(w.boss.hp, 2, "ボスの体力は戻らない")
	return true


## 帯(sweep)は弱点の高さの横一文字: 予兆の後にだけ当たり、上か下にいれば当たらない。全方向の弾(ring)は斬るボタンで消える。
func test_sweep_hurts_after_telegraph_and_ring_bullets_can_be_slashed() -> bool:
	for a in [3, 4]:
		var w := _world(a)
		var tele := -1
		var hurt := -1
		for i in 4000:
			w.mover.pos = Vector2(400, w.boss.core_pos().y)  # 帯の高さに居続ける(部屋の左の端の近く)
			w.mover.vel = Vector2.ZERO
			w.step(IDLE)
			for e: Dictionary in w.events():
				if e["type"] == "telegraph" and e.get("attack") == "sweep" and tele < 0:
					tele = w.tick
				if e["type"] == "hurt" and tele >= 0 and hurt < 0:
					hurt = w.tick
		ok(tele > 0 and hurt > 0, "ボス %d: 帯の予兆の後に当たった" % a)
		ok(hurt - tele >= int(B.TUNING["TELEGRAPH_MIN_TICKS"]), "ボス %d: 予兆から当たるまで %d tick" % [a, hurt - tele])
		var b: Boss = w.boss
		b.state = "attack"
		b.attack = "sweep"
		var room := Rect2(0, 0, w.course["width"], w.course["height"])
		var above := Rect2(Vector2(400, b.core_pos().y - B.BOSS["boss_%d" % a]["sweep_h"] / 2.0 - B.PLAYER_H - 2), Vector2(B.PLAYER_W, B.PLAYER_H))
		ok(not b.attack_hits(above, room), "ボス %d: 帯の上なら当たらない" % a)
	var w2 := _world(2)
	var shots := 0
	for i in 3000:
		w2.step(IDLE)
		shots += Area.types(w2.events(), "shot").size()
		if w2.boss.attack == "ring" and w2.boss.state == "attack":
			break
	ok(shots >= 1 and w2.bullets.size() >= int(B.BOSS["boss_2"]["ring_count"]), "吊り鐘の全方向の弾: %d 発" % w2.bullets.size())
	var w3 := _world(2)
	w3.boss.timer = 100000
	w3.bullets = [{"pos": Vector2(460, 900), "vel": Vector2.ZERO, "life": 100}]
	w3.mover.pos = Vector2(400, 960 - B.PLAYER_H / 2)
	w3.mover.facing = 1
	w3.step(IDLE)
	w3.step({"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false, "slash": true})
	eq(Area.types(w3.events(), "bullet_cut").size(), 1, "全方向の弾も斬るボタンで消える")
	return true


## 歯車の番人は回る: 縁の杭は体の真ん中のまわりを回り、刺さったまま糸の長さを守る(INV-3)。
func test_gear_horns_rotate_and_rope_holds() -> bool:
	var w := _world(3)
	w.boss.timer = 100000
	var horn_id: int = w.boss.anchor_ids[0]
	var start: Vector2 = w.boss.anchors()[0]["pos"] - w.boss.pos
	w.mover.pos = w.boss.anchors()[0]["pos"] + Vector2(0, 150)
	w.mover.vel = Vector2.ZERO
	w.step({"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.UP, "jump": false, "tether": true})
	eq(w.mover.anchor_id, horn_id, "縁の杭に刺さった")
	var worst := 0.0
	for i in 600:
		w.step({"move_x": 1.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": true})
		w.events()
		if w.mover.anchor_id != horn_id:
			break
		worst = maxf(worst, w.mover.pos.distance_to(w.boss.anchors()[0]["pos"]) - w.mover.rope_length)
	var now: Vector2 = w.boss.anchors()[0]["pos"] - w.boss.pos
	ok(absf(start.angle_to(now)) > deg_to_rad(30.0), "縁の杭が回った: %.0f 度" % rad_to_deg(start.angle_to(now)))
	ok(is_equal_approx(now.length(), start.length()), "縁の杭は真ん中から同じ距離")
	ok(worst <= B.ROPE_SLACK_EPS, "刺さったまま糸の長さを守る: 超えた最大 %.3f px" % worst)
	return true
