# 部屋の絵(図形だけ): 奥の薄い格子・床と壁・穴・チェックポイント・ゴール・杭・選んでいる杭の印・糸・空振りの線、
# 敵 6 種の形と予兆・攻撃の当たり・弾・斬るボタンの弧・斬り線(FR-9)・白く光る敵。snapshot を描くだけで、何も決めない。
# 糸は 杭 → 体の真ん中から杭の向きへ HAND_OFFSET(振る絵の、糸をつかむ手)へ引く。敵の絵は Phase 5 で作り込む(今は形だけ)。
extends Node2D

const B := preload("res://core/balance.gd")
const Kit := preload("res://ui/kit.gd")
const Kinds := preload("res://core/enemy_kinds.gd")

var course: Dictionary = {}
var snap: Dictionary = {}
var tuning: Dictionary = B.TUNING
var whiffs: Array = []  # [{from, dir, left}] left は残りの秒
var cut_lines: Array = []  # [{pos, dir, left}]
var dying: Array = []  # 斬った敵 [{id, kind, pos}](白く光る間だけ描く)
var flash_ids: Array = []  # いま白く光らせる敵の id(fx が決める。光を切っていれば空)
var _clock := 0.0  # 点滅に使う秒
var draws := 0  # 描いた回数(--smoke で、敵の部屋の絵が実際に描かれたことを見る)
var kinds_drawn := {}  # 描いた敵の種類と state("brute:attack" など。--smoke が見る)


func add_whiff(from: Vector2, dir: Vector2) -> void:
	whiffs.append({"from": from, "dir": dir, "left": B.WHIFF_SECONDS})


func add_cut(e: Dictionary, kind: String) -> void:
	var dir: Vector2 = e["dir"]
	cut_lines.append({"pos": e["pos"], "dir": dir if dir.length() > 0.5 else Vector2.RIGHT, "left": B.CUT_LINE_SECONDS})
	if kind != "":  # ボスを削った時は斬り線だけ
		dying.append({"id": e["enemy"], "kind": kind, "pos": e["pos"]})


func advance(dt: float) -> void:
	_clock += dt
	for list: Array in [whiffs, cut_lines]:
		for w: Dictionary in list:
			w["left"] -= dt
	whiffs = whiffs.filter(func(w: Dictionary) -> bool: return w["left"] > 0.0)
	cut_lines = cut_lines.filter(func(w: Dictionary) -> bool: return w["left"] > 0.0)
	dying = dying.filter(func(d: Dictionary) -> bool: return d["id"] in flash_ids)
	queue_redraw()


static func hand_point(pos: Vector2, anchor: Vector2) -> Vector2:
	var d := anchor - pos
	return pos + d.limit_length(B.HAND_OFFSET)


func _draw() -> void:
	if course.is_empty() or snap.is_empty():
		return
	draws += 1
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
	for r: Rect2 in course.get("pits", []):
		draw_rect(r, Color(Kit.PIT))
	var cps: Array = course.get("checkpoints", [])
	for i in range(1, cps.size()):
		var p: Vector2 = cps[i]
		var c := Color(Kit.CHECKPOINT_ON if i <= int(snap["checkpoint"]) else Kit.CHECKPOINT)
		draw_line(p, p - Vector2(0, 110), c, 4.0)
		draw_colored_polygon(PackedVector2Array([p - Vector2(0, 110), p - Vector2(-36, 96), p - Vector2(0, 82)]), c)
	if course.has("goal"):
		var g: Vector2 = course["goal"]
		var gc := Color(Kit.GOAL)
		draw_rect(Rect2(g.x - B.GOAL_W / 2, g.y - B.GOAL_H, B.GOAL_W, B.GOAL_H), Color(gc, 0.25))
		draw_rect(Rect2(g.x - B.GOAL_W / 2, g.y - B.GOAL_H, B.GOAL_W, B.GOAL_H), gc, false, 4.0)
	var pos: Vector2 = snap["player"]["pos"]
	for a: Dictionary in snap["anchors"]:
		draw_circle(a["pos"], B.ANCHOR_PX, Color(Kit.ANCHOR))
		if snap["aim_target"] != null and a["id"] == snap["aim_target"] and not snap["rope"]["attached"]:
			draw_arc(a["pos"], B.AIM_RING_PX, 0.0, TAU, 32, Color(Kit.ANCHOR_RING), 3.0)
		if a["id"] == snap["rope"]["anchor_id"]:
			draw_line(a["pos"], hand_point(pos, a["pos"]), Color(Kit.ROPE), 3.0)
	if snap.get("boss") != null:
		_draw_boss(snap["boss"], B.BOSS_ID in flash_ids)
	for e: Dictionary in snap.get("enemies", []):
		_draw_enemy(e, pos, e["id"] in flash_ids)
	for d: Dictionary in dying:
		_draw_body(d["kind"], d["pos"], Color(Kit.FLASH))
	for b: Vector2 in snap.get("bullets", []):
		draw_circle(b, tuning["GUNNER_BULLET_R"], Color(Kit.BULLET))
	if int(snap["player"].get("slash", 0)) > 0:
		var facing: int = snap["player"]["facing"]
		var mid := 0.0 if facing > 0 else PI
		var half := deg_to_rad(B.SLASH_ARC_DEG) / 2
		draw_arc(pos, B.PLAYER_W / 2 + tuning["SLASH_REACH"], mid - half, mid + half, 16, Color(Kit.SLASH), 5.0)
	for cl: Dictionary in cut_lines:
		var c := Color(Kit.CUT_LINE)
		c.a = cl["left"] / B.CUT_LINE_SECONDS
		var half_line: Vector2 = cl["dir"].rotated(-0.35) * B.CUT_LINE_PX / 2
		draw_line(cl["pos"] - half_line, cl["pos"] + half_line, c, 4.0)
	for wf: Dictionary in whiffs:
		var c := Color(Kit.WHIFF)
		c.a = wf["left"] / B.WHIFF_SECONDS
		draw_line(wf["from"], wf["from"] + wf["dir"] * B.WHIFF_LINE_PX, c, 3.0)


