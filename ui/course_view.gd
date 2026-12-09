# コースの画面: core を経った時間ぶん step し、snapshot を描く(自分の絵・糸・尾・敵・ボス・カメラ・揺れと白い光・音と区域の曲・HUD)。
# 入力は動作名から作りマウスは自分からの向きに直す(§9.1)。始めた時・一時停止から戻った時に押されていたボタンは離すまで渡さない。走りを記録し、残っていた一番速い走り(FR-27)を 2 つめの world で再生して半透明で描く。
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
const Ghost := preload("res://core/ghost.gd")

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
var bgm: AudioStreamPlayer  # 区域の曲(FR-26)。開発の部屋では鳴らさない
var area := 0  # 区域(曲を選ぶ。main が add_child の前に入れる)。開発の部屋は 0
var recorder: Ghost = null  # 今の走りの入力の記録(FR-27。区域のコースだけ)
var ghost_sig := ""  # このコースのゴーストの印(main が入れる)
var ghost_inputs: Array = []  # 残っていた一番速い走りの入力の列(main が入れる。無ければ空)
var ghost_world: World = null  # ゴーストを再生する 2 つめの world(自分の姿だけ半透明で描く)
var ghost_at := 0
var ghost_on := true  # 設定(FR-27: 設定で消せる)
var ghost_body: Node2D
var ghost_actor: Actor
var ghost_rope: Line2D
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
	ghost_rope = Line2D.new()
	ghost_rope.width = 3.0
	ghost_rope.default_color = Color(Kit.ROPE, B.GHOST_ALPHA)
	add_child(ghost_rope)
	ghost_body = Node2D.new()
	ghost_body.modulate = Color(1, 1, 1, B.GHOST_ALPHA)
	ghost_body.visible = false
	add_child(ghost_body)
	ghost_actor = Actor.new()
	ghost_actor.position = Vector2(0, B.PLAYER_H / 2)
	ghost_body.add_child(ghost_actor)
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
	bgm = AudioStreamPlayer.new()
	bgm.volume_db = B.BGM_DB
	add_child(bgm)
	if area > 0:
		bgm.stream = load_bgm(area)
		if bgm.stream != null:
			bgm.play()
	var sheet := Sprites.load_sheet("player")
	if sheet.is_empty():
		hud.text = S.SHEET_MISSING
	else:
		actor.setup(sheet, "stand", 1)
		ghost_actor.setup(sheet, "stand", 1)
	hold_pressed()
	if course_data.is_empty():
		load_room(1)
	else:
		_start(course_data)


## 区域 a の曲(audio/bgm/area<a>.wav)を頭から尻まで繰り返す形で読む。無ければ null(曲なしで続ける)。
## WAV は繰り返しの印を持たないので、読んだ後に繰り返しを付ける(継ぎ目は tools/gen_bgm.py が 0 近くにしている)。
static func load_bgm(a: int) -> AudioStreamWAV:
	var path := B.BGM_PATH % a
	if not ResourceLoader.exists(path):
		return null
	var s := load(path) as AudioStreamWAV
	if s != null:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = roundi(s.get_length() * s.mix_rate)
	return s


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
	recorder = Ghost.new() if room == 0 else null
	ghost_world = World.new(c, 1) if room == 0 and not ghost_inputs.is_empty() else null  # 調整値は既定(印が既定の値で取った物だけ読む)
	ghost_at = 0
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
	ghost_on = bool(st.get("ghost", true))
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
			step_once(inp)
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
		step_once(inp)


## 1 tick 進める: 入力を記録し(記録と同じ値を world に渡す)、ゴーストも同じ tick だけ進める。
func step_once(inp: Dictionary) -> void:
	if world.state() != "play":  # 済んだ後は進めない(ゴールを見せる間に記録が伸びない)
		return
	world.step(recorder.push(inp, world.press_pending()) if recorder != null else inp)
	_handle(world.events())
	if ghost_world != null and ghost_at < ghost_inputs.size():
		ghost_world.step(ghost_inputs[ghost_at])
		ghost_world.events()
		ghost_at += 1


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
	_show_ghost()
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
	boss_label.text = "" if bs == null else S.BOSS_HP % [S.BOSS_NAMES[bs["kind"]], S.BOSS_HP_MARK.repeat(int(bs["hp"]))]
	var r := world.result
	clear_label.text = "" if r.is_empty() else (S.BOSS_DOWN if bs != null else S.CLEAR) % r["grade"]


## ゴーストの自分の姿と糸(半透明)。設定で消した時・ゴーストが済んだ後は描かない。
func _show_ghost() -> void:
	var on := ghost_on and ghost_world != null and ghost_world.state() == "play"
	ghost_body.visible = on
	ghost_rope.clear_points()
	if not on:
		return
	var g := ghost_world.snapshot()
	var gp: Dictionary = g["player"]
	ghost_body.position = gp["pos"]
	ghost_body.rotation = 0.0
	for a: Dictionary in g["anchors"]:
		if a["id"] == g["rope"]["anchor_id"]:
			ghost_rope.add_point(a["pos"])
			ghost_rope.add_point(RoomView.hand_point(gp["pos"], a["pos"]))
			if gp["anim"] == "swing":
				ghost_body.rotation = (a["pos"] - gp["pos"]).angle() + PI / 2
	if ghost_actor.sprite_frames != null:
		var anim: String = gp["anim"]
		ghost_actor.show_anim(anim, gp["facing"], (0 if gp["vel"].y < 0.0 else 1) if anim == "jump" else -1)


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
