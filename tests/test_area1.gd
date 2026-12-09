# 区域のコースの試験(§12 Phase 3・4・AC-2・AC-11): 区域 1〜4 にコース 6 + ボス 1 があり、全部が検査(刺せる距離の見積つき)を通る・
# bot が既定の値で全部を最後まで遊べる(区域ごとに 6 種の敵が居る)・1-1 は §1 の 4 区間の順に教える(下は床、区間 3 の敵は動かない、硬さ 3 は床の上で跳ね返される)・
# 動かない敵(still)は動かず攻撃しない・同じ入力なら同じ snapshot(INV-1)。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Store := preload("res://core/course_store.gd")
const Bot := preload("res://tests/bot.gd")
const BossBot := preload("res://tests/boss_bot.gd")

const MAX_TICKS := 20000


## bot で区域 area のコース n を遊ぶ。{world, events, inputs}
static func play(n: int, area := 1) -> Dictionary:
	var w := World.new(Store.load_course(area, n)["course"], 1)
	var bot: RefCounted = BossBot.new(w.course) if n == Store.COURSES_PER_AREA + 1 else Bot.new(w.course)
	var evs: Array = []
	var inputs: Array = []
	for i in MAX_TICKS:
		if w.state() != "play":
			break
		var inp: Dictionary = bot.input_for(w.snapshot(), w.tuning)
		inputs.append(inp)
		w.step(inp)
		evs.append_array(w.events())
	return {"world": w, "events": evs, "inputs": inputs}


static func types(evs: Array, type: String) -> Array:
	return evs.filter(func(e: Dictionary) -> bool: return e["type"] == type)


func test_every_area_has_six_courses_and_a_boss() -> bool:
	eq(Store.AREA_COURSES.size(), B.AREAS, "区域は 4 つ(§3)")
	for a in range(1, B.AREAS + 1):
		var list: Array = Store.AREA_COURSES[a - 1]
		eq(list.size(), Store.COURSES_PER_AREA + 1, "区域 %d はコース 6 + ボス 1(AC-11)" % a)
		var ids: Array = []
		for n in range(1, list.size() + 1):
			var got := Store.load_course(a, n)
			eq(got["errors"], [], "%d-%d の検査" % [a, n])
			if got["errors"].is_empty():
				ids.append(got["course"]["id"])
				eq(got["course"]["boss"] != null, n == list.size(), "%d-%d のボスの有無" % [a, n])
				if n == list.size():
					eq(got["course"]["boss"]["kind"], "boss_%d" % a, "区域 %d のボス" % a)
		var want: Array = range(1, 7).map(func(i: int) -> String: return "%d-%d" % [a, i]) + ["%d-B" % a]
		eq(ids, want, "区域 %d のコースの id" % a)
	return true


func test_bot_clears_every_course() -> bool:
	var kinds := {}
	for a in range(1, B.AREAS + 1):
		var placed := {}
		for n in range(1, Store.COURSES_PER_AREA + 2):
			var r := play(n, a)
			var w: World = r["world"]
			eq(w.state(), "clear", "%d-%d を bot が最後まで遊べる(tick %d)" % [a, n, w.tick])
			ok(w.result.get("grade", "") in ["S", "A", "B"], "%d-%d の評価" % [a, n])
			ok(w.tick <= int(w.course["grade"]["s_ticks"]), "%d-%d: bot の時間 %d は S の時間 %d 以内" % [a, n, w.tick, w.course["grade"]["s_ticks"]])
			for e: Dictionary in types(r["events"], "cut"):
				for foe: Variant in w.enemies:
					if foe.id == e["enemy"]:
						kinds[foe.kind] = true
			for foe: Dictionary in w.course["enemies"]:
				placed[foe["kind"]] = true
		for k: String in B.ENEMY.keys():
			ok(placed.has(k), "区域 %d に %s が居る" % [a, k])
	for k: String in B.ENEMY.keys():
		ok(kinds.has(k), "どこかで bot が %s を斬った" % k)
	return true


