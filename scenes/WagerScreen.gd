extends Control
## 黄昏的赌局 —— 新游戏流程内的加注界面（跟随新游戏解锁）。
## 横向契约牌：桌面悬停 / 触屏长按看介绍，点击 / 短按选中。
## 叠加在难度三档之上的独立轴。机制参照凯西模组，叙事/条款/数值全原创。

const VT := preload("res://core/VisualTheme.gd")
const TF := preload("res://core/TextureForge.gd")
const WagerCardScript := preload("res://scenes/WagerCard.gd")

var _wager: WagerRun = null
var _level: int = 1
var _cards: Dictionary = {}          # id -> WagerCard
var _cost_label: Label = null
var _status_label: Label = null
var _bar_fill: ColorRect = null
var _confirm_button: Button = null
var _info_layer: Control = null      # 介绍浮层
var _info_name: Label = null
var _info_desc: Label = null
var _info_tag: Label = null
var _hide_timer: SceneTreeTimer = null

func _ready() -> void:
	_level = MetaStore.get_wager_level()
	_wager = WagerRun.new(_level)

	# 背景：暗角覆盖，聚焦中央
	var bg := TextureRect.new()
	bg.texture = TF.vignette(256, 256)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# 顶部标题区（居中，不进面板）
	var header := VBoxContainer.new()
	header.set_anchors_preset(Control.PRESET_TOP_WIDE)
	header.offset_top = 14
	header.custom_minimum_size.y = 62
	header.add_theme_constant_override("separation", 2)
	add_child(header)
	header.add_child(VT.title("黄 昏 的 赌 局", 30))
	var sub := VT.body("黄昏把牌摊开——选几道加注，赌注越高，赢下这夜的筹码越多。", VT.F_SMALL, true)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(sub)

	# 筹码进度条（顶部）
	_build_progress()

	# 横向契约牌列（中部）
	_build_cards()

	# 底部按钮
	var bottom := HBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -80
	bottom.offset_bottom = -20
	bottom.custom_minimum_size.y = 54
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 16)
	add_child(bottom)
	_confirm_button = VT.button("落注 · 进入地图", 230)
	_confirm_button.name = "ConfirmButton"
	_confirm_button.pressed.connect(_on_confirm)
	bottom.add_child(_confirm_button)
	var skip := VT.button("不加注 · 直接进地图", 230)
	skip.pressed.connect(_on_skip)
	bottom.add_child(skip)
	var back := VT.button("返回", 120)
	back.pressed.connect(func(): SceneRouter.replace("newgame"))
	bottom.add_child(back)

	# 介绍浮层（最上层，默认隐藏）
	_build_info_layer()

	_refresh()
	# 布局稳定后隐藏横向滚动条（Godot 会重排，需 deferred）
	call_deferred("_hide_scrollbar")

func _hide_scrollbar() -> void:
	var scroll := get_node_or_null("WagerScroll") as ScrollContainer
	if scroll != null:
		var hb := scroll.get_h_scroll_bar() as HScrollBar
		if hb != null:
			hb.custom_minimum_size.y = 0
			hb.hide()

func _build_progress() -> void:
	var box := PanelContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_WIDE)
	box.offset_top = 84
	box.offset_bottom = 136
	box.offset_left = 380
	box.offset_right = -380
	box.add_theme_stylebox_override("panel", VT.panel_style(VT.WOOD, VT.GOLD_DIM, 8))
	add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	box.add_child(v)
	_cost_label = VT.body("", VT.F_BODY)
	_cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_cost_label)
	var bar_bg := ColorRect.new()
	bar_bg.color = VT.INK
	bar_bg.custom_minimum_size = Vector2(0, 14)
	v.add_child(bar_bg)
	_bar_fill = ColorRect.new()
	_bar_fill.color = VT.GOLD
	_bar_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar_bg.add_child(_bar_fill)
	_status_label = VT.body("", VT.F_SMALL, true)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_status_label)

func _build_cards() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "WagerScroll"
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_top = 156
	scroll.offset_bottom = -92
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	# 彻底隐藏横向滚动条：把它所有样式设为透明且尺寸归零（保留滚动功能）
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus"]:
		scroll.add_theme_stylebox_override("scrollbar_" + state, empty)
		scroll.add_theme_stylebox_override("hscrollbar_" + state, empty)
	scroll.add_theme_constant_override("scrollbar_h_separation", 0)
	var hb := scroll.get_h_scroll_bar()
	if hb != null:
		hb.custom_minimum_size.y = 0
		for part in ["slider", "slider_hover", "slider_pressed", "slider_focus",
				"track", "grabber", "grabber_hover", "grabber_pressed", "grabber_highlight",
				"back", "forward", "up", "down", "left", "right"]:
			hb.add_theme_stylebox_override(part, empty)
	var row := HBoxContainer.new()
	row.name = "ClauseRow"
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	scroll.add_child(row)

	var left_pad := Control.new()
	left_pad.custom_minimum_size = Vector2(40, 0)
	row.add_child(left_pad)
	row.set_v_size_flags(Control.SIZE_EXPAND_FILL)
	for w in WagerCatalog.all():
		var id := String(w.get("id", ""))
		var is_locked := int(w.get("unlock", 0)) > _level
		# 垂直居中包裹：让卡牌落在可用区中部，消除下方死区
		var slot := VBoxContainer.new()
		slot.set_v_size_flags(Control.SIZE_EXPAND_FILL)
		slot.alignment = BoxContainer.ALIGNMENT_CENTER
		var card := WagerCardScript.new() as Control
		card.name = "Card_" + id
		card.setup(w, is_locked, false)
		card.toggled_wager.connect(_on_card_toggle)
		card.hover_info.connect(_on_card_hover)
		card.hover_end.connect(_on_card_hover_end)
		_cards[id] = card
		slot.add_child(card)
		row.add_child(slot)

