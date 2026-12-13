extends Control
## 地图非战斗节点交互界面 —— 覆盖在地图之上的一层，由 MapScreen 实例化。
## 四类节点：蒸汽水房（选牌+二选一）/ 引雷针（选牌+引雷）/ 魔法阵（选供体+受体）/ 商人事件（对话结算）。
## 逻辑走 core/NodeEvents.gd（已验证数值），视觉走 UIFactory + FXDirector，文本用内联浮字。
## 结算后回调 MapScreen 刷新牌组/背包并写档；本层不直接碰存档。

signal node_finished()   # 结算完成、玩家关闭 → 通知地图刷新

const SteamCard := preload("res://scenes/SteamCard.gd")
const BlueprintCard := preload("res://scenes/BlueprintCard.gd")
const ShopCard := preload("res://scenes/ShopCard.gd")

var _node_type: String = ""
var _node_label: String = ""
var _events: NodeEvents = null
var _editor: DeckEditor = null
var _panel: VBoxContainer = null
var _box: PanelContainer = null
var _shade: ColorRect = null
var _message: Label = null
var _fx: Node = null
var _grave_pool: Array[Dictionary] = []   # v0.109 墓园三选一当前候选

# v0.91：节点 3D 舞台（复用战斗/地图的暗黑木刻桌面，中央立体装置）
var _stage3d: Node3D = null
var _use_3d: bool = true

# v0.114 蒸汽水房实体场景：底部卡牌带 + 顶部浮字，替代右侧表单面板。
var _steam_rail: HBoxContainer = null      # 底部横向实体卡牌带
var _steam_overlay: Control = null         # 顶部标题/结果浮层
var _entity_mode: bool = false             # 当前是否实体场景模式（仅 steam 节点）
var _steam_busy: bool = false              # 播放演出中，防重复点击

func setup(node_type: String, node_label: String) -> void:
	# 只存参数；节点入树前不能 get_node 绝对路径，也不宜构造依赖场景树的逻辑。
	_node_type = node_type
	_node_label = node_label

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# v0.119 氛围层：节点是地图内 overlay，走不到 SceneRouter，显式切 node 氛围；关闭时恢复 map。
	var amb := get_node_or_null("/root/AmbienceDirector")
	if amb != null and amb.has_method("play_ambience"):
		amb.call("play_ambience", "node", 0.8)
	_editor = GameState.deck_editor
	var logger := get_node_or_null("/root/Logger")
	_events = NodeEvents.new(_editor, GameState.sigil_registry, Callable(), logger)
	_fx = get_node_or_null("/root/FXDirector")
	if _use_3d:
		# v0.114：同步建 3D 舞台——_build_steam 需据此判定实体模式（deferred 会导致首帧落到表单回退）。
		_ensure_stage3d()
	_build_shell()
	match _node_type:
		"steam_room", "campfire":
			_build_steam()
		"lightning":
			_build_lightning()
		"magic_circle":
			_build_magic()
		"merchant":
			_build_merchant()
		"event":
			_build_event()
		"graveyard":
			_build_graveyard()
		"packrat":
			_build_packrat()
		_:
			_build_event()

## v0.91：延迟一帧挂 3D 节点舞台（Web 单线程避开嵌套实例化竞态），并让 2D 面板半透明叠加。
func _ensure_stage3d() -> void:
	if not is_inside_tree() or _stage3d != null:
		return
	var packed := load("res://scenes/NodeStage3D.tscn") as PackedScene
	if packed == null:
		_use_3d = false
		return
	_stage3d = packed.instantiate() as Node3D
	if _stage3d == null:
		_use_3d = false
		return
	_stage3d.name = "NodeStage3D"
	add_child(_stage3d)
	move_child(_stage3d, 0)
	if _stage3d.has_method("set_node_type"):
		_stage3d.call("set_node_type", _node_type)
	# CRT 后处理与战斗/地图统一
	var crt_script := load("res://core/CRTOverlay.gd") as GDScript
	if crt_script != null:
		var crt := crt_script.new(true, 0.22) as CanvasLayer
		crt.name = "CRTOverlay"
		add_child(crt)
	# 舞台加载后面板/遮罩改半透明，露出 3D 装置
	if _shade != null:
		_shade.color = Color(0.02, 0.03, 0.02, 0.42)
	if _box != null:
		_box.modulate = Color(1, 1, 1, 0.92)

func _build_shell() -> void:
	var shade := ColorRect.new()
	# v0.91：3D 舞台透出来——遮罩降到 0.42（纯 2D 回退仍 0.82 保持可读）
	shade.color = Color(0.02, 0.03, 0.02, 0.42 if _stage3d != null else 0.82)
	shade.name = "Shade"
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_shade = shade
	# v0.91：左右分栏——左半屏展示 3D 装置，右半屏是交互面板（3D 相机视线已右偏）。
	var layout := HBoxContainer.new()
	layout.set_anchors_preset(Control.PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 0)
	add_child(layout)
	var left_space := Control.new()
	left_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(left_space)
	var right_slot := CenterContainer.new()
	right_slot.custom_minimum_size = Vector2(600, 0)
	layout.add_child(right_slot)
	var box := PanelContainer.new()
	box.name = "PanelBox"
	right_slot.add_child(box)
	_box = box
	var sb := StyleBoxFlat.new()
	sb.bg_color = UIFactory.C_PANEL
	sb.border_color = UIFactory.C_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 36
	sb.content_margin_right = 36
	sb.content_margin_top = 28
	sb.content_margin_bottom = 28
	sb.shadow_color = Color(0, 0, 0, 0.7)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 4)
	box.add_theme_stylebox_override("panel", sb)
	_panel = VBoxContainer.new()
	_panel.name = "Panel"
	_panel.add_theme_constant_override("separation", 14)
	_panel.custom_minimum_size = Vector2(520, 0)
	box.add_child(_panel)
	# v0.114 实体场景浮层：顶部标题/结果 + 底部实体卡牌带（默认隐藏，仅 steam 节点启用）
	var rail_wrap := MarginContainer.new()
	rail_wrap.name = "SteamRailWrap"
	rail_wrap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	rail_wrap.offset_top = -228
	rail_wrap.add_theme_constant_override("margin_left", 24)
	rail_wrap.add_theme_constant_override("margin_right", 24)
	rail_wrap.add_theme_constant_override("margin_bottom", 34)
	rail_wrap.mouse_filter = Control.MOUSE_FILTER_PASS
	_steam_rail = HBoxContainer.new()
	_steam_rail.name = "SteamRail"
	_steam_rail.add_theme_constant_override("separation", 10)
	_steam_rail.alignment = BoxContainer.ALIGNMENT_CENTER
	rail_wrap.add_child(_steam_rail)
	add_child(rail_wrap)
	rail_wrap.hide()
	_steam_overlay = Control.new()
	_steam_overlay.name = "SteamOverlay"
	_steam_overlay.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_steam_overlay.offset_bottom = 150
	_steam_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_steam_overlay)
	_steam_overlay.hide()

func _head(title: String, subtitle: String) -> void:
	_panel.add_child(UIFactory.title(title, 27))
	_panel.add_child(UIFactory.body_text(subtitle, true))

func _add_message() -> void:
	_message = Label.new()
	_message.name = "Message"
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(480, 0)
	_message.add_theme_font_size_override("font_size", 17)
	_message.add_theme_color_override("font_color", UIFactory.C_GREEN_HI)
	_panel.add_child(_message)

func _say(text: String) -> void:
	if _message != null:
		_message.text = text

