# 画面の切り替え(§2): タイトル → 区域選択 → コース → 結果、コースの上の一時停止、設定(キーの割り当て)。
# 土台の画面(screen)の上に、重ねる画面(stack: 一時停止・設定・キー)を積む。積むと下の画面は止めて隠す(一時停止の下のコースは見せる)。
# 保存(save_store)を持ち、設定をすぐ効かせる。窓から離れた・パッドが抜けた時はコースを自動で止める(FR-21)。--smoke は ui/smoke.gd。写し元: parry-storm の ui/main.gd(コミット c62babb)。
extends Node2D

const B := preload("res://core/balance.gd")
const S := preload("res://core/strings.gd")
const Store := preload("res://core/course_store.gd")
const Save := preload("res://save/save_store.gd")
const Kit := preload("res://ui/kit.gd")
const InputSetup := preload("res://ui/input_setup.gd")
const CourseView := preload("res://ui/course_view.gd")
const Title := preload("res://ui/title.gd")
const AreaSelect := preload("res://ui/area_select.gd")
const Result := preload("res://ui/result.gd")
const Pause := preload("res://ui/pause.gd")
const Settings := preload("res://ui/settings.gd")
const KeysView := preload("res://ui/keys_view.gd")
const Bot := preload("res://tests/bot.gd")
const BossBot := preload("res://tests/boss_bot.gd")
const Smoke := preload("res://ui/smoke.gd")
const Ghost := preload("res://core/ghost.gd")

const MENU_LAYER := 10  # コースの HUD(CanvasLayer 1)より上
const SMOKE_SAVE := "user://smoke_save.json"  # --smoke は手元の保存に触らない(毎回消して決まった状態から)

var save_path := Save.PATH  # テストは別の置き場を入れてから足す
var save: Save
var screen: Node = null  # 土台の画面
var stack: Array = []  # 重ねた画面(上が後ろ)
var course_view: Node2D = null  # 今のコース(土台がコースの時だけ)
var course_at := {}  # 今のコースの {area, number}
var bot_play := false  # 真なら、次に始めるコースは bot が遊ぶ(--smoke)
var menus: CanvasLayer  # メニューの画面はここへ足す(コースのカメラに引きずられず、コースの HUD より上に出る)


func _ready() -> void:
	var smoke := "--smoke" in Array(OS.get_cmdline_user_args()) + Array(OS.get_cmdline_args())
	if smoke and FileAccess.file_exists(SMOKE_SAVE):
		DirAccess.remove_absolute(SMOKE_SAVE)
	if smoke and DirAccess.dir_exists_absolute(Save.new(SMOKE_SAVE).ghost_path("x").get_base_dir()):  # smoke のゴーストも毎回消す
		var gdir := Save.new(SMOKE_SAVE).ghost_path("x").get_base_dir()
		for f: String in DirAccess.get_files_at(gdir):
			DirAccess.remove_absolute(gdir.path_join(f))
	menus = CanvasLayer.new()
	menus.layer = MENU_LAYER
	add_child(menus)
	save = Save.new(SMOKE_SAVE if smoke else save_path)
	apply_keys()
	apply_settings()
	Input.joy_connection_changed.connect(_on_joy)
	show_title()
	if smoke:
		var s := Smoke.new()
		s.main = self
		add_child(s)


# ---------- 土台の画面 ----------

func _set_screen(n: Node) -> Node:
	while not stack.is_empty():
		stack.pop_back().queue_free()
	if screen != null:
		screen.queue_free()
	screen = n
	course_view = n if n is CourseView else null
	if course_view != null:
		add_child(n)
	else:
		menus.add_child(n)
	return n


func show_title() -> void:
	var t := Title.new()
	t.note = S.SAVE_BROKEN if save.broken else ""
	t.chose.connect(_on_title)
	_set_screen(t)


func _on_title(what: String, _arg: Variant) -> void:
	match what:
		"area":
			show_area(1)
		"settings":
			open_settings()
		"quit":
			get_tree().quit()


func show_area(area: int, error: String = "") -> void:
	var a := AreaSelect.new()
	a.save = save
	a.area = area
	a.error = error
	a.chose.connect(func(what: String, arg: Variant) -> void:
		if what == "play":
			start_course(arg[0], arg[1])
		else:
			show_title())
	_set_screen(a)


