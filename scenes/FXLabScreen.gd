extends Control
## FX 特效实验室（Godot 版，对齐 JS fxLab.js）—— 复用 FXDirector 同一注册表，
## 分组按钮 + speed/ease/dur/step 实时调参 + 舞台靶子预览。开发调试用，不改游戏逻辑。
## 铁律：无 3D，靶子与动画全部走 FXDirector。

var _fx: Node = null
var _stage: Control = null
var _status: Label = null
var _cur: String = "unfoldMap"
var _speed: float = 1.0
var _ease_idx: int = 0
var _dur: float = -1.0     # -1 = 用注册表默认
var _step: float = -1.0
var _ease_values: Array[String] = ["", "ease-in", "ease-out", "ease-in-out", "ease", "cubic-bezier(.2,1.7,.4,1)"]
var _ease_labels: Array[String] = ["用默认", "ease-in", "ease-out", "ease-in-out", "ease", "回弹(overshoot)"]

func _ready() -> void:
	_fx = get_node_or_null("/root/FXDirector")
	if _fx != null:
		_fx.call("set_reduced_motion", false)  # 实验室强制播动画以便预览
	_build_ui()
	_select("unfoldMap")

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 16; root.offset_right = -16
	root.offset_top = 12; root.offset_bottom = -12
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	root.add_child(UIFactory.title("FX 特效实验室 · 2D / 2.5D", 26))
	var hint := UIFactory.body_text("调参即时重播 · 特效注册表为唯一真相源 · 无 3D", true)
	root.add_child(hint)

	# 主体：左按钮列表 + 右舞台
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)

	var left := ScrollContainer.new()
	left.custom_minimum_size = Vector2(300, 0)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	left.add_child(list)
	body.add_child(left)
	_build_buttons(list)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	_stage = Control.new()
	_stage.name = "Stage"
	_stage.custom_minimum_size = Vector2(620, 340)
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_stage)
	_status = UIFactory.body_text("", true)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(_status)

	# 调参栏
	var tune := HBoxContainer.new()
	tune.alignment = BoxContainer.ALIGNMENT_CENTER
	tune.add_theme_constant_override("separation", 18)
	root.add_child(tune)
	tune.add_child(_make_slider("速度", 0.25, 3.0, 1.0, 0.05, func(v: float): _speed = v))
	tune.add_child(_make_ease_picker())
	tune.add_child(_make_slider("时长", -1.0, 2.0, -1.0, 0.05, func(v: float): _dur = v))
	tune.add_child(_make_slider("步距", -1.0, 0.2, -1.0, 0.005, func(v: float): _step = v))
	var replay := UIFactory.button("重播")
	replay.custom_minimum_size = Vector2(100, 40)
	replay.pressed.connect(_play)
	tune.add_child(replay)
	var back := UIFactory.button("返回")
	back.custom_minimum_size = Vector2(100, 40)
	back.pressed.connect(func(): SceneRouter.back())
	tune.add_child(back)

func _build_buttons(list: VBoxContainer) -> void:
	if _fx == null:
		return
	var groups: Dictionary = _fx.get("GROUPS")
	for g in groups.keys():
		list.add_child(UIFactory.body_text("【%s】" % String(g), true))
		for n in groups[g]:
			var name := String(n)
			var b := UIFactory.button(_label(name))
			b.custom_minimum_size = Vector2(280, 34)
			b.pressed.connect(_select.bind(name))
			list.add_child(b)

func _label(name: String) -> String:
	var labels := {
		"unfoldMap": "整张地图展开", "flip": "翻页(2.5D)", "unfold": "地图纸摊开",
		"treeGrow": "松树生长", "routeIn": "路径浮现", "nodePop": "节点弹入",
		"pieceDrop": "棋子落下", "hudIn": "HUD淡入", "flamePulse": "烛火脉动(常驻)",
		"flameBurst": "烛火爆燃", "iconBurn": "图标燃烧", "snapback": "拖拽回弹",
		"strike": "引雷打击", "scaleWarn": "天平警告(常驻)", "toastIn": "Toast入场",
		"attackHit": "战斗受击", "deathFade": "战斗死亡", "haloPulse": "节点光晕(常驻)",
		"pawnBreathe": "棋子呼吸(常驻)", "slotReady": "卡槽就绪(常驻)",
		"dragLift": "拖拽抬起", "cardSlam": "落牌", "bellRing": "按铃摇晃",
		"weightDrop": "砝码落下", "scaleTilt": "天平倾斜", "queueReveal": "队列揭示",
	}
	return labels.get(name, name)

func _make_slider(text: String, mn: float, mx: float, initial: float, step: float, cb: Callable) -> VBoxContainer:
	var box := VBoxContainer.new()
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_size_override("font_size", 14)
	lab.add_theme_color_override("font_color", UIFactory.C_TEXT_DIM)
	box.add_child(lab)
	var s := HSlider.new()
	s.min_value = mn; s.max_value = mx; s.step = step; s.value = initial
	s.custom_minimum_size = Vector2(130, 24)
	s.value_changed.connect(cb)
	box.add_child(s)
	return box

