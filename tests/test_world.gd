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
	for n in [1, 2, 3, 4, 5]:
		var r := _play(n, n == 4)  # 部屋 4 は巻く bot(漕ぐだけでは届かない)
		eq(r["attached"], _ids(n), "部屋 %d で杭を順に全部つないだ" % n)
	return true


func test_room4_needs_reel() -> bool:
	# 2026-12-05 の決定: 部屋 4 は漕ぐだけでは届かず、巻けば届く。「届く」は糸が外れてから次に刺すまで地面に付かないこと
	var pump := _play(4)
	eq(pump["attached"], [_ids(4)[0]], "漕ぐ bot は 1 本目から先へ届かない(低い杭で床を引きずる)")
	var reel := _play(4, true)
	eq(reel["attached"], _ids(4), "巻く bot は 3 本とも刺す")
	eq(reel["ground_free"], 0, "巻く bot は杭から杭へ地面に付かずに渡る")
	return true


func test_room4_drags_unless_reeled() -> bool:
	# bot の離し方に頼らない形: 部屋 4 の杭 1 に床から刺すと、漕いでもほとんど地面のまま。W を押せば浮いて振れる
	for reel in [false, true]:
		var w := World.new(Store.load_room(4), 1)
		var a: Vector2 = w.course["anchors"][0]["pos"]
		w.mover.reset_at(Vector2(a.x - 250.0, 1320.0))
		for i in 10:
			w.step({"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false})
		w.step({"move_x": 0.0, "move_y": 0.0, "aim_dir": (a - w.mover.pos).normalized(), "jump": false, "tether": true})
		ok(w.mover.anchor_id == 1, "床から杭 1 に刺さった")
		var air := 0
		for i in 360:
			var mx := signf(w.mover.vel.x) if absf(w.mover.vel.x) > 30.0 else 1.0
			w.step({"move_x": mx, "move_y": -1.0 if reel and i < 120 else 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": true})
			if not w.mover.grounded:
				air += 1
		if reel:
			ok(air > 300, "巻くと床から浮いて振れる: 空中 %d tick" % air)
		else:
			ok(air < 150, "巻かないと床を引きずる(漕ぐと少し浮くだけ): 空中 %d tick" % air)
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
