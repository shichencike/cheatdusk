extends CanvasLayer
## 对话字幕 —— 原作式呈现：字幕直接浮在画面上（无框、无说话者名标签）、逐字浮现、点击/空格推进。
## 实证（见 /workspace/邪恶冥刻-对话呈现与自报姓名考证.md）：
##   原作第一章无配音（字幕 + 低音模拟说话），身份是谜、不自报姓名——直到第二章才说"I am Leshy"；
##   字幕无姓名标签、无可见边框。故背景透明度极高（近全透明，只留字），且不显示 speaker。
## 数据层 speaker 字段保留为元数据（供未来多角色），但画面不显示。
## 只订阅 DialogueDirector 信号，不反向调用逻辑；点击推进由宿主场景决定是否调用 advance()。

signal advance_requested()   # 玩家点击/按键想推进；宿主决定是否可以

const C_TEXT := Color("e8e4d2")          # 暖米白，接近原作暖色字幕
const C_TEXT_SHADOW := Color("000000")   # 文字描边保证浅底可读（原作有低音氛围，此处仅保可读）
const C_HINT := Color("6b6450")          # 提示极淡，不抢文字主体

var panel: PanelContainer
var text_label: Label
var hint_label: Label
var _visible: bool = false

func _ready() -> void:
	layer = 30  # 高于场景 UI，低于崩溃遮罩
	_build()
	DialogueDirector.dialogue_started.connect(_on_started)
	DialogueDirector.line_began.connect(_on_line_began)
	DialogueDirector.line_typing.connect(_on_typing)
	DialogueDirector.dialogue_finished.connect(_on_finished)
	# 玩家点击/按键 → 请求推进；默认直接推进（宿主可在 need_host_advance 时自行接管）。
	advance_requested.connect(_on_advance_requested)
	_set_visible(false)

@export var need_host_advance: bool = false  # true 时本框不自行推进，由宿主处理 advance_requested

func _on_advance_requested() -> void:
	if not need_host_advance:
		DialogueDirector.advance()

func _build() -> void:
	# 字幕浮在画面下方（不居中遮挡棋盘）；容器本身近全透明，只承载文字与点击热区。
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 160
	panel.offset_right = -160
	panel.offset_bottom = -54
	panel.offset_top = -190
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(_on_panel_gui_input)
	add_child(panel)

	# 透明度极高：仅留极淡底色保证文字在亮场景上可读，无边框、无阴影。
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.02, 0.02, 0.18)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 14
	sb.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	# 不创建说话者名标签——原作第一章身份是谜、字幕无姓名标签。

	text_label = Label.new()
	text_label.name = "Text"
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_label.add_theme_font_size_override("font_size", 24)
	text_label.add_theme_color_override("font_color", C_TEXT)
	text_label.add_theme_color_override("font_shadow_color", C_TEXT_SHADOW)
	text_label.add_theme_constant_override("font_shadow_offset_x", 1)
	text_label.add_theme_constant_override("font_shadow_offset_y", 1)
	vbox.add_child(text_label)

	hint_label = Label.new()
	hint_label.name = "Hint"
	hint_label.text = "▸ 点击继续"
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_label.add_theme_font_size_override("font_size", 13)
	hint_label.add_theme_color_override("font_color", C_HINT)
	vbox.add_child(hint_label)

func _on_started(_id: String, _title: String) -> void:
	_set_visible(true)

func _on_line_began(_speaker: String, text: String, _index: int, _total: int) -> void:
	# _speaker 保留为元数据参数（原作第一章身份是谜，画面不显示姓名）
	text_label.text = text
	text_label.visible_characters = 0
	hint_label.text = "▸ 点击显示"

func _on_typing(_index: int, shown: int, total: int) -> void:
	text_label.visible_characters = shown
	if shown >= total:
		hint_label.text = "▸ 点击继续"

func _on_finished(_id: String, _act: String) -> void:
	_set_visible(false)

func _set_visible(v: bool) -> void:
	_visible = v
	panel.visible = v

## 鼠标点击字幕框任意处 → 请求推进（宿主未订阅时无副作用）。
func _on_panel_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance_requested.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not _visible:
		return
	if event is InputEventKey and event.pressed and (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER):
		advance_requested.emit()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance_requested.emit()
