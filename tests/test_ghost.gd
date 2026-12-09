# ゴーストの試験(FR-27・§9.10・§10・INV-1): 記録 → 書く → 読む → 再生した走りが、元の走りと毎 tick 同じ位置と速さになる
# (パッドの途中の倒し方・マウスの狙いでも)・壊れた物・印の違う物は捨てて null・一番速い走りだけ残る・設定で消せる・置き場は保存の隣。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const World := preload("res://core/world.gd")
const Store := preload("res://core/course_store.gd")
const Ghost := preload("res://core/ghost.gd")
const Save := preload("res://save/save_store.gd")
const Bot := preload("res://tests/bot.gd")
const Rng := preload("res://core/rng.gd")
const InputSetup := preload("res://ui/input_setup.gd")
const MainScript := preload("res://ui/main.gd")

const PATH := "user://test_ghost_save.json"
const SIG := "test-signature"


## 記録しながら遊び、書いて読んで再生し、毎 tick の位置・速さ・体力・刺さっている杭を比べる。返すのは食い違った tick の数。
func _round_trip(c: Dictionary, inputs: Array) -> int:
	var live := World.new(c, 1)
	var rec := Ghost.new()
	var trace: Array = []
	for inp: Dictionary in inputs:
		live.step(rec.push(inp, live.press_pending()))
		trace.append([live.mover.pos, live.mover.vel, live.hp, live.mover.anchor_id])
	var got: Variant = Ghost.decode(rec.to_bytes(SIG), SIG)
	ok(got != null and (got as Array).size() == inputs.size(), "読める・長さが同じ")
	if got == null:
		return -1
	var again := World.new(c, 1)
	var bad := 0
	for i in (got as Array).size():
		again.step(got[i])
		if [again.mover.pos, again.mover.vel, again.hp, again.mover.anchor_id] != trace[i]:
			bad += 1
	eq([again.state(), again.tick, again.cuts], [live.state(), live.tick, live.cuts], "最後の状態・tick・斬った数が同じ")
	return bad


func test_bot_run_replays_exactly() -> bool:
	for an in [[2, 1], [3, 7]]:
		var c: Dictionary = Store.load_course(an[0], an[1])["course"]
		var w := World.new(c, 1)
		var bot: RefCounted = preload("res://tests/boss_bot.gd").new(c) if an[1] == 7 else Bot.new(c)
		var inputs: Array = []
		while w.state() == "play" and w.tick < 20000:
			var inp: Dictionary = bot.input_for(w.snapshot(), w.tuning)
			inputs.append(inp)
			w.step(inp)
		eq(w.state(), "clear", "%d-%d: bot が済ませた" % an)
		eq(_round_trip(c, inputs), 0, "%d-%d: 再生が毎 tick 同じ" % an)
	return true


