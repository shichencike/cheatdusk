extends Control
## 程序化小火苗 —— 拖拽图标离开原位时贴在图标顶部跳动的小火。
## 无外部素材：用 _draw 画三层火舌（外橙红 / 中橙黄 / 内核亮黄），_process 抖动重绘。
## 纯色块 + Nearest 过滤，与像素风一致；mouse_filter 忽略，不拦截拖拽点击。

var _t: float = 0.0
var _active: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func set_active(on: bool) -> void:
	_active = on
	visible = on
	if on:
		_t = 0.0
		queue_redraw()

func _process(delta: float) -> void:
	if not _active:
		return
	_t += delta
	queue_redraw()

func _draw() -> void:
	if not _active:
		return
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	var cx := w * 0.5
	var flick := sin(_t * 15.0) * 0.10 + sin(_t * 23.0) * 0.05
	var tip_y := h * (0.16 + flick)
	# 外焰（橙红）
	var outer := PackedVector2Array([
		Vector2(cx - w * 0.44, h),
		Vector2(cx - w * 0.30, h * 0.58),
		Vector2(cx, tip_y),
		Vector2(cx + w * 0.30, h * 0.58),
		Vector2(cx + w * 0.44, h),
	])
	draw_colored_polygon(outer, Color(1.0, 0.40, 0.06, 0.80))
	# 中焰（橙黄）
	var sway := sin(_t * 11.0) * w * 0.06
	var mid := PackedVector2Array([
		Vector2(cx - w * 0.25, h),
		Vector2(cx - w * 0.17, h * 0.62),
		Vector2(cx + sway, tip_y + h * 0.16),
		Vector2(cx + w * 0.17, h * 0.62),
		Vector2(cx + w * 0.25, h),
	])
	draw_colored_polygon(mid, Color(1.0, 0.72, 0.18, 0.95))
	# 内核（亮黄）
	var inner_tip := tip_y + h * 0.34
	var inner := PackedVector2Array([
		Vector2(cx - w * 0.10, h),
		Vector2(cx + sway * 0.4, inner_tip),
		Vector2(cx + w * 0.10, h),
	])
	draw_colored_polygon(inner, Color(1.0, 0.96, 0.62, 1.0))
