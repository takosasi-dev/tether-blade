# 部屋を通しで遊ぶ試験: 同じ入力の列なら同じ snapshot(INV-1・AC-4)、bot が既定の値で 5 部屋とも抜ける、
# 部屋 5(穴の上の杭 3 本、R-2 の区間)を地面に降りずに渡れる、--smoke と同じ入力の列で流しごとの出来事が出る。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Store := preload("res://core/course_store.gd")
const Bot := preload("res://tests/bot.gd")
const SmokePlay := preload("res://ui/smoke_play.gd")

const MAX_TICKS := 3000


## bot で部屋を遊ぶ。{world, inputs, attached: [杭の id], ground_ticks_after_first_attach}
func _play(n: int, reel := false) -> Dictionary:
	var c := Store.load_room(n)
	var w := World.new(c, 7)
	var bot := Bot.new(c)
	bot.reel = reel
	var inputs: Array = []
	var attached: Array = []
	var ground_mid := 0
	var ground_free := 0  # 最初に刺してから最後の杭に刺すまでに、糸が外れていて地面にいた tick(歩いて届いたら増える)
	var tier3 := 0
	var last_x: float = c["anchors"].map(func(a: Dictionary) -> float: return a["pos"].x).max()
	for i in MAX_TICKS:
		var inp := bot.input_for(w.snapshot(), w.tuning)
		inputs.append(inp)
		w.step(inp)
		for e: Dictionary in w.events():
			if e["type"] == "attach":
				attached.append(e["anchor"])
		if not attached.is_empty() and w.mover.grounded and w.mover.pos.x < last_x:
			ground_mid += 1
		if not attached.is_empty() and attached.size() < c["anchors"].size() and w.mover.grounded and w.mover.anchor_id < 0:
			ground_free += 1
		if w.mover.tier == 3:
			tier3 += 1
	return {"world": w, "inputs": inputs, "attached": attached, "ground_mid": ground_mid, "ground_free": ground_free, "tier3": tier3}


func _ids(n: int) -> Array:
	var c := Store.load_room(n)
	var a: Array = c["anchors"].duplicate()
	a.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["pos"].x < q["pos"].x)
	return a.map(func(p: Dictionary) -> int: return p["id"])


func test_same_inputs_same_snapshots() -> bool:
	# INV-1・AC-4: 部屋 2 で記録した入力の列を 2 回流すと、毎 tick の snapshot と出来事が同じ
	var rec := _play(2)
	var runs: Array = []
	for k in 2:
		var w := World.new(Store.load_room(2), 7)
		var trace: Array = []
		for inp: Dictionary in rec["inputs"]:
			w.step(inp)
			trace.append([w.snapshot(), w.events()])
		runs.append(trace)
	eq(runs[0].size(), MAX_TICKS, "長さ")
	ok(runs[0] == runs[1], "2 回の流しで snapshot が違う")
	eq(runs[0][-1][0], rec["world"].snapshot(), "bot で遊んだ時と最後の snapshot が同じ")
	return true


func test_bot_chains_every_room() -> bool:
	for n in [1, 2, 3, 5]:  # 部屋 4 は縦の穴なので bot(左から右へつなぐ)ではなく、下の入力の列で確かめる
		var r := _play(n)
		eq(r["attached"], _ids(n), "部屋 %d で杭を順に全部つないだ" % n)
	return true


func _in(mx := 0.0, my := 0.0, aim := Vector2.ZERO, jump := false, tether := false) -> Dictionary:
	return {"move_x": mx, "move_y": my, "aim_dir": aim, "jump": jump, "tether": tether}


func _anchor(w: World, id: int) -> Vector2:
	for a: Dictionary in w.course["anchors"]:
		if a["id"] == id:
			return a["pos"]
	return Vector2.INF


## 部屋 4 の床の x に立ち、跳んで頂点で杭 1 に刺す。
func _r4_hang(w: World, x: float) -> void:
	w.mover.reset_at(Vector2(x, 1320.0))
	for i in 30:
		w.step(_in())
	w.step(_in(0, 0, Vector2.ZERO, true))
	for i in 200:
		if w.mover.vel.y >= 0.0:
			break
		w.step(_in(0, 0, Vector2.ZERO, true))
	w.step(_in(0, 0, (_anchor(w, 1) - w.mover.pos).normalized(), false, true))


func test_room4_next_anchor_out_of_range_without_reel() -> bool:
	# 2026-12-05 の決定: 部屋 4 は「巻いて杭へ近づかないと次の杭が射程に入らない」。縦の穴の壁で振り幅が縛られ、漕いでも高く上がれない。
	# 床の 3 か所から刺し、漕ぎ方 6 通りで 1500 tick: 杭 2 との距離はいつも刺せる距離より遠く、杭 2 を狙っても選ばれない
	var t: Dictionary = B.TUNING
	var patterns := [
		func(_i: int, v: Vector2) -> float: return 1.0,
		func(_i: int, v: Vector2) -> float: return -1.0,
		func(_i: int, v: Vector2) -> float: return signf(v.x) if absf(v.x) > 30.0 else 1.0,
		func(_i: int, v: Vector2) -> float: return -signf(v.x) if absf(v.x) > 30.0 else 1.0,
		func(i: int, _v: Vector2) -> float: return 1.0 if (i / 37) % 2 == 0 else -1.0,
		func(i: int, _v: Vector2) -> float: return 1.0 if (i / 61) % 2 == 0 else -1.0,
	]
	for x: float in [1220.0, 1300.0, 1380.0]:
		for p: Callable in patterns:
			var w := World.new(Store.load_room(4), 1)
			_r4_hang(w, x)
			ok(w.mover.anchor_id == 1, "x=%d から杭 1 に刺さった" % x)
			var nearest := INF
			var picked := false
			for i in 1500:
				var a2 := _anchor(w, 2)
				w.step(_in(p.call(i, w.mover.vel), 0.0, (a2 - w.mover.pos).normalized(), false, true))
				nearest = minf(nearest, w.mover.pos.distance_to(a2))
				picked = picked or w.mover.aim_target == 2
			ok(nearest > t["TETHER_RANGE"] and not picked, "x=%d: 巻かずに杭 2 へ %d px まで近づいた(選ばれた %s)" % [x, nearest, picked])
	return true


