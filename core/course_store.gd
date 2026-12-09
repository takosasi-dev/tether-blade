# data/courses/ の json(§9.8 の形)の読み込みと検査。区域のコース(area<区域>/1〜6.json とボスの boss.json)と、開発の部屋
# (動きの部屋 5 つ tuning/1〜5、敵ごとの確認の部屋 6 つ enemies/)。一覧はフォルダを走査せず、固定の表で持つ(書き出しの pck でも同じに読む)。
# 検査: 形・杭と敵の id の重複・敵の種類と still・ボス・部屋の中か・チェックポイントとゴールが床の上・評価の欄・杭から杭へ届くかの見積(§9.8)。
extends RefCounted

const B := preload("res://core/balance.gd")

const ROOMS := ["res://data/courses/tuning/1.json", "res://data/courses/tuning/2.json", "res://data/courses/tuning/3.json",
	"res://data/courses/tuning/4.json", "res://data/courses/tuning/5.json",
	"res://data/courses/enemies/grunt.json", "res://data/courses/enemies/flyer.json", "res://data/courses/enemies/guard.json",
	"res://data/courses/enemies/gunner.json", "res://data/courses/enemies/brute.json", "res://data/courses/enemies/spiker.json"]
const TUNING_ROOMS := 5  # ROOMS の最初の 5 つが動きの部屋(敵なし、FR-20)
# 区域ごとのコース(§3: 区域 4 つ × コース 6 + ボス 1)。番号 1〜6 が普通のコース、7 がボス
const AREA_COURSES := [
	["res://data/courses/area1/1.json", "res://data/courses/area1/2.json", "res://data/courses/area1/3.json",
		"res://data/courses/area1/4.json", "res://data/courses/area1/5.json", "res://data/courses/area1/6.json",
		"res://data/courses/area1/boss.json"],
	["res://data/courses/area2/1.json", "res://data/courses/area2/2.json", "res://data/courses/area2/3.json",
		"res://data/courses/area2/4.json", "res://data/courses/area2/5.json", "res://data/courses/area2/6.json",
		"res://data/courses/area2/boss.json"],
	["res://data/courses/area3/1.json", "res://data/courses/area3/2.json", "res://data/courses/area3/3.json",
		"res://data/courses/area3/4.json", "res://data/courses/area3/5.json", "res://data/courses/area3/6.json",
		"res://data/courses/area3/boss.json"],
	["res://data/courses/area4/1.json", "res://data/courses/area4/2.json", "res://data/courses/area4/3.json",
		"res://data/courses/area4/4.json", "res://data/courses/area4/5.json", "res://data/courses/area4/6.json",
		"res://data/courses/area4/boss.json"],
]
const COURSES_PER_AREA := 6
const MAX_HEIGHT := 1440  # §9.8: 2 画面分まで
const ON_FLOOR_PX := 1.0  # チェックポイントの足元と床の上面の差の許し


## 読めて検査を通れば {course, errors: []}、だめなら {course: {}, errors: [...]}。
static func load_path(path: String, check_reach: bool, reach: float) -> Dictionary:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(doc) != TYPE_DICTIONARY:
		return {"course": {}, "errors": ["%s を json として読めない" % path]}
	var errors := validate(doc, check_reach, reach)
	return {"course": {} if not errors.is_empty() else to_course(doc), "errors": errors}


## 部屋 n(1 から)。動きの部屋・敵の部屋は杭から杭の見積をしない(部屋 1 は杭 1 本)。
static func load_room(n: int) -> Dictionary:
	return load_path(ROOMS[n - 1], false, 0.0)["course"]


## 区域 area のコース n(1〜6、7 がボス)があるか。
static func has_course(area: int, n: int) -> bool:
	return area >= 1 and area <= AREA_COURSES.size() and n >= 1 and n <= AREA_COURSES[area - 1].size()


## 区域のコースの json の中身(ゴーストの印に使う。無ければ空)。
static func course_text(area: int, n: int) -> String:
	return FileAccess.get_file_as_string(AREA_COURSES[area - 1][n - 1]) if has_course(area, n) else ""


## 区域のコースを、刺せる距離の見積つきで読む。{course, errors}
static func load_course(area: int, n: int) -> Dictionary:
	if not has_course(area, n):
		return {"course": {}, "errors": ["%d-%d が無い" % [area, n]]}
	return load_path(AREA_COURSES[area - 1][n - 1], true, B.TUNING["TETHER_RANGE"])


