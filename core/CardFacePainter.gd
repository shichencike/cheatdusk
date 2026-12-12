extends RefCounted
## 卡面绘制单一真源（v0.78）—— 供 2D 手牌/场上牌 与 3D 桌面卡面烘焙共用。
## 所有函数接收一个 CanvasItem 作为绘制目标 cv：BattleScreen 传 self（直接画到 2D 层），
## CardFaceBaker 传离屏 CanvasItem（烘焙成纹理贴到 3D 桌面）。
## 这样 2D 与 3D 卡面永远像素级一致，不会出现两套绘制逻辑漂移。

const TF := preload("res://core/TextureForge.gd")
const VT := preload("res://core/VisualTheme.gd")
const SigilArt := preload("res://core/SigilArt.gd")

const C_PAPER := Color("ded6a4")
const C_INK := Color("2a1c12")
const C_BLOOD := Color("a3271e")
const C_GOLD := Color("e8c14a")

## 与 BattleScreen._theme_font 同源的字体加载（离屏烘焙时用）。
static func load_font() -> Font:
	var f := load("res://data/fonts/NotoSansCJKsc-Regular.otf") as Font
	if f != null:
		return f
	return ThemeDB.fallback_font

## 统一卡面绘制：羊皮纸底 + 名字条 + 木刻插画 + 左下攻/右下血 + 费用角标 + 印记。
## 参数与旧 BattleScreen._draw_card_face 完全一致，cv 为绘制目标。
static func paint_face(cv: CanvasItem, r: Rect2, font: Font, card_id: String, cname: String,
		atk: int, hp: int, sigils: Array, cost: Dictionary, is_item: bool,
		highlight: bool, show_back: bool, sacrifice_mark: bool = false) -> void:
	if show_back:
		cv.draw_rect(r, Color("5a1616"), true)
		cv.draw_rect(r, C_GOLD, false, 2.0)
		paw(cv, r.get_center(), Color(C_GOLD, 0.7))
		return
	# 羊皮纸质底（真实纹理，带斑驳焦痕）+ 墨框 + 内金线
	var parch: Texture2D = TF.parchment(256, 384, 5)
	cv.draw_texture_rect(parch, r, false)
	cv.draw_rect(r, C_INK, false, 2.5)
	var inner := r.grow(-4)
	cv.draw_rect(inner, Color(C_GOLD, 0.55), false, 1.0)
	# 名字条（暗木底 + 金线 + 浅字）
	var name_h := clampf(r.size.y * 0.20, 16.0, 24.0)
	var nb := Rect2(r.position.x + 3, r.position.y + 3, r.size.x - 6, name_h)
	cv.draw_rect(nb, Color("2e2013"), true)
	cv.draw_line(Vector2(nb.position.x, nb.end.y), Vector2(nb.end.x, nb.end.y), C_GOLD, 1.0)
	cv.draw_string(font, Vector2(nb.position.x + 5, nb.position.y + name_h - 5), cname,
		HORIZONTAL_ALIGNMENT_LEFT, -1, clampi(int(name_h) - 5, 11, 15), C_PAPER)
	# 插画区（中间，保持纵横比）—— 底部留出徽章行空间
	var stat_h := clampf(r.size.y * 0.19, 22.0, 30.0)
	var art_top := nb.end.y + 3.0
	var art_bottom := r.end.y - stat_h - 2.0
	var art_rect := Rect2(r.position.x + 6, art_top, r.size.x - 12, maxf(10.0, art_bottom - art_top))
	var tex := CardArt.texture(card_id)
	if tex != null:
		var ts := tex.get_size()
		var scale := minf(art_rect.size.x / ts.x, art_rect.size.y / ts.y)
		var dw := ts.x * scale
		var dh := ts.y * scale
		var dx := art_rect.position.x + (art_rect.size.x - dw) / 2.0
		var dy := art_rect.position.y + (art_rect.size.y - dh) / 2.0
		cv.draw_texture_rect(tex, Rect2(dx, dy, dw, dh), false, Color(1, 1, 1, 1))
	else:
		cv.draw_string(font, art_rect.get_center() + Vector2(-6, 8), "✦", HORIZONTAL_ALIGNMENT_CENTER, -1, 22, Color(C_INK, 0.5))
	# 底行：左攻血徽章（醒目）+ 中印记专属图案
	var sy := r.end.y - stat_h + 2.0
	var badge_sz := stat_h - 4.0
	if is_item:
		stat_badge(cv, font, r.position.x + 4.0, sy, badge_sz, "具", Color("7a4a8a"), C_PAPER)
	else:
		stat_badge(cv, font, r.position.x + 4.0, sy, badge_sz, str(atk), C_BLOOD, C_PAPER)
		stat_badge(cv, font, r.end.x - badge_sz - 4.0, sy, badge_sz, str(hp), Color("2e7d32"), C_PAPER)
		if sigils.size() > 0:
			var show_n := mini(sigils.size(), 3)
			var isz := clampf(badge_sz * 0.92, 12.0, 22.0)
			var gap := 3.0
			var total_w := show_n * isz + (show_n - 1) * gap
			var sx := r.position.x + (r.size.x - total_w) / 2.0
			for i in range(show_n):
				SigilArt.draw_icon(cv, Vector2(sx + isz / 2.0 + i * (isz + gap), sy + badge_sz / 2.0), isz, String(sigils[i]))
			if sigils.size() > show_n:
				cv.draw_string(font, Vector2(r.end.x - 3.0, sy + badge_sz - 2.0), "+%d" % (sigils.size() - show_n),
					HORIZONTAL_ALIGNMENT_RIGHT, -1, 9, Color(C_INK, 0.7))
	# 费用角标（右上）——照原作：所需血/骨/能/燃料用「图形计数」直示
	if not cost.is_empty():
		cost_pips(cv, r, nb, font, String(cost.get("resource", "")), int(cost.get("amount", 0)))
	# 选中态：手牌选中用金框；场上造物被选为献祭则红罩 + 点亮血滴 + 贡献值
	if highlight:
		if sacrifice_mark:
			cv.draw_rect(r, Color(C_BLOOD, 0.28), true)
			cv.draw_rect(r, VT.GOLD_HI, false, 3.0)
			var hx := r.position.x + 6.0
			var hy := nb.end.y + 6.0
			drop(cv, Vector2(hx + 4, hy + 2), 5.5, C_BLOOD)
			cv.draw_string(font, Vector2(hx + 12, hy + 6), "+%d血" % maxi(0, hp),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, VT.GOLD_HI)
		else:
			cv.draw_rect(r, VT.GOLD_HI, false, 3.0)