func _draw_enemy(e: Dictionary, me: Vector2, white: bool) -> void:
	var kind: String = e["kind"]
	var s := Kinds.params(kind, tuning)
	kinds_drawn["%s:%s" % [kind, e["state"]]] = true
	var p: Vector2 = e["pos"]
	var blink := sin(_clock * 30.0) > 0.0
	var state: String = e["state"]
	var tele := Color(Kit.TELEGRAPH)
	var hit := Color(Kit.ATTACK)
	var dir: int = e["dir"]
	var body := Color(Kit.FLASH) if white else Color(Kit.ENEMY[kind])
	if state == "tele" and blink and not white:
		body = body.lerp(tele, 0.6)
	_draw_body(kind, p, body)
	# 硬さの印: 頭の上に点を硬さの数だけ
	var hard: int = s["hard"]
	for i in hard:
		draw_circle(p + Vector2((i - (hard - 1) / 2.0) * 10.0, -s["h"] / 2 - 10.0), 3.5, Color(Kit.HARD_MARK))
	match kind:
		"grunt":
			var b := Rect2(p - Vector2(s["w"], s["h"]) / 2, Vector2(s["w"], s["h"]))
			var punch := Rect2(b.end.x if dir > 0 else b.position.x - s["punch"], b.position.y, s["punch"], b.size.y)
			if state == "tele":
				draw_rect(punch, tele, false, 3.0)
			elif state == "attack":
				draw_rect(punch, Color(hit, 0.7))
		"guard":
			var side := 1.0 if me.x >= p.x else -1.0
			draw_rect(Rect2(p.x + side * s["w"] / 2 - (0.0 if side > 0 else 10.0), p.y - s["h"] / 2 - 6.0, 10.0, s["h"] + 6.0),
				Color(Kit.SHIELD))
		"gunner":
			var aim: Vector2 = e["aim"]
			if state == "tele":
				draw_line(p, p + aim * s["range"], Color(tele, 0.8 if blink else 0.35), 2.0)
			draw_line(p, p + (aim if state != "idle" else Vector2(dir, 0)) * 34.0, Color(Kit.ENEMY_LINE), 6.0)
		"brute":
			if state == "tele":
				var tip := p + Vector2(dir * (s["w"] / 2 + 40.0), 0)
				draw_line(p, tip, tele, 6.0)
				draw_colored_polygon(PackedVector2Array([tip + Vector2(dir * 18.0, 0), tip + Vector2(0, -14), tip + Vector2(0, 14)]), tele)
			elif state == "attack":
				draw_rect(Rect2(p - Vector2(s["w"], s["h"]) / 2, Vector2(s["w"], s["h"])), hit, false, 5.0)
		"spiker":
			if state == "tele":
				draw_arc(p, s["spike_r"], 0.0, TAU, 32, Color(tele, 0.9 if blink else 0.3), 3.0)
			elif state == "attack":
				for i in 12:
					var d := Vector2.RIGHT.rotated(TAU * i / 12.0)
					draw_line(p + d * s["w"] / 2, p + d * s["spike_r"], hit, 4.0)