# ---------- 卡牌选择列表 ----------
## 列出牌组/背包里带印记或全部卡，点选回调 on_pick(pool, index)。
func _card_picker(on_pick: Callable, only_with_sigils: bool = false, exclude_boss: bool = false) -> void:
	var host := VBoxContainer.new()
	host.add_theme_constant_override("separation", 4)
	var scroll := ScrollContainer.new()
	# v0.91：右侧竖列布局，列表高度适配整屏（可滚动，不损失可选卡）。
	scroll.custom_minimum_size = Vector2(500, 260)
	scroll.add_child(host)
	_panel.add_child(scroll)
	var shown := 0
	for pool in ["deck", "collection"]:
		var arr: Array = (_editor.deck.cards if pool == "deck" else _editor.collection.cards)
		for i in range(arr.size()):
			var card: CardInstance = arr[i]
			if only_with_sigils and card.sigils.count() == 0:
				continue
			if exclude_boss and not String(card.boss).is_empty():
				continue   # v0.95 魔法阵：首领牌不可承接/转移印记，直接不列出
			var label := "%s · %s · 攻%d 血%d" % [
				("牌组" if pool == "deck" else "背包"),
				_events.card_display_name(card), card.attack, card.health]
			if card.sigils.count() > 0:
				var names: Array = []
				for sid in card.sigils.all():
					names.append(SigilCatalog.display_name(GameState.sigil_registry, String(sid)))
				label += " · 印[%s]" % ", ".join(PackedStringArray(names))
			var btn := UIFactory.button(label)
			btn.custom_minimum_size = Vector2(0, 40)
			btn.pressed.connect(on_pick.bind(pool, i))
			host.add_child(btn)
			shown += 1
	if shown == 0:
		host.add_child(UIFactory.body_text("（无可用卡牌）", true))

func _clear_panel() -> void:
	for c in _panel.get_children():
		c.queue_free()
	_message = null

# ---------- 蒸汽水房 ----------
func _build_steam() -> void:
	# v0.114 实体场景模式：3D 装置居中放大，底部真卡面卡牌带，替代右侧表单。
	# 无 3D（headless/弱机）时回退原表单，保证可测与兼容。
	_entity_mode = _use_3d and _stage3d != null
	if _entity_mode:
		_build_steam_entity()
	else:
		_build_steam_form()

func _build_steam_form() -> void:
	_head("蒸汽水房", "铜炉里的白汽，会决定泡进去的东西变成什么样。")
	var pick_lbl := UIFactory.body_text("取一张造物放上铜炉：")
	_panel.add_child(pick_lbl)
	_card_picker(_on_steam_pick, false, true)  # v0.112：首领牌归墟不可进蒸汽水房
	_add_message()
	_say("浸泡的结果，蒸汽说了算。")
	var btn := UIFactory.button("放弃离开")
	btn.pressed.connect(_close)
	_panel.add_child(btn)

