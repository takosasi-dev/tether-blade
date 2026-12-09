# 保存のテスト(save/save_store.gd): 無い時は既定・壊れた save.json は save.broken.json に退避して新しく始める(共通 §3)・
# コースの一番は評価が上か同じ評価で速い時だけ置き換える・ボスで次の区域が開く(FR-18)・設定と割り当てが読み直しても残る。
# 写し元: parry-storm の tests/test_save.gd(コミット c62babb)。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const Save := preload("res://save/save_store.gd")

const PATH := "user://test_save.json"


func _clean() -> void:
	for p: String in [PATH, "user://test_save.broken.json"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _write(text: String) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_missing_file_starts_with_defaults() -> bool:
	_clean()
	var s := Save.new(PATH)
	eq(s.data, Save.defaults(), "既定")
	ok(not s.broken, "壊れていない")
	ok(not FileAccess.file_exists(PATH), "読むだけでは書かない")
	_clean()
	return true


func test_broken_save_is_moved_aside_and_new_one_starts() -> bool:
	for text: String in ["{ これは json でない", "[1, 2]", "{\"version\": 99, \"areas_open\": 4}", ""]:
		_clean()
		_write(text)
		var s := Save.new(PATH)
		ok(s.broken, "壊れていると分かる: %s" % text)
		eq(s.broken_path(), "user://test_save.broken.json", "退避先の名前")
		ok(FileAccess.file_exists(s.broken_path()), "save.broken.json ができる")
		eq(FileAccess.get_file_as_string(s.broken_path()), text, "退避した物は元のまま")
		eq(Save.parse(FileAccess.get_file_as_string(PATH)), Save.defaults(), "新しい save.json は既定の形で読める")
		eq(s.areas_open(), 1, "新しく始まる")
	_clean()
	return true


func test_bad_values_fall_back_one_by_one() -> bool:
	_clean()
	_write(JSON.stringify({"version": 1, "areas_open": 9, "courses": {"1-1": {"grade": "C", "best_ticks": 10}, "1-2": {"grade": "A", "best_ticks": 300}},
		"settings": {"sfx": 3, "shake": "big", "flash": "yes", "camera": -2}, "keymap": {"jump": 75, "dance": 70, "tether": -1}}))
	var s := Save.new(PATH)
	ok(not s.broken, "形は読める")
	eq(s.areas_open(), B.AREAS, "区域は上限まで")
	eq(s.data["courses"].keys(), ["1-2"], "知らない評価の記録は捨てる(C は無い)")
	eq(s.settings(), {"sfx": 1.0, "shake": "full", "flash": true, "camera": 0.0, "ghost": true}, "変な設定は既定に戻す(音量と引きは範囲に切る)")
	eq(s.keymap(), {"jump": 75}, "知らない動作と変な値は捨てる")
	_clean()
	return true


func test_best_record_rules() -> bool:
	_clean()
	var s := Save.new(PATH)
	var r := s.record_course("1-1", "B", 9000, false, 1)
	ok(r["new_best"] and r["prev"] == null, "初めては一番")
	ok(s.record_course("1-1", "A", 12000, false, 1)["new_best"], "評価が上なら遅くても一番")
	ok(not s.record_course("1-1", "B", 5000, false, 1)["new_best"], "評価が下なら速くても違う")
	ok(not s.record_course("1-1", "A", 12000, false, 1)["new_best"], "同じ評価・同じ時間は違う")
	ok(s.record_course("1-1", "A", 11000, false, 1)["new_best"], "同じ評価で速ければ一番")
	eq(Save.new(PATH).best("1-1"), {"grade": "A", "best_ticks": 11000}, "読み直しても残る")
	eq(r["opened_area"], 0, "普通のコースでは区域は開かない")
	_clean()
	return true


func test_boss_opens_next_area_once() -> bool:
	_clean()
	var s := Save.new(PATH)
	eq(s.record_course("1-B", "A", 3000, true, 1)["opened_area"], 2, "ボス 1 で区域 2")
	eq(s.record_course("1-B", "S", 2000, true, 1)["opened_area"], 0, "2 回目は開けない")
	eq(Save.new(PATH).areas_open(), 2, "読み直しても開いている")
	eq(s.record_course("4-B", "A", 3000, true, 4)["opened_area"], 0, "区域 4 の先は無い")
	eq(s.areas_open(), 2, "区域 4 のボスでも区域の数を超えない")
	_clean()
	return true


func test_settings_and_keys_persist() -> bool:
	_clean()
	var s := Save.new(PATH)
	s.set_setting("shake", "0")
	s.set_setting("flash", false)
	s.set_setting("sfx", 0.3)
	s.set_setting("camera", 0.0)
	s.set_key("jump", KEY_K)
	var t := Save.new(PATH)
	eq(t.settings(), {"sfx": 0.3, "shake": "0", "flash": false, "camera": 0.0, "ghost": true}, "設定が残る")
	eq(t.keymap(), {"jump": KEY_K}, "割り当てが残る")
	t.reset_keys()
	eq(Save.new(PATH).keymap(), {}, "初期に戻す")
	_clean()
	return true
