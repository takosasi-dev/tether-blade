# 絵の通り道のテスト: シートの表が共通 §5.3 の形で読め、動きとコマの数・印・足元の点が合う。色の表が palette.py と同じ。
# 写し元: knock-chain の tests/test_art.gd(コミット 242bcba)。見る動きを 走る・振る にした。
extends "res://tests/suite.gd"

const Sprites := preload("res://ui/sprites.gd")
const Actor := preload("res://ui/actor.gd")
const Kit := preload("res://ui/kit.gd")


func test_player_sheet_loads() -> bool:
	var s := Sprites.load_sheet("player")
	ok(not s.is_empty(), "player のシートを読めない")
	if s.is_empty():
		return true
	var f: SpriteFrames = s["frames"]
	for anim: String in ["run", "swing"]:
		ok(f.has_animation(anim), "動き %s が無い" % anim)
		ok(f.get_frame_count(anim) >= 2, "動き %s のコマが少ない" % anim)
		eq(f.get_animation_loop(anim), true, "%s は繰り返す" % anim)
	eq(float(s["scale"]), 0.5, "2 倍で描いて半分で出す(共通 §5.2)")
	# Phase 1 で足した: 立つ(1 コマ)と跳ぶ(上り・下りの 2 コマ、画面が速さの向きでコマを選ぶ)
	eq(f.get_frame_count("stand"), 1, "立つは 1 コマ")
	eq(f.get_frame_count("jump"), 2, "跳ぶは上り・下りの 2 コマ")
	eq(f.get_animation_loop("jump"), false, "跳ぶは繰り返さない")
	return true


func test_sheet_counts_match_json() -> bool:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/player.json"))
	var s := Sprites.load_sheet("player")
	for anim: String in doc["animations"]:
		eq(s["frames"].get_frame_count(anim), doc["animations"][anim]["frames"].size(), "%s のコマの数" % anim)
	return true


func test_run_has_step_marks() -> bool:
	var s := Sprites.load_sheet("player")
	var found := 0
	for m: Array in s["marks"]["run"]:
		if "step" in m:
			found += 1
	eq(found, 2, "走るの印 step は 2 歩で 2 コマ")
	return true


func test_actor_stands_on_pivot() -> bool:
	var s := Sprites.load_sheet("player")
	var right: AnimatedSprite2D = Actor.new()
	var left: AnimatedSprite2D = Actor.new()
	right.setup(s, "run", 1)
	left.setup(s, "run", -1)
	var p: Vector2 = s["pivots"]["run"][0]
	var w: float = s["size"]["run"][0].x
	eq(right.offset, -p, "右向きの足元")
	eq(left.offset, Vector2(-(w - p.x), -p.y), "左向きは足元の点も左右を返す")
	right.free()
	left.free()
	return true


func test_palette_matches_art_src() -> bool:
	var text := FileAccess.get_file_as_string("res://art_src/palette.py")
	ok(not text.is_empty(), "art_src/palette.py を読めない")
	var re := RegEx.create_from_string("\"(\\w+)\":\\s*\"(#[0-9A-Fa-f]{6})\"")
	var py := {}
	for m in re.search_all(text):
		py[m.get_string(1)] = m.get_string(2).to_upper()
	eq(py, Kit.PALETTE, "palette.py と ui/kit.gd の色")
	return true
