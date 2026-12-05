# コースの評価(§9.8・D-12・FR-17): S = s_ticks 以内 かつ 斬った数 ≥ s_cuts、A = a_ticks 以内、B = ゴール。C は無し。
# 順は 時間 → 斬った数 → 地面にいた時間(D-12)。地面の時間は §9.8 の式に無いので評価の字は変えず、結果に出すだけ。
extends RefCounted


static func grade(ticks: int, cuts: int, g: Dictionary) -> String:
	if ticks <= int(g["s_ticks"]) and cuts >= int(g["s_cuts"]):
		return "S"
	if ticks <= int(g["a_ticks"]):
		return "A"
	return "B"
