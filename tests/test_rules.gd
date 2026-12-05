# コースの決まりを tick の単位で確かめる(§9.8・§10・D-11・D-12・FR-9・FR-13〜FR-15・FR-17・INV-1):
# 被弾と無敵・体力 0 で最後のチェックポイントから・ヒットストップ(長い方 1 回・止めの間の押しを貯める)・斬るボタンの間・
# 穴に落ちるとチェックポイントへ・ゴールと評価・ゴールと落下が同じ tick ならゴール・敵の部屋でも同じ入力なら同じ snapshot・
# 敵の部屋で、杭をつなぐ bot がその種類を斬れる(硬さ 2・3 も、杭の下で速さの段が足りる)。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Store := preload("res://core/course_store.gd")
const Grade := preload("res://core/grade.gd")
const Bot := preload("res://tests/bot.gd")

const FLOOR_Y := 1000.0


func _world(foes: Array, extra := {}, start := Vector2(400, FLOOR_Y)) -> World:
	var list: Array = []
	for i in foes.size():
		list.append({"id": i + 1, "kind": foes[i][0], "pos": foes[i][1]})
	var c := {"id": "test", "width": 4000.0, "height": 1440.0, "solids": [Rect2(-1000, FLOOR_Y, 6000, 200)],
		"anchors": [], "enemies": list, "start": start}
	c.merge(extra, true)
	return World.new(c, 1)


