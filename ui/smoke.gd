# --smoke(§9.10・共通 §3): 窓なしで、画面を本物の入力(マウスの左クリック・ゲームパッドの A・B・十字キー・動作)で通す。
# タイトル(マウスで「はじめる」)→ 区域選択 → 1-1 を bot で遊ぶ → 結果 → 保存される → 次のコース → 一時停止と続ける → 窓から離れて自動で止まる →
# 区域選択 → タイトル → 設定(音量・揺れ・白い光(マウス)・カメラの引きを変えて保存される)→ 一時停止から設定を変えてその場で効く →
# ボスを bot で倒して区域 2 が開く → 開発の部屋を data/smoke.json の入力の列で流す(敵 6 種が描かれる・調整画面はデバッグの exe だけ)。全部通れば SMOKE_OK。
extends Node

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const Save := preload("res://save/save_store.gd")
const Title := preload("res://ui/title.gd")
const AreaSelect := preload("res://ui/area_select.gd")
const Result := preload("res://ui/result.gd")
const Pause := preload("res://ui/pause.gd")
const Settings := preload("res://ui/settings.gd")
const CourseView := preload("res://ui/course_view.gd")
const SmokePlay := preload("res://ui/smoke_play.gd")

var main: Node2D


func _ready() -> void:
	run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## ゲームパッドのボタンを押して離す(メニューのボタンは離した時に押される)。
func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _action(action: String) -> void:
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


