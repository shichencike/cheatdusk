class_name UIFactory
extends RefCounted
## 界面通用构件（v0.72 视觉升级）—— 内部改用 VisualTheme/TextureForge 的
## 暗木 + 烛金 + 羊皮纸材质，所有 API 签名保持不变，调用方无需改动。
## 只做视觉构造，不含业务逻辑。

const VT := preload("res://core/VisualTheme.gd")
const TF := preload("res://core/TextureForge.gd")

# 兼容旧常量引用（部分界面直接读 UIFactory.C_GREEN 等）
const C_GREEN := Color("d9a441")
const C_GREEN_HI := Color("f2cf7a")
const C_BORDER := Color("8a6c34")
const C_BORDER_HI := Color("d9a441")
const C_PANEL := Color("2e2418")
const C_PANEL_IN := Color("463524")
const C_TEXT := Color("e8dfc8")
const C_TEXT_DIM := Color("a99b7d")

## 全屏暗色半透明底 + 居中木纹面板。返回面板内容容器（VBoxContainer）。
static func make_panel_layer(host: Control) -> VBoxContainer:
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.03, 0.02, 0.86)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	host.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(center)

	var panel_box := PanelContainer.new()
	panel_box.name = "PanelBox"
	center.add_child(panel_box)
	# 木纹面板底 + 金边 + 阴影
	var wood_tex: Texture2D = TF.wood(512, 512, 7)
	var sb := StyleBoxTexture.new()
	sb.texture = wood_tex
	sb.content_margin_left = 32
	sb.content_margin_right = 32
	sb.content_margin_top = 26
	sb.content_margin_bottom = 26
	sb.modulate_color = Color("b8aa8c")  # 压暗木纹，突出文字
	panel_box.add_theme_stylebox_override("panel", sb)

	var panel := VBoxContainer.new()
	panel.name = "Panel"
	panel.add_theme_constant_override("separation", 16)
	panel.custom_minimum_size = Vector2(560, 0)
	panel_box.add_child(panel)
	return panel

static func title(text: String, size: int = 30) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", VT.font(size))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", VT.GOLD_HI)
	l.add_theme_color_override("font_outline_color", VT.INK)
	l.add_theme_constant_override("outline_size", 3)
	return l

static func body_text(text: String, dim: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(480, 0)
	l.add_theme_font_override("font", VT.font(VT.F_BODY))
	l.add_theme_font_size_override("font_size", VT.F_BODY)
	l.add_theme_color_override("font_color", VT.TEXT_DIM if dim else VT.TEXT)
	return l

static func button(text: String) -> Button:
	return VT.button(text)

## 一组互斥选项按钮：返回 (容器, 按钮字典 value->Button)。
static func choice_group(values: Array, labels: Dictionary, default_value: String) -> Array:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	var buttons := {}
	for v in values:
		var b := button(String(labels.get(v, v)))
		b.custom_minimum_size = Vector2(150, 46)
		b.set_meta("value", v)
		row.add_child(b)
		buttons[String(v)] = b
	return [row, buttons]

static func mark_selected(buttons: Dictionary, value: String) -> void:
	for k in buttons.keys():
		var b: Button = buttons[k]
		if k == value:
			b.add_theme_stylebox_override("normal", _selected_style())
			b.add_theme_color_override("font_color", VT.GOLD_HI)
		else:
			b.add_theme_stylebox_override("normal", _normal_style())
			b.add_theme_color_override("font_color", VT.GOLD)

static func _selected_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("5a4520")
	sb.border_color = VT.GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	return sb

static func _normal_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = VT.WOOD
	sb.border_color = VT.GOLD_DIM
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	return sb