func _make_ease_picker() -> VBoxContainer:
	var box := VBoxContainer.new()
	var lab := Label.new()
	lab.text = "缓动"
	lab.add_theme_font_size_override("font_size", 14)
	lab.add_theme_color_override("font_color", UIFactory.C_TEXT_DIM)
	box.add_child(lab)
	var opt := OptionButton.new()
	for e in _ease_labels:
		opt.add_item(e)
	opt.selected = 0
	opt.custom_minimum_size = Vector2(150, 28)
	opt.item_selected.connect(func(idx: int): _ease_idx = idx; _play())
	box.add_child(opt)
	return box

func _select(name: String) -> void:
	_cur = name
	_status.text = "当前预览：%s（%s）" % [_label(name), name]
	_play()

func _opts() -> Dictionary:
	var o := {"speed": _speed}
	if _ease_idx > 0 and _ease_idx < _ease_values.size():
		o["ease"] = _ease_values[_ease_idx]
	if _dur > 0:
		o["dur"] = _dur * 1000.0
	if _step >= 0:
		o["step"] = _step * 1000.0
	return o

func _play() -> void:
	if _fx == null:
		return
	_fx.call("set_speed", _speed)
	for c in _stage.get_children():
		c.queue_free()
	var o := _opts()
	match _cur:
		"unfoldMap":
			_play_unfold_map()
		"flip":
			_play_flip()
		_:
			_play_single(o)

func _play_single(o: Dictionary) -> void:
	# 交错类造多个靶子，其余造一个。
	var count := 4 if _cur in ["treeGrow", "routeIn", "nodePop", "queueReveal"] else 1
	var nodes: Array = []
	for i in range(count):
		var t := _make_target()
		t.position = Vector2(60 + i * 130, 120)
		_stage.add_child(t)
		nodes.append(t)
	if count > 1:
		_fx.call("stagger", nodes, _cur, o)
	else:
		var mode := _mode(_cur)
		if mode == "loop":
			_fx.call("set_loop", nodes[0], _cur, true)
		elif mode == "pulse":
			_fx.call("pulse", nodes[0], _cur, o)
		else:
			_fx.call("play", nodes[0], _cur, o)

func _mode(name: String) -> String:
	if name in ["flamePulse", "scaleWarn", "haloPulse", "pawnBreathe", "slotReady"]:
		return "loop"
	if name in ["flameBurst", "iconBurn", "attackHit", "deathFade"]:
		return "pulse"
	return "once"

func _make_target() -> Control:
	match _cur:
		"pieceDrop", "pawnBreathe":
			var l := Label.new()
			l.text = "棋"
			l.add_theme_font_size_override("font_size", 36)
			l.add_theme_color_override("font_color", Color("ffcf7a"))
			l.pivot_offset = Vector2(16, 20)
			l.custom_minimum_size = Vector2(40, 50)
			return l
		"flamePulse", "flameBurst":
			var f := ColorRect.new()
			f.color = Color(0.9, 0.45, 0.15, 0.9)
			f.custom_minimum_size = Vector2(72, 72)
			f.pivot_offset = Vector2(36, 36)
			return f
		_:
			var c := ColorRect.new()
			c.color = Color("6e7a52")
			c.custom_minimum_size = Vector2(96, 72)
			c.pivot_offset = Vector2(48, 36)
			return c

func _play_unfold_map() -> void:
	var o := _opts()
	var paper := ColorRect.new()
	paper.color = Color("23251d")
	paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.pivot_offset = Vector2(310, 170)
	_stage.add_child(paper)
	var sheen := ColorRect.new()
	sheen.color = Color(1, 0.93, 0.72, 0.2)
	sheen.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheen.modulate.a = 0.0
	_stage.add_child(sheen)
	var paths := Control.new()
	paths.set_anchors_preset(Control.PRESET_FULL_RECT)
	paths.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(paths)
	var nodes: Array = []
	for i in range(6):
		var n := ColorRect.new()
		n.color = Color("c9d99a")
		n.custom_minimum_size = Vector2(30, 30)
		n.pivot_offset = Vector2(15, 15)
		n.position = Vector2(60 + i * 90, 180 + (i % 2) * 40)
		_stage.add_child(n)
		nodes.append(n)
	var piece := _make_target()
	piece.position = Vector2(300, 240)
	_stage.add_child(piece)
	var hud: Array = []
	for i in range(2):
		var h := ColorRect.new()
		h.color = Color("b6d189")
		h.custom_minimum_size = Vector2(160, 16)
		h.position = Vector2(240, 20 + i * 24)
		_stage.add_child(h)
		hud.append(h)
	_fx.call("unfold_map", {"paper": paper, "sheen": sheen, "routes": [paths], "nodes": nodes, "piece": piece, "hud": hud}, o)

func _play_flip() -> void:
	var o := _opts()
	var sheet := ColorRect.new()
	sheet.color = Color("d9c79a")
	sheet.custom_minimum_size = Vector2(360, 200)
	sheet.position = Vector2(130, 70)
	sheet.pivot_offset = Vector2(180, 100)
	_stage.add_child(sheet)
	var sheen := ColorRect.new()
	sheen.color = Color(1, 0.93, 0.72, 0.35)
	sheen.custom_minimum_size = Vector2(360, 200)
	sheen.position = sheet.position
	sheen.modulate.a = 0.0
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(sheen)
	_fx.call("flip_in", sheet, sheen)
