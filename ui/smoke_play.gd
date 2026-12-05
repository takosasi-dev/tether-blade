# --smoke で部屋 1 を遊ぶ決まった入力の列(data/smoke.json)を、tick ごとの入力に開く。テストも同じ列を流す。
# 区間は {ticks, move_x, jump, tether, aim: [x, y]}。書いていない欄は 0・離している。
extends RefCounted

const PATH := "res://data/smoke.json"


## {room, inputs: [tick ごとの入力], expect: [出来事の種類]}。読めなければ空。
static func load_script() -> Dictionary:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(doc) != TYPE_DICTIONARY:
		return {}
	var inputs: Array = []
	for seg: Dictionary in doc["segments"]:
		var aim: Array = seg.get("aim", [0, 0])
		var one := {"move_x": float(seg.get("move_x", 0)), "move_y": 0.0, "aim_dir": Vector2(aim[0], aim[1]).normalized(),
			"jump": bool(seg.get("jump", false)), "tether": bool(seg.get("tether", false))}
		for i in int(seg["ticks"]):
			inputs.append(one)
	return {"room": int(doc["room"]), "inputs": inputs, "expect": doc["expect"]}
