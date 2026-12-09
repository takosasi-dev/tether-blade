# 曲の試験(FR-26・2026-12-09 の決定): 区域ごとに 1 曲あり、WAV の形(16bit・モノラル・44100 Hz)・長さ・繰り返しの継ぎ目
# (頭と尻の振幅が 0 近く)・読んだ曲が頭から尻まで繰り返す形になる・コースの画面が区域の曲を鳴らす(開発の部屋は鳴らさない)。
# 曲は tools/gen_bgm.py が作る(git に入れない。gd.py が test の前に無ければ作る)。音は鳴らして確かめない。
extends "res://tests/suite.gd"

const B := preload("res://core/balance.gd")
const CourseView := preload("res://ui/course_view.gd")
const Store := preload("res://core/course_store.gd")
const InputSetup := preload("res://ui/input_setup.gd")

const MIN_SECONDS := 20.0
const MAX_SECONDS := 40.0
const SEAM_MAX := 100  # 16bit の値で、頭の最初と尻の最後のサンプルの絶対値の上限


func test_one_song_per_area_with_clean_seam() -> bool:
	for a in range(1, B.AREAS + 1):
		var path := B.BGM_PATH % a
		var raw := FileAccess.get_file_as_bytes(path)
		ok(raw.size() > 44, "%s がある" % path)
		if raw.size() <= 44:
			continue
		eq(raw.slice(0, 4).get_string_from_ascii() + raw.slice(8, 12).get_string_from_ascii(), "RIFFWAVE", "%s は WAV" % path)
		eq([raw.decode_u16(22), raw.decode_u32(24), raw.decode_u16(34)], [1, 44100, 16], "%s: モノラル・44100 Hz・16bit" % path)
		var data := raw.slice(44)
		var frames := data.size() / 2
		var seconds := frames / 44100.0
		ok(seconds >= MIN_SECONDS and seconds <= MAX_SECONDS, "%s の長さ %.2f 秒" % [path, seconds])
		var head := data.decode_s16(0)
		var tail := data.decode_s16(data.size() - 2)
		ok(absi(head) <= SEAM_MAX and absi(tail) <= SEAM_MAX, "%s の継ぎ目: 頭 %d・尻 %d" % [path, head, tail])
		var s := CourseView.load_bgm(a)
		ok(s != null, "%s を読めた" % path)
		if s != null:
			eq(s.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s は繰り返す" % path)
			ok(absi(s.loop_end - frames) <= 1, "%s は尻まで繰り返す: %d / %d" % [path, s.loop_end, frames])
	return true


func test_course_plays_area_song() -> bool:
	InputSetup.setup()
	for a in [1, Store.AREA_COURSES.size()]:
		var v := CourseView.new()
		v.course_data = Store.load_course(a, 1)["course"]
		v.area = a
		Engine.get_main_loop().root.add_child(v)
		ok(v.bgm.stream != null and v.bgm.stream.resource_path == B.BGM_PATH % a, "区域 %d のコースは区域 %d の曲" % [a, a])
		v.free()
	var dev := CourseView.new()
	Engine.get_main_loop().root.add_child(dev)
	ok(dev.bgm.stream == null, "開発の部屋は曲なし")
	dev.free()
	return true
