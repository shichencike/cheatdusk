class_name BagOverlay
extends Control
## v0.154 地图行囊覆盖层（只读查看）：当前牌组 / 卡牌背包 / 消耗品道具。
## 不参与地图拓扑、不改游戏状态、不写档——玩家点开看一眼就关掉。
## 全部代码内构建 UI（无 .tscn），由 MapScreen 实例化并 add_child。

const CARD_W := 92.0
const CARD_H := 138.0
const CardFacePainter := preload("res://core/CardFacePainter.gd")
const MapArt := preload("res://core/MapArt.gd")

var _deck: Array = []         # CardInstance[] 当前牌组
var _collection: Array = []   # CardInstance[] 卡牌背包
var _items: Array = []        # String[] 消耗品 id
var _font: Font = null

signal closed

## 从 GameState 当前局面拉取数据（只读）。
func setup() -> void:
	_font = CardFacePainter.load_font()
	# autoload 在编译期不作全局标识符（本类经 preload 依赖），统一从场景树取，避免 Identifier not found。
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		_build()
		return
	if gs.get("deck_editor") != null:
		var de: Object = gs.get("deck_editor")
		if de.get("deck") != null:
			_deck = (de.get("deck") as Object).get("cards").duplicate()
		if de.get("collection") != null:
			_collection = (de.get("collection") as Object).get("cards").duplicate()
	if gs.has_method("item_ids"):
		_items = gs.call("item_ids")
	_build()

func _ready() -> void:
	# 尺寸由 MapScreen._open_bag 在 add_child 后显式设置（纯 new 的 Control 无锚点预设会拿 0 尺寸）。
	mouse_filter = Control.MOUSE_FILTER_STOP

func _build() -> void:
	# 遮罩：点击空白关闭
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.01, 0.86)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_close())
	add_child(shade)

	var margin := 26.0
	# 用普通 Control 作面板（PanelContainer 等 Container 会按子节点最小尺寸塌缩自身，
	# 导致面板只剩标题一条）——背景自绘，内容用 anchors 铺满，尺寸完全可控。
	var panel := _PanelBG.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = margin; panel.offset_top = margin
	panel.offset_right = -margin; panel.offset_bottom = -margin
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 18; vb.offset_top = 14
	vb.offset_right = -18; vb.offset_bottom = -14
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	# 标题行
	var head := HBoxContainer.new()
	vb.add_child(head)
	var t := Label.new()
	t.text = "行囊 · 牌组与道具"
	t.add_theme_font_override("font", _font)
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", Color("f2cf7a"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close := UIFactory.button("关闭 ✕")
	close.custom_minimum_size = Vector2(96, 38)
	close.pressed.connect(_close)
	head.add_child(close)

	var hint := Label.new()
	hint.text = "当前牌组 %d 张 · 卡牌背包 %d 张 · 道具 %d 件　（点「关闭」或按 Esc 返回地图）" % [
		_deck.size(), _collection.size(), _items.size()]
	hint.add_theme_font_override("font", _font)
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color("a99b7d"))
	vb.add_child(hint)

	# 三栏
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	vb.add_child(cols)

	cols.add_child(_make_card_column("当前牌组 (%d)" % _deck.size(), _deck))
	cols.add_child(_make_card_column("卡牌背包 (%d)" % _collection.size(), _collection))
	cols.add_child(_make_item_column("消耗品道具 (%d)" % _items.size()))

func _make_card_column(title_text: String, cards: Array) -> Control:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var h := Label.new()
	h.text = title_text
	h.add_theme_font_override("font", _font)
	h.add_theme_font_size_override("font_size", 17)
	h.add_theme_color_override("font_color", Color("d9a441"))
	col.add_child(h)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("hseparation", 8)
	grid.add_theme_constant_override("vseparation", 8)
	scroll.add_child(grid)
	for inst in cards:
		grid.add_child(_CardThumb.new(inst, _font))
	if cards.is_empty():
		var empty := Label.new()
		empty.text = "（空）"
		empty.add_theme_font_override("font", _font)
		empty.add_theme_color_override("font_color", Color("7a6d55"))
		grid.add_child(empty)
	return col

func _make_item_column(title_text: String) -> Control:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var h := Label.new()
	h.text = title_text
	h.add_theme_font_override("font", _font)
	h.add_theme_font_size_override("font_size", 17)
	h.add_theme_color_override("font_color", Color("d9a441"))
	col.add_child(h)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vb)
	for iid in _items:
		vb.add_child(_ItemRow.new(String(iid), _font))
	if _items.is_empty():
		var empty := Label.new()
		empty.text = "（暂无道具）"
		empty.add_theme_font_override("font", _font)
		empty.add_theme_color_override("font_color", Color("7a6d55"))
		vb.add_child(empty)
	return col

func _close() -> void:
	closed.emit()
	queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_close()
		get_viewport().set_input_as_handled()

## 单张卡面缩略：复用 CardFacePainter 单一真源。
class _CardThumb extends Control:
	var _inst: CardInstance
	var _font: Font
	func _init(inst: CardInstance, font: Font) -> void:
		_inst = inst
		_font = font
		custom_minimum_size = Vector2(BagOverlay.CARD_W, BagOverlay.CARD_H)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		if _inst == null:
			return
		var sigils: Array = _inst.sigils.all() if _inst.sigils != null else []
		CardFacePainter.paint_face(self, Rect2(Vector2.ZERO, size), _font,
			_inst.template_id, _inst.display_name, _inst.attack, _inst.health,
			sigils, _inst.cost, _inst.kind == "item", false, false, false, _inst.broken)

## 道具行：图标 + 名称 + 说明。
class _ItemRow extends Control:
	var _id: String
	var _font: Font
	func _init(id: String, font: Font) -> void:
		_id = id
		_font = font
		custom_minimum_size = Vector2(0, 62)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var d := ItemCatalog.by_id(_id)
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color("2e2013", 0.7), true)
		draw_rect(r, Color("6b5334"), false, 1.0)
		# 道具图标：优先用 ItemCatalog 的 icon（如锤子 webp），无图则用行囊素材占位。
		var tex: Texture2D = null
		var icon_path := String(d.get("icon", ""))
		if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
			tex = load(icon_path) as Texture2D
		if tex == null:
			tex = MapArt.node_texture("bag")
		if tex != null:
			draw_texture_rect(tex, Rect2(Vector2(8, 9), Vector2(44, 44)), false)
		var nm := String(d.get("name", _id))
		var desc := String(d.get("desc", ""))
		if desc.length() > 30:
			desc = desc.substr(0, 30) + "…"
		draw_string(_font, Vector2(60, 26), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("f2cf7a"))
		draw_string(_font, Vector2(60, 48), desc, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("a99b7d"))

## 面板木框背景（自绘，避免 Container 塌缩）：羊皮纸暗底 + 金边 + 内描线。
class _PanelBG extends Control:
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color("241a10", 0.98), true)
		draw_rect(r, Color("8a6c34"), false, 3.0)
		draw_rect(r.grow(-6), Color("6b5334", 0.5), false, 1.0)
