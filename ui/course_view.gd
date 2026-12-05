# コースの画面: core を経った時間ぶん step し、snapshot を描く(自分の絵・糸・尾・敵・ボス・カメラ・揺れと白い光・音・HUD)。
# 入力は InputMap の動作名から作り、マウスの位置は自分からの向きに直して渡す(§9.1)。始めた時・一時停止から戻った時に押されていたボタンは、離すまで渡さない。
# 済んだら finished、Esc・Start で pause_requested。bot(--smoke)か feed(入力の列)があれば自分で遊ぶ。調整画面と開発の部屋はデバッグの exe だけ(INV-5)。
extends Node2D

signal finished(info: Dictionary)  # {grade, ticks, cuts, ground_ticks}
signal pause_requested
signal feed_done  # feed を流し切った

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const World := preload("res://core/world.gd")
const Store := preload("res://core/course_store.gd")
const Sprites := preload("res://ui/sprites.gd")
const Actor := preload("res://ui/actor.gd")
const Kit := preload("res://ui/kit.gd")
const CameraRig := preload("res://ui/camera_rig.gd")
const RoomView := preload("res://ui/room_view.gd")
const InputSetup := preload("res://ui/input_setup.gd")
const Sfx := preload("res://ui/sfx.gd")
const TuningPanel := preload("res://ui/tuning_panel.gd")
const Fx := preload("res://ui/fx.gd")

const HOLD_BUTTONS := ["tether", "slash", "jump"]

var course_data: Dictionary = {}  # 区域のコース(main が add_child の前に入れる)。空なら開発の部屋 1
var world: World
var room := 0  # 開発の部屋の番号(区域のコースなら 0)
var tuning: Dictionary = B.TUNING.duplicate()
var settings := {"shake": "full", "flash": true, "camera": B.DEFAULT_CAMERA}
var rig := CameraRig.new()
var view: RoomView
var trail: Line2D
var body: Node2D  # 自分の体の真ん中。振っている間は杭の向きへ回す
var actor: Actor
var camera: Camera2D
var layer: CanvasLayer
var hud: Label
var boss_label: Label
var sfx: Sfx
var panel: TuningPanel = null
var fx := Fx.new()
var clear_label: Label
var bot: RefCounted = null  # 真なら bot が遊ぶ(--smoke)。input_for(snapshot, tuning)
var feed: Array = []  # 入力の列(--smoke の開発の部屋)。流し切ったら feed_done
var feed_at := 0
var steps_per_frame := B.MAX_STEPS_PER_FRAME  # bot と feed の 1 フレームの step 数
var seen: Array = []  # 出た出来事の種類(--smoke が見る)
var _acc := 0.0
var _clear_wait := -1.0  # 済んでから finished を出すまでの残りの秒
var _sent := false  # finished を出した
var _aim_mouse := true  # 最後に動かしたのがマウスなら真、ゲームパッドなら偽
var _held := {}  # 離すまで渡さないボタン(画面を押した左クリック・調整画面の上で押した「刺す」)


func _ready() -> void:
	view = RoomView.new()
	add_child(view)
	trail = Line2D.new()
	trail.joint_mode = Line2D.LINE_JOINT_ROUND
	trail.begin_cap_mode = Line2D.LINE_CAP_ROUND
	trail.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(trail)
	body = Node2D.new()
	add_child(body)
	actor = Actor.new()
	actor.position = Vector2(0, B.PLAYER_H / 2)  # 絵の足元 = 当たりの箱の下の辺
	body.add_child(actor)
	camera = Camera2D.new()
	add_child(camera)
	camera.make_current()
	layer = CanvasLayer.new()
	add_child(layer)
	hud = _label(Vector2(16, 10), 20)
	boss_label = _label(Vector2(16, 40), 24)
	boss_label.add_theme_color_override("font_color", Kit.C_BAD)
	clear_label = _label(Vector2(16, 300), 40)
	clear_label.size = Vector2(1248, 80)
	clear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var help := _label(Vector2(16, 686), 16)
	help.text = S.HELP + (S.HELP_DEV if OS.is_debug_build() else "")
	sfx = Sfx.new()
	add_child(sfx)
	var sheet := Sprites.load_sheet("player")
	if sheet.is_empty():
		hud.text = S.SHEET_MISSING
	else:
		actor.setup(sheet, "stand", 1)
	hold_pressed()
	if course_data.is_empty():
		load_room(1)
	else:
		_start(course_data)


## いま押されているボタンを、離すまで渡さない(メニューを押した左クリックが「刺す」に、Space が「跳ぶ」に漏れない)。
func hold_pressed() -> void:
	for a: String in HOLD_BUTTONS:
		if Input.is_action_pressed(a):
			_held[a] = true


## 開発の部屋 n(動きの部屋 1〜5・敵の部屋 6〜11)。
func load_room(n: int) -> void:
	var c := Store.load_room(n)
	if c.is_empty():
		hud.text = S.ROOM_MISSING % n
		return
	room = n
	_start(c)


