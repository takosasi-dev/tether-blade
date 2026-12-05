# 動きの部屋の絵(図形だけ): 奥の薄い格子・床と壁・杭・選んでいる杭の印・糸・空振りの線。snapshot を描くだけで、何も決めない。
# 糸は 杭 → 体の真ん中から杭の向きへ HAND_OFFSET(振る絵の、糸をつかむ手)へ引く。
extends Node2D

const B := preload("res://core/balance.gd")
const Kit := preload("res://ui/kit.gd")

var course: Dictionary = {}
var snap: Dictionary = {}
var whiffs: Array = []  # [{from, dir, left}] left は残りの秒

func add_whiff(from: Vector2, dir: Vector2) -> void:
	whiffs.append({"from": from, "dir": dir, "left": B.WHIFF_SECONDS})

func advance(dt: float) -> void:
	for w: Dictionary in whiffs:
		w["left"] -= dt
	whiffs = whiffs.filter(func(w: Dictionary) -> bool: return w["left"] > 0.0)
	queue_redraw()

static func hand_point(pos: Vector2, anchor: Vector2) -> Vector2:
	var d := anchor - pos
	return pos + d.limit_length(B.HAND_OFFSET)

func _draw() -> void:
	if course.is_empty() or snap.is_empty():
		return
	var w: float = course["width"]
	var h: float = course["height"]
	var grid := Color(Kit.GRID)
	var x := 0.0
	while x <= w:
		draw_line(Vector2(x, 0), Vector2(x, h), grid, 2.0)
		x += B.GRID_PX
	var y := 0.0
	while y <= h:
		draw_line(Vector2(0, y), Vector2(w, y), grid, 2.0)
		y += B.GRID_PX
	for r: Rect2 in course["solids"]:
		draw_rect(r, Color(Kit.SOLID))
		draw_rect(Rect2(r.position, Vector2(r.size.x, minf(6.0, r.size.y))), Color(Kit.SOLID_TOP))
	var pos: Vector2 = snap["player"]["pos"]
	for a: Dictionary in course["anchors"]:
		draw_circle(a["pos"], B.ANCHOR_PX, Color(Kit.ANCHOR))
		if snap["aim_target"] != null and a["id"] == snap["aim_target"] and not snap["rope"]["attached"]:
			draw_arc(a["pos"], B.AIM_RING_PX, 0.0, TAU, 32, Color(Kit.ANCHOR_RING), 3.0)
		if a["id"] == snap["rope"]["anchor_id"]:
			draw_line(a["pos"], hand_point(pos, a["pos"]), Color(Kit.ROPE), 3.0)
	for wf: Dictionary in whiffs:
		var c := Color(Kit.WHIFF)
		c.a = wf["left"] / B.WHIFF_SECONDS
		draw_line(wf["from"], wf["from"] + wf["dir"] * B.WHIFF_LINE_PX, c, 3.0)