## ボス(形だけ。絵は Phase 5): 体(箱・鐘・歯車。傾きごと回す)・体の杭への柱・弱点(開いている間は光る)・
## 予兆(扇の線・全方向の線・柱の枠・帯の枠)・柱と帯。
func _draw_boss(bs: Dictionary, white: bool) -> void:
	var c: Dictionary = B.BOSS[bs["kind"]]
	kinds_drawn["%s:%s" % [bs["kind"], bs["state"]]] = true
	var p: Vector2 = bs["pos"]
	var rot: float = bs.get("rot", 0.0)
	var blink := sin(_clock * 30.0) > 0.0
	var tele := Color(Kit.TELEGRAPH)
	if bs["state"] == "down":
		return
	var col := Color(Kit.FLASH) if white else Color(Kit.BOSS_BODY)
	if bs["state"] == "tele" and blink and not white:
		col = col.lerp(tele, 0.5)
	if bs["state"] == "stagger" and blink:
		col = col.lerp(Color(Kit.FLASH), 0.4)
	var line := Color(Kit.BOSS_LINE)
	var hw: float = c["w"] / 2.0
	var hh: float = c["h"] / 2.0
	draw_set_transform(p, rot)
	match str(c.get("shape", "box")):
		"bell":
			var bell := PackedVector2Array([Vector2(-hw * 0.45, -hh), Vector2(hw * 0.45, -hh), Vector2(hw, hh), Vector2(-hw, hh)])
			draw_colored_polygon(bell, col)
			draw_polyline(bell + PackedVector2Array([bell[0]]), line, 3.0)
		"gear":
			for i in 12:
				var d := Vector2.RIGHT.rotated(TAU * i / 12.0)
				draw_line(d * hw * 0.8, d * hw, line, 18.0)
			draw_circle(Vector2.ZERO, hw * 0.8, col)
			draw_arc(Vector2.ZERO, hw * 0.8, 0.0, TAU, 48, line, 3.0)
		_:
			draw_rect(Rect2(-hw, -hh, c["w"], c["h"]), col)
			draw_rect(Rect2(-hw, -hh, c["w"], c["h"]), line, false, 3.0)
	for off: Array in c["anchors"]:
		draw_line(Vector2(off[0], off[1]) * 0.5, Vector2(off[0], off[1]), line, 6.0)
	draw_set_transform(Vector2.ZERO, 0.0)
	var core: Vector2 = bs["core"]
	draw_circle(core, c["core_r"], Color(Kit.CORE_OPEN) if bs["core_open"] else Color(Kit.CORE_SHUT))
	draw_arc(core, c["core_r"], 0.0, TAU, 32, line, 3.0)
	var tele_on: bool = bs["state"] == "tele"
	var tc := Color(tele, 0.8 if blink else 0.35)
	match str(bs["attack"]):
		"fan":
			if tele_on:
				var n: int = c["fan_count"]
				for i in n:
					var a := deg_to_rad(c["fan_spread_deg"]) * (i - (n - 1) / 2.0) / maxf(1.0, (n - 1) / 2.0)
					draw_line(core, core + bs["aim"].rotated(a) * 220.0, tc, 2.0)
		"ring":
			if tele_on:
				var n: int = c["ring_count"]
				for i in n:
					var d := Vector2.RIGHT.rotated(TAU * i / n)
					draw_line(core + d * c["core_r"], core + d * 160.0, tc, 2.0)
		"beam":
			var beam := Rect2(core.x - c["beam_w"] / 2.0, core.y, c["beam_w"], float(course["height"]) - core.y)
			if tele_on:
				draw_rect(beam, Color(tele, 0.9 if blink else 0.3), false, 4.0)
			elif bs["state"] == "attack":
				draw_rect(beam, Color(Kit.ATTACK, 0.7))
		"sweep":
			var band := Rect2(0.0, core.y - c["sweep_h"] / 2.0, float(course["width"]), c["sweep_h"])
			if tele_on:
				draw_rect(band, Color(tele, 0.9 if blink else 0.3), false, 4.0)
			elif bs["state"] == "attack":
				draw_rect(band, Color(Kit.ATTACK, 0.7))


func _draw_body(kind: String, p: Vector2, c: Color) -> void:
	var s: Dictionary = B.ENEMY[kind]
	var line := Color(Kit.ENEMY_LINE)
	match kind:
		"flyer", "spiker":
			draw_circle(p, s["w"] / 2, c)
			draw_arc(p, s["w"] / 2, 0.0, TAU, 24, line, 2.0)
			if kind == "flyer":
				draw_line(p + Vector2(-s["w"] / 2, 0), p + Vector2(-s["w"], -s["h"] / 2), line, 3.0)
				draw_line(p + Vector2(s["w"] / 2, 0), p + Vector2(s["w"], -s["h"] / 2), line, 3.0)
		_:
			var r := Rect2(p - Vector2(s["w"], s["h"]) / 2, Vector2(s["w"], s["h"]))
			draw_rect(r, c)
			draw_rect(r, line, false, 2.0)
