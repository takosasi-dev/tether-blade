# 画面の決まりの試験: カメラの引き 0 で倍率がいつも 1(INV-6・AC-10)、調整画面のつまみ・保存・読み込み、
# 調整画面とマウスのぶつかり(gate)、糸をつかむ手が 自分→杭 の線の上、デバッグの版で調整画面が開く(リリースは smoke で見る)、
# 揺れ 0 でカメラがずれない・白い光を切ったら光らせない(共通 §4)、敵の部屋を画面ごと動かして描ける。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Store := preload("res://core/course_store.gd")
const Bot := preload("res://tests/bot.gd")
const CameraRig := preload("res://ui/camera_rig.gd")
const RoomView := preload("res://ui/room_view.gd")
const TuningPanel := preload("res://ui/tuning_panel.gd")
const Main := preload("res://ui/main.gd")
const MainScene := preload("res://ui/main.tscn")
const Fx := preload("res://ui/fx.gd")
const S := preload("res://core/strings.gd")

const VIEW := Vector2(1280, 720)


func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


## bot で部屋を遊びながら、1 フレーム 2 tick(60 fps)でカメラを動かし、毎フレームの倍率を返す。
func _zooms(n: int, strength: float) -> Array:
	var c := Store.load_room(n)
	var w := World.new(c, 1)
	w.set_tuning({"CAMERA_ZOOM_STRENGTH": strength})
	var bot := Bot.new(c)
	var rig := CameraRig.new()
	rig.snap_to(w.snapshot(), w.tuning, VIEW)
	var zooms: Array = []
	for frame in 900:
		for k in 2:
			w.step(bot.input_for(w.snapshot(), w.tuning))
		rig.update(w.snapshot(), w.tuning, VIEW, 1.0 / 60.0)
		zooms.append(rig.zoom)
	return zooms


func test_camera_zoom_strength_zero_is_one() -> bool:
	for n in [2, 5]:
		var zooms := _zooms(n, 0.0)
		ok(zooms.all(func(z: float) -> bool: return z == 1.0), "部屋 %d: 引き 0 で倍率が 1 でないフレームがある" % n)
		var pulled := _zooms(n, 1.0)
		ok(pulled.min() < 0.97, "部屋 %d: 引き 1 なら速い時に引く: %s" % [n, pulled.min()])
		ok(pulled.min() >= B.TUNING["CAMERA_ZOOM_MIN"] - 0.001, "引きの下限を守る")
	return true


func test_camera_looks_ahead() -> bool:
	var snap := {"player": {"pos": Vector2(1000, 500), "vel": Vector2(B.TUNING["MAX_SPEED"], 0)}}
	var c := CameraRig.target_center(snap, B.TUNING, VIEW)
	ok(c.x > 1000.0 + 0.3 * VIEW.x, "速さの上限で、画面の幅の CAMERA_LOOKAHEAD だけ先を映す: %s" % c)
	return true


func test_tuning_table_matches_ranges() -> bool:
	eq(B.TUNING.keys(), B.TUNING_RANGE.keys(), "つまみの範囲が全部の値にある")
	for key: String in B.TUNING:
		var r: Array = B.TUNING_RANGE[key]
		ok(r[0] <= B.TUNING[key] and B.TUNING[key] <= r[1], "%s の初期値が範囲の中" % key)
	return true


func test_gate_blocks_mouse_over_panel_and_typing() -> bool:
	var inp := {"move_x": 1.0, "move_y": -1.0, "aim_dir": Vector2.RIGHT, "jump": true, "tether": true}
	inp["slash"] = true
	eq(Main.gate(inp, false, false), inp, "何も無ければそのまま")
	eq(Main.gate(inp, true, false)["slash"], false, "調整画面の上では斬らない")
	var over := Main.gate(inp, true, false)
	eq([over["tether"], over["aim_dir"], over["move_x"]], [false, Vector2.ZERO, 1.0], "調整画面の上では刺さない・狙わない")
	var typing := Main.gate(inp, false, true)
	eq([typing["move_x"], typing["move_y"], typing["jump"], typing["tether"]], [0.0, 0.0, false, true], "打っている間はキーで動かない")
	return true


