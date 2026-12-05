# 同梱の全コースの検査(§9.8・AC-2): 区域のコースは刺せる距離の見積つき、開発の部屋は見積なしで course_store.validate を通し、
# 区域のコースは bot(ボスは boss_bot)が既定の値で最後まで遊べるかも見る。全部通れば CHECK_OK。
# python tools/gd.py run res://tools/check_courses.gd
extends SceneTree

const Store := preload("res://core/course_store.gd")
const Area := preload("res://tests/test_area1.gd")


func _initialize() -> void:
	var bad := 0
	for path: String in Store.ROOMS:
		var errs: Array = Store.load_path(path, false, 0.0)["errors"]
		bad += int(not errs.is_empty())
		print("%s %s %s" % ["OK" if errs.is_empty() else "NG", path, ", ".join(errs)])
	for a in Store.AREA_COURSES.size():
		for n in range(1, Store.AREA_COURSES[a].size() + 1):
			var got := Store.load_course(a + 1, n)
			var line := ", ".join(got["errors"])
			if got["errors"].is_empty():
				var r := Area.play(n) if a == 0 else {}
				var w: RefCounted = r.get("world")
				var cleared: bool = w != null and w.state() == "clear"
				line = "bot %s tick=%d 評価=%s" % ["clear" if cleared else "NG", w.tick if w != null else 0, w.result.get("grade", "-") if w != null else "-"]
				if not cleared:
					got["errors"].append("bot が最後まで遊べない")
			bad += int(not got["errors"].is_empty())
			print("%s %s %s" % ["OK" if got["errors"].is_empty() else "NG", Store.AREA_COURSES[a][n - 1], line])
	if bad == 0:
		print("CHECK_OK")
	quit(0 if bad == 0 else 1)
