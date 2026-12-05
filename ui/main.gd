# 画面: 部屋で core を経った時間ぶん step し、snapshot を描く(自分の絵・糸・尾・敵・カメラ・揺れと白い光・音・HUD・ゴールの結果)。
# 入力は InputMap の動作名から作り、マウスの位置は自分からの向きに直して渡す(§9.1)。調整画面はデバッグの exe だけ(INV-5)。
# --smoke: data/smoke.json の流しを部屋ごとに遊び、全部で期待した出来事が出て、敵 6 種とも描かれ、調整画面の開け閉めが版どおりなら SMOKE_OK。
# 起動引数 --shake=0|half|full(揺れ)・--no-flash(白い光を切る)。設定の画面は Phase 3。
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
const Fx := preload("res://ui/fx.gd")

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
var fx := Fx.new()
var clear_label: Label
var _acc := 0.0
var _aim_mouse := true  # 最後に動かしたのがマウスなら真、ゲームパッドなら偽
var _tether_blocked := false  # 調整画面の上で押し始めた「刺す」は、離すまで渡さない
var _smoke := {}
var _smoke_run := 0
var _smoke_tick := 0
var _smoke_seen: Array = []
var _smoke_missing: Array = []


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
	clear_label = _label(Vector2(16, 300), 32)
	clear_label.size = Vector2(1248, 80)
	clear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var help := _label(Vector2(16, 686), 16)
	help.text = S.HELP + (S.HELP_TUNING if OS.is_debug_build() else "")
	sfx = Sfx.new()
	add_child(sfx)
	var sheet := Sprites.load_sheet("player")
	if sheet.is_empty():
		hud.text = S.SHEET_MISSING
	else:
		actor.setup(sheet, "stand", 1)
	var args := Array(OS.get_cmdline_user_args()) + Array(OS.get_cmdline_args())
	for a: String in args:
		if a.begins_with("--shake="):
			fx.shake_scale = float(B.SHAKE_LEVELS.get(a.trim_prefix("--shake="), 1.0))
		elif a == "--no-flash":
			fx.flash_on = false
	if "--smoke" in args:
		_smoke = SmokePlay.load_script()
		if _smoke.is_empty():
			print("SMOKE data/smoke.json を読めない")
			get_tree().quit(1)
			return
		load_room(_smoke["runs"][0]["room"])
		return
	load_room(1)


func load_room(n: int) -> void:
	var c := Store.load_room(n)
	if c.is_empty():
		hud.text = S.ROOM_MISSING % n
		return
	room = n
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
	for n in Store.ROOMS.size():
		if event.is_action_pressed("room_%d" % (n + 1)):
			load_room(n + 1)
	if event.is_action_pressed("room_next"):
		load_room(room % Store.ROOMS.size() + 1)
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
		"aim_dir": aim, "jump": Input.is_action_pressed("jump"), "tether": tether and not _tether_blocked,
		"slash": Input.is_action_pressed("slash")}
	return gate(inp, over, typing)


func _handle(events: Array) -> void:
	var now := Time.get_ticks_msec()
	for e: Dictionary in events:
		if not _smoke.is_empty():
			_smoke_seen.append(e["type"])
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
	hud.text = S.HUD % [room, S.ROOM_NAMES[room - 1], p["hp"], int(p["vel"].length()), tier, world.cuts,
		p["air_ticks"] / float(B.TICK_HZ), rope]
	var r := world.result
	clear_label.text = "" if r.is_empty() else S.CLEAR % [r["grade"], r["ticks"] / float(B.TICK_HZ), r["cuts"],
		r["ground_ticks"] / float(B.TICK_HZ)]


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
	var run: Dictionary = _smoke["runs"][_smoke_run]
	var inputs: Array = run["inputs"]
	for i in B.MAX_STEPS_PER_FRAME:
		if _smoke_tick >= inputs.size():
			_smoke_next()
			return
		world.step(inputs[_smoke_tick])
		_smoke_tick += 1
		_handle(world.events())


## 1 つの流しを終える: 出なかった出来事を控え、次の部屋へ。全部終えたら確かめて終わる。
func _smoke_next() -> void:
	var run: Dictionary = _smoke["runs"][_smoke_run]
	var missing: Array = run["expect"].filter(func(t: String) -> bool: return not t in _smoke_seen)
	print("SMOKE room=%d ticks=%d events=%s missing=%s" % [room, _smoke_tick, ",".join(_unique(_smoke_seen)), ",".join(missing)])
	for m: String in missing:
		_smoke_missing.append("%d:%s" % [room, m])
	_smoke_run += 1
	_smoke_tick = 0
	_smoke_seen.clear()
	if _smoke_run < _smoke["runs"].size():
		load_room(_smoke["runs"][_smoke_run]["room"])
	else:
		_smoke_end()


func _smoke_end() -> void:
	toggle_tuning()  # リリースの exe では開かないこと(AC-9)、デバッグでは開くことを見る
	var opened := panel != null and panel.visible
	var all_kinds := B.ENEMY.keys().all(func(k: String) -> bool:
		return view.kinds_drawn.keys().any(func(d: String) -> bool: return d.begins_with(k + ":")))
	var ok := _smoke_missing.is_empty() and opened == OS.is_debug_build() and actor.sprite_frames != null and all_kinds
	var drawn: Array = view.kinds_drawn.keys()
	drawn.sort()
	print("SMOKE runs=%d missing=%s tuning=%s debug=%s frames=%d draws=%d drawn=%s" % [_smoke["runs"].size(),
		",".join(_smoke_missing), "open" if opened else "locked", OS.is_debug_build(), actor.frames_seen, view.draws, ",".join(drawn)])
	if ok:
		print("SMOKE_OK")
	_smoke = {}
	get_tree().quit(0 if ok else 1)


static func _unique(list: Array) -> Array:
	var out: Array = []
	for x: Variant in list:
		if not x in out:
			out.append(x)
	return out
