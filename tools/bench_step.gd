# 窓なしで測る: bot で全部の部屋(動きの部屋 5 つと敵の部屋 6 つ)を遊び、world.step() 1 回の時間(中央値・99%・最大)と、速さの最大・段ごとの tick・
# 空中の最長を部屋ごとに、区域 1〜4 の全コースとボスは bot で最後まで遊んで step の時間(ゴーストありの 2 つの world ぶんも)を印字する。手触りは測らない。
# 実行: python tools/gd.py run res://tools/bench_step.gd
extends SceneTree

const World := preload("res://core/world.gd")
const Store := preload("res://core/course_store.gd")
const Bot := preload("res://tests/bot.gd")
const BossBot := preload("res://tests/boss_bot.gd")
const TICKS := 3000


func _initialize() -> void:
	var all: Array = []
	for n in range(1, Store.ROOMS.size() + 1):
		var c := Store.load_room(n)
		var w := World.new(c, 1)
		var bot := Bot.new(c)
		bot.reel = n == 4
		var times: Array = []
		var top := 0.0
		var tiers := [0, 0, 0]
		var air := 0
		for i in TICKS:
			var inp := bot.input_for(w.snapshot(), w.tuning)
			var t0 := Time.get_ticks_usec()
			w.step(inp)
			times.append(Time.get_ticks_usec() - t0)
			w.events()
			top = maxf(top, w.mover.vel.length())
			tiers[w.mover.tier - 1] += 1
			air = maxi(air, w.mover.air_ticks)
		times.sort()
		all.append_array(times)
		print("部屋 %d: step 中央値 %d µs・99%% %d µs・最大 %d µs / 速さの最大 %d px/秒 / 段 1・2・3 の tick %s / 空中の最長 %.2f 秒" % [
			n, times[times.size() / 2], times[times.size() * 99 / 100], times[-1], int(top), tiers, air / 120.0])
	all.sort()
	print("全部: step %d 回、中央値 %d µs・99%% %d µs・最大 %d µs(1 tick の持ち時間 8333 µs)" % [
		all.size(), all[all.size() / 2], all[all.size() * 99 / 100], all[-1]])
	_areas()
	quit(0)


## 区域のコース: 1 tick ぶん(自分の world とゴーストの world の 2 つ)の時間。一番重いコース(99% が一番大きい)を最後に出す。
func _areas() -> void:
	var worst := ["", 0, 0, 0]
	for a in range(1, Store.AREA_COURSES.size() + 1):
		for n in range(1, Store.AREA_COURSES[a - 1].size() + 1):
			var c: Dictionary = Store.load_course(a, n)["course"]
			var w := World.new(c, 1)
			var ghost := World.new(c, 1)
			var bot: RefCounted = BossBot.new(c) if c["boss"] != null else Bot.new(c)
			var times: Array = []
			while w.state() == "play" and w.tick < 20000:
				var inp: Dictionary = bot.input_for(w.snapshot(), w.tuning)
				var t0 := Time.get_ticks_usec()
				w.step(inp)
				ghost.step(inp)
				times.append(Time.get_ticks_usec() - t0)
				w.events()
				ghost.events()
			times.sort()
			var row := [c["id"], times[times.size() / 2], times[times.size() * 99 / 100], times[-1]]
			print("%s: %d tick、1 tick(ゴーストあり)中央値 %d µs・99%% %d µs・最大 %d µs" % [row[0], times.size(), row[1], row[2], row[3]])
			if row[2] > worst[2]:
				worst = row
	print("一番重い: %s 中央値 %d µs・99%% %d µs・最大 %d µs(ゴーストありの 2 つの world、1 tick の持ち時間 8333 µs)" % worst)
