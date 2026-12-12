extends Control
## 拖拽幽灵卡：跟随鼠标的半透明卡面，自绘（插画 + 名字条 + 攻血徽章 + 印记图案 + 费用）。
## 由 BattleScreen._make_ghost 挂到实例上并 configure()。

const SigilArt := preload("res://core/SigilArt.gd")

var _entry: Dictionary = {}
var _card: Dictionary = {}
var _owner: Control = null

func configure(entry: Dictionary, card: Dictionary, owner: Control) -> void:
	_entry = entry
	_card = card
	_owner = owner
	size = Vector2(104, 132)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()

func _draw() -> void:
	if _entry.is_empty():
		return
	var font: Font = ThemeDB.fallback_font
	if _owner != null and _owner.has_method("_theme_font"):
		font = _owner.call("_theme_font")
	var id := String(_entry.get("id", ""))
	var cname := String(_card.get("name", id))
	var av: Variant = _entry.get("attack", null)
	var hv: Variant = _entry.get("health", null)
	var atk: int = int(av) if av != null else int(_card.get("attack", 0))
	var hp: int = int(hv) if hv != null else int(_card.get("health", 0))
	var r := Rect2(0, 0, size.x, size.y)
	# 羊皮纸 + 金边（抓起态）
	draw_rect(r, Color("ded6a4", 0.94), true)
	draw_rect(r, Color(1, 0.84, 0.29, 0.95), false, 3.0)
	# 名字条
	var nb := Rect2(3, 3, r.size.x - 6, 20)
	draw_rect(nb, Color("3a2a1a"), true)
	draw_string(font, Vector2(nb.position.x + 5, nb.position.y + 15), cname,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("ded6a4"))
	# 插画
	var tex := CardArt.texture(id)
	if tex != null:
		var ts := tex.get_size()
		var ar := Rect2(6, 26, r.size.x - 12, r.size.y - 52)
		var sc := minf(ar.size.x / ts.x, ar.size.y / ts.y)
		var dw := ts.x * sc
		var dh := ts.y * sc
		draw_texture_rect(tex, Rect2(ar.position.x + (ar.size.x - dw) / 2, ar.position.y + (ar.size.y - dh) / 2, dw, dh),
			false, Color(1, 1, 1, 0.95))
	# 底行：攻血徽章 + 印记图案
	var stat_h := 24.0
	var sy := r.end.y - stat_h + 2.0
	var badge_sz := stat_h - 4.0
	_draw_badge(font, 4.0, sy, badge_sz, str(atk), Color("a3271e"))
	_draw_badge(font, r.end.x - badge_sz - 4.0, sy, badge_sz, str(hp), Color("2e7d32"))
	var sv: Variant = _entry.get("sigils", null)
	var sigils: Array = sv if sv is Array else (_card.get("sigils", []) if _card.get("sigils", []) is Array else [])
	if sigils.size() > 0:
		var show_n := mini(sigils.size(), 3)
		var isz := clampf(badge_sz * 0.92, 12.0, 20.0)
		var gap := 3.0
		var total_w := show_n * isz + (show_n - 1) * gap
		var sx := (r.size.x - total_w) / 2.0
		for i in range(show_n):
			SigilArt.draw_icon(self, Vector2(sx + isz / 2.0 + i * (isz + gap), sy + badge_sz / 2.0), isz, String(sigils[i]))

func _draw_badge(font: Font, x: float, y: float, sz: float, text: String, bg: Color) -> void:
	var r := Rect2(x, y, sz, sz)
	draw_rect(r, Color("1a1208"), true)
	draw_rect(r.grow(-2), bg, true)
	draw_rect(r.grow(-2), Color("e8c14a", 0.75), false, 1.0)
	var fsz := clampi(int(sz * 0.78), 13, 20)
	var center := Vector2(x + sz / 2.0, y + sz / 2.0)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	var tp := Vector2(center.x - tw / 2.0, center.y + fsz * 0.35)
	for off in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		draw_string(font, tp + off, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0, 0, 0, 0.85))
	draw_string(font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color("f5ecd0"))
