extends Control
## 卡牌燃烧特效 —— 程序化模拟真实"烧牌"魔术，无外部素材、无 shader（保 Web/软件渲染兼容）。
##
## 视觉阶段（按进度 p 0→1，取自联网实证：一角点燃→burn across→冒烟→爆燃→焦黑碎片）：
##   ① 一角起火    ignite  ：起火角先亮起小火
##   ② 沿边蔓延    spread  ：燃烧前沿从起火角沿纸面铺开（网格按到起火角的距离延迟着火）
##   ③ 炭化变黑    （贯穿 spread/flare）：纸由暖亮渐变成炭黑
##   ④ 冒烟        （贯穿）：燃烧格上方升起灰烟
##   ⑤ 爆燃        flare   ：中段火焰整体骤亮、外扩光晕
##   ⑥ 焦黑碎片飘散 shatter：纸碎成焦黑小片，上扬后下落、旋转淡出
##
## 进度由 _process 推进（DURATION 秒）；也可 set_progress() 手动驱动，供 headless 自检与逐帧截图。

signal burn_finished()

const DURATION := 1.85          # 整段燃烧时长（秒）
const COLS := 8                 # 网格列数（像素风，格子不必太细）
const ROWS := 12
const CHAR_DURATION := 0.18     # 单格从起火到炭黑的进度跨度
const IGNITE_START := 0.10      # 起火格开始时刻
const SPREAD_SPAN := 0.50       # 火焰从起火角铺到最远角的进度跨度
const FLARE_CENTER := 0.50      # 爆燃峰值时刻
const FLARE_HALF := 0.09        # 爆燃窗口半宽
const CARD_BASE := Color("2a2f24")  # 纸牌底板：暗木绿，贴合开始界面木牌风格

var tex: Texture2D = null
var p: float = 0.0
var _t: float = 0.0
var _playing: bool = false
var _done: Callable = Callable()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false        # 烟往上飘、碎片外散需越过节点矩形
	visible = false

func start(p_texture: Texture2D, on_done: Callable = Callable()) -> void:
	tex = p_texture
	_done = on_done
	p = 0.0
	_t = 0.0
	_playing = true
	visible = true
	if tex != null:
		size = Vector2(tex.get_width(), tex.get_height())
	queue_redraw()

func set_progress(v: float) -> void:
	p = clampf(v, 0.0, 1.0)
	queue_redraw()

func get_progress() -> float:
	return p

func is_playing() -> bool:
	return _playing

## 供自检断言阶段划分。
func stage() -> String:
	if p <= 0.0: return "idle"
	if p < 0.18: return "ignite"
	if p < FLARE_CENTER - FLARE_HALF: return "spread"
	if p < 0.68: return "flare"
	if p < 1.0: return "shatter"
	return "done"

func _process(delta: float) -> void:
	_t += delta
	if not _playing:
		if visible:
			queue_redraw()       # 火苗/烟仍抖动
		return
	advance(delta)
	queue_redraw()

## 手动推进（供 headless 自检 / 逐帧截图）：返回是否已结束。
func advance(delta: float) -> bool:
	if not _playing:
		return true
	_t += delta
	p += delta / DURATION
	if p >= 1.0:
		p = 1.0
		_playing = false
		_finish()
		return true
	return false

func _finish() -> void:
	visible = false
	burn_finished.emit()
	if _done.is_valid():
		_done.call()

# ---------- 确定性工具（不用随机，海森帧稳定） ----------
func _hash01(n: int) -> float:
	var x := sin(float(n) * 127.1) * 43758.5453
	return x - floor(x)

## 起火角 = 左下角 (c=0, r=ROWS-1)。到起火角的归一化距离决定着火先后。
func _cell_burn_start(c: int, r: int) -> float:
	var dx := float(c) / float(COLS - 1)
	var dy := float(ROWS - 1 - r) / float(ROWS - 1)
	var dist := sqrt(dx * dx + dy * dy) / 1.41421356   # 左下 0，右上 1
	var jitter := (_hash01(c * 31 + r * 17) - 0.5) * 0.05
	return IGNITE_START + dist * SPREAD_SPAN + jitter

func _cell_shatter_start(c: int, r: int) -> float:
	return _cell_burn_start(c, r) + CHAR_DURATION + 0.02 + _hash01(c * 7 + r * 13) * 0.08

func _flare_amount() -> float:
	var d := absf(p - FLARE_CENTER)
	if d >= FLARE_HALF:
		return 0.0
	return 1.0 - d / FLARE_HALF

