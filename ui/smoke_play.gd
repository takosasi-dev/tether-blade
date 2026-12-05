# --smoke で遊ぶ決まった入力の列(data/smoke.json)を、tick ごとの入力に開く。テストも同じ列を流す。
# 流しは部屋ごとに {room, segments, expect}。区間は {ticks, move_x, move_y, jump, tether, slash, aim: [x, y]}。書いていない欄は 0・離している。
extends RefCounted

const PATH := "res://data/smoke.json"


## {runs: [{room, inputs: [tick ごとの入力], expect: [出来事の種類]}]}。読めなければ空。
static func load_script() -> Dictionary:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(doc) != TYPE_DICTIONARY or typeof(doc.get("runs")) != TYPE_ARRAY:
		return {}
	var runs: Array = []
	for run: Dictionary in doc["runs"]:
		var inputs: Array = []
		for seg: Dictionary in run["segments"]:
			var aim: Array = seg.get("aim", [0, 0])
			var one := {"move_x": float(seg.get("move_x", 0)), "move_y": float(seg.get("move_y", 0)),
				"aim_dir": Vector2(aim[0], aim[1]).normalized(), "jump": bool(seg.get("jump", false)),
				"tether": bool(seg.get("tether", false)), "slash": bool(seg.get("slash", false))}
			for i in int(seg["ticks"]):
				inputs.append(one)
		runs.append({"room": int(run["room"]), "inputs": inputs, "expect": run["expect"]})
	return {"runs": runs}