func test_analog_and_mouse_inputs_replay_exactly() -> bool:
	# パッドの途中の倒し方(0.37 など)と、毎 tick 動くマウスの狙い。刺す・跳ぶ・斬るはときどき押す
	var c: Dictionary = Store.load_course(1, 3)["course"]
	var rng := Rng.new(7)
	var inputs: Array = []
	var tether := false
	for i in 3000:
		if rng.unit() < 0.03:
			tether = not tether
		var ang := rng.unit() * TAU
		inputs.append({"move_x": snappedf(rng.unit() * 2.0 - 0.6, 0.0001), "move_y": rng.unit() - 0.5 if rng.unit() < 0.2 else 0.0,
			"aim_dir": Vector2.RIGHT.rotated(ang), "jump": rng.unit() < 0.05, "tether": tether, "slash": rng.unit() < 0.01})
	eq(_round_trip(c, inputs), 0, "途中の倒し方とマウスの狙いでも毎 tick 同じ")
	var rec := Ghost.new()
	for inp: Dictionary in inputs:
		rec.push(inp)
	ok(rec.to_bytes(SIG).size() < inputs.size() * 12, "1 tick あたり %.1f バイト" % (rec.to_bytes(SIG).size() / float(inputs.size())))
	var keys := Ghost.new()
	for i in 1000:
		keys.push({"move_x": 1.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": i % 50 == 0, "tether": false, "slash": false})
	ok(keys.buf.data_array.size() <= 1000 + 8, "キーボードだけなら 1 tick 1 バイト: %d" % keys.buf.data_array.size())
	return true


func test_press_during_hitstop_replays_exactly() -> bool:
	# 斬った止めの間に「刺す」を 1 tick だけ押して離し、狙いを左上の杭から右上の杭へ動かす。止めが明けた tick の狙い(右上)で刺さる
	var c := {"id": "x", "width": 3000.0, "height": 1440.0, "solids": [Rect2(0, 1320, 3000, 120)], "start": Vector2(600, 1320),
		"anchors": [{"id": 1, "pos": Vector2(400, 900)}, {"id": 2, "pos": Vector2(800, 900)}],
		"enemies": [{"id": 1, "kind": "flyer", "pos": Vector2(600, 1278), "still": true}]}
	var me := Vector2(600, 1278)
	var left := (Vector2(400, 900) - me).normalized()
	var right := (Vector2(800, 900) - me).normalized()
	var inputs: Array = [{"move_x": 0.0, "move_y": 0.0, "aim_dir": left, "jump": false, "tether": false, "slash": false},
		{"move_x": 0.0, "move_y": 0.0, "aim_dir": left, "jump": false, "tether": true, "slash": false}]
	for i in 40:
		inputs.append({"move_x": 1.0, "move_y": 0.0, "aim_dir": right, "jump": false, "tether": false, "slash": false})
	var w := World.new(c, 1)
	var attached := []
	for inp: Dictionary in inputs:
		w.step(inp)
		attached.append_array(w.events().filter(func(e: Dictionary) -> bool: return e["type"] == "attach").map(func(e: Dictionary) -> int: return e["anchor"]))
	eq(attached, [2], "止めが明けた tick の狙いで右上の杭に刺さった(試験の前提)")
	eq(_round_trip(c, inputs), 0, "止めの間の押しでも再生が毎 tick 同じ")
	return true


func test_record_stops_at_goal() -> bool:
	# 人の道(_process)はゴールを見せる間も回る。済んだ後は記録が伸びず、記録の長さ = ゴールの tick
	InputSetup.setup()
	var m: Node2D = MainScript.new()
	m.save_path = PATH
	(Engine.get_main_loop() as SceneTree).root.add_child(m)
	m.start_course(1, 3)
	var v: Node2D = m.course_view
	var bot := Bot.new(v.world.course)
	while v.world.state() == "play":
		v.step_once(bot.input_for(v.world.snapshot(), v.world.tuning))
	for i in 10:
		v._process(B.DT * 4)
	eq(v.recorder.ticks, int(v.world.result["ticks"]), "記録の長さはゴールの tick")
	eq(v.world.tick, int(v.world.result["ticks"]), "済んだ後は進めない")
	m.free()
	DirAccess.remove_absolute(PATH)
	return true


func test_broken_or_stale_ghost_is_dropped() -> bool:
	var path := "user://test_ghosts/x.bin"
	var rec := Ghost.new()
	for i in 100:
		rec.push({"move_x": 1.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": i > 50, "slash": false})
	ok(rec.save_file(path, SIG), "書けた")
	eq(Ghost.peek_ticks(path, SIG), 100, "頭の tick の数")
	ok(Ghost.load_file(path, SIG) != null, "読める")
	eq(Ghost.load_file(path, "other"), null, "印が違う(コースか調整値が変わった)物は捨てる")
	ok(not FileAccess.file_exists(path), "捨てた物は消える")
	var bytes := rec.to_bytes(SIG)
	var cases := {"途中で切れた": bytes.slice(0, bytes.size() - 3), "余りがある": bytes + PackedByteArray([0]), "頭が違う": PackedByteArray([1, 2, 3, 4]) + bytes.slice(4),
		"空": PackedByteArray()}
	for why: String in cases:
		eq(Ghost.decode(cases[why], SIG), null, "壊れた物は読まない: %s" % why)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes.slice(0, 20))
	f.close()
	eq(Ghost.load_file(path, SIG), null, "壊れたファイルは null")
	ok(not FileAccess.file_exists(path), "壊れたファイルは消える(§10)")
	return true


func test_ghost_path_next_to_save() -> bool:
	eq(Save.new("user://save.json").ghost_path("2-3"), "user://ghosts/2-3.bin", "本物は user://ghosts/<コース>.bin(§9.10)")
	eq(Save.new("user://smoke_save.json").ghost_path("1-B"), "user://smoke_save_ghosts/1-B.bin", "smoke・テストは別の置き場")
	return true


func test_main_keeps_only_fastest_and_plays_ghost() -> bool:
	InputSetup.setup()
	var m: Node2D = MainScript.new()
	m.save_path = PATH
	(Engine.get_main_loop() as SceneTree).root.add_child(m)
	var gpath: String = m.save.ghost_path("1-1")
	if FileAccess.file_exists(gpath):
		DirAccess.remove_absolute(gpath)
	m.start_course(1, 1)
	var v: Node2D = m.course_view
	eq(v.ghost_world, null, "ゴーストが無ければ再生しない")
	var bot := Bot.new(v.world.course)
	while v.world.state() == "play":
		v.step_once(bot.input_for(v.world.snapshot(), v.world.tuning))
	var ticks: int = v.world.tick
	ok(m.save_ghost("1-1"), "はじめての走りは残す")
	eq(Ghost.peek_ticks(gpath, v.ghost_sig), ticks, "残した走りの長さ")
	ok(not m.save_ghost("1-1"), "同じ長さの走りでは置き換えない")
	m.start_course(1, 1)
	v = m.course_view
	ok(v.ghost_world != null and v.ghost_inputs.size() == ticks, "次に始めるとゴーストが走る")
	for i in 300:
		v.step_once({"move_x": 0.0, "move_y": 0.0, "aim_dir": Vector2.ZERO, "jump": false, "tether": false, "slash": false})
	ok(v.ghost_world.mover.pos.distance_to(v.world.mover.pos) > 100.0, "ゴーストは自分と別に走る")
	v._show_ghost()
	ok(v.ghost_body.visible, "ゴーストを描く")
	v.apply_settings({"sfx": 0.5, "shake": "full", "flash": true, "camera": 1.0, "ghost": false})
	v._show_ghost()
	ok(not v.ghost_body.visible, "設定で消せる")
	m.free()
	DirAccess.remove_absolute(gpath)
	DirAccess.remove_absolute(PATH)
	return true
