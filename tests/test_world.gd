# 部屋を通しで遊ぶ試験: 同じ入力の列なら同じ snapshot(INV-1・AC-4)、bot が既定の値で 5 部屋とも抜ける、
# 部屋 5(穴の上の杭 3 本、R-2 の区間)を地面に降りずに渡れる、--smoke と同じ入力の列で部屋 1 の出来事が出る。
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
	return {"world": w, "inputs": inputs, "attached": attached, "ground_mid": ground_mid}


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
		var r := _play(n)
		eq(r["attached"], _ids(n), "部屋 %d で杭を順に全部つないだ" % n)
	return true


func test_room5_crosses_pit_without_ground() -> bool:
	var r := _play(5)
	eq(r["ground_mid"], 0, "穴の上の杭 3 本を、降りずに渡った")
	var w: World = r["world"]
	ok(w.mover.grounded and w.mover.pos.x > 3300.0, "向こうの床に立った: %s" % w.mover.pos)
	return true


func test_smoke_script_plays_room1() -> bool:
	var s := SmokePlay.load_script()
	ok(not s.is_empty(), "data/smoke.json を読めない")
	var w := World.new(Store.load_room(s["room"]), 1)
	var seen: Array = []
	for inp: Dictionary in s["inputs"]:
		w.step(inp)
		for e: Dictionary in w.events():
			seen.append(e["type"])
	ok(s["inputs"].size() <= B.SMOKE_MAX_TICKS, "smoke の長さ")
	for want: String in s["expect"]:
		ok(want in seen, "smoke の入力の列で %s が出ない: %s" % [want, seen])
	return true
