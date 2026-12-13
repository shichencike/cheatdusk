class_name WagerCard
extends Control
## 单张契约牌：木刻插画 + 羊皮纸底 + 名称条 + 筹码角标 + 锁态。
## 交互：桌面悬停 / 触屏长按 → emit hover_info；点击 / 短按 → emit toggled_wager。
## 只负责绘制与输入分发，不改变数据；数据由 WagerScreen 持有。

signal toggled_wager(card_id: String)
signal hover_info(card_id: String)      # 鼠标移入 / 触屏长按触发
signal hover_end(card_id: String)

const VT := preload("res://core/VisualTheme.gd")
const TF := preload("res://core/TextureForge.gd")
const CARD_ART := preload("res://data/WagerArt.gd")

var card_id: String = ""
var card_name: String = ""
var tag: String = ""
var cost: int = 0
var locked: bool = false
var implemented: bool = true
var desc: String = ""
var selected: bool = false
var hovered: bool = false

var _art: Texture2D = null
var _long_press_timer: float = 0.0
var _long_press_fired: bool = false
var _pressing: bool = false
var _press_pos: Vector2 = Vector2.ZERO
const LONG_PRESS_SEC := 0.45

const CARD_W := 168.0
const CARD_H := 250.0

func setup(data: Dictionary, is_locked: bool, is_selected: bool) -> void:
	card_id = String(data.get("id", ""))
	card_name = String(data.get("name", card_id))
	tag = String(data.get("tag", ""))
	cost = int(data.get("cost", 0))
	locked = is_locked
	implemented = bool(data.get("implemented", false))
	desc = String(data.get("desc", ""))
	selected = is_selected
	_art = CARD_ART.texture(card_id)
	custom_minimum_size = Vector2(CARD_W, CARD_H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)

func _process(delta: float) -> void:
	if _pressing and not locked and not _long_press_fired:
		_long_press_timer += delta
		if _long_press_timer >= LONG_PRESS_SEC:
			_long_press_fired = true
			hovered = true
			queue_redraw()
			hover_info.emit(card_id)

func _gui_input(event: InputEvent) -> void:
	if locked:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			# 锁态也允许看介绍（知道解锁后是什么）
			hover_info.emit(card_id)
			get_tree().create_timer(2.2).timeout.connect(func(): hover_end.emit(card_id))
		return
	if event is InputEventMouseMotion:
		if not hovered:
			hovered = true
			queue_redraw()
			hover_info.emit(card_id)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressing = true
			_press_pos = event.position
			_long_press_timer = 0.0
			_long_press_fired = false
		else:
			_pressing = false
			if not _long_press_fired:
				toggled_wager.emit(card_id)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_pressing = true
			_press_pos = event.position
			_long_press_timer = 0.0
			_long_press_fired = false
		else:
			_pressing = false
			if not _long_press_fired:
				toggled_wager.emit(card_id)

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_pressing = false
		if hovered:
			hovered = false
			queue_redraw()
			hover_end.emit(card_id)

func set_selected(v: bool) -> void:
	selected = v
	queue_redraw()

func _draw() -> void:
	var lift := 14.0 if selected else 0.0
	var r := Rect2(0, lift, CARD_W, CARD_H - lift)
	# 阴影
	draw_rect(Rect2(r.position + Vector2(3, 5), r.size), Color(0, 0, 0, 0.55))
	# 羊皮纸底纹
	var parch: Texture2D = TF.parchment(256, 384, 5)
	draw_texture_rect(parch, r, false)
	# 外框：选中金 / 悬停亮金 / 默认暗金
	var frame := VT.GOLD if selected else (VT.GOLD_HI if hovered else VT.GOLD_DIM)
	draw_rect(r, frame, false, 3.0)
	draw_rect(r.grow(1), VT.INK, false, 1.0)

	# 插画区：木刻版画铺满上部
	var art_rect := Rect2(r.position.x + 8, r.position.y + 30, CARD_W - 16, 128)
	if _art != null:
		draw_texture_rect(_art, art_rect, false)
		# 插画与卡面的分隔金线
		draw_line(Vector2(art_rect.position.x, art_rect.end.y), Vector2(art_rect.end.x, art_rect.end.y), VT.GOLD_DIM, 1.0)
	else:
		draw_rect(art_rect, VT.BOARD)

	# 名称条：暗木底 + 金边
	var name_rect := Rect2(r.position.x + 8, art_rect.end.y + 8, CARD_W - 16, 30)
	draw_rect(name_rect, VT.WOOD)
	draw_rect(name_rect, VT.GOLD_DIM, false, 1.0)
	var f = VT.font(VT.F_BODY)
	draw_string(f, Vector2(name_rect.position.x + 6, name_rect.position.y + 21), card_name,
		HORIZONTAL_ALIGNMENT_CENTER, -1, VT.F_BODY, VT.PARCH)

	# 效果标签（缩略）——暗木底小条上浅字，避免直接叠在木纹上看不清
	var fs = VT.font(VT.F_SMALL)
	var tag_rect := Rect2(r.position.x + 8, name_rect.end.y + 6, CARD_W - 16, 24)
	draw_rect(tag_rect, Color(VT.WOOD.r, VT.WOOD.g, VT.WOOD.b, 0.82))
	draw_rect(tag_rect, Color(VT.GOLD_DIM.r, VT.GOLD_DIM.g, VT.GOLD_DIM.b, 0.5), false, 1.0)
	draw_string(fs, Vector2(tag_rect.position.x + 4, tag_rect.position.y + 17), tag,
		HORIZONTAL_ALIGNMENT_CENTER, tag_rect.size.x - 8, VT.F_SMALL, VT.PARCH)

	# 筹码角标：左上圆形金章
	var badge := Vector2(r.position.x + 20, r.position.y + 20)
	draw_circle(badge, 16, VT.INK)
	draw_circle(badge, 13, VT.GOLD if not locked else VT.LOCKED)
	draw_string(fs, badge + Vector2(-7, 5), str(cost), HORIZONTAL_ALIGNMENT_LEFT, 14, VT.F_SMALL, VT.INK)

	# 叙事加注角标（右下小字）
	if not implemented:
		draw_string(fs, Vector2(r.position.x + 8, r.end.y - 8), "叙事", HORIZONTAL_ALIGNMENT_LEFT, -1, VT.F_TINY, VT.TEXT_DIM)

	# 锁态遮罩
	if locked:
		draw_rect(r, Color(0.05, 0.04, 0.03, 0.72))
		var lf = VT.font(40)
		draw_string(lf, Vector2(r.position.x + CARD_W * 0.5 - 14, r.position.y + CARD_H * 0.6), "🔒",
			HORIZONTAL_ALIGNMENT_CENTER, -1, 40, VT.PARCH_DK)
