# 動きの決まりを tick の単位で確かめる(§9.4・§9.5・§10・AC-5・AC-6・AC-7・INV-3)。
# 部屋の json を使わず、床と壁と杭を手で置いた小さな場で見る。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Rng := preload("res://core/rng.gd")
const AnchorPick := preload("res://core/anchor_pick.gd")

const FLOOR_Y := 1000.0


func _course(anchors: Array, solids: Array = [], start := Vector2(400, FLOOR_Y)) -> Dictionary:
	var list: Array = []
	for i in anchors.size():
		list.append({"id": i + 1, "pos": anchors[i]})
	return {"id": "test", "width": 4000.0, "height": 1440.0, "solids": solids, "anchors": list, "start": start}


func _floor() -> Array:
	return [Rect2(-1000, FLOOR_Y, 6000, 200)]


func _inp(over: Dictionary = {}) -> Dictionary:
	var i := {"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false}
	i.merge(over, true)
	return i


func _types(evs: Array) -> Array:
	return evs.map(func(e: Dictionary) -> String: return e["type"])


func _settle(w: World, ticks := 10) -> void:
	for i in ticks:
		w.step(_inp())
	w.events()


func test_stand_and_run() -> bool:
	var w := World.new(_course([], _floor()), 1)
	_settle(w)
	ok(w.mover.grounded, "床に立つ")
	eq(w.mover.box().end.y, FLOOR_Y, "足元が床の上面")
	for i in 120:
		w.step(_inp({"move_x": 1.0}))
	ok(absf(w.mover.vel.x - w.tuning["RUN_SPEED"]) < 0.01, "1 秒走ると RUN_SPEED: %s" % w.mover.vel.x)
	eq(w.snapshot()["player"]["anim"], "run", "走る絵")
	return true


func test_jump_height_depends_on_hold() -> bool:
	var heights: Array = []
	for hold in [4, 200]:
		var w := World.new(_course([], _floor()), 1)
		_settle(w)
		var top := w.mover.pos.y
		for i in 200:
			w.step(_inp({"jump": i < hold}))
			top = minf(top, w.mover.pos.y)
		heights.append(FLOOR_Y - B.PLAYER_H / 2 - top)
		ok(w.mover.grounded, "跳んだ後に床へ戻る")
	ok(heights[1] > heights[0] * 2.0, "長く押すと高い: %s" % [heights])
	var v: float = B.TUNING["JUMP_SPEED"]
	ok(absf(heights[1] - v * v / (2.0 * B.TUNING["G"])) < 12.0, "長押しの高さ ≈ v²/2g: %s" % heights[1])
	return true


func test_attach_whiff_detach() -> bool:
	var a := Vector2(600, 700)
	var w := World.new(_course([a], _floor()), 1)
	_settle(w)
	var up := (a - w.mover.pos).normalized()
	# 狙いの外(真下)で押すと空振り。押し続けた間に狙いを杭へ向けても刺さらない(§10: 押し直しが要る)
	w.step(_inp({"tether": true, "aim_dir": Vector2.DOWN}))
	eq(_types(w.events()), ["whiff"], "空振り")
	for i in 5:
		w.step(_inp({"tether": true, "aim_dir": up}))
	eq(w.events(), [], "押し続けても後から刺さらない")
	ok(w.mover.anchor_id < 0, "刺さっていない")
	w.step(_inp({"aim_dir": up}))
	w.step(_inp({"tether": true, "aim_dir": up}))
	var evs := w.events()
	eq(_types(evs), ["attach"], "押し直すと刺さる")
	eq(evs[0]["anchor"], 1, "杭 1")
	var length: float = w.snapshot()["rope"]["length"]
	ok(absf(length - (a - Vector2(400, FLOOR_Y - B.PLAYER_H / 2)).length()) < 2.0, "糸の長さは刺した時の距離: %s" % length)
	w.step(_inp({"aim_dir": up}))
	eq(_types(w.events()), ["detach"], "離すと外れる")
	ok(not w.snapshot()["rope"]["attached"], "外れた")
	return true


func test_release_keeps_velocity() -> bool:
	var w := World.new(_course([Vector2(400, 400)], [], Vector2(700, 800)), 1)
	w.step(_inp({"tether": true, "aim_dir": (Vector2(400, 400) - w.mover.pos).normalized()}))
	for i in 60:
		w.step(_inp({"tether": true}))
	var before := w.mover.vel
	w.step(_inp())
	var dv := w.mover.vel - before
	ok(dv.distance_to(Vector2(0, w.tuning["G"] * B.DT)) < 0.01, "離した tick は重力だけ変わる: %s" % dv)
	eq(_types(w.events()), ["attach", "detach"], "刺す → 離す")
	return true


func test_rope_constraint_random_10000() -> bool:
	# AC-5・INV-3: でたらめな初速で 1 万 tick。漕ぐ・巻く・伸ばすもでたらめに混ぜる。床と壁のある場でも回す
	var rng := Rng.new(2026)
	var walls := _floor() + [Rect2(150, 300, 40, 500), Rect2(900, 500, 300, 40)]
	for solids: Array in [[], walls]:
		var a := Vector2(600, 450)
		var w := World.new(_course([a], solids, Vector2(600, 900)), 1)
		var worst := 0.0
		var taut_ticks := 0
		var t := 0
		while t < 10000:
			w.mover.pos = a + Vector2(rng.unit() * 400.0 - 200.0, 150.0 + rng.unit() * 250.0)
			w.mover.vel = Vector2(rng.unit() * 5000.0 - 2500.0, rng.unit() * 5000.0 - 2500.0)
			w.mover.anchor_id = -1
			w.mover._prev_tether = false
			if AnchorPick.blocked(w.mover.pos, a, solids) or w.mover.box().intersects(Rect2(-1000, FLOOR_Y, 6000, 200)):
				continue
			w.step(_inp({"tether": true, "aim_dir": (a - w.mover.pos).normalized()}))
			t += 1
			for i in 400:
				if w.mover.anchor_id < 0:
					break
				w.step(_inp({"tether": true, "move_x": rng.unit() * 2.0 - 1.0, "move_y": float(rng.range_int(3) - 1)}))
				t += 1
				if w.mover.anchor_id >= 0:
					var d := w.mover.pos.distance_to(a)
					worst = maxf(worst, d - w.mover.rope_length)
					if d > w.mover.rope_length - 1.0:
						taut_ticks += 1
			w.events()
		ok(worst <= B.ROPE_SLACK_EPS, "糸の長さを超えた: %s px(壁 %d)" % [worst, solids.size()])
		ok(taut_ticks > 2000, "張っている tick が少ない: %d" % taut_ticks)
	return true


func test_pick_nearest_when_same_angle() -> bool:
	# AC-6: 角度が同じで距離の違う 2 本 → 近い方
	var anchors := [{"id": 1, "pos": Vector2(400, 0)}, {"id": 2, "pos": Vector2(200, 0)}]
	eq(AnchorPick.pick(Vector2.ZERO, Vector2.RIGHT, anchors, [], 520, 25), 2, "近い方")
	# 角度が違えば、遠くても角度の小さい方
	anchors = [{"id": 1, "pos": Vector2(400, 0)}, {"id": 2, "pos": Vector2(200, 60)}]
	eq(AnchorPick.pick(Vector2.ZERO, Vector2.RIGHT, anchors, [], 520, 25), 1, "角度の小さい方")
	# 角度も距離も同じなら id の小さい方
	anchors = [{"id": 5, "pos": Vector2(300, 100)}, {"id": 3, "pos": Vector2(300, -100)}]
	eq(AnchorPick.pick(Vector2.ZERO, Vector2.RIGHT, anchors, [], 520, 25), 3, "id の小さい方")
	return true


func test_pick_rejects_wall_range_cone() -> bool:
	var anchors := [{"id": 1, "pos": Vector2(400, 0)}]
	eq(AnchorPick.pick(Vector2.ZERO, Vector2.RIGHT, anchors, [Rect2(190, -50, 20, 100)], 520, 25), -1, "壁の向こうは選ばない")
	eq(AnchorPick.pick(Vector2.ZERO, Vector2.RIGHT, anchors, [Rect2(190, 10, 20, 100)], 520, 25), 1, "壁が線から外れていれば選ぶ")
	eq(AnchorPick.pick(Vector2.ZERO, Vector2.RIGHT, anchors, [], 399, 25), -1, "届かない")
	eq(AnchorPick.pick(Vector2.ZERO, Vector2.RIGHT.rotated(deg_to_rad(26)), anchors, [], 520, 25), -1, "角度の外")
	eq(AnchorPick.pick(Vector2.ZERO, Vector2.RIGHT.rotated(deg_to_rad(24)), anchors, [], 520, 25), 1, "角度の中")
	return true


func test_no_aim_uses_facing_diagonal() -> bool:
	var w := World.new(_course([Vector2(700, 650), Vector2(100, 650)], _floor()), 1)
	_settle(w)
	w.step(_inp({"tether": true}))
	eq(w.mover.anchor_id, 1, "右向きなら右斜め上の杭")
	w = World.new(_course([Vector2(700, 650), Vector2(100, 650)], _floor()), 1)
	_settle(w)
	w.step(_inp({"move_x": -1.0}))
	w.step(_inp({"tether": true}))
	eq(w.mover.anchor_id, 2, "左向きなら左斜め上の杭")
	return true


func test_pump_adds_speed() -> bool:
	var speeds: Array = []
	for pump in [false, true]:
		var a := Vector2(400, 400)
		var w := World.new(_course([a], [], Vector2(400 + 300, 400 + 342)), 1)
		w.step(_inp({"tether": true, "aim_dir": (a - w.mover.pos).normalized()}))
		var top := 0.0
		for i in 1200:
			var mx := signf(w.mover.vel.x) if pump else 0.0
			w.step(_inp({"tether": true, "move_x": mx}))
			top = maxf(top, w.mover.vel.length())
		speeds.append(top)
	ok(speeds[1] > speeds[0] * 1.3, "漕ぐと速くなる: %s" % [speeds])
	return true


func test_reel_in_and_out_limits() -> bool:
	var a := Vector2(400, 400)
	var w := World.new(_course([a], [], Vector2(400, 750)), 1)
	w.step(_inp({"tether": true, "aim_dir": Vector2.UP}))
	for i in 240:
		w.step(_inp({"tether": true, "move_y": -1.0}))
	ok(absf(w.mover.rope_length - w.tuning["ROPE_MIN"]) < 0.01, "巻くと下限で止まる: %s" % w.mover.rope_length)
	ok(w.mover.pos.distance_to(a) <= w.tuning["ROPE_MIN"] + B.ROPE_SLACK_EPS, "体も寄る")
	for i in 600:
		w.step(_inp({"tether": true, "move_y": 1.0}))
	ok(absf(w.mover.rope_length - w.tuning["TETHER_RANGE"]) < 0.01, "伸ばすと刺せる距離で止まる: %s" % w.mover.rope_length)
	return true


func test_tier_up_and_decay() -> bool:
	# AC-7: 空中では速さが落ちても段は下がらない。地面で TIER_DECAY_TICKS を超えると 1 に戻る
	var w := World.new(_course([], _floor(), Vector2(400, 200)), 1)
	w.mover.vel = Vector2(1600, 0)
	w.step(_inp())
	eq(_types(w.events()), ["tier_up"], "段が上がった")
	eq(w.mover.tier, 3, "段 3")
	w.mover.vel = Vector2(100, -100)
	w.step(_inp())
	eq(w.mover.tier, 3, "空中で遅くなっても段 3 のまま")
	while not w.mover.grounded:
		w.step(_inp())
	var decay := int(w.tuning["TIER_DECAY_TICKS"])
	for i in decay - 1:
		w.step(_inp())
	eq(w.mover.tier, 3, "地面で TIER_DECAY_TICKS 以内は下がらない")
	w.step(_inp())
	eq(w.mover.tier, 1, "地面で TIER_DECAY_TICKS を超えると段 1")
	ok("tier_down" in _types(w.events()), "tier_down が出た")
	return true


func test_tier_2_threshold() -> bool:
	var w := World.new(_course([], [], Vector2(400, 200)), 1)
	w.mover.vel = Vector2(w.tuning["TIER_SPEED_2"] + 20.0, 0)
	w.step(_inp())
	eq(w.mover.tier, 2, "段 2")
	return true


func test_no_tunneling_at_max_speed() -> bool:
	var w := World.new(_course([], [Rect2(800, 0, 4, 2000)], Vector2(400, 600)), 1)
	w.mover.vel = Vector2(99999, 0)
	for i in 60:
		w.step(_inp())
	ok(w.mover.box().end.x <= 800.0, "薄い壁を抜けない: %s" % w.mover.pos)
	return true


func test_max_speed_clamp() -> bool:
	var w := World.new(_course([], [], Vector2(400, 200)), 1)
	w.mover.vel = Vector2(9000, 9000)
	w.step(_inp())
	ok(w.mover.vel.length() <= w.tuning["MAX_SPEED"] + 0.01, "上限で切る: %s" % w.mover.vel.length())
	return true


func test_wall_between_cuts_rope() -> bool:
	# 振っている途中に、杭と自分の間に壁が入ったら糸を切る(§10)
	var a := Vector2(600, 400)
	var w := World.new(_course([a], [Rect2(560, 640, 80, 20)], Vector2(900, 700)), 1)
	w.step(_inp({"tether": true, "aim_dir": (a - w.mover.pos).normalized()}))
	eq(w.mover.anchor_id, 1, "刺さった")
	var cut := false
	for i in 240:
		w.step(_inp({"tether": true}))
		if "detach" in _types(w.events()):
			cut = true
			break
	ok(cut, "壁の陰に入って切れた")
	return true


func test_fall_returns_to_start() -> bool:
	var w := World.new(_course([], [], Vector2(400, 1000)), 1)
	var fell := false
	for i in 600:
		w.step(_inp())
		if "fall" in _types(w.events()):
			fell = true
			break
	ok(fell, "部屋の下へ落ちると fall")
	eq(w.mover.box().end.y, 1000.0, "始めの位置に戻る")
	return true


func test_set_tuning_changes_motion() -> bool:
	var w := World.new(_course([], [], Vector2(400, 200)), 1)
	w.set_tuning({"G": 3600.0, "UNKNOWN": 1.0})
	w.step(_inp())
	ok(absf(w.mover.vel.y - 3600.0 * B.DT) < 0.001, "重力が変わった")
	ok(not w.tuning.has("UNKNOWN"), "知らない名前は無視")
	return true
