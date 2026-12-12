extends Control
## 地图非战斗节点交互界面 —— 覆盖在地图之上的一层，由 MapScreen 实例化。
## 四类节点：蒸汽水房（选牌+二选一）/ 引雷针（选牌+引雷）/ 魔法阵（选供体+受体）/ 商人事件（对话结算）。
## 逻辑走 core/NodeEvents.gd（已验证数值），视觉走 UIFactory + FXDirector，文本用内联浮字。
## 结算后回调 MapScreen 刷新牌组/背包并写档；本层不直接碰存档。

signal node_finished()   # 结算完成、玩家关闭 → 通知地图刷新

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

func setup(node_type: String, node_label: String) -> void:
	# 只存参数；节点入树前不能 get_node 绝对路径，也不宜构造依赖场景树的逻辑。
	_node_type = node_type
	_node_label = node_label

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_editor = GameState.deck_editor
	var logger := get_node_or_null("/root/Logger")
	_events = NodeEvents.new(_editor, GameState.sigil_registry, Callable(), logger)
	_fx = get_node_or_null("/root/FXDirector")
	if _use_3d:
		call_deferred("_ensure_stage3d")
	_build_shell()
	match _node_type:
		"steam_room", "campfire":
			_build_steam()
		"lightning":
			_build_lightning()
		"magic_circle":
			_build_magic()
		"merchant", "event":
			_build_event()
		"graveyard":
			_build_graveyard()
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
	_head("蒸汽水房", "选一张造物浸泡强化：首次安全，之后蒸汽老化有炸毁风险。")
	var pick_lbl := UIFactory.body_text("点击选中一张造物，再选强化方向：")
	_panel.add_child(pick_lbl)
	_card_picker(_on_steam_pick)
	_add_message()
	_say("提示：第 1 次浸泡必定成功；第 2 次起炸率 22.5% / 45% / 67.5% 递增。")
	var btn := UIFactory.button("放弃离开")
	btn.pressed.connect(_close)
	_panel.add_child(btn)

var _steam_pool: String = ""
var _steam_index: int = -1

func _on_steam_pick(pool: String, index: int) -> void:
	_steam_pool = pool
	_steam_index = index
	_clear_panel()
	_head("蒸汽水房", "选择强化方向 —— 浸泡有老化风险。")
	var card := _events._get_card(pool, index)
	_add_message()
	_say("已选 %s。选 +1 攻击 或 +2 生命。" % (_events.card_display_name(card) if card != null else "造物"))
	var choices := UIFactory.choice_group(["attack", "health"], {"attack": "+1 攻击", "health": "+2 生命"}, "attack")
	_panel.add_child(choices[0])
	var buttons: Dictionary = choices[1]
	buttons["attack"].pressed.connect(_do_steam.bind("attack"))
	buttons["health"].pressed.connect(_do_steam.bind("health"))
	var back := UIFactory.button("重选造物")
	back.pressed.connect(_build_steam)
	_panel.add_child(back)

func _do_steam(choice: String) -> void:
	var risk_bonus := float(GameState.effect("node_risk_bonus", 0.0))
	var r: Dictionary = _events.steam_soak(_steam_pool, _steam_index, choice, GameState.difficulty, risk_bonus)
	_clear_panel()
	_head("蒸汽水房", "浸泡结果")
	_add_message()
	if r["boom"]:
		_say("蒸汽压力过载！%s 在爆炸中被炸毁，永远离开了牌组。" % String(r["card_name"]))
		if _fx != null:
			_fx.call("pulse", self, "flameBurst")
		_play_3d("play_steam", true)
	else:
		var delta := "+1 攻击" if choice == "attack" else "+2 生命"
		_say("%s 强化完成：%s。（当前 攻%d 血%d）" % [
			String(r["card_name"]), delta, int(r["attack"]), int(r["health"])])
		if _fx != null:
			_fx.call("pulse", self, "haloPulse")
		_play_3d("play_steam", false)
	_add_close_button()

# ---------- 引雷针 ----------
func _build_lightning() -> void:
	_head("引雷针", "闪电劈向造物：扛过去随机得一个印记，没扛住灰飞烟灭。看运气，不看血量。")
	_panel.add_child(UIFactory.body_text("点击选中一张造物引雷："))
	_card_picker(_on_lightning_pick)
	_add_message()
	_say("毁灭率逐次递增：0% → 25% → 50% → 75%，最多引雷 4 次；难度不影响闪电。")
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
	_head("魔法阵", "献祭一张带印记的供体，把它全部印记刻到受体上。供体永久离开牌组。")
	_panel.add_child(UIFactory.body_text("第 1 步：点击选供体（须带印记）"))
	_card_picker(_on_magic_donor, true, true)
	_add_message()
	_say("受体最多接受 2 次转移；供体印记一次性全转。")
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
	_panel.add_child(UIFactory.body_text("把供体的全部印记刻到这张卡上："))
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

func _build_cremation() -> void:
	_head("焚尽 · 灰烬里的新生", "黄昏抬手：让一枚造物走到它的终局，投入火里。烧尽之后，灰烬里会浮出新的牌。")
	_panel.add_child(UIFactory.body_text("第 1 步：挑一枚造物送向终局（它将永久化为灰，不会回来）。"))
	_card_picker(_on_cremation_pick, false, true)
	_add_message()
	_say("黄昏：天亮之前，总有些东西要走到头。烧尽的，会从灰里重生。")
	var skip := UIFactory.button("不烧了，离开")
	skip.pressed.connect(_close)
	_panel.add_child(skip)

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
	node_finished.emit()
	queue_free()
