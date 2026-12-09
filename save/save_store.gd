# 保存の読み書き(§9.10・共通 §3): user://save.json。区域の解放・コースごとの評価と一番の時間・設定・キーの割り当て(ゴーストの置き場もここが決める)。
# 読めない・形が違う時は壊れた物を save.broken.json に退避し、新しい save.json で始める(共通 §3)。書けなくても止めない。
# 写し元: parry-storm の save/save_store.gd(コミット c62babb)。面 → コース、判定のずれを外し、カメラの引きの強さを足した。
extends RefCounted

const B := preload("res://core/balance.gd")

const PATH := "user://save.json"
const VERSION := 1
const GRADES := ["B", "A", "S"]  # 後ろほど良い(§9.8: C は無い)
const ACTIONS := ["move_left", "move_right", "reel_in", "reel_out", "jump", "tether", "slash", "pause"]  # 割り当てを変えられる動作(§9.1)

var path: String
var data: Dictionary = {}
var broken := false  # 起動した時に読めず、退避して新しく始めた(タイトルに 1 行出す)
var write_failed := false


func _init(p_path: String = PATH) -> void:
	path = p_path
	load_data()


static func defaults() -> Dictionary:
	return {"version": VERSION, "areas_open": 1, "courses": {},
		"settings": {"sfx": B.DEFAULT_SFX, "shake": "full", "flash": true, "camera": B.DEFAULT_CAMERA, "ghost": true}, "keymap": {}}


## 退避する先(save.json → save.broken.json)。
func broken_path() -> String:
	return path.get_base_dir().path_join(path.get_file().get_basename() + ".broken.json")


func load_data() -> void:
	data = defaults()
	broken = false
	if not FileAccess.file_exists(path):
		return
	var read: Variant = parse(FileAccess.get_file_as_string(path))
	if read != null:
		data = read
		return
	broken = true
	DirAccess.copy_absolute(path, broken_path())
	save_data()


## 保存の文字を決まった形に直す。読めない・辞書でない・version が違う時は null。中の値が変な時は、その値だけ既定に戻す。
static func parse(text: String) -> Variant:
	var j := JSON.new()
	if j.parse(text) != OK or not (j.data is Dictionary):
		return null
	var v: Dictionary = j.data
	if not _is_num(v.get("version")) or int(v["version"]) != VERSION:
		return null
	var out := defaults()
	if _is_num(v.get("areas_open")):
		out["areas_open"] = clampi(int(v["areas_open"]), 1, B.AREAS)
	var cs: Variant = v.get("courses")
	if cs is Dictionary:
		for id: Variant in cs:
			var r: Variant = cs[id]
			if id is String and r is Dictionary and r.get("grade") in GRADES and _is_num(r.get("best_ticks")):
				out["courses"][id] = {"grade": r["grade"], "best_ticks": maxi(int(r["best_ticks"]), 0)}
	var se: Variant = v.get("settings")
	if se is Dictionary:
		if _is_num(se.get("sfx")):
			out["settings"]["sfx"] = clampf(float(se["sfx"]), 0.0, 1.0)
		if se.get("shake") in B.SHAKE_LEVELS:
			out["settings"]["shake"] = se["shake"]
		if se.get("flash") is bool:
			out["settings"]["flash"] = se["flash"]
		if se.get("ghost") is bool:  # Phase 4 で足した(無い古い保存は既定のあり)
			out["settings"]["ghost"] = se["ghost"]
		if _is_num(se.get("camera")):
			out["settings"]["camera"] = clampf(float(se["camera"]), 0.0, 1.0)
	var km: Variant = v.get("keymap")
	if km is Dictionary:
		for a: Variant in km:
			if a in ACTIONS and _is_num(km[a]) and int(km[a]) > 0:
				out["keymap"][a] = int(km[a])
	return out


static func _is_num(v: Variant) -> bool:
	return v is float or v is int


func save_data() -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	write_failed = f == null
	if f != null:
		f.store_string(JSON.stringify(data, "  ", false))
		f.close()
	return not write_failed


## a が b より良い記録か(評価が上、同じ評価なら時間が短い)。
static func better(a: Dictionary, b: Variant) -> bool:
	if not (b is Dictionary):
		return true
	var ga := GRADES.find(a["grade"])
	var gb := GRADES.find(b["grade"])
	return ga > gb or (ga == gb and int(a["best_ticks"]) < int(b["best_ticks"]))


func best(course_id: String) -> Variant:
	return data["courses"].get(course_id, null)


## コースが済んだ時に呼ぶ。一番なら置き換え、ボスなら次の区域を開ける(FR-18)。{prev, new_best, opened_area(開けた区域。無ければ 0)}
func record_course(course_id: String, grade: String, ticks: int, is_boss: bool, area: int) -> Dictionary:
	var prev: Variant = best(course_id)
	var now := {"grade": grade, "best_ticks": ticks}
	var out := {"prev": prev, "new_best": better(now, prev), "opened_area": 0}
	if out["new_best"]:
		data["courses"][course_id] = now
	if is_boss and area + 1 <= B.AREAS and int(data["areas_open"]) < area + 1:
		data["areas_open"] = area + 1
		out["opened_area"] = area + 1
	save_data()
	return out


## ゴースト(FR-27)の置き場: save.json の隣の ghosts/<コース>.bin(§9.10)。smoke・テストの別の保存は <名前>_ghosts/ に分ける。
func ghost_path(course_id: String) -> String:
	var base := path.get_file().get_basename()
	return path.get_base_dir().path_join("ghosts" if base == "save" else base + "_ghosts").path_join(course_id + ".bin")


func areas_open() -> int:
	return int(data["areas_open"])


func settings() -> Dictionary:
	return data["settings"]


## 設定を変えてすぐ書く(FR-22: すぐ効き、保存される。効かせるのは呼んだ側)。
func set_setting(key: String, value: Variant) -> void:
	data["settings"][key] = value
	save_data()


## キーボードの割り当て(動作 → physical_keycode)。書いていない動作は初期のまま(ui/input_setup.gd)。
func keymap() -> Dictionary:
	return data["keymap"]


func set_key(action: String, keycode: int) -> void:
	if keycode <= 0:
		data["keymap"].erase(action)
	else:
		data["keymap"][action] = keycode
	save_data()


func reset_keys() -> void:
	data["keymap"] = {}
	save_data()