## v0.114：实体场景——隐藏右侧面板，底部一条可翻看的实体卡带，顶部浮字标题。
func _build_steam_entity() -> void:
	_entity_mode = true
	_steam_busy = false
	if _box != null:
		_box.hide()
	if _shade != null:
		_shade.color = Color(0.04, 0.03, 0.02, 0.12)   # 不再糊住 3D 装置
	# 镜头推近中央蒸汽阀
	if _stage3d.has_method("focus_device"):
		_stage3d.call("focus_device")
	# 顶部浮层：标题 + 提示 + 放弃按钮
	for c in _steam_overlay.get_children():
		c.queue_free()
	var title := UIFactory.title("蒸 汽 水 房")
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_left = 40
	title.offset_right = -200
	title.offset_top = 14
	_steam_overlay.add_child(title)
	var hint := UIFactory.body_text("从下方台面取一张造物，放上铜炉 —— 白汽会决定它的去向。")
	hint.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hint.offset_left = 40
	hint.offset_right = -200
	hint.offset_top = 60
	if hint is Label:
		(hint as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_steam_overlay.add_child(hint)
	var leave := UIFactory.button("放弃离开")
	leave.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	leave.offset_left = -170
	leave.offset_top = 16
	leave.pressed.connect(_close)
	_steam_overlay.add_child(leave)
	_steam_overlay.show()
	# 底部实体卡带：只列牌组/背包中非首领牌
	for c in _steam_rail.get_children():
		c.queue_free()
	var made := 0
	for pool in ["deck", "collection"]:
		var arr: Array = (_editor.deck.cards if pool == "deck" else _editor.collection.cards)
		for i in range(arr.size()):
			var card: CardInstance = arr[i]
			if not String(card.boss).is_empty():
				continue   # 归墟等首领牌不可浸泡
			var sc: Control = SteamCard.new()
			sc.setup(pool, i, card)
			sc.custom_minimum_size = Vector2(132, 184)
			sc.size = Vector2(132, 184)
			sc.picked.connect(_on_steam_entity_pick)
			_steam_rail.add_child(sc)
			made += 1
	if made == 0:
		var empty := UIFactory.body_text("（无可用造物）")
		_steam_rail.add_child(empty)
	_steam_rail.get_parent().show()

var _steam_pool: String = ""
var _steam_index: int = -1

## v0.114：点实体卡——先把卡飞向中央铜炉、镜头推近、蒸汽嘶鸣，再结算。
func _on_steam_entity_pick(pool: String, index: int, card_node: Control) -> void:
	if _steam_busy:
		return
	_steam_busy = true
	# headless 自检：跳过纯视觉飞行 tween，直接结算（演出不影响逻辑，且 tween 在无渲染下不稳）。
	if DisplayServer.get_name() == "headless":
		_do_steam_entity(pool, index, card_node)
		return
	_sfx("steam_hiss")
	# 目标：画面左中（3D 铜炉投影位置）。position 是相对父容器(rail)的局部坐标，
	# 先用 canvas 变换把卡的当前局部位置换算到屏幕，求出到目标的屏幕位移，再换回局部目标。
	# 目标对准铜炉前方桌面的受试立牌（3D TestPlaque），让"卡放上牌座"意象成立。
	var target_screen := Vector2(size.x * 0.44, size.y * 0.62)
	var xform := card_node.get_global_transform_with_canvas()
	var card_center_screen: Vector2 = xform.origin + (card_node.size * 0.5) * xform.get_scale()
	var delta := target_screen - card_center_screen
	var target_local_center: Vector2 = card_node.position + delta / xform.get_scale()
	var tw: Tween = card_node.call("fly_to", target_local_center)
	# 让其余卡淡出，聚焦被选中的卡
	for c in _steam_rail.get_children():
		if c != card_node and c is Control:
			var other := c as Control
			var otw := create_tween()
			otw.tween_property(other, "modulate:a", 0.25, 0.3)
	await tw.finished
	if not is_instance_valid(self):
		return
	_do_steam_entity(pool, index, card_node)

## 表单模式回调（无 3D 回退）
func _on_steam_pick(pool: String, index: int) -> void:
	_do_steam(pool, index)

## v0.114：实体结算——炉门爆亮/蒸汽喷发 + 音效 + 顶部结果浮字，卡面数字跳动。
func _do_steam_entity(pool: String, index: int, card_node: Control) -> void:
	var risk_bonus := float(GameState.effect("node_risk_bonus", 0.0))
	var r: Dictionary = _events.steam_soak(pool, index, "random", GameState.difficulty, risk_bonus)
	var boom: bool = bool(r["boom"])
	_sfx("steam_burst" if boom else "steam_boost")
	_play_3d("play_steam", boom)
	if _fx != null:
		_fx.call("pulse", self, "flameBurst" if boom else "haloPulse")
	# 卡面数字跳动：强化则短暂放大发亮；炸毁则碎裂下沉
	if is_instance_valid(card_node):
		var ctw := create_tween()
		if boom:
			ctw.tween_property(card_node, "scale", Vector2(0.2, 0.2), 0.45).set_trans(Tween.TRANS_QUAD)
			ctw.parallel().tween_property(card_node, "rotation", 0.5, 0.45)
			ctw.parallel().tween_property(card_node, "modulate:a", 0.0, 0.45)
		else:
			ctw.tween_property(card_node, "scale", Vector2(1.3, 1.3), 0.14)
			ctw.tween_property(card_node, "scale", Vector2(1.12, 1.12), 0.18)
	# 顶部结果浮字
	for c in _steam_overlay.get_children():
		if c is Label and (c as Label).name == "SteamResult":
			c.queue_free()
	var result := UIFactory.body_text("")
	result.name = "SteamResult"
	result.set_anchors_preset(Control.PRESET_TOP_WIDE)
	result.offset_left = 40
	result.offset_right = -40
	result.offset_top = 104
	result.add_theme_font_size_override("font_size", 22)
	if result is Label:
		(result as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if boom:
		result.text = "蒸汽过载！%s 在爆炸中被炸毁，永远离开牌组。" % String(r["card_name"])
		result.add_theme_color_override("font_color", Color("d0603a"))
	else:
		var delta := "+1 攻击" if String(r.get("choice", "attack")) == "attack" else "+2 生命"
		result.text = "%s 浸泡完成 · 蒸汽赐予 %s（现 攻%d 血%d）" % [
			String(r["card_name"]), delta, int(r["attack"]), int(r["health"])]
		result.add_theme_color_override("font_color", Color("d8c27a"))
	_steam_overlay.add_child(result)
	# 结算后淡出底部卡带：把注意力全留给炉前那张卡 + 结果文字，避免空洞露出桌面。
	if _steam_rail != null and _steam_rail.get_parent() != null:
		var rail_tw := create_tween()
		rail_tw.tween_interval(0.35)
		rail_tw.tween_property(_steam_rail.get_parent(), "modulate:a", 0.0, 0.4)
	# 结算后给一个"返回地图"按钮（放顶部右侧，替换放弃按钮位置）
	var done := UIFactory.button("返回地图")
	done.name = "DoneButton"
	done.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	done.offset_left = -170
	done.offset_top = 16
	done.pressed.connect(_close)
	_steam_overlay.add_child(done)

func _do_steam(pool: String, index: int) -> void:
	var risk_bonus := float(GameState.effect("node_risk_bonus", 0.0))
	var r: Dictionary = _events.steam_soak(pool, index, "random", GameState.difficulty, risk_bonus)
	_clear_panel()
	_head("蒸汽水房", "浸泡结果")
	_add_message()
	if r["boom"]:
		_say("蒸汽压力过载！%s 在爆炸中被炸毁，永远离开了牌组。" % String(r["card_name"]))
		if _fx != null:
			_fx.call("pulse", self, "flameBurst")
		_play_3d("play_steam", true)
	else:
		var delta := "+1 攻击" if String(r.get("choice", "attack")) == "attack" else "+2 生命"
		_say("%s 浸泡完成，蒸汽随机赐予：%s。（当前 攻%d 血%d）" % [
			String(r["card_name"]), delta, int(r["attack"]), int(r["health"])])
		if _fx != null:
			_fx.call("pulse", self, "haloPulse")
		_play_3d("play_steam", false)
	_add_close_button()

# ---------- 引雷针 ----------
func _build_lightning() -> void:
	_head("引雷针", "那根针指着天上。雷落下来，能不能扛住，只有试过才知道。")
	_panel.add_child(UIFactory.body_text("点击选中一张造物引雷："))
	_card_picker(_on_lightning_pick, false, true)  # v0.113：首领牌归墟不可进引雷针承受印记
	_add_message()
	_say("云里藏着几道雷，谁也说不准哪一道会落下来。")
	var btn := UIFactory.button("放弃离开")
	btn.pressed.connect(_close)
	_panel.add_child(btn)

func _on_lightning_pick(pool: String, index: int) -> void:
	var r: Dictionary = _events.lightning_strike(pool, index)
	_clear_panel()
	_head("引雷针", "雷击结果")
	_add_message()
	if r["destroyed"]:
		_say("一道焦雷劈下——%s 灰飞烟灭，永远离开了牌组。" % String(r["card_name"]))
		if _fx != null:
			_fx.call("pulse", self, "strike")
		_play_3d("play_strike", true)
	else:
		if String(r["sigil"]) != "":
			_say("%s 扛住了雷击，获得印记【%s】。" % [String(r["card_name"]), String(r["sigil_name"])])
		else:
			_say("%s 扛住了雷击，但已有的印记已满，未能获得新印记。" % String(r["card_name"]))
		if _fx != null:
			_fx.call("pulse", self, "scaleWarn")
		_play_3d("play_strike", false)
	_add_close_button()

## v0.91：把动画调用转发到 3D 舞台（舞台缺席时静默，纯 2D 回退照常）。
func _play_3d(method: String, arg: bool) -> void:
	if _stage3d != null and _stage3d.has_method(method):
		_stage3d.call(method, arg)

# ---------- 魔法阵 ----------
func _build_magic() -> void:
	_head("魔法阵", "阵纹蚀在桌面上，隐约还能看见前人刻下的痕迹。")
	_panel.add_child(UIFactory.body_text("第 1 步：选一张造物"))
	_card_picker(_on_magic_donor, true, true)
	_add_message()
	_say("刻阵的旧纸只剩半页，另一半早被风烧了。")
	var btn := UIFactory.button("放弃离开")
	btn.pressed.connect(_close)
	_panel.add_child(btn)

var _donor_pool: String = ""
var _donor_index: int = -1

func _on_magic_donor(pool: String, index: int) -> void:
	_donor_pool = pool
	_donor_index = index
	_clear_panel()
	_head("魔法阵", "第 2 步：点击选受体")
	_panel.add_child(UIFactory.body_text("第 2 步：再选一张造物"))
	_card_picker(_on_magic_receiver, false, true)
	_add_message()
	var card := _events._get_card(pool, index)
	_say("供体：%s（将永久离组）" % (_events.card_display_name(card) if card != null else ""))

func _on_magic_receiver(pool: String, index: int) -> void:
	var r: Dictionary = _events.magic_transfer(_donor_pool, _donor_index, pool, index)
	_clear_panel()
	_head("魔法阵", "转移结果")
	_add_message()
	if r["ok"]:
		var names := ", ".join(PackedStringArray(r["moved_names"]))
		_say("献祭 %s，将印记【%s】刻到 %s 上（已接受 %d 次转移）。" % [
			String(r["donor_name"]), names, String(r["receiver_name"]), int(r["receiver_transfer_count"])])
		if _fx != null:
			_fx.call("pulse", self, "haloPulse")
		_play_3d("play_magic", true)   # v0.94：3D 法阵脉冲 + 供体立牌焦碎下沉
	else:
		_say("转移失败：%s" % String(r["reason"]))
	_add_close_button()

# ---------- 商人 / 事件 → v0.107 诸神黄昏母题（焚尽→重生） ----------
## 诸神黄昏的内核不是"火"，是"赴死→焚尽→重生"的命运循环（rök=命运）。
## 造卡＝一次微型诸神黄昏：一枚造物走向终局、被火吞没，灰烬里重生出新造物。
## 不堆狼/蛇/彩虹桥符号（那是外壳）；靠文案+音效+已有焚炉演出兑现"毁灭即重生"。
## 有供体则走仪式（选造物→赴死焚尽→重生新卡）；无供体/背包满则保底走原 resolve_event，不锁死流程。
func _build_event() -> void:
	if _events.can_cremate():
		_build_cremation()
	else:
		_legacy_event()

func _legacy_event() -> void:
	_head("路遇" if _node_type == "event" else "商人", "（点击继续）")
	var r: Dictionary = _events.resolve_event(_node_type, GameState.side_deck)
	_add_message()
	_say(String(r["text"]))
	if _fx != null:
		_fx.call("pulse", self, "toastIn")
	_add_close_button()

## v0.124 背包客补给节点 —— 全息3D打印机 + 黄昏焚炉的道具获取流程。
## 原作背包客给道具的动画朴素；本作改为：三选一 → 打印图纸 → 黄昏把图纸投入焚炉
## → 灰烬里实体道具浮现入手。内核是"图纸=设计，焚炉=赋灵"（呼应诸神黄昏焚尽重生母题）。
var _packrat_choices: Array = []
var _packrat_busy: bool = false

# ---------- v0.127 商人 · 赌场柜台（筹码买道具/卡） ----------
var _shop_offers: Array = []
var _shop_busy: bool = false
var _shop_balance_label: Label = null

func _build_merchant() -> void:
	_shop_offers = _events.shop_offers(GameState.side_deck, GameState)
	_shop_busy = false
	if _use_3d and _stage3d != null:
		_build_merchant_entity()
	else:
		_build_merchant_form()

## 商人实体模式：赌场柜台居中放大、镜头推近，顶部筹码余额浮字，底部货架卡带。
func _build_merchant_entity() -> void:
	_entity_mode = true
	if _box != null:
		_box.hide()
	if _shade != null:
		_shade.color = Color(0.04, 0.03, 0.02, 0.10)
	if _stage3d.has_method("focus_device"):
		_stage3d.call("focus_device")
	for c in _steam_overlay.get_children():
		c.queue_free()
	var title := UIFactory.title("商 人 · 赌 场 柜 台")
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_left = 40
	title.offset_right = -200
	title.offset_top = 14
	_steam_overlay.add_child(title)
	# 进门费铭牌：贪婪商人每次交易先收 2 筹码（信息不是教学）
	var fee_tag := UIFactory.body_text("入柜 2 筹码")
	fee_tag.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	fee_tag.offset_left = -360
	fee_tag.offset_top = 64
	fee_tag.add_theme_font_size_override("font_size", 16)
	fee_tag.add_theme_color_override("font_color", Color("c8623e"))
	_steam_overlay.add_child(fee_tag)
	# 筹码余额浮字（购买后刷新）
	_shop_balance_label = UIFactory.body_text("")
	_shop_balance_label.name = "ShopBalance"
	_shop_balance_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_shop_balance_label.offset_left = 40
	_shop_balance_label.offset_right = -200
	_shop_balance_label.offset_top = 60
	_shop_balance_label.add_theme_font_size_override("font_size", 20)
	_shop_balance_label.add_theme_color_override("font_color", Color("f0d878"))
	if _shop_balance_label is Label:
		_shop_balance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_refresh_shop_balance()
	_steam_overlay.add_child(_shop_balance_label)
	var leave := UIFactory.button("离开柜台")
	leave.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	leave.offset_left = -170
	leave.offset_top = 16
	leave.pressed.connect(_close)
	_steam_overlay.add_child(leave)
	_steam_overlay.show()
	# 底部货架卡带：道具区 + 卡牌区，共用 ShopCard
	_build_shop_rail()

func _refresh_shop_balance() -> void:
	if _shop_balance_label != null and is_instance_valid(_shop_balance_label):
		_shop_balance_label.text = "筹码 %d" % GameState.chips()

func _build_shop_rail() -> void:
	for c in _steam_rail.get_children():
		c.queue_free()
	for i in range(_shop_offers.size()):
		var offer: Dictionary = _shop_offers[i]
		var card: Control = ShopCard.new()
		card.setup(i, offer)
		card.custom_minimum_size = Vector2(132, 172)
		card.size = Vector2(132, 172)
		card.picked.connect(_on_shop_pick)
		_steam_rail.add_child(card)
	_steam_rail.get_parent().show()

## 2D 回退（headless/弱机）：文字货架 + 价格 + 购买按钮，逻辑与实体模式同一套 shop_buy。
func _build_merchant_form() -> void:
	_head("商人 · 赌场柜台", "筹码 %d · 入门 2" % GameState.chips())
	_add_message()
	_say("兜帽商人推开筹码盘：想清楚再押，柜台不赊账。")
	for i in range(_shop_offers.size()):
		var offer: Dictionary = _shop_offers[i]
		var nm := String(offer.get("name", "?"))
		var total := int(offer.get("price", 0)) + int(NodeEvents.SHOP_ENTRY_FEE)
		var tag := "牌" if String(offer.get("kind", "")) == "card" else "物"
		var owned := bool(offer.get("owned", false))
		var can := bool(offer.get("affordable", false))
		# v0.128：买不起不禁用（点了才有商人反应/赶客），仅已拥有禁用
		var btn := UIFactory.button("[%s] %s · %d 筹码%s" % [
			tag, nm, total, "（已拥有）" if owned else "（不足）" if not can else ""])
		btn.disabled = owned
		btn.custom_minimum_size = Vector2(0, 46)
		btn.pressed.connect(_on_shop_pick.bind(i, null))
		_panel.add_child(btn)
	var skip := UIFactory.button("离开柜台")
	skip.pressed.connect(_close)
	_panel.add_child(skip)

## 点货架商品：飞向柜台（实体模式）→ 结算购买 → 3D 演出 → 结果浮字。
func _on_shop_pick(index: int, card_node: Control = null) -> void:
	if _shop_busy or index < 0 or index >= _shop_offers.size():
		return
	var offer: Dictionary = _shop_offers[index]
	# v0.128：买不起也点得动——赶客判定交给 shop_buy（余额<进门费才赶，否则普通拒绝）。
	# 仅已拥有拦截；灰显的卡仍可点击以触发商人反应。
	if bool(offer.get("owned", false)):
		return
	_shop_busy = true
	if card_node != null and is_instance_valid(card_node) and DisplayServer.get_name() != "headless":
		var target_screen := Vector2(size.x * 0.40, size.y * 0.52)
		var xform := card_node.get_global_transform_with_canvas()
		var center: Vector2 = xform.origin + (card_node.size * 0.5) * xform.get_scale()
		var delta := target_screen - center
		var target_local: Vector2 = card_node.position + delta / xform.get_scale()
		var tw: Tween = card_node.call("fly_to", target_local)
		for c in _steam_rail.get_children():
			if c != card_node and c is Control:
				var otw := create_tween()
				otw.tween_property(c as Control, "modulate:a", 0.22, 0.28)
		await tw.finished
		if not is_instance_valid(self):
			return
	_do_shop_buy(index, offer, card_node)

func _do_shop_buy(index: int, offer: Dictionary, card_node: Control) -> void:
	var kind := String(offer.get("kind", "item"))
	var iid := String(offer.get("id", ""))
	var nm := String(offer.get("name", iid))
	var price := int(offer.get("price", 0))
	# 结算（扣筹码 + 授予 + 账本）——与演出解耦，headless 也走这里。
	var r: Dictionary = _events.shop_buy(index, GameState.side_deck, _shop_offers, GameState, GameState)
	var ok := bool(r.get("ok", false))
	var expelled := bool(r.get("expelled", false))
	var total := int(r.get("total", price + int(NodeEvents.SHOP_ENTRY_FEE)))
	# v0.128 赶客：连 2 筹码进门费都掏不出 → 愤怒演出 → 延迟踢出节点
	if expelled:
		_sfx("scale_weight", 0.0)
		if _stage3d != null and _stage3d.has_method("play_merchant_expel"):
			_stage3d.call("play_merchant_expel")
		_put_shop_line("商人暴怒：连进门费都掏不出——滚！", 100, Color("e04028"), 24)
		_refresh_shop_balance()
		_shop_busy = true
		await get_tree().create_timer(1.2).timeout
		if not is_instance_valid(self):
			return
		_close()
		return
	# 3D 购买演出：筹码弹飞 + 商品浮现（仅成功时给商品，失败只有筹码不动）
	if ok and _stage3d != null and _stage3d.has_method("play_shop_buy"):
		_stage3d.call("play_shop_buy", kind, iid)
	_sfx("scale_weight", 0.0)
	if ok:
		_sfx("cremation_reveal", 0.25)
		if _fx != null:
			_fx.call("pulse", self, "toastIn")
	# 顶部结果浮字（商人专用 Shop* 前缀，不与背包客行冲突）
	var result_text := ""
	var result_color := Color("d0603a")
	if ok:
		result_text = "【%s】归你了 · 花去 %d 筹码（含入门 2）" % [nm, total]
		result_color = Color("f0d878") if kind == "item" else Color("d8a24a")
	else:
		result_text = "柜台摇头：%s" % String(r.get("reason", "交易未成"))
	_put_shop_line(result_text, 100, result_color, 22)
	_refresh_shop_balance()
	if card_node != null and is_instance_valid(card_node):
		var ctw := create_tween()
		ctw.tween_property(card_node, "modulate:a", 0.0, 0.4)
	# 刷新货架：已购道具标"已拥有"、余额变化更新 affordable（重建卡带）
	_shop_offers = _events.shop_offers(GameState.side_deck, GameState)
	if _use_3d and _stage3d != null:
		await get_tree().create_timer(0.5).timeout
		if not is_instance_valid(self):
			return
		_build_shop_rail()
	_shop_busy = false

## 商人专用顶部浮字：写新行前清掉所有 Shop* 行，避免叠字（不碰背包客 Packrat* 行）。
func _put_shop_line(text: String, top: int, color: Color, size: int = 18) -> void:
	for c in _steam_overlay.get_children():
		if c is Label and String((c as Label).name).begins_with("Shop") \
			and String((c as Label).name) != "ShopBalance":
			c.queue_free()
	var line := UIFactory.body_text(text)
	line.name = "ShopResult"
	line.set_anchors_preset(Control.PRESET_TOP_WIDE)
	line.offset_left = 40
	line.offset_right = -40
	line.offset_top = top
	line.add_theme_font_size_override("font_size", size)
	line.add_theme_color_override("font_color", color)
	if line is Label:
		(line as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_steam_overlay.add_child(line)

func _build_packrat() -> void:
	# v0.125 实体模式：3D 舞台在场时隐藏 2D 面板，走全息工坊实体交互（同蒸汽水房范式）。
	# 无 3D（headless/弱机）回退原来的 2D 表单，保证可测与兼容。
	if _use_3d and _stage3d != null:
		_build_packrat_entity()
	else:
		_build_packrat_form()

## v0.124 原 2D 表单流程（无 3D 回退）——保留以兼容 headless/弱机。
func _build_packrat_form() -> void:
	_head("背包客 · 全息工坊", "黄昏支起一台会发光的机器。")
	_add_message()
	_say("黄昏：挑一个。图纸是死的，火才是活的——烧过一遍，它才是你的。")
	# 三选一候选（从 4 件消耗品抽 3，不重复）；已在背包里的也列出但会提示。
	_packrat_choices = ItemCatalog.roll_three_consumables()
	if _packrat_choices.is_empty():
		_say("背包客收起了机器：没有可打印的图纸了。")
		_add_close_button()
		return
	for i in range(_packrat_choices.size()):
		var iid := String(_packrat_choices[i])
		var def := ItemCatalog.by_id(iid)
		var owned := "（背包已有）" if GameState.has_item(iid) else ""
		var label := "%s · %s%s" % [String(def.get("name", iid)), String(def.get("desc", "")), owned]
		var btn := UIFactory.button(label)
		btn.custom_minimum_size = Vector2(0, 52)
		btn.pressed.connect(_on_packrat_pick.bind(i))
		_panel.add_child(btn)
	var skip := UIFactory.button("不做了，离开")
	skip.pressed.connect(_close)
	_panel.add_child(skip)

## v0.125 背包客实体模式：3D 全息打印机 + 焚炉居中放大、镜头推近，
## 底部一条可点选的"图纸卡"带（替代 2D 文字按钮）；点卡→飞向打印台→打印→焚炉→道具浮出→结果浮字。
func _build_packrat_entity() -> void:
	_entity_mode = true
	_packrat_busy = false
	_packrat_choices = ItemCatalog.roll_three_consumables()
	if _box != null:
		_box.hide()
	if _shade != null:
		_shade.color = Color(0.04, 0.03, 0.02, 0.10)   # 让 3D 工坊几乎全露出来
	if _stage3d.has_method("focus_device"):
		_stage3d.call("focus_device")   # 镜头推近全息打印机
	# 顶部浮层：标题 + 提示 + 离开按钮
	for c in _steam_overlay.get_children():
		c.queue_free()
	var title := UIFactory.title("背 包 客 · 全 息 工 坊")
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_left = 40
	title.offset_right = -200
	title.offset_top = 14
	_steam_overlay.add_child(title)
	var hint := UIFactory.body_text("机器嗡嗡低鸣，几张图纸浮在台面上，等一只手来取。")
	hint.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hint.offset_left = 40
	hint.offset_right = -200
	hint.offset_top = 60
	if hint is Label:
		(hint as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_steam_overlay.add_child(hint)
	var leave := UIFactory.button("放弃离开")
	leave.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	leave.offset_left = -170
	leave.offset_top = 16
	leave.pressed.connect(_close)
	_steam_overlay.add_child(leave)
	_steam_overlay.show()
	# 底部图纸卡带：三张全息蓝图卡（自绘，点选飞向打印机）
	for c in _steam_rail.get_children():
		c.queue_free()
	if _packrat_choices.is_empty():
		var empty := UIFactory.body_text("（没有可打印的图纸了）")
		_steam_rail.add_child(empty)
	else:
		for i in range(_packrat_choices.size()):
			var iid := String(_packrat_choices[i])
			var card: Control = BlueprintCard.new()
			card.setup(i, iid, GameState.has_item(iid))
			card.custom_minimum_size = Vector2(150, 186)
			card.size = Vector2(150, 186)
			card.picked.connect(_on_packrat_entity_pick)
			_steam_rail.add_child(card)
	_steam_rail.get_parent().show()

## v0.125 点图纸卡：先飞向全息打印台（其余卡淡出），再走打印→焚炉→浮出三段演出。
func _on_packrat_entity_pick(index: int, card_node: Control) -> void:
	if _packrat_busy or index < 0 or index >= _packrat_choices.size():
		return
	_packrat_busy = true
	if DisplayServer.get_name() == "headless":
		_do_packrat_entity(String(_packrat_choices[index]), card_node)
		return
	# 目标：画面左中（3D 打印台投影位置），对齐打印机受图台。
	var target_screen := Vector2(size.x * 0.40, size.y * 0.50)
	var xform := card_node.get_global_transform_with_canvas()
	var card_center_screen: Vector2 = xform.origin + (card_node.size * 0.5) * xform.get_scale()
	var delta := target_screen - card_center_screen
	var target_local_center: Vector2 = card_node.position + delta / xform.get_scale()
	var tw: Tween = card_node.call("fly_to", target_local_center)
	for c in _steam_rail.get_children():
		if c != card_node and c is Control:
			var otw := create_tween()
			otw.tween_property(c as Control, "modulate:a", 0.22, 0.3)
	await tw.finished
	if not is_instance_valid(self):
		return
	_do_packrat_entity(String(_packrat_choices[index]), card_node)

## v0.125 实体模式三段演出：打印图纸 → 黄昏焚炉 → 真3D道具浮出 → 顶部结果浮字。
## 逻辑授予仍走 NodeEvents.grant_blueprint_item（不依赖演出，headless 直接结算）。
func _do_packrat_entity(iid: String, card_node: Control) -> void:
	var def := ItemCatalog.by_id(iid)
	var nm := String(def.get("name", iid))
	# 第一段：打印图纸（3D 打印头下落 + 扫描光 + 清鸣音效）
	if _stage3d != null and _stage3d.has_method("play_print_blueprint"):
		_stage3d.call("play_print_blueprint")
	_sfx("cremation_ignite", 0.0)
	_sfx("cremation_reveal", 0.30)
	if _fx != null:
		_fx.call("pulse", self, "haloPulse")
	_put_overlay_line("扫描光走了一遍。", "PackratStep1", 104, Color("9fe8f2"))
	await get_tree().create_timer(0.95).timeout
	if not is_instance_valid(self):
		return
	# 第二段：黄昏接过图纸投入焚炉（四段音效签名）
	if _stage3d != null and _stage3d.has_method("play_blueprint_burn"):
		_stage3d.call("play_blueprint_burn")
	_sfx("cremation_ignite", 0.0)
	_sfx("cremation_crackle", 0.22)
	_sfx("cremation_ash", 0.5)
	_sfx("cremation_reveal", 0.8)
	_put_overlay_line("黄昏：纸上的东西没有命。火烧过，它才活。", "PackratStep2", 104, Color("d8a24a"))
	var r: Dictionary = _events.grant_blueprint_item(iid, GameState)
	await get_tree().create_timer(0.9).timeout
	if not is_instance_valid(self):
		return
	# 第三段：真 3D 道具从灰烬浮起（复用战斗桌上道具低模）
	if _stage3d != null and _stage3d.has_method("play_item_reveal"):
		_stage3d.call("play_item_reveal", iid)
	if is_instance_valid(card_node):
		var ctw := create_tween()
		ctw.tween_property(card_node, "modulate:a", 0.0, 0.4)
	# 顶部结果浮字 + 返回地图按钮
	# v0.131：Godot 4 下 bool(null) 抛错；r 虽恒带 ok，补默认值杜绝同类 null 强断
	var ok: bool = bool(r.get("ok", false))
	var color_hex := String(r.get("color", "b8943f"))
	var result_text := ""
	var result_color := Color("d0603a")
	if ok:
		result_text = "【%s】浮出灰烬，落入背包" % nm
		result_color = Color(color_hex)
	else:
		result_text = "火烧过了，但%s没能成形：%s" % [nm, String(r.get("reason", "未知原因"))]
	_put_overlay_line(result_text, "PackratResult", 100, result_color, 22)
	if _fx != null and ok:
		_fx.call("pulse", self, "flameBurst")
	# 淡出底部卡带，把注意力留给炉前浮出的道具
	if _steam_rail != null and _steam_rail.get_parent() != null:
		var rail_tw := create_tween()
		rail_tw.tween_interval(0.2)
		rail_tw.tween_property(_steam_rail.get_parent(), "modulate:a", 0.0, 0.4)
	# 移除"放弃离开"，放"返回地图"（立即 remove_child 避免与新按钮争位一帧）
	var old_leave: Button = null
	for c in _steam_overlay.get_children():
		if c is Button and (c as Button).text == "放弃离开":
			old_leave = c as Button
			break
	if old_leave != null:
		_steam_overlay.remove_child(old_leave)
		old_leave.queue_free()
	var done := UIFactory.button("返回地图")
	done.name = "DoneButton"
	done.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	done.offset_left = -170
	done.offset_top = 16
	done.pressed.connect(_close)
	_steam_overlay.add_child(done)
	_packrat_busy = false

## 往顶部浮层写一行居中浮字（同名旧行先清掉，避免堆叠）。
func _put_overlay_line(text: String, node_name: String, top: int, color: Color, size: int = 18) -> void:
	# 三段进度文字互斥：写新行前清掉所有 PackratStep*/PackratResult，避免叠字。
	for c in _steam_overlay.get_children():
		if c is Label and String((c as Label).name).begins_with("Packrat"):
			c.queue_free()
	var line := UIFactory.body_text(text)
	line.name = node_name
	line.set_anchors_preset(Control.PRESET_TOP_WIDE)
	line.offset_left = 40
	line.offset_right = -40
	line.offset_top = top
	line.add_theme_font_size_override("font_size", size)
	line.add_theme_color_override("font_color", color)
	if line is Label:
		(line as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_steam_overlay.add_child(line)

func _on_packrat_pick(index: int) -> void:
	if _packrat_busy or index < 0 or index >= _packrat_choices.size():
		return
	_packrat_busy = true
	var iid := String(_packrat_choices[index])
	var def := ItemCatalog.by_id(iid)
	var nm := String(def.get("name", iid))
	_clear_panel()
	_head("打印图纸", "全息打印机正在把【%s】的设计印成图纸……" % nm)
	_add_message()
	_say("打印头落下，青色扫描光走了一遍——一张发光的图纸浮在半空。")
	# 第一段演出：打印图纸（3D 全息打印机 + 机械/清鸣音效）
	if _stage3d != null and _stage3d.has_method("play_print_blueprint"):
		_stage3d.call("play_print_blueprint")
	_sfx("cremation_ignite", 0.0)
	_sfx("cremation_reveal", 0.35)
	if _fx != null:
		_fx.call("pulse", self, "haloPulse")
	# 演出走完（headless 也走 timer，仅延时无视觉），再进入焚炉段。
	await get_tree().create_timer(0.9).timeout
	if not is_instance_valid(self):
		return
	_blueprint_to_furnace(iid, nm)

## 焚炉段：黄昏接过图纸投入火中 → 四段音效签名 + 灰烬里道具浮现 → 结算入手。
func _blueprint_to_furnace(iid: String, nm: String) -> void:
	_clear_panel()
	_head("黄昏 · 焚图赋灵", "黄昏接过图纸，抬手投进焚炉。")
	_add_message()
	_say("黄昏：纸上的东西还没有命。火烧过，它才活过来。")
	if _stage3d != null and _stage3d.has_method("play_blueprint_burn"):
		_stage3d.call("play_blueprint_burn")
	# 四段音效签名（与造卡仪式同源，仪式感一致）
	_sfx("cremation_ignite", 0.0)
	_sfx("cremation_crackle", 0.22)
	_sfx("cremation_ash", 0.5)
	_sfx("cremation_reveal", 0.8)
	# 逻辑结算（不依赖演出是否播完，headless 直接可测）
	var r: Dictionary = _events.grant_blueprint_item(iid, GameState)
	# 道具从灰烬浮现的 2D 视觉（复用面板，展示图标色块 + 名字 + 描述）
	await get_tree().create_timer(0.9).timeout
	if not is_instance_valid(self):
		return
	_clear_panel()
	_head("焚炉 · 实体浮现", "灰烬里浮出一件实物 —— 它现在是你的了。")
	_add_message()
	var color_hex := String(r.get("color", "b8943f"))
	var swatch := ColorRect.new()
	swatch.color = Color(color_hex)
	swatch.custom_minimum_size = Vector2(56, 56)
	_panel.add_child(swatch)
	if bool(r.get("ok", false)):
		_say("【%s】从火里浮出，落入背包。" % nm)
		if _fx != null:
			_fx.call("pulse", self, "flameBurst")
	else:
		_say("火烧过了，但%s没能成形：%s" % [nm, String(r.get("reason", "未知原因"))])
	_packrat_busy = false
	_add_close_button()

## v0.109 墓园节点：从累积的死亡卡中抽三张、三选一召回一位先人（致敬原作"三选一"结构）。
## 取回不移除墓园原件（衔尾蛇：先人可被反复召回）。空墓园给保底，不锁死流程。
func _build_graveyard() -> void:
	var garden := get_node_or_null("/root/GardenOfDead")
	var pool: Array[Dictionary] = []
	if garden != null:
		pool = garden.call("roll_three")   # 用全局 RNG，墓园采样无需确定性
	_head("墓园 · 召回先人", "这里长眠着每一位走到终局的你。从三张墓志里召回一张，它会陪你走完这一夜。")
	_add_message()
	if pool.is_empty():
		_say("墓园空空，尚无人长眠。你还没有走到过终局——先去活下来，再来。")
		var leave := UIFactory.button("离开墓园")
		leave.pressed.connect(_close)
		_panel.add_child(leave)
		return
	_say("黄昏：他们曾和你一样，走到烛火尽头。挑一个，带他再走一程。")
	# 三选一按钮（复用 UIFactory，展示墓园卡的名字/费用/攻血/印记）
	for i in range(pool.size()):
		var rec: Dictionary = pool[i]
		var label := _grave_card_label(rec)
		var btn := UIFactory.button(label)
		btn.custom_minimum_size = Vector2(0, 48)
		btn.pressed.connect(_on_grave_pick.bind(i))
		_panel.add_child(btn)
	var skip := UIFactory.button("不召回，离开")
	skip.pressed.connect(_close)
	_panel.add_child(skip)
	_grave_pool = pool

func _grave_card_label(rec: Dictionary) -> String:
	var nm := String(rec.get("name", rec.get("display_name", "无名氏")))
	nm = nm.trim_prefix("归墟 · ").trim_prefix("死亡卡 · ")	# 新名归墟 + 旧存档兼容
	var atk := int(rec.get("attack", 0))
	var hp := int(rec.get("health", 0))
	var cost_cn := "0费"
	var cost_v = rec.get("cost", {})
	if typeof(cost_v) == TYPE_DICTIONARY and not (cost_v as Dictionary).is_empty():
		var res := String((cost_v as Dictionary).get("resource", ""))
		var res_label: String = String({"blood": "血", "bone": "骨", "energy": "能", "fuel": "燃"}.get(res, res))
		cost_cn = "%s%d" % [res_label, int((cost_v as Dictionary).get("amount", 1))]
	# 墓园记录的 sigils 是 SigilSet.snapshot() 的 Dictionary{ids, innate, transfer_count}
	var sigs: Array = []
	var sigv = rec.get("sigils", [])
	if typeof(sigv) == TYPE_DICTIONARY:
		sigs = (sigv as Dictionary).get("ids", [])
	elif typeof(sigv) == TYPE_ARRAY:
		sigs = sigv
	var names: Array = []
	for sid in sigs:
		names.append(SigilCatalog.display_name(GameState.sigil_registry, String(sid)))
	var s := "【%s】 · %s · 攻%d 血%d" % [nm, cost_cn, atk, hp]
	if not names.is_empty():
		s += " · 印[%s]" % ", ".join(PackedStringArray(names))
	return s

func _on_grave_pick(index: int) -> void:
	if index < 0 or index >= _grave_pool.size():
		return
	var rec: Dictionary = _grave_pool[index]
	var card: CardInstance = CardInstance.from_save_record(rec)
	if card != null and _editor != null:
		_editor.collection.add(card)
	_sfx("cremation_reveal", 0.15)
	_play_3d("play_cremation", true)
	_clear_panel()
	_head("召回 · 再走一程", "先人之卡已从墓园归来")
	_add_message()
	var nm := String(rec.get("name", "无名氏"))
	nm = nm.trim_prefix("归墟 · ").trim_prefix("死亡卡 · ")	# 新名归墟 + 旧存档兼容
	var seq := int(rec.get("seq", 1))
	_say("【%s】从墓园回到你身边（第 %d 次铭刻的先人）。他不会从墓园消失——轮回，本就是一次次重逢。" % [nm, seq])
	if _fx != null:
		_fx.call("pulse", self, "flameBurst")
	# 关闭时 emit node_finished → MapScreen 统一刷新牌组/背包并写档
	_add_close_button()

## v0.115 回炉造卡实体场景分派：3D 就绪则「放卡上焚炉」（去网页表单），否则回退表单。
func _build_cremation() -> void:
	if _use_3d and _stage3d != null:
		_build_cremation_entity()
	else:
		_build_cremation_form()

func _build_cremation_form() -> void:
	_head("焚尽 · 灰烬里的新生", "黄昏抬手：让一枚造物走到它的终局，投入火里。烧尽之后，灰烬里会浮出新的牌。")
	_panel.add_child(UIFactory.body_text("第 1 步：挑一枚造物送向终局（它将永久化为灰，不会回来）。"))
	_card_picker(_on_cremation_pick, false, true)
	_add_message()
	_say("黄昏：天亮之前，总有些东西要走到头。烧尽的，会从灰里重生。")
	var skip := UIFactory.button("不烧了，离开")
	skip.pressed.connect(_close)
	_panel.add_child(skip)

## v0.115：实体焚炉场景——复用蒸汽样板的底部实体卡带 + 顶部浮层，装置换成焚炉。
## 选一张造物 → 飞向焚炉 → 炉火吞没 → 灰烬里浮出新卡。逻辑仍走 NodeEvents.cremate_inscribe。
## 归墟等首领牌不可作供体（NodeEvents 已拒），卡带同样过滤，与三节点一致。
func _build_cremation_entity() -> void:
	_entity_mode = true
	_steam_busy = false
	if _box != null:
		_box.hide()
	if _shade != null:
		_shade.color = Color(0.04, 0.03, 0.02, 0.12)
	# 镜头推近中央焚炉（与蒸汽阀共用 focus_device）
	if _stage3d.has_method("focus_device"):
		_stage3d.call("focus_device")
	# 顶部浮层：标题 + 提示 + 放弃按钮
	for c in _steam_overlay.get_children():
		c.queue_free()
	var title := UIFactory.title("回 炉 · 灰 烬 新 生")
	title.name = "CremateTitle"
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_left = 40
	title.offset_right = -200
	title.offset_top = 14
	_steam_overlay.add_child(title)
	var hint := UIFactory.body_text("黄昏抬手。从台面取一枚造物，投入焚炉 —— 它走到终局，灰烬里浮出新的牌。")
	hint.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hint.offset_left = 40
	hint.offset_right = -200
	hint.offset_top = 60
	if hint is Label:
		(hint as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_steam_overlay.add_child(hint)
	var leave := UIFactory.button("不烧了，离开")
	leave.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	leave.offset_left = -170
	leave.offset_top = 16
	leave.pressed.connect(_close)
	_steam_overlay.add_child(leave)
	_steam_overlay.show()
	# 底部实体卡带：只列牌组/背包中非首领牌（首领不可投入焚炉）
	for c in _steam_rail.get_children():
		c.queue_free()
	var made := 0
	for pool in ["deck", "collection"]:
		var arr: Array = (_editor.deck.cards if pool == "deck" else _editor.collection.cards)
		for i in range(arr.size()):
			var card: CardInstance = arr[i]
			if not String(card.boss).is_empty():
				continue
			var sc: Control = SteamCard.new()
			sc.setup(pool, i, card)
			sc.custom_minimum_size = Vector2(132, 184)
			sc.size = Vector2(132, 184)
			sc.picked.connect(_on_cremation_entity_pick)
			_steam_rail.add_child(sc)
			made += 1
	if made == 0:
		var empty := UIFactory.body_text("（无可供奉的造物）")
		_steam_rail.add_child(empty)
	_steam_rail.get_parent().show()

var _cremation_busy: bool = false

## v0.115：点实体卡——飞向焚炉、炉火演出，再结算。headless 跳过纯视觉 tween。
func _on_cremation_entity_pick(pool: String, index: int, card_node: Control) -> void:
	if _cremation_busy:
		return
	_cremation_busy = true
	_sfx("cremation_ignite")
	_play_3d("play_cremation", false)   # 供体牌前倾下沉（投入炉前）
	if DisplayServer.get_name() == "headless":
		_do_cremation_entity(pool, index, card_node)
		return
	var target_screen := Vector2(size.x * 0.44, size.y * 0.62)
	var xform := card_node.get_global_transform_with_canvas()
	var card_center_screen: Vector2 = xform.origin + (card_node.size * 0.5) * xform.get_scale()
	var delta := target_screen - card_center_screen
	var target_local_center: Vector2 = card_node.position + delta / xform.get_scale()
	var tw: Tween = card_node.call("fly_to", target_local_center)
	for c in _steam_rail.get_children():
		if c != card_node and c is Control:
			var other := c as Control
			var otw := create_tween()
			otw.tween_property(other, "modulate:a", 0.25, 0.3)
	await tw.finished
	if not is_instance_valid(self):
		return
	_do_cremation_entity(pool, index, card_node)

## v0.115：实体结算——四段音效签名 + 焚炉演出 + 供体卡焦碎 + 新卡从灰烬浮现 + 顶部结果浮字。
func _do_cremation_entity(pool: String, index: int, card_node: Control) -> void:
	var r: Dictionary = _events.cremate_inscribe(pool, index, GameState.side_deck)
	_sfx("cremation_crackle", 0.22)
	_sfx("cremation_ash", 0.5)
	_sfx("cremation_reveal", 0.8)
	_play_3d("play_cremation", true)   # 火舌窜起 → 供体焦碎 → 灰烬升腾
	if _fx != null:
		_fx.call("pulse", self, "flameBurst")
	# 供体卡面焦碎下沉
	if is_instance_valid(card_node):
		var ctw := create_tween()
		ctw.tween_property(card_node, "scale", Vector2(0.18, 0.18), 0.5).set_trans(Tween.TRANS_QUAD)
		ctw.parallel().tween_property(card_node, "rotation", 0.6, 0.5)
		ctw.parallel().tween_property(card_node, "modulate:a", 0.0, 0.5)
	# 新卡从灰烬里浮现（result_id 来自逻辑层）
	if bool(r["ok"]):
		_spawn_reborn_card(String(r["result_id"]))
	# 顶部结果浮字
	for c in _steam_overlay.get_children():
		if c is Label and (c as Label).name == "CremateResult":
			c.queue_free()
	var result := UIFactory.body_text("")
	result.name = "CremateResult"
	result.set_anchors_preset(Control.PRESET_TOP_WIDE)
	result.offset_left = 70
	result.offset_right = -70
	result.offset_top = 104
	result.add_theme_font_size_override("font_size", 19)
	if result is Label:
		(result as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		(result as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if bool(r["ok"]):
		# 分两行，避免长句左右裁切（v0.115 图证：单行会被视口边缘吞掉）。
		result.text = "%s 化入灰烬，【%s】从中重生。\n旧的不曾消失，只是换了模样 · 第 %d 次轮回" % [
			String(r["donor_name"]), String(r["result_name"]), int(r["seq"])]
		result.add_theme_color_override("font_color", Color("d8c27a"))
	else:
		result.text = String(r.get("reason", "焚烧未能进行"))
		result.add_theme_color_override("font_color", Color("d0603a"))
	_steam_overlay.add_child(result)
	# 卡带淡出，注意力留给炉前新卡
	if _steam_rail != null and _steam_rail.get_parent() != null:
		var rail_tw := create_tween()
		rail_tw.tween_interval(0.35)
		rail_tw.tween_property(_steam_rail.get_parent(), "modulate:a", 0.0, 0.4)
	# 返回地图按钮
	var done := UIFactory.button("返回地图")
	done.name = "DoneButton"
	done.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	done.offset_left = -170
	done.offset_top = 16
	done.pressed.connect(_close)
	_steam_overlay.add_child(done)

## v0.115：在炉前生成"重生"的新卡面（复用 SteamCard 真卡面），从灰烬淡入放大。
func _spawn_reborn_card(result_id: String) -> void:
	var CI: GDScript = load("res://core/CardInstance.gd") as GDScript
	var new_card: CardInstance = CI.new(result_id)
	var sc: Control = SteamCard.new()
	sc.name = "RebornCard"
	sc.setup("reborn", -1, new_card)
	sc.custom_minimum_size = Vector2(150, 210)
	sc.size = Vector2(150, 210)
	add_child(sc)
	sc.z_index = 60
	# v0.115 图证：新卡贴底被裁 → 上移锚点（0.60→0.50）。
	var home := Vector2(size.x * 0.44, size.y * 0.50)
	if DisplayServer.get_name() == "headless":
		sc.position = home - sc.size * 0.5
		return
	sc.position = home - sc.size * 0.5
	sc.scale = Vector2(0.35, 0.35)
	sc.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(sc, "modulate:a", 1.0, 0.5)
	tw.parallel().tween_property(sc, "scale", Vector2(1.12, 1.12), 0.55).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(sc, "position", home - sc.size * 0.5 - Vector2(0, 18), 0.6)

func _on_cremation_pick(pool: String, index: int) -> void:
	var donor := _events._get_card(pool, index)
	var donor_name := _events.card_display_name(donor) if donor != null else "造物"
	_sfx("cremation_ignite")
	_play_3d("play_cremation", false)   # 投入 + 引燃
	var r: Dictionary = _events.cremate_inscribe(pool, index, GameState.side_deck)
	_clear_panel()
	_head("灰烬 · 重生", "毁灭不是终点，是另一场开始")
	_add_message()
	if r["ok"]:
		# 四段音效签名：火燃→焦裂→灰簌→浮现（仪式感，对齐 IGF 音效奖原则）
		_sfx("cremation_crackle", 0.22)
		_sfx("cremation_ash", 0.5)
		_sfx("cremation_reveal", 0.8)
		_play_3d("play_cremation", true)   # 焦裂 + 化灰 + 新卡浮现
		_say("%s 走到了它的终局，化入灰烬。而灰烬里，【%s】重生——旧的不曾真正消失，只是换了模样。（第 %d 次轮回）" % [
			String(r["donor_name"]), String(r["result_name"]), int(r["seq"])])
		if _fx != null:
			_fx.call("pulse", self, "flameBurst")
	else:
		_say(String(r.get("reason", "焚烧未能进行")))
	_add_close_button()

## 音效统一出口：autoload 缺席时静默降级（同 BattleScreen._sfx）。
func _sfx(id: String, delay: float = 0.0) -> void:
	var audio := get_node_or_null("/root/AudioDirector")
	if audio == null or not audio.has_method("play"):
		return
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
		if not is_instance_valid(self):
			return
	audio.call("play", id)

# ---------- 关闭 ----------
func _add_close_button() -> void:
	var btn := UIFactory.button("返回地图")
	btn.name = "DoneButton"
	btn.pressed.connect(_close)
	_panel.add_child(btn)

func _close() -> void:
	var amb := get_node_or_null("/root/AmbienceDirector")
	if amb != null and amb.has_method("play_ambience"):
		amb.call("play_ambience", "map", 0.6)   # 回到地图氛围
	node_finished.emit()
	queue_free()
