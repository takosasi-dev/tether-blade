# 面の json の検査(§9.8・AC-2): 同梱の部屋(動きの部屋 5 つ・敵の部屋 6 つ)が通る。壊した json は、それぞれの理由で落ちる。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const Store := preload("res://core/course_store.gd")


func _good() -> Dictionary:
	return {"version": 1, "id": "x", "width": 2000, "height": 1440,
		"solids": [[0, 1320, 2000, 120]],
		"anchors": [{"id": 1, "pos": [600, 800]}, {"id": 2, "pos": [1000, 800]}],
		"enemies": [{"id": 1, "kind": "grunt", "pos": [800, 1280]}], "pits": [[1500, 1340, 100, 80]],
		"checkpoints": [[300, 1320], [1200, 1320]], "goal": [1900, 1320], "grade": {"s_ticks": 100, "a_ticks": 200, "s_cuts": 1}}


func test_bundled_rooms_pass() -> bool:
	eq(Store.TUNING_ROOMS, 5, "動きの部屋は 5 つ(§9.7)")
	eq(Store.ROOMS.size(), 5 + B.ENEMY.size(), "敵の部屋は種類ごとに 1 つ")
	for n in Store.TUNING_ROOMS:
		eq(Store.load_room(n + 1)["enemies"], [], "動きの部屋 %d に敵は居ない(FR-20)" % (n + 1))
	var kinds: Array = []
	for n in range(Store.TUNING_ROOMS + 1, Store.ROOMS.size() + 1):
		var c := Store.load_room(n)
		var ks: Array = c["enemies"].map(func(e: Dictionary) -> String: return e["kind"])
		ok(ks.size() > 0 and ks.all(func(k: String) -> bool: return k == ks[0]), "敵の部屋 %d は 1 種類だけ" % n)
		kinds.append(ks[0])
		ok(c["checkpoints"].size() >= 2 and c["pits"].size() >= 1, "敵の部屋 %d に 2 つめのチェックポイントと穴" % n)
	kinds.sort()
	var all_kinds: Array = B.ENEMY.keys()
	all_kinds.sort()
	eq(kinds, all_kinds, "6 種とも部屋がある")
	for path: String in Store.ROOMS:
		var r := Store.load_path(path, false, 0.0)
		eq(r["errors"], [], path)
		ok(not r["course"].is_empty(), "%s を読めた" % path)
	# 杭から杭の見積は、杭 1 本の部屋 1 を除いて通る(部屋 4 は杭どうしは近いが、ぶら下がった所からは遠い。test_world が見る)
	for n in [2, 3, 4, 5]:
		eq(Store.load_path(Store.ROOMS[n - 1], true, B.TUNING["TETHER_RANGE"])["errors"], [], "部屋 %d の杭の間" % n)
	return true


func test_good_fixture_passes() -> bool:
	eq(Store.validate(_good(), true, 520.0), [], "壊していない物は通る")
	var c := Store.to_course(_good())
	eq(c["start"], Vector2(300, 1320), "スタートは最初のチェックポイント")
	eq(c["solids"][0], Rect2(0, 1320, 2000, 120), "壁は Rect2")
	eq(c["anchors"][1], {"id": 2, "pos": Vector2(1000, 800)}, "杭は {id, pos}")
	eq(c["enemies"][0], {"id": 1, "kind": "grunt", "pos": Vector2(800, 1280), "still": false}, "敵は {id, kind, pos, still}")
	eq(c["pits"][0], Rect2(1500, 1340, 100, 80), "穴は Rect2")
	eq(c["checkpoints"], [Vector2(300, 1320), Vector2(1200, 1320)], "チェックポイント")
	eq([c["goal"], c["grade"]["s_cuts"]], [Vector2(1900, 1320), 1], "ゴールと評価")
	return true


func test_broken_fixtures_fail() -> bool:
	var cases := {
		"重なる id": func(d: Dictionary) -> void: d["anchors"][1]["id"] = 1,
		"床の上でないチェックポイント": func(d: Dictionary) -> void: d["checkpoints"] = [[300, 1300]],
		"穴の上の届かない杭": func(d: Dictionary) -> void:
			d["solids"] = [[0, 1320, 500, 120], [1800, 1320, 200, 120]]
			d["checkpoints"] = [[300, 1320]]
			d["anchors"][1]["pos"] = [1600, 800],
		"部屋の外の杭": func(d: Dictionary) -> void: d["anchors"][0]["pos"] = [-10, 800],
		"壁の中の杭": func(d: Dictionary) -> void: d["anchors"][0]["pos"] = [600, 1330],
		"高すぎる部屋": func(d: Dictionary) -> void: d["height"] = 2000,
		"版が違う": func(d: Dictionary) -> void: d["version"] = 2,
		"欄が無い": func(d: Dictionary) -> void: d.erase("anchors"),
		"チェックポイントが無い": func(d: Dictionary) -> void: d["checkpoints"] = [],
		"チェックポイントが逆順": func(d: Dictionary) -> void: d["checkpoints"] = [[1200, 1320], [300, 1320]],
		"知らない敵": func(d: Dictionary) -> void: d["enemies"][0]["kind"] = "dragon",
		"重なる敵の id": func(d: Dictionary) -> void: d["enemies"].append({"id": 1, "kind": "flyer", "pos": [900, 1000]}),
		"部屋の外の敵": func(d: Dictionary) -> void: d["enemies"][0]["pos"] = [2100, 1000],
		"形の変な穴": func(d: Dictionary) -> void: d["pits"] = [[1500, 1340, 0, 80]],
		"宙に浮いたゴール": func(d: Dictionary) -> void: d["goal"] = [1900, 1000],
		"評価が無い": func(d: Dictionary) -> void: d.erase("grade"),
		"S が A より遅い": func(d: Dictionary) -> void: d["grade"]["s_ticks"] = 300,
	}
	for what: String in cases:
		var d := _good()
		cases[what].call(d)
		ok(not Store.validate(d, true, 520.0).is_empty(), "%s が通ってしまう" % what)
	return true


func test_guard_only_under_anchor_in_area_courses() -> bool:
	# 2026-12-09 の決定: 区域のコースの guard は杭の下(振りの途中)にだけ置く。開発の部屋(見積なし)は平らな所の guard も通す
	var d := _good()
	d["enemies"] = [{"id": 1, "kind": "guard", "pos": [1000, 1276]}]
	eq(Store.validate(d, true, 520.0), [], "杭の真下の guard は通る")
	d["enemies"] = [{"id": 1, "kind": "guard", "pos": [1600, 1276]}]
	ok(not Store.validate(d, true, 520.0).is_empty(), "杭の無い所の guard は落ちる")
	eq(Store.validate(d, false, 0.0), [], "開発の部屋では落とさない")
	d["enemies"] = [{"id": 1, "kind": "guard", "pos": [1000, 1400]}]
	d["height"] = 1440
	ok(not Store.validate(d, true, 520.0).is_empty(), "杭から刺せる距離より遠い guard は落ちる")
	for a in Store.AREA_COURSES.size():
		for n in range(1, Store.AREA_COURSES[a].size() + 1):
			eq(Store.load_course(a + 1, n)["errors"], [], "%d-%d" % [a + 1, n])
	return true