static func validate(doc: Dictionary, check_reach: bool, reach: float) -> Array:
	var e: Array = []
	for key: String in ["version", "id", "width", "height", "solids", "anchors", "enemies", "pits", "checkpoints", "goal", "grade"]:
		if not doc.has(key):
			e.append("%s が無い" % key)
	if not e.is_empty():
		return e
	if int(doc["version"]) != 1:
		e.append("version が 1 でない")
	var w := float(doc["width"])
	var h := float(doc["height"])
	if w <= 0 or h <= 0 or h > MAX_HEIGHT:
		e.append("大きさが変: %s × %s" % [w, h])
	var bounds := Rect2(0, 0, w, h)
	var solids: Array = []
	for s: Variant in doc["solids"]:
		if typeof(s) != TYPE_ARRAY or s.size() != 4 or float(s[2]) <= 0 or float(s[3]) <= 0:
			e.append("壁の形が変: %s" % [s])
			continue
		solids.append(Rect2(s[0], s[1], s[2], s[3]))
	var ids := {}
	var points: Array = []
	for a: Variant in doc["anchors"]:
		if typeof(a) != TYPE_DICTIONARY or not a.has("id") or not a.has("pos") or a["pos"].size() != 2:
			e.append("杭の形が変: %s" % [a])
			continue
		var id := int(a["id"])
		if ids.has(id):
			e.append("杭の id が重なる: %d" % id)
		ids[id] = true
		var p := Vector2(a["pos"][0], a["pos"][1])
		if not bounds.has_point(p):
			e.append("杭 %d が部屋の外" % id)
		for r: Rect2 in solids:
			if r.has_point(p):
				e.append("杭 %d が壁の中" % id)
		points.append(p)
	var enemy_ids := {}
	for en: Variant in doc["enemies"]:
		if typeof(en) != TYPE_DICTIONARY or not en.has("id") or not en.has("kind") or not en.has("pos") or en["pos"].size() != 2:
			e.append("敵の形が変: %s" % [en])
			continue
		var id := int(en["id"])
		if enemy_ids.has(id) or id == B.BOSS_ID:
			e.append("敵の id が重なる: %d" % id)
		enemy_ids[id] = true
		if not B.ENEMY.has(str(en["kind"])):
			e.append("敵 %d の種類を知らない: %s" % [id, en["kind"]])
		if not bounds.has_point(Vector2(en["pos"][0], en["pos"][1])):
			e.append("敵 %d が部屋の外" % id)
		if en.has("still") and typeof(en["still"]) != TYPE_BOOL:
			e.append("敵 %d の still が真偽でない" % id)
	var boss: Variant = doc.get("boss")
	if boss != null:
		if typeof(boss) != TYPE_DICTIONARY or not B.BOSS.has(str(boss.get("kind"))) or typeof(boss.get("pos")) != TYPE_ARRAY \
				or boss["pos"].size() != 2 or typeof(boss.get("anchor_ids")) != TYPE_ARRAY:
			e.append("ボスの形が変: %s" % [boss])
		else:
			if not bounds.has_point(Vector2(boss["pos"][0], boss["pos"][1])):
				e.append("ボスが部屋の外")
			if boss["anchor_ids"].size() != B.BOSS[boss["kind"]]["anchors"].size():
				e.append("ボスの杭の数が違う")
			for id: Variant in boss["anchor_ids"]:
				if ids.has(int(id)):
					e.append("ボスの杭の id が重なる: %d" % int(id))
				ids[int(id)] = true
	for pit: Variant in doc["pits"]:
		if typeof(pit) != TYPE_ARRAY or pit.size() != 4 or float(pit[2]) <= 0 or float(pit[3]) <= 0 \
				or not bounds.has_point(Vector2(pit[0], pit[1])):
			e.append("穴の形が変: %s" % [pit])
	if doc["checkpoints"].is_empty():
		e.append("チェックポイントが無い(最初がスタート)")
	var last_x := -INF
	for c: Variant in doc["checkpoints"]:
		var p := Vector2(c[0], c[1])
		if not bounds.has_point(p) or not _on_floor(p, solids):
			e.append("チェックポイント %s が床の上でない" % [c])
		if p.x <= last_x:
			e.append("チェックポイントが左から右の順でない: %s" % [c])  # 通り過ぎた所を x で決めるため
		last_x = p.x
	var goal: Variant = doc["goal"]
	if boss != null:
		if goal != null:
			e.append("ボスのコースの goal は null(倒したらゴール)")
	elif typeof(goal) != TYPE_ARRAY or goal.size() != 2 or not _on_floor(Vector2(goal[0], goal[1]), solids):
		e.append("ゴール %s が床の上でない" % [goal])
	var g: Variant = doc["grade"]
	if typeof(g) != TYPE_DICTIONARY or not (g.has("s_ticks") and g.has("a_ticks") and g.has("s_cuts")):
		e.append("評価の欄(s_ticks・a_ticks・s_cuts)が無い")
	elif int(g["s_ticks"]) <= 0 or int(g["s_ticks"]) > int(g["a_ticks"]) or int(g["s_cuts"]) < 0:
		e.append("評価の値が変: %s" % [g])
	if check_reach:  # 区域のコースだけ: guard は杭の下(振りの途中)にだけ置く(2026-12-09 の決定。段 2 = 700 は走って跳ぶだけで届くため)
		for en: Variant in doc["enemies"]:
			if typeof(en) == TYPE_DICTIONARY and str(en.get("kind")) == "guard" and en.get("pos") is Array and en["pos"].size() == 2:
				var gp := Vector2(en["pos"][0], en["pos"][1])
				if not points.any(func(p: Vector2) -> bool: return absf(p.x - gp.x) <= B.GUARD_UNDER_X and p.y < gp.y and p.distance_to(gp) <= reach):
					e.append("guard %d が杭の下にない(横 %d px・刺せる距離の中)" % [int(en["id"]), int(B.GUARD_UNDER_X)])
	if check_reach and points.size() > 1:
		for i in points.size():
			if _floor_below(points[i], solids):
				continue  # 下が床の杭は歩いて来て歩いて去れる(区間 1 の杭 1 本など)。穴の上の杭だけ次の杭を見る
			var near := false
			for j in points.size():
				if i != j and points[i].distance_to(points[j]) <= reach:
					near = true
			if not near:
				e.append("杭 %d から %d px 以内に次の杭が無い" % [int(doc["anchors"][i]["id"]), int(reach)])
	return e


