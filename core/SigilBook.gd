extends Control
## 印记书浮层 —— 原作第 1 章「规则书」的实体化交互：摊开的羊皮纸书页，
## 展示本作全部 45 条印记（复用 SigilCatalog.all_defs + SigilArt 图标）。
## 键位：A/D 翻页（由 BattleScreen 转发）、右键卡牌跳到对应印记页、Esc/点关闭。
## 纯 2D 自绘，不造专名、不依赖外部图片；只在打开时入树，关闭即 queue_free。

const SigilArt := preload("res://core/SigilArt.gd")
const TF := preload("res://core/TextureForge.gd")
const VT := preload("res://core/VisualTheme.gd")

const PER_PAGE := 6
const CAT_NAME := {
	"attack": "攻击", "defense": "防御", "resource": "资源", "token": "衍生",
	"debuff": "负面", "position": "位移", "trigger": "触发", "finish": "终结",
}

var defs: Array = []
var page: int = 0
var _font: Font = null
var _close_cb: Callable = Callable()

func _init(font: Font = null) -> void:
	_font = font

func configure(all_defs: Array, font: Font = null, close_cb: Callable = Callable()) -> void:
	defs = all_defs.duplicate()
	if font != null:
		_font = font
	_close_cb = close_cb
	page = clampi(page, 0, maxi(0, int(ceilf(float(defs.size()) / float(PER_PAGE))) - 1))
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _theme_font() -> Font:
	if _font != null:
		return _font
	return ThemeDB.fallback_font

func page_count() -> int:
	return maxi(1, int(ceilf(float(defs.size()) / float(PER_PAGE))))

func turn(delta: int) -> void:
	page = wrapi(page + delta, 0, page_count())
	queue_redraw()

## 跳到指定印记 id 所在页；找不到返回 false。
func goto_sigil(id: String) -> bool:
	for i in range(defs.size()):
		var d = defs[i]
		var did := String((d as Object).get("id")) if d is Object else String(d.get("id", ""))
		if did == id:
			page = i / PER_PAGE
			queue_redraw()
			return true
	return false

func current_ids() -> Array:
	var out: Array = []
	var start := page * PER_PAGE
	for i in range(start, mini(start + PER_PAGE, defs.size())):
		var d = defs[i]
		var did := String((d as Object).get("id")) if d is Object else String(d.get("id", ""))
		out.append(did)
	return out

func _draw() -> void:
	var w := size.x
	var h := size.y
	# 全屏压暗
	draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, 0.62), true)
	# 摊开的书：两页羊皮纸（左右对开）
	var bw := minf(900.0, w * 0.82)
	var bh := minf(560.0, h * 0.86)
	var bx := (w - bw) / 2.0
	var by := (h - bh) / 2.0
	var book := Rect2(bx, by, bw, bh)
	var parch: Texture2D = TF.parchment(256, 384, 9)
	draw_texture_rect(parch, book, false)
	draw_rect(book, Color("2a1c12"), false, 4.0)
	# 书脊（中缝）
	var midx := book.get_center().x
	draw_line(Vector2(midx, book.position.y + 6), Vector2(midx, book.end.y - 6), Color("6a4d28"), 6.0)
	draw_line(Vector2(midx - 2, book.position.y + 6), Vector2(midx - 2, book.end.y - 6), Color("e8cd7a", 0.4), 1.0)
	var font := _theme_font()
	# 标题
	draw_string(font, Vector2(book.position.x + 24, book.position.y + 38), "印记图鉴 · 黎善明夜",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("3a2413"))
	draw_string(font, Vector2(book.end.x - 24, book.position.y + 38), "第 %d / %d 页" % [page + 1, page_count()],
		HORIZONTAL_ALIGNMENT_RIGHT, -1, 16, Color("5a4020"))
	# 每页 6 条：左右各 3
	var start := page * PER_PAGE
	var col_w := (bw - 60) / 2.0
	var row_h := (bh - 120) / 3.0
	for k in range(PER_PAGE):
		var idx := start + k
		if idx >= defs.size():
			break
		var d = defs[idx]
		var did := ""
		var dname := ""
		var dcat := ""
		var ddesc := ""
		if d is Object:
			did = String(d.get("id")); dname = String(d.get("name"))
			dcat = String(d.get("category")); ddesc = String(d.get("desc"))
		else:
			did = String(d.get("id", "")); dname = String(d.get("name", ""))
			dcat = String(d.get("category", "")); ddesc = String(d.get("desc", ""))
		var side := k / 3
		var row := k % 3
		var cx := book.position.x + 30 + side * (col_w + 10) + 26
		var cy := book.position.y + 74 + row * row_h + row_h * 0.5
		# 图标圆牌
		draw_circle(Vector2(cx, cy), 26, Color("1a0d07", 0.15))
		SigilArt.draw_icon(self, Vector2(cx, cy), 44, did)
		# 名称 + 类别
		var tx := cx + 40
		var ty := cy - 8
		draw_string(font, Vector2(tx, ty), dname, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("2a1c12"))
		var cn: String = String(CAT_NAME.get(dcat, dcat))
		draw_string(font, Vector2(tx, ty + 20), "〔%s〕" % cn, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, SigilArt.color_for(did))
		# 描述（自动按宽度折行，最多两行）
		var lines := _wrap(font, ddesc, int(col_w - 110), 14)
		for li in range(mini(lines.size(), 2)):
			draw_string(font, Vector2(tx, ty + 38 + li * 17), lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("4a3620"))
	# 底部操作提示
	draw_string(font, Vector2(book.get_center().x, book.end.y - 16), "A / D 翻页　·　右键造物查看详情　·　Esc 或点击合上",
		HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color("6a4d28"))

func _wrap(font: Font, text: String, max_w: int, fsz: int) -> Array:
	var out: Array = []
	var line := ""
	for ch in text:
		var trial := line + String(ch)
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x > max_w and not line.is_empty():
			out.append(line)
			line = String(ch)
		else:
			line = trial
	if not line.is_empty():
		out.append(line)
	return out

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# 点左右半页翻页，点中缝/关闭区合上
		var lp: bool = event.position.x < size.x * 0.42
		var rp: bool = event.position.x > size.x * 0.58
		if lp:
			turn(-1)
		elif rp:
			turn(1)
		else:
			close()
		accept_event()

func close() -> void:
	if _close_cb.is_valid():
		_close_cb.call()
	queue_free()