func restart() -> void:
	if room > 0:
		load_room(room)
	else:
		_start(course_data)


func _start(c: Dictionary) -> void:
	world = World.new(c, 1)
	world.set_tuning(tuning)
	view.course = world.course
	view.tuning = tuning
	view.cut_lines.clear()
	view.dying.clear()
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(c["width"])
	camera.limit_bottom = int(c["height"])
	trail.clear_points()
	_clear_wait = -1.0
	_sent = false
	feed_at = 0
	rig.snap_to(world.snapshot(), tuning, _view_size())
	_show(0.0)


## 設定(揺れ・白い光・カメラの引き)をすぐ効かせる。
func apply_settings(st: Dictionary) -> void:
	settings = st.duplicate()
	fx.shake_scale = float(B.SHAKE_LEVELS.get(st["shake"], 1.0))
	fx.flash_on = bool(st["flash"])
	tuning["CAMERA_ZOOM_STRENGTH"] = float(st["camera"])
	_on_tuning(tuning)


func _process(delta: float) -> void:
	if world == null:
		return
	if bot != null or not feed.is_empty():
		_auto_frame()
	else:
		_acc = minf(_acc + delta, B.DT * B.MAX_STEPS_PER_FRAME)
		var inp := _read_input()
		while _acc >= B.DT:
			_acc -= B.DT
			world.step(inp)
			_handle(world.events())
	if world.state() == "clear" and not _sent and room == 0:  # 済んだら「ゴール」を少し見せてから結果へ(bot はすぐ)。開発の部屋は R でやり直すだけ(保存しない)
		if _clear_wait < 0.0:
			_clear_wait = 0.0 if bot != null else B.CLEAR_HOLD_SECONDS
		_clear_wait -= delta
		if _clear_wait <= 0.0:
			_sent = true
			finished.emit(world.result)
	_show(delta)


func _auto_frame() -> void:
	for i in steps_per_frame:
		if world.state() != "play":
			return
		var inp: Dictionary
		if bot != null:
			inp = bot.input_for(world.snapshot(), world.tuning)
		else:
			if feed_at >= feed.size():
				var done := feed
				feed = []
				if not done.is_empty():
					feed_done.emit()
				return
			inp = feed[feed_at]
			feed_at += 1
		world.step(inp)
		_handle(world.events())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		get_viewport().gui_release_focus()  # 数値の欄の外を押したら、打つのをやめる
	if event.is_action_pressed("pause") and not event.is_echo():
		get_viewport().set_input_as_handled()
		pause_requested.emit()
	elif event.is_action_pressed("room_restart"):
		restart()
	elif OS.is_debug_build():  # 開発の部屋と調整画面はデバッグの exe だけ(INV-5)
		for n in Store.ROOMS.size():
			if event.is_action_pressed("room_%d" % (n + 1)):
				load_room(n + 1)
		if event.is_action_pressed("room_next"):
			load_room(room % Store.ROOMS.size() + 1)
		elif event.is_action_pressed("tuning_toggle"):
			toggle_tuning()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.relative.length() > B.MOUSE_SWITCH_PX:
		_aim_mouse = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) > B.PAD_SWITCH:
		_aim_mouse = false


## 調整画面を開け閉めする。リリースの exe では何もしない(INV-5・AC-9)。
func toggle_tuning() -> void:
	if not OS.is_debug_build():
		return
	if panel == null:
		panel = TuningPanel.new()
		layer.add_child(panel)
		panel.set_all(tuning)
		panel.values_changed.connect(_on_tuning)
		panel.room_pressed.connect(load_room)
	else:
		panel.visible = not panel.visible
	get_viewport().gui_release_focus()


func _on_tuning(values: Dictionary) -> void:
	tuning = values
	view.tuning = values
	if world != null:
		world.set_tuning(values)


## 調整画面の上にマウスがある間は「刺す」と狙いを渡さない。数値や名前を打っている間は、キーで動かない。
static func gate(inp: Dictionary, over_panel: bool, typing: bool) -> Dictionary:
	var out := inp.duplicate()
	if over_panel:
		out["tether"] = false
		out["slash"] = false
		out["aim_dir"] = Vector2.ZERO
	if typing:
		out["move_x"] = 0.0
		out["move_y"] = 0.0
		out["jump"] = false
	return out


