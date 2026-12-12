class_name VisualTheme
extends RefCounted
## 全局统一视觉语言 —— 锚定 data/art/menu-bg.webp 的烛光小屋基调。
## 暗木 + 烛金 + 羊皮纸 + 墨绿棋盘。所有界面共用，杜绝「纯色块调试面板」观感。
## 只做样式构造，不含业务逻辑。与 UIFactory 并存：新界面优先用本类。

# ── 配色 ──
const INK := Color("17130d")          # 墨黑底
const WOOD := Color("2e2418")         # 暗木
const WOOD_LT := Color("463524")      # 亮木
const GOLD := Color("d9a441")         # 烛金
const GOLD_HI := Color("f2cf7a")      # 烛金高光
const GOLD_DIM := Color("8a6c34")     # 暗金
const PARCH := Color("d8c9a0")        # 羊皮纸
const PARCH_DK := Color("b9a67a")     # 旧羊皮纸
const BOARD := Color("18261c")        # 墨绿棋盘
const BOARD_LT := Color("263d2c")     # 棋盘亮格
const BLOOD := Color("a63232")        # 血
const BONE := Color("d8d2bd")         # 骨
const TEXT := Color("e8dfc8")         # 主文字
const TEXT_DIM := Color("a99b7d")     # 次文字
const LOCKED := Color("5a5348")       # 锁定灰

# ── 字体层级（像素高度）──
const F_TITLE := 34
const F_HEAD := 24
const F_BODY := 18
const F_SMALL := 14
const F_TINY := 11

static func font(size: int = F_BODY) -> Font:
	var f := load("res://data/fonts/NotoSansCJKsc-Regular.otf") as Font
	return f if f != null else ThemeDB.fallback_font

## 标题：烛金大字 + 轻阴影感（用 outline 模拟）。
static func title(text: String, size: int = F_TITLE) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font(size))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", GOLD_HI)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", 4)
	return l

## 正文：羊皮纸色，可自动换行。
static func body(text: String, size: int = F_BODY, dim: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", font(size))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", TEXT_DIM if dim else TEXT)
	return l

## 木框面板 StyleBox：带暖边、内阴影感、圆角。
static func panel_style(bg: Color = WOOD, border: Color = GOLD_DIM, pad: int = 20) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.shadow_color = Color(0, 0, 0, 0.65)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 5)
	return sb

## 羊皮纸面板 StyleBox（说明板/卡面底）。
static func parchment_style(pad: int = 14) -> StyleBoxFlat:
	var sb := panel_style(PARCH, GOLD_DIM, pad)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	return sb

## 按钮三态：暗木底 + 金边，hover 提亮，pressed 下沉。
static func button(text: String, min_w: int = 0) -> Button:
	var b := Button.new()
	b.text = text
	if min_w > 0:
		b.custom_minimum_size.x = min_w
	b.custom_minimum_size.y = 46
	b.add_theme_stylebox_override("normal", _btn_style(WOOD, GOLD_DIM))
	b.add_theme_stylebox_override("hover", _btn_style(WOOD_LT, GOLD))
	b.add_theme_stylebox_override("pressed", _btn_style(GOLD_DIM, GOLD_HI))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_override("font", font(F_BODY))
	b.add_theme_font_size_override("font_size", F_BODY)
	b.add_theme_color_override("font_color", PARCH)
	b.add_theme_color_override("font_color_hover", GOLD_HI)
	b.add_theme_color_override("font_color_pressed", INK)
	return b

static func _btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

## 全屏暗色遮罩 + 居中木框面板，返回内容 VBox。金色装饰角在 _draw 之外由 PanelBox 承载。
static func make_panel(host: Control, width: int = 720) -> VBoxContainer:
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.03, 0.02, 0.86)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	host.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(center)
	var box := PanelContainer.new()
	box.name = "PanelBox"
	center.add_child(box)
	box.add_theme_stylebox_override("panel", panel_style())
	var inner := VBoxContainer.new()
	inner.name = "Panel"
	inner.add_theme_constant_override("separation", 14)
	inner.custom_minimum_size = Vector2(width, 0)
	box.add_child(inner)
	return inner

## 装饰性分隔线：金线 + 中央菱形（用一个细 Label 近似，纯绘制留给 _draw）。
static func divider(width: int = 560) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	var left := ColorRect.new()
	left.color = GOLD_DIM
	left.custom_minimum_size = Vector2(width / 2 - 20, 1)
	var dia := Label.new()
	dia.text = "◆"
	dia.add_theme_font_override("font", font(F_SMALL))
	dia.add_theme_color_override("font_color", GOLD)
	var right := ColorRect.new()
	right.color = GOLD_DIM
	right.custom_minimum_size = Vector2(width / 2 - 20, 1)
	row.add_child(left)
	row.add_child(dia)
	row.add_child(right)
	return row
