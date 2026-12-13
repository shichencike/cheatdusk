extends Control
## v0.127 商人「货架商品卡」控件 —— 实体模式底部货架带的商品。
## 承接 NodeEvents.shop_offers 的 offer 字典（道具区/卡牌区共用），自绘赌场价签风格：
## 顶部价签（价格数字 + 筹码点）、中央商品 short 大字、名称、描述；
## 买不起（affordable=false）压暗灰显仍可见价；已持有标角标。悬停抬起、点击选中发 picked 信号。
## 只画静态卡 + 交互态；购买规则/扣筹码仍走 NodeEvents.shop_buy，逻辑与本控件无关。

signal picked(index: int, card_node: Control)

const VT := preload("res://core/VisualTheme.gd")

var item_index: int = -1
var item_id: String = ""
var item_name: String = ""
var item_short: String = ""
var item_desc: String = ""
var item_color: Color = Color("b8943f")
var kind: String = "item"       # item | card
var sub_kind: String = ""       # ace | card | （道具空）
var price: int = 0
var affordable: bool = true
var owned: bool = false
var hovered: bool = false
var picked_locked: bool = false
var _font_big: Font = null
var _font_sm: Font = null
var _font_price: Font = null

func setup(p_index: int, offer: Dictionary) -> void:
	item_index = p_index
	item_id = String(offer.get("id", ""))
	item_name = String(offer.get("name", item_id))
	item_short = String(offer.get("short", "?"))
	item_desc = String(offer.get("desc", ""))
	item_color = Color(String(offer.get("color", "b8943f")))
	kind = String(offer.get("kind", "item"))
	sub_kind = String(offer.get("sub", ""))
	price = int(offer.get("price", 0))
	affordable = bool(offer.get("affordable", true))
	owned = bool(offer.get("owned", false))
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))
	gui_input.connect(_on_gui_input)
	_font_big = VT.font(44)
	_font_sm = VT.font(15)
	_font_price = VT.font(19)
	queue_redraw()

func _on_hover(on: bool) -> void:
	hovered = on and not picked_locked
	queue_redraw()

func _on_gui_input(ev: InputEvent) -> void:
	if picked_locked or not affordable or owned:
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed \
		and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		picked.emit(item_index, self)
		accept_event()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	# 买不起 / 已拥有：整体压暗（仍可见价，信息不是教学）
	var dim := (not affordable) or owned
	if hovered and not dim:
		draw_rect(Rect2(5, 8, size.x, size.y), Color(0, 0, 0, 0.5))
	# 卡底：赌场绿呢绒深底 + 商品色微染
	var bg := Color("12231b")
	bg.r = lerpf(bg.r, item_color.r, 0.10)
	bg.g = lerpf(bg.g, item_color.g, 0.10)
	bg.b = lerpf(bg.b, item_color.b, 0.10)
	if dim:
		bg = Color("141614")
	draw_rect(r, bg, true)
	# 黄铜描边
	var edge := Color("d8b24a", 0.95) if hovered and not dim else Color("8a6b2a", 0.7)
	draw_rect(r, edge, false, 2.0)
	# 顶部价签：红黑筹码条 + 价格数字
	var tag_col := Color("7a2018") if kind == "card" else Color("1d4e8a")
	draw_rect(Rect2(0, 0, size.x, 30), tag_col, true)
	if _font_price != null:
		# 筹码圆点示意
		draw_circle(Vector2(20, 15), 9.0, Color("e8c860"))
		draw_circle(Vector2(20, 15), 5.0, Color("7a5a18"))
		var ptext := str(price)
		var pw: float = _font_price.get_string_size(ptext).x
		draw_string(_font_price, Vector2(size.x - 20 - pw, 21), ptext,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("f6e9b8"))
	# 分类小标签（道具 / 卡 / 王牌）
	if _font_sm != null:
		var cat := "卡 牌" if kind == "card" else "道 具"
		if sub_kind == "ace":
			cat = "王 牌"
		draw_string(_font_sm, Vector2(12, 48), cat, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Color("9fb8a8", 0.85))
	# 中央 short 大字
	var short_pos := Vector2(size.x * 0.5, size.y * 0.54)
	if _font_big != null:
		var tw: float = _font_big.get_string_size(item_short).x
		short_pos.x -= tw * 0.5
		draw_string(_font_big, short_pos, item_short, HORIZONTAL_ALIGNMENT_LEFT, -1, 44,
			item_color if not dim else Color("8a8a80"))
	# 名称
	if _font_sm != null:
		var nw: float = _font_sm.get_string_size(item_name).x
		draw_string(_font_sm, Vector2((size.x - nw) * 0.5, size.y * 0.72), item_name,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("f2e6c8") if not dim else Color("9a9a90"))
		# 描述（截断）
		var desc := item_desc
		if _font_sm.get_string_size(desc).x > size.x - 20:
			desc = item_desc.substr(0, 7) + "…"
		var dw: float = _font_sm.get_string_size(desc).x
		draw_string(_font_sm, Vector2((size.x - dw) * 0.5, size.y * 0.84), desc,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("a9b9b0", 0.8))
	# 买不起角标 / 已拥有角标
	if _font_sm != null:
		if owned:
			draw_rect(Rect2(6, size.y - 26, 70, 20), Color("5a4a22", 0.9))
			draw_string(_font_sm, Vector2(10, size.y - 11), "已拥有", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("f2cf7a"))
		elif not affordable:
			draw_string(_font_sm, Vector2(10, size.y - 9), "筹码不够", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("c0725a"))

## 飞向柜台：外层结束后释放本卡。返回 Tween 供外层编排。
func fly_to(target_local_center: Vector2) -> Tween:
	picked_locked = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "position", target_local_center - size * 0.5, 0.42)
	tw.parallel().tween_property(self, "scale", Vector2(0.35, 0.35), 0.42)
	tw.parallel().tween_property(self, "rotation", -0.14, 0.42)
	return tw