func test_panel_rows_focus_and_save_load() -> bool:
	var panel: TuningPanel = TuningPanel.new()
	_root().add_child(panel)
	eq(panel.sliders.keys(), B.TUNING.keys(), "全部の値につまみ")
	ok(panel.sliders.values().all(func(s: HSlider) -> bool: return s.focus_mode == Control.FOCUS_NONE), "つまみはフォーカスを持たない")
	var got: Array = []
	panel.values_changed.connect(func(v: Dictionary) -> void: got.append(v))
	panel.sliders["G"].value = 2400.0
	eq(got.size(), 1, "つまみを動かすと 1 回知らせる")
	eq(got[-1]["G"], 2400.0, "知らせた値")
	eq(panel.spins["G"].value, 2400.0, "数値の欄も動く")
	var path := panel.save("test_ui の保存")
	ok(FileAccess.file_exists(path), "保存した: %s" % path)
	ok("test_ui の保存" in panel.saved_names(), "保存した名前が一覧にある")
	panel.set_all(B.TUNING)
	eq(panel.values["G"], B.TUNING["G"], "初期値に戻した")
	ok(panel.load_named("test_ui の保存"), "読み込めた")
	eq(panel.values["G"], 2400.0, "読み込んだ値")
	eq(panel.sliders["G"].value, 2400.0, "つまみも読み込んだ値")
	eq(panel.save("  "), "", "空の名前は保存しない")
	DirAccess.remove_absolute(path)
	panel.free()
	return true


func test_hand_on_rope_line() -> bool:
	var pos := Vector2(300, 400)
	for anchor: Vector2 in [Vector2(500, 100), Vector2(100, 120), Vector2(310, 380)]:
		var hand := RoomView.hand_point(pos, anchor)
		var d := (anchor - pos).normalized()
		ok(absf(d.cross(hand - pos)) < 0.001, "手が 自分→杭 の線の上")
		ok(hand.distance_to(pos) <= minf(B.HAND_OFFSET, pos.distance_to(anchor)) + 0.001, "手は杭を越えない")
		var rot := (anchor - pos).angle() + PI / 2
		ok(Vector2.UP.rotated(rot).distance_to(d) < 0.001, "回した絵の上が杭を向く(左右どちら向きでも回し方は同じ)")
	return true


func test_main_opens_tuning_in_debug_and_applies() -> bool:
	var main: Node = MainScene.instantiate()
	_root().add_child(main)
	ok(OS.is_debug_build(), "テストはデバッグの版で回る(リリースの閉じ方は exe の smoke で見る)")
	main.toggle_tuning()
	ok(main.panel != null and main.panel.visible, "デバッグでは F1 で開く")
	main.panel.sliders["G"].value = 1000.0
	eq(main.world.tuning["G"], 1000.0, "つまみが core の値に届く")
	main.load_room(3)
	eq(main.world.tuning["G"], 1000.0, "部屋を替えても値が残る")
	eq(main.world.course["id"], "tuning-3", "部屋 3")
	main.toggle_tuning()
	ok(not main.panel.visible, "もう一度で閉じる")
	main.free()
	return true


func test_number_field_releases_focus() -> bool:
	# 数値の欄に打って値が決まったら、フォーカスを外す(外さないと A/D・Space が効かないまま、main.gate)
	var panel: TuningPanel = TuningPanel.new()
	_root().add_child(panel)
	var vp := panel.get_viewport()
	var edit: LineEdit = panel.spins["G"].get_line_edit()
	edit.grab_focus()
	ok(vp.gui_get_focus_owner() == edit, "数値の欄にフォーカスが入った")
	panel.spins["G"].value = 2000.0
	ok(not vp.gui_get_focus_owner() is LineEdit, "値が決まるとフォーカスが外れる")
	panel._name_edit.grab_focus()
	panel.save("")
	ok(not vp.gui_get_focus_owner() is LineEdit, "保存を押すと名前の欄からも外れる")
	panel.free()
	return true


