# 面の json の検査(§9.8・AC-2): 同梱の動きの部屋 5 つが通る。壊した json は、それぞれの理由で落ちる。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const Store := preload("res://core/course_store.gd")


func _good() -> Dictionary:
	return {"version": 1, "id": "x", "width": 2000, "height": 1440,
		"solids": [[0, 1320, 2000, 120]],
		"anchors": [{"id": 1, "pos": [600, 800]}, {"id": 2, "pos": [1000, 800]}],
		"enemies": [], "pits": [], "checkpoints": [[300, 1320]], "goal": [1900, 1320]}


func test_bundled_rooms_pass() -> bool:
	eq(Store.ROOMS.size(), 5, "動きの部屋は 5 つ(§9.7)")
	for path: String in Store.ROOMS:
		var r := Store.load_path(path, false, 0.0)
		eq(r["errors"], [], path)
		ok(not r["course"].is_empty(), "%s を読めた" % path)
	# 杭から杭の見積は、杭 1 本の部屋 1 と、間の遠い部屋 4 を除いて通る
	for n in [2, 3, 5]:
		eq(Store.load_path(Store.ROOMS[n - 1], true, B.TUNING["TETHER_RANGE"])["errors"], [], "部屋 %d の杭の間" % n)
	ok(not Store.load_path(Store.ROOMS[3], true, B.TUNING["TETHER_RANGE"])["errors"].is_empty(), "部屋 4 は杭の間が刺せる距離より遠い")
	return true


func test_good_fixture_passes() -> bool:
	eq(Store.validate(_good(), true, 520.0), [], "壊していない物は通る")
	var c := Store.to_course(_good())
	eq(c["start"], Vector2(300, 1320), "スタートは最初のチェックポイント")
	eq(c["solids"][0], Rect2(0, 1320, 2000, 120), "壁は Rect2")
	eq(c["anchors"][1], {"id": 2, "pos": Vector2(1000, 800)}, "杭は {id, pos}")
	return true


func test_broken_fixtures_fail() -> bool:
	var cases := {
		"重なる id": func(d: Dictionary) -> void: d["anchors"][1]["id"] = 1,
		"床の上でないチェックポイント": func(d: Dictionary) -> void: d["checkpoints"] = [[300, 1300]],
		"届かない杭": func(d: Dictionary) -> void: d["anchors"][1]["pos"] = [1600, 800],
		"部屋の外の杭": func(d: Dictionary) -> void: d["anchors"][0]["pos"] = [-10, 800],
		"壁の中の杭": func(d: Dictionary) -> void: d["anchors"][0]["pos"] = [600, 1330],
		"高すぎる部屋": func(d: Dictionary) -> void: d["height"] = 2000,
		"版が違う": func(d: Dictionary) -> void: d["version"] = 2,
		"欄が無い": func(d: Dictionary) -> void: d.erase("anchors"),
		"チェックポイントが無い": func(d: Dictionary) -> void: d["checkpoints"] = [],
	}
	for what: String in cases:
		var d := _good()
		cases[what].call(d)
		ok(not Store.validate(d, true, 520.0).is_empty(), "%s が通ってしまう" % what)
	return true
