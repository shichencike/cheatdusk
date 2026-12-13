extends Control
## v0.118 搜牌镜浮层 —— 列出本场主牌组，让玩家挑一张拿到手。
## 纯 2D 自绘羊皮纸书页，风格对齐 CreatureCodex/SigilBook。
## 数据源：Battle.mirror_deck_entries()（单一真源），卡名/数值查 CardCatalog 中文兜底。
## 点格子 → pick_cb.call(index)；点"合上"或 Esc → close_cb.call()。

var _font: Font = null
var _entries: Array = []
var _pick_cb: Callable = Callable()
var _close_cb: Callable = Callable()
var _cell_rects: Array = []   # 与 _entries 一一对应的格子矩形

const COLS := 5

func _init(font: Font = null) -> void:
	_font = font

func configure(entries: Array, font: Font = null,
		pick_cb: Callable = Callable(), close_cb: Callable = Callable()) -> void:
	_entries = entries.duplicate(true)
	if font != null:
		_font = font
	_pick_cb = pick_cb
	_close_cb = close_cb
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _theme_font() -> Font:
	return _font if _font != null else ThemeDB.fallback_font

func _card_name(id: String) -> String:
	var d := CardCatalog.by_id(id)
	if not d.is_empty():
		return String(d.get("name", id))
	return id

func _card_stats(id: String) -> String:
	var d := CardCatalog.by_id(id)
	if d.is_empty():
		return ""
	return "%d / %d" % [int(d.get("attack", 0)), int(d.get("health", 0))]

func _draw() -> void:
	var w := size.x
	var h := size.y
	# 遮罩
	draw_rect(Rect2(0, 0, w, h), Color(0.05, 0.03, 0.02, 0.82))
	var panel := Rect2(w * 0.14, h * 0.12, w * 0.72, h * 0.76)
	draw_rect(panel, Color("d8c9a3"), true)
	draw_rect(panel, Color("4a3520"), false, 4.0)
	draw_rect(panel.grow(-8), Color("8a6c3a"), false, 1.5)
	var font := _theme_font()
	draw_string(font, Vector2(panel.position.x + 22, panel.position.y + 34),
		"搜牌镜 · 从牌组挑一张拿到手", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("3a2410"))
	draw_string(font, Vector2(panel.position.x + 22, panel.position.y + 60),
		"牌组共 %d 张 · 点一张取回（每场限 1 次）" % _entries.size(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("6a5230"))
	# 关闭按钮
	var close_r := Rect2(panel.end.x - 78, panel.position.y + 14, 60, 28)
	draw_rect(close_r, Color("6a4a2a"), true)
	draw_string(font, Vector2(close_r.position.x + close_r.size.x * 0.5, close_r.position.y + 20),
		"合上", HORIZONTAL_ALIGNMENT_CENTER, -1, 15, Color("f0e2c0"))

	# 网格
	_cell_rects = []
	var gx := panel.position.x + 22.0
	var gy := panel.position.y + 78.0
	var gw := panel.size.x - 44.0
	var gap := 8.0
	var cw := (gw - gap * float(COLS - 1)) / float(COLS)
	var ch := 92.0
	for i in range(_entries.size()):
		var col := i % COLS
		var row := i / COLS
		var r := Rect2(gx + col * (cw + gap), gy + row * (ch + gap), cw, ch)
		_cell_rects.append(r)
		draw_rect(r, Color("e8dcb8"), true)
		draw_rect(r, Color("7a5c34"), false, 2.0)
		var e: Variant = _entries[i]
		var id := ""
		if e is Dictionary:
			id = String((e as Dictionary).get("id", ""))
		else:
			id = String(e)
		var nm := _card_name(id)
		draw_string(font, Vector2(r.position.x + 8, r.position.y + 24), nm,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("2a1a0c"))
		draw_string(font, Vector2(r.position.x + 8, r.position.y + 48), "攻/血 %s" % _card_stats(id),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("5a4020"))
		var sigs: Array = []
		if e is Dictionary:
			var sd = e.get("sigils", null)
			if sd is Array:
				sigs = sd
		if not sigs.is_empty():
			var parts: Array[String] = []
			for s in sigs:
				parts.append(String(s))
			draw_string(font, Vector2(r.position.x + 8, r.position.y + 72), ", ".join(parts),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("6a4a24"))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in range(_cell_rects.size()):
			var r: Rect2 = _cell_rects[i]
			if r.has_point(event.position):
				if _pick_cb.is_valid():
					_pick_cb.call(i)
				accept_event()
				return
		# 点网格外 = 合上
		if _close_cb.is_valid():
			_close_cb.call()
		accept_event()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _close_cb.is_valid():
			_close_cb.call()
		accept_event()
