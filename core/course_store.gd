# data/courses/ の json(§9.8 の形)の読み込みと検査。Phase 1 は動きの部屋 5 つ(§9.7、data/courses/tuning/1〜5.json)だけ。
# 検査: 形・杭の id の重複・杭と始めの位置が部屋の中・チェックポイントが床の上・杭から杭へ届くかの簡易な見積(§9.8)。
# スタートは checkpoints の最初(足元の位置)。部屋の一覧はフォルダを走査せず、固定の表で持つ(書き出しの pck でも同じに読む)。
extends RefCounted

const ROOMS := ["res://data/courses/tuning/1.json", "res://data/courses/tuning/2.json", "res://data/courses/tuning/3.json",
	"res://data/courses/tuning/4.json", "res://data/courses/tuning/5.json"]
const MAX_HEIGHT := 1440  # §9.8: 2 画面分まで
const ON_FLOOR_PX := 1.0  # チェックポイントの足元と床の上面の差の許し


## 読めて検査を通れば {course, errors: []}、だめなら {course: {}, errors: [...]}。
static func load_path(path: String, check_reach: bool, reach: float) -> Dictionary:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(doc) != TYPE_DICTIONARY:
		return {"course": {}, "errors": ["%s を json として読めない" % path]}
	var errors := validate(doc, check_reach, reach)
	return {"course": {} if not errors.is_empty() else to_course(doc), "errors": errors}


## 動きの部屋 n(1〜5)。部屋 1 は杭 1 本、部屋 4 は杭の間が刺せる距離より遠い(離して飛んで届かせる)ので、杭から杭の見積は外す。
static func load_room(n: int) -> Dictionary:
	return load_path(ROOMS[n - 1], false, 0.0)["course"]


static func validate(doc: Dictionary, check_reach: bool, reach: float) -> Array:
	var e: Array = []
	for key: String in ["version", "id", "width", "height", "solids", "anchors", "enemies", "pits", "checkpoints", "goal"]:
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
	if doc["checkpoints"].is_empty():
		e.append("チェックポイントが無い(最初がスタート)")
	for c: Variant in doc["checkpoints"]:
		var p := Vector2(c[0], c[1])
		if not bounds.has_point(p) or not _on_floor(p, solids):
			e.append("チェックポイント %s が床の上でない" % [c])
	if check_reach and points.size() > 1:
		for i in points.size():
			var near := false
			for j in points.size():
				if i != j and points[i].distance_to(points[j]) <= reach:
					near = true
			if not near:
				e.append("杭 %d から %d px 以内に次の杭が無い" % [int(doc["anchors"][i]["id"]), int(reach)])
	return e


static func _on_floor(p: Vector2, solids: Array) -> bool:
	for r: Rect2 in solids:
		if absf(r.position.y - p.y) <= ON_FLOOR_PX and p.x >= r.position.x and p.x <= r.end.x:
			return true
	return false


## 検査を通った json を、core が使う形に直す: {id, width, height, solids: [Rect2], anchors: [{id, pos}], start: Vector2}
static func to_course(doc: Dictionary) -> Dictionary:
	var anchors: Array = []
	for a: Dictionary in doc["anchors"]:
		anchors.append({"id": int(a["id"]), "pos": Vector2(a["pos"][0], a["pos"][1])})
	var solids: Array = []
	for s: Array in doc["solids"]:
		solids.append(Rect2(s[0], s[1], s[2], s[3]))
	var c: Array = doc["checkpoints"][0]
	return {"id": str(doc["id"]), "width": float(doc["width"]), "height": float(doc["height"]),
		"solids": solids, "anchors": anchors, "start": Vector2(c[0], c[1])}