func test_no_rotation_when_tethered_on_ground() -> bool:
	# 地面に立ったまま刺さっている時は、立つ・走るの絵を杭の向きへ回さない。空中で振っている時だけ回す
	var main: Node = MainScene.instantiate()
	_root().add_child(main)
	var w: World = main.world
	for i in 20:
		w.step({"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false})
	var m: Variant = w.mover
	m.anchor_id = 1
	m.rope_length = m.pos.distance_to(w.course["anchors"][0]["pos"])
	ok(m.grounded and w.snapshot()["rope"]["attached"], "地面で刺さっている")
	main._show(0.0)
	eq(main.body.rotation, 0.0, "地面では回さない")
	m.pos.y -= 200.0
	m.grounded = false
	main._show(0.0)
	ok(main.body.rotation != 0.0, "空中で振っている時は回す")
	main.free()
	return true


func test_zoom_strength_to_zero_snaps_to_one() -> bool:
	var t: Dictionary = B.TUNING.duplicate()
	var snap := {"player": {"pos": Vector2(500, 500), "vel": Vector2(B.TUNING["MAX_SPEED"], 0)}}
	var rig := CameraRig.new()
	rig.snap_to(snap, t, VIEW)
	ok(rig.zoom < 0.9, "速い時は引いている: %s" % rig.zoom)
	t["CAMERA_ZOOM_STRENGTH"] = 0.0
	rig.update(snap, t, VIEW, 1.0 / 60.0)
	eq(rig.zoom, 1.0, "途中で引き 0 にすると、その場で倍率 1")
	return true


func test_shake_zero_and_flash_off() -> bool:
	# 共通 §4: 揺れ 0 ならカメラのずれはいつも (0, 0)、光を切ったら光る敵を持たない。普通なら揺れて光る
	var events := [{"type": "cut", "enemy": 1, "tier": 3}, {"type": "bounce_off", "enemy": 2}, {"type": "hurt", "hp": 2}]
	var on := Fx.new()
	var off := Fx.new()
	off.shake_scale = 0.0
	off.flash_on = false
	for e: Dictionary in events:
		on.on_event(e, 1000)
		off.on_event(e, 1000)
	var moved := false
	for ms in range(1000, 1000 + int(B.SHAKE_MS) + 50, 5):
		eq(off.offset(ms), Vector2.ZERO, "揺れ 0 でずれない(%d ms)" % ms)
		eq(off.flash_ids(ms), [], "光を切ったら光らない")
		moved = moved or on.offset(ms) != Vector2.ZERO
	ok(moved, "揺れが普通なら揺れる")
	eq(on.flash_ids(1010), [1, 2], "斬った敵と跳ね返した敵が光る")
	eq(on.flash_ids(1000 + B.FLASH_MS), [], "FLASH_MS で消える")
	var half := Fx.new()
	half.shake_scale = B.SHAKE_LEVELS["half"]
	half.on_event(events[2], 1000)
	ok(half.offset(1001).length() <= B.SHAKE_HURT * 0.5 * 1.5 + 1.0, "半分の揺れは小さい")
	return true


func test_room_names_match_rooms() -> bool:
	eq(S.ROOM_NAMES.size(), Store.ROOMS.size(), "部屋の名前が部屋の数だけ")
	return true


func test_main_plays_enemy_rooms() -> bool:
	# 敵の部屋を画面ごと動かす: 走って跳んで斬るボタンを押し、出来事を画面に渡して描く(スクリプトエラーが出ないこと)
	var main: Node = MainScene.instantiate()
	_root().add_child(main)
	for n in range(Store.TUNING_ROOMS + 1, Store.ROOMS.size() + 1):
		main.load_room(n)
		var seen := {}
		for i in 900:
			var inp := {"move_x": 1.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": i % 90 < 20,
				"tether": false, "slash": i % 30 == 0}
			main.world.step(inp)
			var evs: Array = main.world.events()
			for e: Dictionary in evs:
				seen[e["type"]] = true
			main._handle(evs)
			if i % 2 == 0:
				main._show(1.0 / 60.0)
		ok(seen.has("telegraph") or seen.has("cut") or seen.has("bounce_off"), "部屋 %d で敵と何か起きた: %s" % [n, seen.keys()])
	main.free()
	return true


func test_hp_and_enemy_knobs_reach_core() -> bool:
	# つまみの体力を上げて部屋を読み直すと、始めから満タン(その値)。敵の値のつまみも core に届く
	var main: Node = MainScene.instantiate()
	_root().add_child(main)
	main.toggle_tuning()
	main.panel.sliders["PLAYER_HP"].value = 5.0
	main.panel.sliders["GRUNT_SPEED"].value = 200.0
	main.load_room(Store.TUNING_ROOMS + 1)
	eq(main.world.hp, 5, "体力 5 で始まる")
	eq(main.world.snapshot()["player"]["hp"], 5, "snapshot の体力")
	eq(main.world.tuning["GRUNT_SPEED"], 200.0, "敵の値も core に届く")
	main.panel.sliders["PLAYER_HP"].value = 2.0
	eq(main.world.hp, 2, "遊んでいる途中で下げたら、その値まで")
	main.free()
	return true