## マウスを c の真ん中へ動かし、左ボタンを押して離す。
func _click(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	get_viewport().push_input(m, true)  # 窓なしの窓は 64×64 なので、画面の座標のまま渡す
	await _frames(2)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		get_viewport().push_input(e, true)
		await _frames(2)


func _wait(cond: Callable, seconds: float) -> bool:
	var start := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - start > seconds * 1000.0:
			return false
		await get_tree().process_frame
	return true


func _focus_text() -> String:
	var f := get_viewport().gui_get_focus_owner()
	return f.text if f is Button else str(f)


func _saved() -> Dictionary:
	var v: Variant = Save.parse(FileAccess.get_file_as_string(main.SMOKE_SAVE)) if FileAccess.file_exists(main.SMOKE_SAVE) else null
	return v if v is Dictionary else {}


func run() -> void:
	await _frames(3)
	var bad: Array = []
	if not await _flow():
		bad.append("flow")
	if not await _settings():
		bad.append("settings")
	if not await _boss():
		bad.append("boss")
	if not await _dev_rooms():
		bad.append("dev_rooms")
	print("SMOKE %s" % ("ok" if bad.is_empty() else "NG " + ",".join(bad)))
	if bad.is_empty():
		print("SMOKE_OK")
	get_tree().quit(0 if bad.is_empty() else 1)


## タイトル → 区域選択 → 1-1 を bot で → 結果と保存 → 次のコース → 一時停止 → 自動の一時停止 → 区域選択 → タイトル。
func _flow() -> bool:
	var title_ok: bool = main.screen is Title and _focus_text() == S.START
	await _click(main.screen.first)
	var area_ok := await _wait(func() -> bool: return main.screen is AreaSelect, 5.0)
	print("SMOKE title focus=%s mouse_click_to_area=%s area_focus=%s" % [title_ok, area_ok, _focus_text()])
	main.bot_play = true
	await _pad(JOY_BUTTON_A)
	var played := await _wait(func() -> bool: return main.screen is Result, B.SMOKE_WAIT_SECONDS)
	main.bot_play = false
	var rec: Variant = _saved().get("courses", {}).get("1-1")
	var grade: String = main.screen.info["grade"] if played else "-"
	print("SMOKE play 1-1 result=%s grade=%s saved=%s focus=%s" % [played, grade, rec, _focus_text()])
	await _pad(JOY_BUTTON_A)
	var next_ok := await _wait(func() -> bool: return main.course_view != null and main.course_view.world.course["id"] == "1-2", 5.0)
	await _frames(3)
	await _action("pause")
	var paused: bool = main.top() is Pause
	if paused:
		await _click(main.top().first)  # 「続ける」をマウスで(カメラが動いていても一時停止の画面が画面の上にあること)
	var resumed: bool = main.stack.is_empty() and main.course_view.process_mode == Node.PROCESS_MODE_INHERIT
	main._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(2)
	var auto: bool = main.top() is Pause and main.top().reason == S.PAUSE_FOCUS
	for i in 3:
		await _pad(JOY_BUTTON_DPAD_DOWN)
	var to_area := _focus_text()
	await _pad(JOY_BUTTON_A)
	var back_area := await _wait(func() -> bool: return main.screen is AreaSelect, 5.0)
	await _pad(JOY_BUTTON_B)
	var back_title := await _wait(func() -> bool: return main.screen is Title, 5.0)
	print("SMOKE pause next=%s paused=%s resumed=%s auto=%s focus=%s to_area=%s to_title=%s" % [next_ok, paused, resumed, auto, to_area, back_area, back_title])
	return title_ok and area_ok and played and rec != null and next_ok and paused and resumed and auto and to_area == S.TO_AREA and back_area and back_title


## タイトル → 設定: 音量を 1 段下げ・揺れを 1 つ替え・白い光をマウスで切り・カメラの引きを 1 段下げる → 保存される。
## 一時停止から設定を開いてカメラの引きを 0 にすると、下のコースにその場で効く。
func _settings() -> bool:
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	var open := await _wait(func() -> bool: return main.top() is Settings, 5.0)
	if not open:
		print("SMOKE settings open=false")
		return false
	var s: Node = main.top()
	await _pad(JOY_BUTTON_DPAD_LEFT)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	await _click(s.flash)
	s.camera.grab_focus()
	await _pad(JOY_BUTTON_DPAD_LEFT)
	var st: Dictionary = _saved().get("settings", {})
	var want := {"sfx": B.DEFAULT_SFX - B.SFX_STEP, "shake": B.SHAKE_ORDER[1], "flash": false, "camera": B.DEFAULT_CAMERA - B.CAMERA_STEP}
	var saved_ok := st.size() == want.size() and want.keys().all(func(k: String) -> bool:
		return is_equal_approx(float(st[k]), float(want[k])) if want[k] is float else st[k] == want[k])
	print("SMOKE settings saved=%s want=%s bus_db=%.1f" % [st, want, AudioServer.get_bus_volume_db(0)])
	await _pad(JOY_BUTTON_B)
	var closed: bool = main.top() is Title
	main.start_course(1, 1)
	await _frames(3)
	main.open_pause("")
	for i in 2:
		await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	var from_pause := await _wait(func() -> bool: return main.top() is Settings, 5.0)
	if from_pause:
		main.top().camera.value = 0.0
	var cam: float = main.course_view.tuning["CAMERA_ZOOM_STRENGTH"]
	var shake: float = main.course_view.fx.shake_scale
	print("SMOKE settings closed=%s from_pause=%s course_camera=%.2f course_shake=%.2f" % [closed, from_pause, cam, shake])
	return saved_ok and closed and from_pause and cam == 0.0 and shake == B.SHAKE_LEVELS[B.SHAKE_ORDER[1]]


## ボスを bot で倒す → 結果 → 区域 2 が開いたと保存される。ボスが描かれた。
func _boss() -> bool:
	main.bot_play = true
	main.start_course(1, 7)
	var v: Node2D = main.course_view
	var got := {}  # 済んだ時に、画面が消える前に控える
	v.finished.connect(func(_info: Dictionary) -> void:
		got["drawn"] = v.view.kinds_drawn.keys().filter(func(k: String) -> bool: return k.begins_with("boss_1:"))
		got["hits"] = v.seen.has("boss_hit") and v.seen.has("boss_down"))
	var result := await _wait(func() -> bool: return main.screen is Result, B.SMOKE_WAIT_SECONDS)
	var cleared := got.has("drawn")
	var drawn: Array = got.get("drawn", [])
	var hits: bool = got.get("hits", false)
	main.bot_play = false
	var opened: int = main.screen.info["rec"]["opened_area"] if result else 0
	var areas: int = int(_saved().get("areas_open", 1))
	drawn.sort()
	print("SMOKE boss cleared=%s hits=%s result=%s opened_area=%d saved_areas=%d drawn=%s" % [cleared, hits, result, opened, areas, ",".join(drawn)])
	return cleared and hits and result and opened == 2 and areas == 2 and not drawn.is_empty()


## 開発の部屋(動きの部屋と敵の部屋)を data/smoke.json の入力の列で流し、流しごとに期待した出来事が出て、敵 6 種が描かれる。
## 最後に調整画面を開けてみる(リリースの exe では開かない AC-9、デバッグでは開く)。
func _dev_rooms() -> bool:
	var script := SmokePlay.load_script()
	if script.is_empty():
		print("SMOKE data/smoke.json を読めない")
		return false
	var missing: Array = []
	var drawn := {}
	var v: Node2D = null
	for run: Dictionary in script["runs"]:
		v = CourseView.new()
		main._set_screen(v)
		v.load_room(run["room"])
		v.steps_per_frame = B.MAX_STEPS_PER_FRAME * 3
		v.feed = run["inputs"]
		await _wait(func() -> bool: return v.feed.is_empty() or v.world.state() != "play", B.SMOKE_WAIT_SECONDS)
		await _frames(2)
		for t: String in run["expect"]:
			if not t in v.seen:
				missing.append("%d:%s" % [run["room"], t])
		for k: String in v.view.kinds_drawn:
			drawn[k] = true
		print("SMOKE room=%d ticks=%d events=%s" % [run["room"], v.world.tick, ",".join(v.seen)])
	v.toggle_tuning()
	var opened: bool = v.panel != null and v.panel.visible
	var all_kinds := B.ENEMY.keys().all(func(k: String) -> bool: return drawn.keys().any(func(d: String) -> bool: return d.begins_with(k + ":")))
	var keys: Array = drawn.keys()
	keys.sort()
	print("SMOKE dev_rooms runs=%d missing=%s tuning=%s debug=%s frames=%d drawn=%s" % [script["runs"].size(), ",".join(missing),
		"open" if opened else "locked", OS.is_debug_build(), v.actor.frames_seen, ",".join(keys)])
	return missing.is_empty() and opened == OS.is_debug_build() and all_kinds and v.actor.sprite_frames != null