func test_room4_reel_climbs_to_goal() -> bool:
	# 巻けば届く: スタートから歩いて跳んで杭 1 → 巻き切って杭 2 → 巻き切って杭 3 → 巻いて漕いで右の台へ離す → ゴール
	var w := World.new(Store.load_room(4), 1)
	var seen: Array = []
	for i in 300:
		if w.mover.pos.x >= 1280.0:
			break
		w.step(_in(1.0))
	for i in 60:
		w.step(_in())
	_r4_hang(w, w.mover.pos.x)
	eq(w.mover.anchor_id, 1, "杭 1 に刺さった")
	for next in [2, 3]:
		for i in 400:
			if w.mover.rope_length <= w.tuning["ROPE_MIN"] + 0.5:
				break
			w.step(_in(0.0, -1.0, Vector2.ZERO, false, true))
		ok(w.mover.pos.distance_to(_anchor(w, next)) <= w.tuning["TETHER_RANGE"], "巻き切ると杭 %d が届く" % next)
		w.step(_in())
		w.step(_in(0.0, 0.0, (_anchor(w, next) - w.mover.pos).normalized(), false, true))
		eq(w.mover.anchor_id, next, "杭 %d に刺し直した" % next)
	for i in 400:
		if w.mover.rope_length <= w.tuning["ROPE_MIN"] + 0.5:
			break
		w.step(_in(0.0, -1.0, Vector2.ZERO, false, true))
	var a3 := _anchor(w, 3)
	var released := false
	for i in 2400:
		if w.state() == "clear":
			break
		var v := w.mover.vel
		if not released and v.x > 0.0 and v.y < 0.0 and w.mover.pos.x > a3.x + 40.0:
			released = true
		var mx := 1.0 if released else (signf(v.x) if absf(v.x) > 30.0 else 1.0)
		w.step(_in(mx, 0.0, Vector2.ZERO, false, not released))
		for e: Dictionary in w.events():
			seen.append(e["type"])
	eq(w.state(), "clear", "ゴールに着いた(pos %s)" % w.mover.pos)
	ok(not "fall" in seen, "落ちていない")
	return true


func test_running_jump_is_tier2() -> bool:
	# 段 2 = 700 px/秒(2026-12-05 の決定)では、平らな床を走って跳んだ瞬間に段 2 になる(走る 320・跳ぶ 680 → 約 738)。
	# 硬さ 2 の guard は走って跳べば斬れる。1-1 の区間 4(硬い敵)は硬さ 3 を使う
	var w := World.new(Store.load_room(1), 1)
	for i in 120:
		w.step(_in(1.0))
	w.events()
	w.step(_in(1.0, 0.0, Vector2.ZERO, true))
	eq(w.mover.tier, 2, "走って跳ぶと段 2(速さ %d)" % w.mover.vel.length())
	return true


func test_pump_bot_reaches_tier3_in_rooms_2_3() -> bool:
	# 2026-12-05 の決定: TIER_SPEED_3 は、漕ぐ bot が既定の値で部屋 2・3 の両方で段 3 に届く値
	for n in [2, 3]:
		ok(_play(n)["tier3"] > 0, "部屋 %d で漕ぐ bot が段 3 に届く" % n)
	return true


func test_room5_crosses_pit_without_ground() -> bool:
	var r := _play(5)
	eq(r["ground_mid"], 0, "穴の上の杭 3 本を、降りずに渡った")
	var w: World = r["world"]
	ok(w.mover.grounded and w.mover.pos.x > 3300.0, "向こうの床に立った: %s" % w.mover.pos)
	return true


func test_smoke_script_plays_every_run() -> bool:
	# --smoke と同じ入力の列で、流しごとに期待した出来事が出る(新しい敵・被弾・落ちて戻る・ゴール)
	var s := SmokePlay.load_script()
	ok(not s.is_empty(), "data/smoke.json を読めない")
	var all: Array = []
	for run: Dictionary in s["runs"]:
		var w := World.new(Store.load_room(run["room"]), 1)
		var seen: Array = []
		for inp: Dictionary in run["inputs"]:
			w.step(inp)
			for e: Dictionary in w.events():
				seen.append(e["type"])
		ok(run["inputs"].size() <= B.SMOKE_MAX_TICKS, "smoke の長さ(部屋 %d)" % run["room"])
		for want: String in run["expect"]:
			ok(want in seen, "部屋 %d: smoke の入力の列で %s が出ない: %s" % [run["room"], want, seen])
		all.append_array(seen)
	for want: String in ["attach", "detach", "cut", "bounce_off", "hurt", "fall", "checkpoint", "course_clear", "slash", "shot"]:
		ok(want in all, "smoke のどこかで %s が出る" % want)
	return true