func test_course_1_1_teaches_in_order() -> bool:
	var c: Dictionary = Store.load_course(1, 1)["course"]
	eq(c["pits"], [], "1-1 の下はずっと床(§1: 落ちても歩いて戻れる)")
	var anchors: Array = c["anchors"].map(func(a: Dictionary) -> float: return a["pos"].x)
	ok(anchors[1] - anchors[0] > B.TUNING["TETHER_RANGE"], "区間 1 は杭 1 本(次の杭は届かない)")
	var firsts := {}
	for e: Dictionary in c["enemies"]:
		ok(e["still"], "1-1 の敵は動かない: %s" % e["kind"])
		if not firsts.has(e["kind"]):
			firsts[e["kind"]] = e["pos"].x
	ok(firsts["brute"] > firsts["flyer"] and firsts["brute"] > firsts["grunt"], "硬い敵(区間 4)は斬れる敵(区間 3)の後")
	var cut_x: float = min(firsts["flyer"], firsts["grunt"])
	ok(anchors.filter(func(x: float) -> bool: return x < cut_x).size() >= 1 + 3, "敵の前に、区間 1 の杭 1 本と区間 2 の杭 3 本以上")
	var r := play(1)
	ok(types(r["events"], "bounce_off").size() >= 1, "床の上の硬さ 3 に跳ね返された")
	eq(types(r["events"], "hurt"), [], "1-1 で体力は減らない(跳ね返されても減らない)")
	ok(types(r["events"], "cut").any(func(e: Dictionary) -> bool: return e["tier"] == 3), "段 3 で斬った")
	return true


func test_still_enemy_never_moves_or_attacks() -> bool:
	for kind: String in ["grunt", "gunner", "brute", "spiker"]:
		var h: float = B.ENEMY[kind]["h"]
		var c := {"id": "x", "width": 3000.0, "height": 1440.0, "solids": [Rect2(0, 1320, 3000, 120)], "anchors": [],
			"start": Vector2(400, 1320), "enemies": [{"id": 1, "kind": kind, "pos": Vector2(560, 1320 - h / 2), "still": true}]}
		var w := World.new(c, 1)
		var at: Vector2 = w.enemies[0].pos
		var evs: Array = []
		for i in 900:
			w.step({"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false})
			evs.append_array(w.events())
		eq(w.enemies[0].pos, at, "%s は動かない" % kind)
		eq(types(evs, "telegraph") + types(evs, "hurt") + types(evs, "shot"), [], "%s は攻撃しない" % kind)
	return true


func test_validate_still_and_boss_fields() -> bool:
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Store.AREA_COURSES[0][6]))
	eq(Store.validate(base, true, B.TUNING["TETHER_RANGE"]), [], "ボスのコースは通る")
	var bad := {
		"ボスの杭の id が固定の杭と重なる": func(d: Dictionary) -> void: d["boss"]["anchor_ids"] = [1, 102],
		"ボスのコースに床のゴール": func(d: Dictionary) -> void: d["goal"] = [1000, 960],
		"知らないボス": func(d: Dictionary) -> void: d["boss"]["kind"] = "boss_9",
		"still が真偽でない": func(d: Dictionary) -> void: d["enemies"] = [{"id": 1, "kind": "grunt", "pos": [600, 920], "still": 1}],
		"敵の id がボスの番号": func(d: Dictionary) -> void: d["enemies"] = [{"id": B.BOSS_ID, "kind": "grunt", "pos": [600, 920]}],
	}
	for why: String in bad:
		var d: Dictionary = base.duplicate(true)
		bad[why].call(d)
		ok(not Store.validate(d, true, B.TUNING["TETHER_RANGE"]).is_empty(), "落ちる: %s" % why)
	return true


func test_same_inputs_same_snapshots_in_courses() -> bool:
	for an in [[1, 6], [1, 7], [4, 6], [4, 7]]:  # 区域 1 と 4 の一番長いコースとボス(INV-1)
		var r := play(an[1], an[0])
		var again := World.new(Store.load_course(an[0], an[1])["course"], 1)
		for inp: Dictionary in r["inputs"]:
			again.step(inp)
		eq(again.snapshot(), r["world"].snapshot(), "%d-%d: 同じ入力の列で最後の snapshot が同じ" % an)
	return true
