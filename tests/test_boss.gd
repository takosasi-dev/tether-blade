# ボス 1「浮き砦」の試験(§9.6・FR-12・FR-13): bot が実際の入力で倒せる・弱点は段 3 でだけ削れる(足りなければ跳ね返し、体力は減らない)・
# どの攻撃も予兆が最短以上・体の杭は体と一緒に動き、刺さったまま糸の長さを守る(INV-3)・倒れたら体の杭の糸は切れる・
# 体力 0 でやり直してもボスの体力は戻らない。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Store := preload("res://core/course_store.gd")
const Boss := preload("res://core/boss.gd")
const Area := preload("res://tests/test_area1.gd")

const IDLE := {"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false}


func _world() -> World:
	return World.new(Store.load_course(1, 7)["course"], 1)


func test_bot_defeats_boss_with_real_inputs() -> bool:
	var r := Area.play(7)
	var w: World = r["world"]
	eq(w.state(), "clear", "倒してゴール")
	eq(Area.types(r["events"], "boss_hit").size(), int(B.BOSS["boss_1"]["hp"]), "体力の数だけ削った")
	eq(Area.types(r["events"], "boss_down").size(), 1, "倒れた")
	eq(Area.types(r["events"], "course_clear").size(), 1, "コースが済んだ")
	ok(Area.types(r["events"], "boss_hit").all(func(e: Dictionary) -> bool: return true), "")
	ok(not w.snapshot()["rope"]["attached"] or not w.mover.anchor_id in w.boss.anchor_ids, "倒れた後に体の杭に刺さっていない")
	return true


func test_core_needs_tier3() -> bool:
	var w := _world()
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
	return true


func test_every_attack_has_min_telegraph() -> bool:
	# 予兆の最短を種類の値より長くしても、最短が守られる(FR-13)。攻撃の state へ入るまでの tele の長さを数える
	for min_ticks in [int(B.TUNING["TELEGRAPH_MIN_TICKS"]), 150]:
		var t: Dictionary = B.TUNING.duplicate()
		t["TELEGRAPH_MIN_TICKS"] = float(min_ticks)
		var boss := Boss.new(Store.load_course(1, 7)["course"]["boss"])
		var me := Rect2(1200, 860, 28, 84)
		var tele := 0
		var attacks := {}
		var prev := boss.state
		for i in 6000:
			boss.step(me, t, [], [])
			if boss.state == "tele":
				tele += 1
			if boss.state == "attack" and prev != "attack":
				ok(tele >= min_ticks, "%s の予兆 %d tick(最短 %d)" % [boss.attack, tele, min_ticks])
				attacks[boss.attack] = true
				tele = 0
			prev = boss.state
		eq(attacks.keys().size(), 2, "fan と beam の両方が出た")
	return true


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