## コースを始める。読めないコースは始めず、区域選択へ戻して理由を出す。
func start_course(area: int, number: int) -> void:
	var got := Store.load_course(area, number)
	if not got["errors"].is_empty():
		show_area(area, S.COURSE_ERROR + ", ".join(got["errors"]))
		return
	var v: Node2D = CourseView.new()
	v.course_data = got["course"]
	v.area = area
	v.ghost_sig = Ghost.signature(Store.course_text(area, number))
	var ghost: Variant = Ghost.load_file(save.ghost_path(got["course"]["id"]), v.ghost_sig)
	if ghost != null:
		v.ghost_inputs = ghost
	if bot_play:
		v.bot = BossBot.new(got["course"]) if got["course"]["boss"] != null else Bot.new(got["course"])
		v.steps_per_frame = B.SMOKE_STEPS_PER_FRAME
	v.finished.connect(_on_course_finished)
	v.pause_requested.connect(open_pause.bind(""))
	course_at = {"area": area, "number": number}
	_set_screen(v)
	v.apply_settings(save.settings())


func _on_course_finished(info: Dictionary) -> void:
	var c: Dictionary = course_view.world.course
	var is_boss: bool = c["boss"] != null
	var rec: Dictionary = save.record_course(c["id"], info["grade"], int(info["ticks"]), is_boss, course_at["area"])
	save_ghost(c["id"])
	var r := Result.new()
	r.info = info.duplicate()
	r.info.merge({"id": c["id"], "area": course_at["area"], "number": course_at["number"], "rec": rec})
	r.chose.connect(func(what: String, arg: Variant) -> void:
		if what == "play":
			start_course(arg[0], arg[1])
		else:
			show_area(int(arg)))
	_set_screen(r)


## 今の走りが、残っているゴーストより速ければ(無ければ)書く(FR-27: 一番速かった走り。評価ではなく時間で比べる)。
## 調整画面を開いた走りは、調整値が違うかもしれないので残さない。
func save_ghost(course_id: String) -> bool:
	var v := course_view
	if v.recorder == null or v.panel != null:
		return false
	var path := save.ghost_path(course_id)
	var old := Ghost.peek_ticks(path, v.ghost_sig)
	if old >= 0 and old <= v.recorder.ticks:
		return false
	return v.recorder.save_file(path, v.ghost_sig)


# ---------- 重ねる画面 ----------

func top() -> Node:
	return screen if stack.is_empty() else stack.back()


## n を上に積む。下の画面は止める。hide_below が偽なら下を見せたまま(一時停止の下のコース)。
func push(n: Node, hide_below: bool = true) -> Node:
	var below := top()
	below.process_mode = Node.PROCESS_MODE_DISABLED
	if hide_below:
		below.visible = false
	stack.append(n)
	menus.add_child(n)
	return n


## 一番上を外し、下の画面を動かして選ぶ所を戻す。コースに戻る時は、押されているボタンを離すまで渡さない。
func pop() -> void:
	stack.pop_back().queue_free()
	var below := top()
	below.process_mode = Node.PROCESS_MODE_INHERIT
	below.visible = true
	if below.has_method("focus_first"):
		below.focus_first()
	if below == course_view:
		course_view.hold_pressed()


## コースを一時停止する(FR-21)。reason は自動で止めた理由(手で止めた時は空)。コースの外・済んだ後・もう止まっている時は何もしない。
func open_pause(reason: String) -> void:
	if course_view == null or not stack.is_empty() or course_view.world.state() != "play":
		return
	var p := Pause.new()
	p.reason = reason
	p.chose.connect(_on_pause)
	push(p, false)


func _on_pause(what: String, _arg: Variant) -> void:
	match what:
		"resume":
			pop()
		"retry":
			start_course(course_at["area"], course_at["number"])
		"settings":
			open_settings()
		"area":
			show_area(course_at["area"])


func open_settings() -> void:
	var s := Settings.new()
	s.save = save
	s.changed.connect(apply_settings)
	s.chose.connect(func(what: String, _arg: Variant) -> void:
		if what == "keys":
			open_keys()
		else:
			pop())
	push(s)


func open_keys() -> void:
	var k := KeysView.new()
	k.save = save
	k.changed.connect(apply_keys)
	k.chose.connect(func(_what: String, _arg: Variant) -> void: pop())
	push(k)


# ---------- 設定を効かせる ----------

## 音量(効果音の Master の母線)と、コースがあれば揺れ・白い光・カメラの引き。設定を変えるたびに呼ぶ。
func apply_settings() -> void:
	var st: Dictionary = save.settings()
	var v := float(st["sfx"])
	AudioServer.set_bus_mute(0, v <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.001)))
	if course_view != null:
		course_view.apply_settings(st)


## 動作を登録し直し、保存のキーボードの割り当てを入れる(マウスとパッドはそのまま)。
func apply_keys() -> void:
	InputSetup.setup(save.keymap())
	Kit.add_pad_menu_keys()


# ---------- 自動で止める(FR-21) ----------

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		open_pause(S.PAUSE_FOCUS)


func _on_joy(_device: int, connected: bool) -> void:
	if not connected:
		open_pause(S.PAUSE_PAD)