func _inp(over: Dictionary = {}) -> Dictionary:
	var i := {"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false, "slash": false}
	i.merge(over, true)
	return i


func _types(evs: Array) -> Array:
	return evs.map(func(e: Dictionary) -> String: return e["type"])


func test_hurt_drops_tier_and_gives_invuln() -> bool:
	# 段 3 で立っている所に grunt が殴る → 体力 −1・段 1・無敵の間はもう当たらない(FR-13)
	var w := _world([["grunt", Vector2(700, FLOOR_Y - 40)]])
	w.mover.tier = 3
	w.mover.ground_ticks = -100000  # 地面で段が戻らないように(被弾で落ちるのを見る)
	var hurts: Array = []
	var saw_tier_down := false
	for i in 600:
		w.step(_inp())
		w.mover.ground_ticks = -100000
		for e: Dictionary in w.events():
			if e["type"] == "hurt":
				hurts.append(w.tick)
				ok(w.mover.tier == 1, "当たると段 1")
			if e["type"] == "tier_down":
				saw_tier_down = true
	ok(hurts.size() >= 2 and saw_tier_down, "2 回以上殴られ、段が落ちた: %s" % [hurts])
	ok(hurts[1] - hurts[0] >= int(B.TUNING["HURT_INVULN_TICKS"]), "無敵の間は当たらない: %s" % [hurts])
	return true


func test_hp_zero_retries_from_last_checkpoint() -> bool:
	# FR-14: 体力 0 で、最後に通ったチェックポイントから(体力は満タン)
	var w := _world([["grunt", Vector2(1300, FLOOR_Y - 40)]], {"checkpoints": [Vector2(400, FLOOR_Y), Vector2(1000, FLOOR_Y)]})
	w.set_tuning({"PLAYER_HP": 1.0})
	w.hp = 1
	var evs: Array = []
	for i in 600:
		w.step(_inp({"move_x": 1.0} if w.mover.pos.x < 1300.0 and w.checkpoint == 0 else {}))
		evs.append_array(w.events())
		if "retry" in _types(evs):
			break
	var t := _types(evs)
	ok("checkpoint" in t and "hurt" in t and "retry" in t, "チェックポイント → 当たる → やり直し: %s" % [t])
	eq(w.mover.box().end.y, FLOOR_Y, "足元が床")
	ok(absf(w.mover.pos.x - 1000.0) < 0.01, "最後のチェックポイントから: %s" % w.mover.pos)
	eq(w.hp, 1, "体力は満タン")
	return true


func test_hitstop_freezes_and_longest_once() -> bool:
	# 段 1 で 1 体: HITSTOP_CUT。段 3 で同じ tick に 2 体: HITSTOP_CUT_T3 を 1 回(§10)
	for case in [[1, 600.0, B.TUNING["HITSTOP_CUT"]], [2, B.TUNING["TIER_SPEED_3"] + 50.0, B.TUNING["HITSTOP_CUT_T3"]]]:
		var foes: Array = [["grunt", Vector2(520, 500)]]
		if case[0] == 2:
			foes.append(["grunt", Vector2(520, 500)])
		var w := _world(foes, {}, Vector2(400, 500 + B.PLAYER_H / 2))
		for e: Variant in w.enemies:
			e.state = "rest"
			e.timer = 9999
		var cut_tick := -1
		for i in 60:
			if cut_tick < 0:
				w.mover.vel = Vector2(case[1], 0)
			w.step(_inp())
			var t := _types(w.events())
			if "cut" in t and cut_tick < 0:
				cut_tick = w.tick
				eq(t.count("cut"), case[0], "同じ tick に %d 体斬った" % case[0])
				eq(w.hitstop_left, int(case[2]), "止めは長い方 1 回")
				var p := w.mover.pos
				for k in int(case[2]):
					w.step(_inp())
					ok(w.mover.pos == p, "止めの間は動かない")
				w.step(_inp())
				ok(w.mover.pos != p, "止めが明けたら動く")
				break
		ok(cut_tick > 0, "斬った")
	return true


func test_hitstop_keeps_presses() -> bool:
	# 止めの間に押して離した「刺す」は、止めが明けた tick に押したことになる(共通 §4)
	var a := Vector2(700, 200)
	var w := _world([["grunt", Vector2(520, 500)]], {"anchors": [{"id": 1, "pos": a}]}, Vector2(400, 500 + B.PLAYER_H / 2))
	w.enemies[0].state = "rest"
	w.enemies[0].timer = 9999
	for i in 60:
		w.mover.vel = Vector2(600, 0)
		w.step(_inp({"aim_dir": (a - w.mover.pos).normalized()}))
		if "cut" in _types(w.events()):
			break
	ok(w.hitstop_left > 1, "止めに入った")
	w.step(_inp({"tether": true, "aim_dir": (a - w.mover.pos).normalized()}))
	w.step(_inp({"aim_dir": (a - w.mover.pos).normalized()}))
	eq(w.mover.anchor_id, -1, "止めの間は刺さらない")
	while w.hitstop_left > 0:
		w.step(_inp({"aim_dir": (a - w.mover.pos).normalized()}))
	w.step(_inp({"aim_dir": (a - w.mover.pos).normalized()}))
	ok("attach" in _types(w.events()), "止めが明けた tick に刺さった")
	return true


func test_slash_cooldown() -> bool:
	var w := _world([])
	var slashes := 0
	for i in int(B.TUNING["SLASH_COOLDOWN_TICKS"]):
		w.step(_inp({"slash": i % 2 == 0}))
		slashes += _types(w.events()).count("slash")
	eq(slashes, 1, "間の中で押し直しても 1 回")
	for i in 4:
		w.step(_inp({"slash": i % 2 == 0}))
		slashes += _types(w.events()).count("slash")
	eq(slashes, 2, "間が過ぎたらまた振れる")
	return true


func test_pit_returns_to_checkpoint_keeps_hp() -> bool:
	# D-11・FR-15: 穴に落ちると、穴の手前のチェックポイントへ。体力は減らない
	var solids := [Rect2(-1000, FLOOR_Y, 2000, 200), Rect2(1200, FLOOR_Y, 2000, 200)]
	var w := _world([], {"solids": solids, "pits": [Rect2(1000, FLOOR_Y + 40, 200, 100)],
		"checkpoints": [Vector2(400, FLOOR_Y), Vector2(800, FLOOR_Y)]})
	var evs: Array = []
	for i in 600:
		w.step(_inp({"move_x": 1.0}))
		evs.append_array(w.events())
		if "fall" in _types(evs):
			break
	eq(_types(evs), ["checkpoint", "fall"], "チェックポイントを通り、穴に落ちた")
	ok(absf(w.mover.pos.x - 800.0) < 0.01 and w.mover.box().end.y == FLOOR_Y, "穴の手前のチェックポイントに戻った: %s" % w.mover.pos)
	eq(w.hp, int(B.TUNING["PLAYER_HP"]), "体力は減らない")
	return true


func test_goal_grades() -> bool:
	eq(Grade.grade(100, 5, {"s_ticks": 100, "a_ticks": 200, "s_cuts": 5}), "S", "時間内で斬った数も足りる")
	eq(Grade.grade(100, 4, {"s_ticks": 100, "a_ticks": 200, "s_cuts": 5}), "A", "斬った数が足りなければ A")
	eq(Grade.grade(200, 9, {"s_ticks": 100, "a_ticks": 200, "s_cuts": 5}), "A", "a_ticks 以内")
	eq(Grade.grade(201, 9, {"s_ticks": 100, "a_ticks": 200, "s_cuts": 5}), "B", "ゴールすれば B")
	var w := _world([], {"goal": Vector2(700, FLOOR_Y), "grade": {"s_ticks": 99999, "a_ticks": 99999, "s_cuts": 0}})
	var evs: Array = []
	for i in 600:
		w.step(_inp({"move_x": 1.0}))
		evs.append_array(w.events())
	var clear: Array = evs.filter(func(e: Dictionary) -> bool: return e["type"] == "course_clear")
	eq(clear.size(), 1, "ゴールで course_clear が 1 回")
	eq(clear[0]["grade"], "S", "評価")
	ok(clear[0]["ground_ticks"] > 0 and clear[0]["ticks"] == w.result["ticks"], "地面の時間と時間を出す")
	eq(w.state(), "clear", "ゴールの後は進まない")
	return true


func test_goal_wins_over_fall_same_tick() -> bool:
	# §10: 落下とゴールが同じ tick ならゴール
	var w := _world([], {"solids": [], "pits": [Rect2(300, 900, 200, 200)], "goal": Vector2(400, FLOOR_Y + 50)}, Vector2(400, FLOOR_Y))
	w.step(_inp())
	var t := _types(w.events())
	ok("course_clear" in t and not "fall" in t, "ゴールが先: %s" % [t])
	return true


func test_same_inputs_same_snapshots_with_enemies() -> bool:
	# INV-1: 敵の部屋で、bot の入力の列を 2 回流すと毎 tick の snapshot と出来事が同じ
	for n in [Store.TUNING_ROOMS + 1, Store.TUNING_ROOMS + 4, Store.TUNING_ROOMS + 5]:
		var c := Store.load_room(n)
		var w := World.new(c, 7)
		var bot := Bot.new(c)
		var inputs: Array = []
		for i in 2400:
			var inp := bot.input_for(w.snapshot(), w.tuning)
			inp["slash"] = i % 50 == 0
			inputs.append(inp)
			w.step(inp)
			w.events()
		var runs: Array = []
		for k in 2:
			var v := World.new(Store.load_room(n), 7)
			var trace: Array = []
			for inp: Dictionary in inputs:
				v.step(inp)
				trace.append([v.snapshot(), v.events()])
			runs.append(trace)
		ok(runs[0] == runs[1], "部屋 %d: 2 回の流しで違う" % n)
		eq(runs[0][-1][0], w.snapshot(), "部屋 %d: 最後の snapshot が同じ" % n)
	return true


func test_bot_cuts_each_kind_in_its_room() -> bool:
	# 敵の部屋の「杭 4 本の下の敵」を、杭をつなぐ bot が斬れる。平らな所の 1 体の先(x=1300)から始める
	for n in range(Store.TUNING_ROOMS + 1, Store.ROOMS.size() + 1):
		var c := Store.load_room(n)
		var w := World.new(c, 1)
		w.mover.reset_at(Vector2(1300, 1320))
		var bot := Bot.new(c)
		var kind: String = c["enemies"][0]["kind"]
		var tiers: Array = []
		for i in 2400:
			w.step(bot.input_for(w.snapshot(), w.tuning))
			for e: Dictionary in w.events():
				if e["type"] == "cut" and e["by"] == "touch":
					tiers.append(e["tier"])
		ok(not tiers.is_empty(), "部屋 %d(%s): 杭をつなぐ bot が斬れた" % [n, kind])
		ok(tiers.all(func(t: int) -> bool: return t >= int(B.ENEMY[kind]["hard"])), "部屋 %d: 段 %s ≥ 硬さ" % [n, tiers])
	return true