## 攻/血徽章：墨底 + 分类色块 + 金描边 + 粗体数字。
static func stat_badge(cv: CanvasItem, font: Font, x: float, y: float, sz: float,
		text: String, bg: Color, fg: Color) -> void:
	var r := Rect2(x, y, sz, sz)
	cv.draw_rect(r, C_INK, true)
	cv.draw_rect(r.grow(-2), bg, true)
	cv.draw_rect(r.grow(-2), Color(C_GOLD, 0.75), false, 1.0)
	var fsz := clampi(int(sz * 0.78), 13, 22)
	if text.length() > 1:
		fsz = clampi(int(sz * 0.62), 11, 18)
	var center := Vector2(x + sz / 2.0, y + sz / 2.0)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	# draw_string 的 y 是基线：基线 = 中心 + 字高约 0.35，数字才落在色块正中
	var tp := Vector2(center.x - tw / 2.0, center.y + fsz * 0.35)
	for off in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		cv.draw_string(font, tp + off, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0, 0, 0, 0.85))
	cv.draw_string(font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, fg)

## 原作式费用角标：右上角画所需资源的图形计数（血滴/骨/水滴/木柴）。
static func cost_pips(cv: CanvasItem, r: Rect2, nb: Rect2, font: Font, res: String, amt: int) -> void:
	if amt <= 0:
		return
	var col: Color = CardArt.cost_color(res)
	var n := clampi(amt, 1, 4)
	var pip_r := 5.0
	var gap := 2.0
	var group_w := n * pip_r * 2.0 + (n - 1) * gap
	var cx := r.end.x - group_w * 0.5 - 5.0
	var cy := nb.end.y + pip_r + 5.0
	var pad := 4.0
	var plate := Rect2(cx - group_w * 0.5 - pad, cy - pip_r - pad,
		group_w + pad * 2.0, pip_r * 2.0 + pad * 2.0)
	cv.draw_rect(plate, Color("1a0d07", 0.85), true)
	cv.draw_rect(plate, Color(C_GOLD, 0.75), false, 1.0)
	for i in range(n):
		var px := cx - group_w * 0.5 + pip_r + i * (pip_r * 2.0 + gap)
		resource_pip(cv, Vector2(px, cy), pip_r, res, col)
	if amt > 4:
		cv.draw_string(font, Vector2(plate.position.x - 2, plate.end.y - 2), "×%d" % amt,
			HORIZONTAL_ALIGNMENT_RIGHT, -1, 10, VT.GOLD_HI)

## 单个资源图标（纯 2D）。
static func resource_pip(cv: CanvasItem, at: Vector2, s: float, res: String, col: Color) -> void:
	match res:
		"blood":
			drop(cv, at, s, col)
			cv.draw_circle(at + Vector2(0, s * 0.3), s * 0.35, Color(1, 1, 1, 0.35))
		"bone":
			cv.draw_line(at + Vector2(-s * 0.8, -s * 0.5), at + Vector2(s * 0.8, s * 0.5), col, 3.0)
			cv.draw_circle(at + Vector2(-s * 0.9, -s * 0.6), s * 0.35, col)
			cv.draw_circle(at + Vector2(s * 0.9, s * 0.6), s * 0.35, col)
		"energy":
			drop(cv, at, s, col)
		"fuel":
			cv.draw_rect(Rect2(at.x - s * 0.7, at.y - s * 0.5, s * 1.4, s), col, true)
			cv.draw_line(at + Vector2(-s * 0.7, -s * 0.5), at + Vector2(s * 0.7, s * 0.5), Color("ded6a4", 0.7), 1.0)
		_:
			cv.draw_circle(at, s, col)

## 血/水滴形。
static func drop(cv: CanvasItem, at: Vector2, rad: float, color: Color) -> void:
	cv.draw_circle(at + Vector2(0, rad * 0.3), rad, color)
	var pts := PackedVector2Array([at + Vector2(-rad, rad * 0.3), at + Vector2(0, -rad * 1.3), at + Vector2(rad, rad * 0.3)])
	cv.draw_colored_polygon(pts, color)

## 爪印（卡背）。
static func paw(cv: CanvasItem, center: Vector2, color: Color) -> void:
	cv.draw_circle(center + Vector2(0, 6), 7.0, color)
	var toes := [Vector2(-14, -8), Vector2(-5, -15), Vector2(5, -15), Vector2(14, -8)]
	for t in toes:
		cv.draw_circle(center + t, 4.0, color)