## 杭の真下(下へ刺せる距離の 2 倍まで)に床があるか。
static func _floor_below(p: Vector2, solids: Array) -> bool:
	for r: Rect2 in solids:
		if p.x >= r.position.x and p.x <= r.end.x and r.position.y > p.y and r.position.y - p.y <= B.TUNING["TETHER_RANGE"] * 2.0:
			return true
	return false


static func _on_floor(p: Vector2, solids: Array) -> bool:
	for r: Rect2 in solids:
		if absf(r.position.y - p.y) <= ON_FLOOR_PX and p.x >= r.position.x and p.x <= r.end.x:
			return true
	return false


## 検査を通った json を、core が使う形に直す:
## {id, width, height, solids: [Rect2], anchors: [{id, pos}], enemies: [{id, kind, pos, still}], pits: [Rect2], checkpoints: [Vector2],
##  start: Vector2, goal: Vector2(ボスのコースは届かない所), boss: {kind, pos, anchor_ids} か null, grade: {s_ticks, a_ticks, s_cuts}}
static func to_course(doc: Dictionary) -> Dictionary:
	var anchors: Array = []
	for a: Dictionary in doc["anchors"]:
		anchors.append({"id": int(a["id"]), "pos": Vector2(a["pos"][0], a["pos"][1])})
	var solids: Array = []
	for s: Array in doc["solids"]:
		solids.append(Rect2(s[0], s[1], s[2], s[3]))
	var enemies: Array = []
	for en: Dictionary in doc["enemies"]:
		enemies.append({"id": int(en["id"]), "kind": str(en["kind"]), "pos": Vector2(en["pos"][0], en["pos"][1]),
			"still": bool(en.get("still", false))})
	var pits: Array = []
	for pit: Array in doc["pits"]:
		pits.append(Rect2(pit[0], pit[1], pit[2], pit[3]))
	var cps: Array = []
	for c: Array in doc["checkpoints"]:
		cps.append(Vector2(c[0], c[1]))
	var g: Dictionary = doc["grade"]
	var boss: Variant = null
	if doc.get("boss") != null:
		var bd: Dictionary = doc["boss"]
		boss = {"kind": str(bd["kind"]), "pos": Vector2(bd["pos"][0], bd["pos"][1]), "anchor_ids": bd["anchor_ids"].map(func(i: Variant) -> int: return int(i))}
	var goal := Vector2(-1e9, -1e9) if doc["goal"] == null else Vector2(doc["goal"][0], doc["goal"][1])
	return {"id": str(doc["id"]), "width": float(doc["width"]), "height": float(doc["height"]),
		"solids": solids, "anchors": anchors, "enemies": enemies, "pits": pits, "checkpoints": cps, "start": cps[0],
		"goal": goal, "boss": boss,
		"grade": {"s_ticks": int(g["s_ticks"]), "a_ticks": int(g["a_ticks"]), "s_cuts": int(g["s_cuts"])}}
