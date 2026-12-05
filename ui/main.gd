# Phase 1 の画面: 動きの部屋で core を経った時間ぶん step し、snapshot を描く(自分の絵・糸・尾・カメラ・音・HUD)。
# 入力は InputMap の動作名から作り、マウスの位置は自分からの向きに直して渡す(§9.1)。調整画面はデバッグの exe だけ(INV-5)。
# --smoke: 部屋 1 を data/smoke.json の入力の列で遊び、期待した出来事が出て、調整画面の開け閉めが版どおりなら SMOKE_OK。
extends Node2D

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
const SmokePlay := preload("res://ui/smoke_play.gd")
const Sfx := preload("res://ui/sfx.gd")
const TuningPanel := preload("res://ui/tuning_panel.gd")

var world: World
var room := 1
var tuning: Dictionary = B.TUNING.duplicate()
var rig := CameraRig.new()
var view: RoomView
var trail: Line2D
var body: Node2D  # 自分の体の真ん中。振っている間は杭の向きへ回す
var actor: Actor
var camera: Camera2D
var layer: CanvasLayer
var hud: Label
var sfx: Sfx
var panel: TuningPanel = null
var _acc := 0.0
var _aim_mouse := true  # 最後に動かしたのがマウスなら真、ゲームパッドなら偽
var _tether_blocked := false  # 調整画面の上で押し始めた「刺す」は、離すまで渡さない
var _smoke := {}
var _smoke_tick := 0
var _smoke_seen: Array = []


func _ready() -> void:
	InputSetup.setup()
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
	var help := _label(Vector2(16, 686), 16)
	help.text = S.HELP + (S.HELP_TUNING if OS.is_debug_build() else "")
	sfx = Sfx.new()
	add_child(sfx)
	var sheet := Sprites.load_sheet("player")
	if sheet.is_empty():
		hud.text = S.SHEET_MISSING
	else:
		actor.setup(sheet, "stand", 1)
	if "--smoke" in OS.get_cmdline_user_args() or "--smoke" in OS.get_cmdline_args():
		_smoke = SmokePlay.load_script()
		if _smoke.is_empty():
			print("SMOKE data/smoke.json を読めない")
			get_tree().quit(1)
			return
	load_room(_smoke.get("room", 1))


func load_room(n: int) -> void:
	var c := Store.load_room(n)
	if c.is_empty():
		hud.text = S.ROOM_MISSING % n
		return
	room = n
	world = World.new(c, 1)
	world.set_tuning(tuning)
	view.course = c
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(c["width"])
	camera.limit_bottom = int(c["height"])
	trail.clear_points()
	rig.snap_to(world.snapshot(), tuning, _view_size())
	_show(0.0)


func _process(delta: float) -> void:
	if world == null:
		return
	if not _smoke.is_empty():
		_smoke_frame()
	else:
		_acc = minf(_acc + delta, B.DT * B.MAX_STEPS_PER_FRAME)
		var inp := _read_input()
		while _acc >= B.DT:
			_acc -= B.DT
			world.step(inp)
			_handle(world.events())
	if world != null:
		_show(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		get_viewport().gui_release_focus()  # 数値の欄の外を押したら、打つのをやめる
	for n in S.ROOM_NAMES.size():
		if event.is_action_pressed("room_%d" % (n + 1)):
			load_room(n + 1)
	if event.is_action_pressed("room_next"):
		load_room(room % S.ROOM_NAMES.size() + 1)
	elif event.is_action_pressed("room_restart"):
		load_room(room)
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
	if world != null:
		world.set_tuning(values)


## 調整画面の上にマウスがある間は「刺す」と狙いを渡さない。数値や名前を打っている間は、キーで動かない。
static func gate(inp: Dictionary, over_panel: bool, typing: bool) -> Dictionary:
	var out := inp.duplicate()
	if over_panel:
		out["tether"] = false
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
	var tether := Input.is_action_pressed("tether")
	if Input.is_action_just_pressed("tether") and over:
		_tether_blocked = true
	if not tether:
		_tether_blocked = false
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
		"aim_dir": aim, "jump": Input.is_action_pressed("jump"), "tether": tether and not _tether_blocked}
	return gate(inp, over, typing)


func _handle(events: Array) -> void:
	for e: Dictionary in events:
		if not _smoke.is_empty():
			_smoke_seen.append(e["type"])
		match e["type"]:
			"attach", "detach", "tier_down":
				sfx.play(e["type"])
			"whiff":
				sfx.play("whiff")
				view.add_whiff(world.mover.pos, e["dir"])
			"tier_up":
				sfx.play("tier_up", (int(e["tier"]) - 2) * B.TIER_UP_SEMITONES)
			"fall":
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
	camera.position = rig.center
	camera.zoom = Vector2.ONE * rig.zoom
	view.snap = snap
	view.advance(delta)
	var rope: String = S.HUD_NO_ROPE if not snap["rope"]["attached"] else str(int(snap["rope"]["length"]))
	hud.text = S.HUD % [room, S.ROOM_NAMES[room - 1], int(p["vel"].length()), tier, p["air_ticks"] / float(B.TICK_HZ), rope]


func _view_size() -> Vector2:
	return get_viewport_rect().size


func _label(pos: Vector2, size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(Kit.HUD))
	layer.add_child(l)
	return l


func _smoke_frame() -> void:
	var inputs: Array = _smoke["inputs"]
	for i in B.MAX_STEPS_PER_FRAME:
		if _smoke_tick >= inputs.size():
			_smoke_end()
			return
		world.step(inputs[_smoke_tick])
		_smoke_tick += 1
		_handle(world.events())


func _smoke_end() -> void:
	toggle_tuning()  # リリースの exe では開かないこと(AC-9)、デバッグでは開くことを見る
	var opened := panel != null and panel.visible
	var missing: Array = _smoke["expect"].filter(func(t: String) -> bool: return not t in _smoke_seen)
	var ok := missing.is_empty() and opened == OS.is_debug_build() and actor.sprite_frames != null
	print("SMOKE room=%d ticks=%d events=%s tuning=%s debug=%s frames=%d" % [room, _smoke_tick, ",".join(_smoke_seen),
		"open" if opened else "locked", OS.is_debug_build(), actor.frames_seen])
	if ok:
		print("SMOKE_OK")
	_smoke = {}
	get_tree().quit(0 if ok else 1)
