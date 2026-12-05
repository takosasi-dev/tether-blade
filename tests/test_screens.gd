# 画面一式の試験(§2・FR-21・FR-22・FR-23): 区域選択の札とコースの並び・コースを始める・一時停止の積み下ろし・コースの外では止めない・
# 設定のカメラの引き 0 で bot が走っても倍率がいつも 1(AC-10 を設定の道で)・メニューを押したボタンがコースに漏れない・
# キーの割り当てがマウスとパッドを残して差し替わる・壊れた保存ではタイトルに 1 行出る・結果の「次のコース」。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const Store := preload("res://core/course_store.gd")
const Save := preload("res://save/save_store.gd")
const Bot := preload("res://tests/bot.gd")
const InputSetup := preload("res://ui/input_setup.gd")
const CourseView := preload("res://ui/course_view.gd")
const MainScript := preload("res://ui/main.gd")
const Title := preload("res://ui/title.gd")
const AreaSelect := preload("res://ui/area_select.gd")
const Pause := preload("res://ui/pause.gd")
const Result := preload("res://ui/result.gd")

const PATH := "user://test_screens_save.json"


func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


func _clean() -> void:
	for p: String in [PATH, "user://test_screens_save.broken.json"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _main() -> Node2D:
	_clean()
	var m: Node2D = MainScript.new()
	m.save_path = PATH
	_root().add_child(m)
	return m


func test_area_select_lists_area1() -> bool:
	var m := _main()
	ok(m.screen is Title, "タイトルから")
	m.show_area(1)
	var a: Node = m.screen
	ok(a is AreaSelect, "区域選択")
	eq(a.course_buttons.size(), 7, "コース 6 とボス 1")
	ok(a.course_buttons[6].text.begins_with("1-B"), "最後はボス: %s" % a.course_buttons[6].text)
	ok(not a.area_buttons[0].disabled and a.area_buttons[1].disabled, "区域 1 だけ押せる")
	m.free()
	_clean()
	return true


func test_pause_stack_and_auto_pause() -> bool:
	var m := _main()
	m.open_pause("")
	eq(m.stack.size(), 0, "コースの外では止めない")
	m.start_course(1, 1)
	ok(m.course_view != null and m.course_view.world.course["id"] == "1-1", "1-1 を始めた")
	m._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok(m.top() is Pause and m.top().reason == S.PAUSE_FOCUS, "窓から離れたら止まる")
	eq(m.course_view.process_mode, Node.PROCESS_MODE_DISABLED, "下のコースは止まる")
	ok(m.course_view.visible, "下のコースは見える")
	m._on_joy(0, false)
	eq(m.stack.size(), 1, "止まっている時はもう積まない")
	ok(m.top().get_parent() is CanvasLayer, "一時停止はコースのカメラに引きずられない層にある")
	m.pop()
	eq(m.course_view.process_mode, Node.PROCESS_MODE_INHERIT, "続けると動く")
	m._on_joy(0, false)
	ok(m.top() is Pause and m.top().reason == S.PAUSE_PAD, "パッドが抜けたら止まる")
	m.free()
	_clean()
	return true


func test_camera_setting_zero_keeps_zoom_one_with_bot() -> bool:
	# AC-10 を設定の道で: 設定のカメラの引き 0 → bot でコースを走る → 全フレームでカメラの倍率 1
	var v: Node2D = CourseView.new()
	v.course_data = Store.load_course(1, 2)["course"]
	_root().add_child(v)
	v.apply_settings({"shake": "full", "flash": true, "camera": 0.0})
	v.bot = Bot.new(v.course_data)
	v.steps_per_frame = 2
	var max_speed := 0.0
	var bad := 0
	for frame in 1500:
		v._process(1.0 / 60.0)
		max_speed = maxf(max_speed, v.world.mover.vel.length())
		if v.camera.zoom != Vector2.ONE or v.rig.zoom != 1.0:
			bad += 1
	ok(max_speed > B.TUNING["TIER_SPEED_3"], "速く走った: %d" % max_speed)
	eq(bad, 0, "倍率が 1 でないフレーム")
	v.apply_settings({"shake": "full", "flash": true, "camera": 1.0})
	eq(v.world.tuning["CAMERA_ZOOM_STRENGTH"], 1.0, "設定を戻すとその場で効く")
	v.free()
	return true


func test_menu_click_does_not_leak_into_course() -> bool:
	# 「はじめる」などを左クリックした押しが、コースの最初の tick の「刺す」にならない。一度離せば効く
	InputSetup.setup()
	Input.action_press("tether")
	var v: Node2D = CourseView.new()
	v.course_data = Store.load_course(1, 1)["course"]
	_root().add_child(v)
	eq(v._read_input()["tether"], false, "押したまま始めたら渡さない")
	Input.action_release("tether")
	eq(v._read_input()["tether"], false, "離した")
	Input.action_press("tether")
	eq(v._read_input()["tether"], true, "押し直すと刺す")
	Input.action_release("tether")
	v.free()
	return true


func test_dev_room_goal_does_not_finish() -> bool:
	# デバッグの exe で開発の部屋へ入ってゴールしても、結果の画面へ行かず保存もしない(R でやり直すだけ)
	var v: Node2D = CourseView.new()
	_root().add_child(v)
	v.load_room(1)
	var got := []
	v.finished.connect(func(info: Dictionary) -> void: got.append(info))
	v.world.mover.reset_at(v.world.course["goal"])
	v.world.step({"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false})
	eq(v.world.state(), "clear", "ゴールした")
	for i in 120:
		v._process(1.0 / 30.0)
	eq(got, [], "開発の部屋では finished を出さない")
	v.course_data = Store.load_course(1, 1)["course"]
	v.room = 0
	v.restart()
	v.world.mover.reset_at(v.world.course["goal"])
	v.world.step({"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false})
	for i in 120:
		v._process(1.0 / 30.0)
	eq(got.size(), 1, "区域のコースでは finished を 1 回出す")
	v.free()
	return true


func test_keymap_replaces_keys_only() -> bool:
	InputSetup.setup({"jump": KEY_K, "tether": KEY_J})
	var keys := func(a: String) -> Array:
		return InputMap.action_get_events(a).filter(func(e: InputEvent) -> bool: return e is InputEventKey).map(
			func(e: InputEvent) -> int: return (e as InputEventKey).physical_keycode)
	eq(keys.call("jump"), [KEY_K], "跳ぶは K だけ")
	eq(keys.call("tether"), [KEY_J], "刺すに J")
	ok(InputMap.action_get_events("tether").any(func(e: InputEvent) -> bool: return e is InputEventMouseButton), "刺すのマウス左は残る")
	ok(InputMap.action_get_events("jump").any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton), "跳ぶのパッド A は残る")
	InputSetup.setup()
	eq(keys.call("jump"), [KEY_SPACE], "初期に戻る")
	return true


func test_broken_save_note_on_title() -> bool:
	_clean()
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("{ 壊れている")
	f.close()
	var m: Node2D = MainScript.new()
	m.save_path = PATH
	_root().add_child(m)
	ok(m.save.broken, "壊れていると分かる")
	eq(m.screen.note, S.SAVE_BROKEN, "タイトルに 1 行")
	ok(FileAccess.file_exists("user://test_screens_save.broken.json"), "save.broken.json ができた")
	m.free()
	_clean()
	return true


func test_result_next_course_and_boss_has_none() -> bool:
	var m := _main()
	for n in [6, 7]:
		m.start_course(1, n)
		m._on_course_finished({"grade": "B", "ticks": 9000, "cuts": 0, "ground_ticks": 10})
		var r: Node = m.screen
		ok(r is Result, "結果")
		eq(r.first.text, S.NEXT if n == 6 else S.RETRY, "1-%d の結果の最初のボタン" % n)
	eq(m.save.areas_open(), 2, "ボスの結果で区域 2 が開いた")
	m.free()
	_clean()
	return true