func _build_info_layer() -> void:
	_info_layer = Control.new()
	_info_layer.name = "InfoLayer"
	_info_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_info_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_layer.visible = false
	add_child(_info_layer)
	var box := PanelContainer.new()
	box.name = "InfoBox"
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -260
	box.offset_right = 260
	box.offset_top = -70
	box.offset_bottom = 70
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", VT.parchment_style(18))
	_info_layer.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	box.add_child(v)
	_info_name = VT.title("", VT.F_HEAD)
	_info_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(_info_name)
	_info_tag = VT.body("", VT.F_BODY, true)
	v.add_child(_info_tag)
	_info_desc = VT.body("", VT.F_BODY)
	v.add_child(_info_desc)

func _on_card_toggle(card_id: String) -> void:
	_wager.toggle(card_id)
	var card: Control = _cards.get(card_id)
	if card != null:
		card.call("set_selected", _wager.selected.has(card_id))
	_refresh()

func _on_card_hover(card_id: String) -> void:
	var w := WagerCatalog.by_id(card_id)
	if w.is_empty():
		return
	_info_name.text = String(w.get("name", card_id))
	_info_tag.text = "筹码 %d · %s" % [int(w.get("cost", 0)), String(w.get("tag", ""))]
	_info_desc.text = String(w.get("desc", ""))
	_info_layer.visible = true
	_info_layer.z_index = 100
	if _hide_timer != null and _hide_timer.is_valid():
		_hide_timer.cancel()
	# 锁态自动收起
	if int(w.get("unlock", 0)) > _level:
		_hide_timer = get_tree().create_timer(2.2)
		_hide_timer.timeout.connect(func(): _info_layer.visible = false)

func _on_card_hover_end(card_id: String) -> void:
	if _hide_timer != null and _hide_timer.is_valid():
		_hide_timer.cancel()
	_hide_timer = get_tree().create_timer(0.25)
	_hide_timer.timeout.connect(func(): _info_layer.visible = false)

func _refresh() -> void:
	# 同步每张契约牌的选中态（程序化 select()/读档后也保持一致，不只在点击时更新）
	for id in _cards.keys():
		var c: Control = _cards[id] as Control
		if c != null and c.has_method("set_selected"):
			c.call("set_selected", _wager.selected.has(id))
	var cost := _wager.total_cost()
	var target := _wager.target()
	_cost_label.text = "本局筹码  %d / %d" % [cost, target]
	var ratio := clampf(float(cost) / float(maxi(1, target)), 0.0, 1.0)
	_bar_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bar_fill.set_deferred("custom_minimum_size", Vector2(600 * ratio, 0))
	# 用 anchor 控制宽度（比例），避免依赖 parent 尺寸
	_bar_fill.anchor_right = ratio
	_bar_fill.offset_right = 0
	if _wager.meets_target():
		_status_label.text = "◆ 筹码达标：本局通关后赌局等级 +1"
		_status_label.add_theme_color_override("font_color", VT.GOLD_HI)
		_bar_fill.color = VT.GOLD_HI
	else:
		_status_label.text = "还差 %d 筹码达标（通关不升级）" % (target - cost)
		_status_label.add_theme_color_override("font_color", VT.TEXT_DIM)
		_bar_fill.color = VT.GOLD_DIM

func _apply_and_go() -> void:
	GameState.set_wager(_wager)
	var l := get_node_or_null("/root/Logger")
	if l != null:
		l.call("write", "info", "wager", "落注: level=%d cost=%d selected=%s" % [
			_wager.level, _wager.total_cost(), str(_wager.selected)])
	var p_name := GameState.pending_name if not GameState.pending_name.is_empty() else "无名氏"
	var p_diff := GameState.pending_difficulty if not GameState.pending_difficulty.is_empty() else "normal"
	var p_side := GameState.pending_side if not GameState.pending_side.is_empty() else "fuel"
	GameState.begin_run("new", p_name, p_diff, p_side)
	var loadout := GameState.deck_save_data()
	var state := {
		"run_mode": "new", "player_name": p_name, "difficulty": p_diff,
		"side_deck": p_side, "chapter_index": 0, "node_id": "",
		"run_seed": GameState.run_seed,  # v0.150 开局固化局种子，之后全程不再摇
		"deck": loadout.get("deck", []), "collection": loadout.get("collection", []),
		"wager_level": _wager.level, "wager_selected": _wager.selected.duplicate(),
		"wager_cost": _wager.total_cost(), "wager_target": _wager.target(),
	}
	var summary := {
		"player_name": p_name, "difficulty": p_diff, "chapter_index": 0,
		"node_id": "", "card_count": GameState.card_count(),
	}
	var save := get_node_or_null("/root/SaveStore")
	if save != null:
		save.call("seal_new_map", state, summary)  # v0.150 开局即封存，备份不留旧图
	EventBus.game_started.emit(p_name, p_diff)
	SceneRouter.replace("map")

func _on_confirm() -> void:
	_apply_and_go()

func _on_skip() -> void:
	_wager.select([])
	_apply_and_go()
