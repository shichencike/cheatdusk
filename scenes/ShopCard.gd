extends Control
## v0.127 商人「货架商品卡」控件 —— 实体模式底部货架带的商品。
## 承接 NodeEvents.shop_offers 的 offer 字典（道具区/卡牌区共用），自绘赌场价签风格：
## 顶部价签（价格数字 + 筹码点）、中央商品 short 大字、名称、描述；
## 买不起（affordable=false）压暗灰显仍可见价；已持有标角标。悬停抬起、点击选中发 picked 信号。
## 只画静态卡 + 交互态；购买规则/扣筹码仍走 NodeEvents.shop_buy，逻辑与本控件无关。

signal picked(index: int, card_node: Control)

const VT := preload("res://core/VisualTheme.gd")
const TF := preload("res://core/TextureForge.gd")
const ItemArt := preload("res://core/ItemArt.gd")
const CardArt := preload("res://data/CardArt.gd")

## 木刻卡面配色（与 CardFacePainter 同源，取代色块大字的廉价感）。
const C_PAPER := Color("ded6a4")
const C_INK := Color("2a1c12")
const C_GOLD := Color("e8c14a")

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
var _art_id: String = ""
var _parch: Texture2D = null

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
	# 王牌 id（如 skeleton_rare）无独立插画，回退到同流派普通卡插画（skeleton）。
	_art_id = item_id.trim_suffix("_rare")
	queue_redraw()

func _on_hover(on: bool) -> void:
	hovered = on and not picked_locked
	queue_redraw()

func _on_gui_input(ev: InputEvent) -> void:
	# v0.128：买不起也允许点击——由 NodeEvents.shop_buy 区分「筹码不够」与
	# 「连 2 筹码进门费都没有→愤怒赶客」。仅已拥有/锁定态拦截。
	if picked_locked or owned:
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed \
		and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		picked.emit(item_index, self)
		accept_event()

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var dim := (not affordable) or owned
	# 悬停阴影
	if hovered and not dim:
		draw_rect(Rect2(5, 8, size.x, size.y), Color(0, 0, 0, 0.5))
	# 羊皮纸底（与战斗卡面同源的真实纹理），买不起压暗
	if _parch == null:
		_parch = TF.parchment(256, 384, 5)
	draw_texture_rect(_parch, r, false)
	if dim:
		draw_rect(r, Color(0.05, 0.05, 0.04, 0.55), true)
	# 墨框 + 内金线（卡面语言）
	draw_rect(r, C_INK, false, 2.5)
	draw_rect(r.grow(-4), Color(C_GOLD, 0.5), false, 1.0)
	# 顶部名字条（暗木底 + 金线 + 浅字）
	var name_h := clampf(size.y * 0.15, 16.0, 22.0)
	var nb := Rect2(r.position.x + 4, r.position.y + 4, r.size.x - 8, name_h)
	draw_rect(nb, Color("2e2013"), true)
	draw_line(Vector2(nb.position.x, nb.end.y), Vector2(nb.end.x, nb.end.y), C_GOLD, 1.0)
	if _font_sm != null:
		draw_string(_font_sm, Vector2(nb.position.x + 5, nb.position.y + name_h - 4), item_name,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_PAPER)
	# 插画区（中上部）：卡=真实木刻插画；道具=程序化木刻线描图标
	var art_top := nb.end.y + 6.0
	var art_bottom := size.y * 0.70
	var art_rect := Rect2(r.position.x + 8, art_top, r.size.x - 16, maxf(10.0, art_bottom - art_top))
	var art_center := art_rect.get_center()
	if kind == "card":
		var tex := CardArt.texture(_art_id)
		if tex != null:
			var ts := tex.get_size()
			var sc := minf(art_rect.size.x / ts.x, art_rect.size.y / ts.y)
			var dw := ts.x * sc
			var dh := ts.y * sc
			draw_texture_rect(tex, Rect2(art_center.x - dw * 0.5, art_center.y - dh * 0.5, dw, dh), false)
	else:
		var icon_sz := minf(art_rect.size.x, art_rect.size.y) * 0.92
		ItemArt.draw_icon(self, art_center, icon_sz, item_id, false, item_color)
	# 插画下淡墨分隔线
	draw_line(Vector2(r.position.x + 8, art_bottom - 2), Vector2(r.end.x - 8, art_bottom - 2),
		Color(C_INK, 0.3), 1.0)
	# 分类标签（道具 / 卡 / 王牌）
	if _font_sm != null:
		var cat := "卡 牌" if kind == "card" else "道 具"
		if sub_kind == "ace":
			cat = "王 牌"
		draw_string(_font_sm, Vector2(10, size.y * 0.78), cat, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color("6a4a24"))
	# 描述（一到两行，木刻卡墨色）
	if _font_sm != null:
		var desc := item_desc
		if _font_sm.get_string_size(desc).x > size.x - 18:
			desc = item_desc.substr(0, 7) + "…"
		draw_string(_font_sm, Vector2(10, size.y * 0.90), desc,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("4a3620"))
	# 顶部价签：红黑筹码条 + 价格数字（赌场价签，压在名字条之上）
	var tag_col := Color("7a2018") if kind == "card" else Color("1d4e8a")
	draw_rect(Rect2(0, 0, size.x, 22), tag_col, true)
	draw_line(Vector2(0, 22), Vector2(size.x, 22), C_GOLD, 1.0)
	if _font_price != null:
		draw_circle(Vector2(15, 11), 7.0, Color("e8c860"))
		draw_circle(Vector2(15, 11), 4.0, Color("7a5a18"))
		var ptext := "+" + str(price + 2)
		var pw: float = _font_price.get_string_size(ptext).x
		draw_string(_font_price, Vector2(size.x - 8 - pw, 16), ptext,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("f6e9b8"))
	# 价签右下的分类小点（道具=金，卡=红）
	# 买不起角标 / 已拥有角标
	if _font_sm != null:
		if owned:
			draw_rect(Rect2(6, size.y - 20, 62, 18), Color("5a4a22", 0.9))
			draw_string(_font_sm, Vector2(9, size.y - 7), "已拥有", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("f2cf7a"))
		elif not affordable:
			draw_rect(Rect2(6, size.y - 20, 62, 18), Color("5a2018", 0.85))
			draw_string(_font_sm, Vector2(9, size.y - 7), "筹码不够", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("e8a08a"))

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
