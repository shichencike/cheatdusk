extends Control
## v0.114 蒸汽水房「实体卡牌」控件 —— 替代右侧表单的文字按钮列表。
## 自绘真卡面（复用 CardFacePainter，与战斗/3D 桌面像素级一致），悬停抬起 + 点击选中。
## 点击后由 NodeScreen 调 fly_to() 把卡飞向中央蒸汽阀，再走结算演出。
## 只画静态卡面，不含高亮态之外的逻辑；规则仍走 NodeEvents.steam_soak。

signal picked(pool: String, index: int, card_node: Control)

const Painter := preload("res://core/CardFacePainter.gd")

var pool: String = ""
var card_index: int = -1
var card: CardInstance = null
var hovered: bool = false
var picked_locked: bool = false
var _font: Font = null

func setup(p_pool: String, p_index: int, p_card: CardInstance) -> void:
	pool = p_pool
	card_index = p_index
	card = p_card
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))
	gui_input.connect(_on_gui_input)
	_font = Painter.load_font()
	queue_redraw()

func _on_hover(on: bool) -> void:
	hovered = on
	queue_redraw()

func _on_gui_input(ev: InputEvent) -> void:
	if picked_locked:
		return
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed \
		and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		picked.emit(pool, card_index, self)
		accept_event()

func _draw() -> void:
	if card == null:
		return
	var r := Rect2(Vector2.ZERO, size)
	# 悬停：整体上抬由外层 tween 负责；这里画阴影 + 金框强调
	if hovered:
		draw_rect(Rect2(4, 6, size.x, size.y), Color(0, 0, 0, 0.45))
	var sigils: Array = card.sigils.all() if card.sigils != null else []
	# 卡名兜底：display_name 为空/等于 id 时查模板中文名；王牌 *_rare 用 NodeEvents 同款中文兜底。
	var cname := card.display_name
	var art_id := card.template_id
	var tpl := CardCatalog.by_id(card.template_id)
	if tpl.is_empty() and String(card.template_id).ends_with("_rare"):
		# 灰烬铸出的王牌（fuel_rare/skeleton_rare/bee_rare）卡表无独立模板：
		# 插画退回基础卡 id（skeleton 等），中文名用"XX造物（王牌）"兜底，避免空白+英文 id。
		art_id = String(card.template_id).trim_suffix("_rare")
		var base := art_id
		if base.contains("fuel"):
			cname = "燃料造物（王牌）"
		elif base.contains("skeleton"):
			cname = "骷髅造物（王牌）"
		elif base.contains("bee"):
			cname = "蜜蜂造物（王牌）"
	if cname.is_empty() or cname == card.template_id:
		if not tpl.is_empty():
			cname = String(tpl.get("name", cname))
	Painter.paint_face(self, r, _font, art_id,
		cname, card.attack, card.health, sigils,
		card.cost, card.kind == "item", hovered, false, false, card.broken)

## 飞向装置：外层结束后释放本卡。返回 Tween 供外层编排。
func fly_to(target_global: Vector2, spin: float = 0.12) -> Tween:
	picked_locked = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var start_pos := position
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "position", target_global - size * 0.5, 0.42)
	tw.parallel().tween_property(self, "scale", Vector2(1.12, 1.12), 0.42)
	tw.parallel().tween_property(self, "rotation", spin, 0.42)
	return tw