func _read_input() -> Dictionary:
	var vp := get_viewport()
	var over := panel != null and panel.visible and panel.get_global_rect().has_point(vp.get_mouse_position())
	var typing := vp.gui_get_focus_owner() is LineEdit
	if Input.is_action_just_pressed("tether") and over:
		_held["tether"] = true
	var now := {}
	for a: String in HOLD_BUTTONS:
		now[a] = Input.is_action_pressed(a)
		if not now[a]:
			_held.erase(a)
		elif _held.has(a):
			now[a] = false
	var aim := Vector2.ZERO
	var stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	if stick.length() > B.AIM_STICK_MIN:
		aim = stick.normalized()
		_aim_mouse = false
	elif _aim_mouse:
		aim = (get_global_mouse_position() - world.mover.pos).normalized()
	else:
		var left := Input.get_vector("move_left", "move_right", "reel_in", "reel_out")
		if left.length() > B.AIM_STICK_MIN:
			aim = left.normalized()  # 右スティックを倒していなければ左スティック、それも無ければ core が向いている方の斜め上(FR-2)
	var inp := {"move_x": Input.get_axis("move_left", "move_right"), "move_y": Input.get_axis("reel_in", "reel_out"),
		"aim_dir": aim, "jump": now["jump"], "tether": now["tether"], "slash": now["slash"]}
	return gate(inp, over, typing)


func _handle(events: Array) -> void:
	var now := Time.get_ticks_msec()
	for e: Dictionary in events:
		if not e["type"] in seen:
			seen.append(e["type"])
		fx.on_event(e, now)
		match e["type"]:
			"attach", "detach", "tier_down", "bounce_off", "hurt", "slash", "shot", "checkpoint", "course_clear":
				sfx.play(e["type"])
			"cut":
				sfx.play("cut", 0 if int(e["tier"]) < 3 else B.TIER_UP_SEMITONES)
				var kind := "grunt"
				for foe: Variant in world.enemies:
					if foe.id == e["enemy"]:
						kind = foe.kind
				view.add_cut(e, kind)
			"boss_hit", "boss_down":
				sfx.play("cut", B.TIER_UP_SEMITONES)
				view.add_cut({"pos": e["pos"], "dir": e.get("dir", Vector2.RIGHT), "enemy": -1}, "")
			"bullet_cut":
				sfx.play("cut")
			"whiff":
				sfx.play("whiff")
				view.add_whiff(world.mover.pos, e["dir"])
			"tier_up":
				sfx.play("tier_up", (int(e["tier"]) - 2) * B.TIER_UP_SEMITONES)
			"fall", "retry":
				sfx.play("fall")
				trail.clear_points()
				rig.snap_to(world.snapshot(), tuning, _view_size())


func _show(delta: float) -> void:
	var snap := world.snapshot()
	var p: Dictionary = snap["player"]
	var pos: Vector2 = p["pos"]
	body.position = pos
	body.rotation = 0.0
	if p["anim"] == "swing":  # 地面で刺さっている間は回さない(立つ・走るの絵が傾く)
		for a: Dictionary in snap["anchors"]:
			if a["id"] == snap["rope"]["anchor_id"]:
				body.rotation = (a["pos"] - pos).angle() + PI / 2  # 絵の上が杭を向く
	var invuln: int = p["invuln"]
	actor.visible = invuln <= 0 or (Time.get_ticks_msec() / B.HURT_BLINK_MS) % 2 == 0
	if actor.sprite_frames != null:
		var anim: String = p["anim"]
		actor.show_anim(anim, p["facing"], (0 if p["vel"].y < 0.0 else 1) if anim == "jump" else -1)
	var tier: int = p["tier"]
	trail.default_color = Color(Kit.TIER_COLORS[tier - 1], 0.55)
	trail.width = B.TRAIL_WIDTH[tier - 1]
	if p["vel"].length() > tuning["RUN_SPEED"] * B.TRAIL_MIN_SPEED:
		trail.add_point(pos)
	elif trail.get_point_count() > 0:
		trail.remove_point(0)
	while trail.get_point_count() > B.TRAIL_POINTS:
		trail.remove_point(0)
	rig.update(snap, tuning, _view_size(), delta)
	var now := Time.get_ticks_msec()
	camera.position = rig.center
	camera.offset = fx.offset(now)
	view.flash_ids = fx.flash_ids(now)
	camera.zoom = Vector2.ONE * rig.zoom
	view.snap = snap
	view.advance(delta)
	var rope: String = S.HUD_NO_ROPE if not snap["rope"]["attached"] else str(int(snap["rope"]["length"]))
	var name_text: String = S.ROOM_NAMES[room - 1] if room > 0 else S.result_title(world.course["id"])
	hud.text = S.HUD % [name_text, p["hp"], int(p["vel"].length()), tier, world.cuts, S.time_text(world.tick, B.TICK_HZ), rope]
	var bs: Variant = snap["boss"]
	boss_label.text = "" if bs == null else S.BOSS_HP % S.BOSS_HP_MARK.repeat(int(bs["hp"]))
	var r := world.result
	clear_label.text = "" if r.is_empty() else (S.BOSS_DOWN if bs != null else S.CLEAR) % r["grade"]


func _view_size() -> Vector2:
	return get_viewport_rect().size


func _label(pos: Vector2, size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(Kit.HUD))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(l)
	return l