# ---------- 绘制 ----------
func _draw() -> void:
	if tex == null or p <= 0.0:
		return
	var tw := tex.get_width()
	var th := tex.get_height()
	var cw := float(tw) / float(COLS)
	var ch := float(th) / float(ROWS)
	var flare := _flare_amount()

	# 未烧/燃烧/炭黑/碎片：逐格按进度判定
	for r in range(ROWS):
		for c in range(COLS):
			var bs := _cell_burn_start(c, r)
			var cell_pos := Vector2(float(c) * cw, float(r) * ch)
			if p < bs:
				# 未烧：不透明纸牌底板 + 原符号贴图块（图标是透明 PNG，需底板才像"一张牌"）
				draw_rect(Rect2(cell_pos, Vector2(cw + 0.6, ch + 0.6)), CARD_BASE)
				draw_texture_rect_region(
					tex,
					Rect2(cell_pos, Vector2(cw + 0.6, ch + 0.6)),
					Rect2(float(c) * cw, float(r) * ch, cw, ch))
				continue

			var ss := _cell_shatter_start(c, r)
			if p >= ss:
				# 碎片飘散
				_draw_fragment(c, r, cell_pos, Vector2(cw, ch), ss)
				continue

			# 燃烧中：暖亮 → 炭黑
			var bp := clampf((p - bs) / CHAR_DURATION, 0.0, 1.0)
			var base := Color(1.0, 0.62, 0.16).lerp(Color(0.10, 0.07, 0.05), bp)
			draw_rect(Rect2(cell_pos, Vector2(cw + 0.6, ch + 0.6)), base)
			# 前沿火舌（未炭黑前）
			if bp < 0.92:
				_draw_flame(c, r, cell_pos, Vector2(cw, ch), 1.0 - bp, flare)

	# 爆燃光晕：牌中心外扩的暖光（爆燃时整张牌火势骤盛）
	if flare > 0.0:
		var glow := Vector2(tw * 0.5, th * 0.5)
		for i in range(7):
			draw_circle(glow, (10.0 + float(i) * 9.0) * (0.5 + flare),
				Color(1.0, 0.58, 0.18, 0.16 * flare))

	# 烟：正在燃烧的格子上方升起、随时间向右飘散
	for r in range(ROWS):
		for c in range(COLS):
			var bs := _cell_burn_start(c, r)
			if p < bs or p > bs + CHAR_DURATION + 0.12:
				continue
			var sp := p - bs
			var sy := float(r) * ch - sp * 78.0 - 5.0
			var sx := float(c) * cw + cw * 0.5 + sin(_t * 2.0 + float(c)) * 4.0 + sp * 70.0
			var a := 0.22 * (1.0 - clampf(sp / 0.34, 0.0, 1.0))
			if a > 0.002:
				draw_circle(Vector2(sx, sy), 3.0 + sp * 26.0, Color(0.60, 0.59, 0.56, a))

## 火舌：贴在格子上方的小火苗，随时间抖动；爆燃时更大更亮。
func _draw_flame(c: int, r: int, cell_pos: Vector2, cell_size: Vector2, intensity: float, flare: float) -> void:
	var cx := cell_pos.x + cell_size.x * 0.5
	var base_y := cell_pos.y + cell_size.y * 0.25
	var wob := sin(_t * 13.0 + float(c) * 1.7 + float(r)) * cell_size.x * 0.18
	var hgt := cell_size.y * (0.9 + flare * 1.3) * (0.7 + 0.3 * intensity)
	var tip := Vector2(cx + wob, base_y - hgt)
	var lft := Vector2(cx - cell_size.x * 0.5, base_y)
	var rgt := Vector2(cx + cell_size.x * 0.5, base_y)
	draw_colored_polygon(PackedVector2Array([lft, tip, rgt]),
		Color(1.0, 0.78 + 0.18 * flare, 0.30, 0.80 * intensity))
	# 内焰
	var inner := PackedVector2Array([
		Vector2(cx - cell_size.x * 0.22, base_y),
		Vector2(cx + wob * 0.5, base_y - hgt * 0.55),
		Vector2(cx + cell_size.x * 0.22, base_y),
	])
	draw_colored_polygon(inner, Color(1.0, 0.96, 0.70, 0.85 * intensity))

## 焦黑碎片：从原格位置起飞，上扬后受"重力"下落，旋转并淡出。
func _draw_fragment(c: int, r: int, cell_pos: Vector2, cell_size: Vector2, ss: float) -> void:
	var f := clampf((p - ss) / maxf(1.0 - ss, 0.001), 0.0, 1.0)
	var vx := (_hash01(float(c) * 3 + float(r) * 5) - 0.5) * 78.0
	var vy := -22.0 - _hash01(float(c) * 11 + float(r) * 7) * 42.0 + f * f * 130.0
	var off := Vector2(vx, vy) * f
	var rot := (_hash01(float(c) * 13 + float(r) * 19) - 0.5) * f * 4.5
	var a := 1.0 - f
	var center := cell_pos + off + cell_size * 0.5
	var hw := cell_size.x * 0.62
	var hh := cell_size.y * 0.62
	draw_set_transform(center, rot, Vector2.ONE)
	# 焦黑主体（提亮到能在暗背景上看见）+ 一点未熄的余烬红
	draw_colored_polygon(PackedVector2Array([
		Vector2(-hw, -hh), Vector2(hw, -hh * 0.6),
		Vector2(hw * 0.6, hh), Vector2(-hw * 0.8, hh * 0.7),
	]), Color(0.28, 0.20, 0.14, a))
	var ember := clampf(0.35 - f, 0.0, 0.35)
	if ember > 0.001:
		draw_circle(Vector2(-hw * 0.2, hh * 0.1), 1.6, Color(0.95, 0.42, 0.12, ember))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
