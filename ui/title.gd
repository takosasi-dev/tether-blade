# タイトルの画面(§2): はじめる(区域選択へ)・設定・終わる。保存を読めずに新しく始めた時は 1 行出す(共通 §3)。
# 選んだ事は chose で main に渡す。マウス・キーボード(矢印と Enter)・ゲームパッド(十字キーと A)で選べる。
# 写し元: parry-storm の ui/title.gd(コミット c62babb)。
extends Control

const S := preload("res://core/strings.gd")
const Kit := preload("res://ui/kit.gd")

signal chose(what: String, arg: Variant)

var note := ""
var first: Button


func _ready() -> void:
	Kit.fill(self)
	Kit.label(self, S.TITLE, Vector2(0, 140), 72)
	Kit.label(self, S.SUBTITLE, Vector2(0, 250), 24, Kit.C_DIM)
	var box := Kit.menu(self, Vector2(490, 340), 300)
	first = Kit.button(box, S.START, func() -> void: chose.emit("area", null))
	Kit.button(box, S.SETTINGS, func() -> void: chose.emit("settings", null))
	Kit.button(box, S.QUIT, func() -> void: chose.emit("quit", null))
	if note != "":
		Kit.label(self, note, Vector2(0, 600), 18, Kit.C_WARN)
	Kit.label(self, S.MOUSE_HINT, Vector2(0, 640), 16, Kit.C_DIM)
	Kit.label(self, S.version(str(ProjectSettings.get_setting("application/config/version"))), Vector2(0, 680), 16, Kit.C_DIM)
	focus_first()


func focus_first() -> void:
	first.grab_focus()
