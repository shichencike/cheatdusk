extends Control
## v0.125 背包客「全息图纸卡」控件 —— 实体模式底部卡带的备选道具。
## 替代 v0.124 右侧 2D 面板的文字按钮列表：每张卡自绘成青色半透明蓝图
## （网格底纹 + 道具 short 大字 + 名称 + 描述），悬停抬起、点击选中，
## 由 NodeScreen 调 fly_to() 把图纸卡飞向全息打印台，再走打印/焚炉演出。
## 只画静态图纸 + 交互态；授予规则仍走 NodeEvents.grant_blueprint_item，逻辑与本控件无关。

signal picked(index: int, card_node: Control)

const VT := preload("res://core/VisualTheme.gd")
const ITEMS := preload("res://data/ItemCatalog.gd")
const ItemArt := preload("res://core/ItemArt.gd")

var item_index: int = -1
var item_id: String = ""
var item_name: String = ""
var item_short: String = ""
var item_desc: String = ""
var item_color: Color = Color("9fd0d8")
var owned: bool = false
var hovered: bool = false
var picked_locked: bool = false
var _font_big: Font = null
var _font_sm: Font = null

func setup(p_index: int, p_item_id: String, p_owned: bool) -> void:
	item_index = p_index
	item_id = p_item_id
	owned = p_owned
	var def: Dictionary = ITEMS.by_id(p_item_id)
	item_name = String(def.get("name", p_item_id))
	item_short = String(def.get("short", "?"))
	item_desc = String(def.get("desc", ""))
	item_color = ITEMS.color(p_item_id)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))
	gui_input.connect(_on_gui_input)
	_font_big = VT.font(46)
	_font_sm = VT.font(15)
	queue_redraw()

func _on_hover(on: bool) -> void:
	hovered = on and not picked_locked
	queue_redraw()

func _on_gui_input(ev: InputEvent) -> void:
	if picked_locked:
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed \
		and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		picked.emit(item_index, self)
		accept_event()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	# 悬停：整体阴影下压（抬起感由外层 tween 的 scale 负责）
	if hovered:
		draw_rect(Rect2(5, 8, size.x, size.y), Color(0, 0, 0, 0.5))
	# 蓝图底：深青玻璃 + 道具色微染
	var bg := Color("0b2024")
	bg.r = lerpf(bg.r, item_color.r, 0.12)
	bg.g = lerpf(bg.g, item_color.g, 0.12)
	bg.b = lerpf(bg.b, item_color.b, 0.12)
	draw_rect(r, bg, true)
	# 青色网格底纹（全息图纸质感）
	var step := 14.0
	var grid_col := Color("2a6b73", 0.42)
	var x := step
	while x < size.x:
		draw_line(Vector2(x, 0), Vector2(x, size.y), grid_col, 1.0)
		x += step
	var y := step
	while y < size.y:
		draw_line(Vector2(0, y), Vector2(size.x, y), grid_col, 1.0)
		y += step
	# 边框：悬停青金高亮，普通青色；已拥有的道具压一层灰
	var edge := Color("6fe3f0", 0.9) if hovered else Color("3a9aa8", 0.75)
	draw_rect(r, edge, false, 2.0)
	# 顶部小标签「图纸 · 消耗品」
	if _font_sm != null:
		draw_string(_font_sm, Vector2(12, 20), "图 纸", HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			Color("9fe8f2", 0.85))
	# 中央道具木刻线描图标（青色单色全息投影，取代单个大字）
	var icon_c := Vector2(size.x * 0.5, size.y * 0.46)
	var icon_sz := minf(size.x * 0.62, size.y * 0.44)
	ItemArt.draw_icon(self, icon_c, icon_sz, item_id, true, Color("8fe6f2"))
	# 图标下方的投影辉光
	draw_circle(Vector2(size.x * 0.5, size.y * 0.66), icon_sz * 0.34, Color("3a9aa8", 0.18))
	# 道具名
	if _font_sm != null:
		var nw: float = _font_sm.get_string_size(item_name).x
		draw_string(_font_sm, Vector2((size.x - nw) * 0.5, size.y * 0.70), item_name,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("f2e6c8"))
		# 描述（截断到一行的宽度）
		var desc := item_desc
		if _font_sm.get_string_size(desc).x > size.x - 20:
			desc = item_desc.substr(0, 9) + "…"
		var dw: float = _font_sm.get_string_size(desc).x
		draw_string(_font_sm, Vector2((size.x - dw) * 0.5, size.y * 0.82), desc,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("a9b9b0", 0.85))
	# 已拥有角标
	if owned and _font_sm != null:
		draw_rect(Rect2(size.x - 62, size.y - 24, 58, 20), Color("6b5a2a", 0.85))
		draw_string(_font_sm, Vector2(size.x - 58, size.y - 9), "背包已有",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("f2cf7a"))

## 飞向打印台：外层结束后释放本卡。返回 Tween 供外层编排。
func fly_to(target_local_center: Vector2) -> Tween:
	picked_locked = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "position", target_local_center - size * 0.5, 0.45)
	tw.parallel().tween_property(self, "scale", Vector2(0.35, 0.35), 0.45)
	tw.parallel().tween_property(self, "rotation", -0.14, 0.45)
	return tw
