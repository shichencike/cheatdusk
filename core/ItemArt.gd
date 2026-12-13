class_name ItemArt
extends RefCounted
## v0.128 道具木刻图标绘制 —— 与 SigilArt 同源的程序化线描体系。
## 让商人货架/背包客图纸卡上的道具拥有真正可辨识的物件图形，取代 v0.127 的
## 「色块 + 单个大字」占位画法（用户批评"像 AI 粗制滥造"）。纯 2D，无外部素材依赖，
## 同 SigilArt 一样用归一化坐标驱动，确定性、每帧一致。
##
## draw_icon(cv, center, size, item_id, mono, tint):
##   mono=false → 木刻配色（羊皮纸卡面用）；mono=true → 全部用 tint 单色（全息图纸用）。

const INK := Color("241708")
const WOOD := Color("8a5a2a")
const WOOD_HI := Color("b98a4a")
const METAL := Color("79838a")
const METAL_HI := Color("c9d0d4")
const CLAY := Color("b85a38")
const CLAY_HI := Color("d98a66")
const GOLD := Color("d8a848")
const BONE := Color("e7d9ae")
const GLASS := Color("9fd0d8")

## 统一入口。size 为图标直径（像素），center 为中心点。
static func draw_icon(cv: CanvasItem, center: Vector2, size: float, item_id: String,
		mono: bool = false, tint: Color = INK) -> void:
	var wood := WOOD if not mono else tint
	var wood_hi := WOOD_HI if not mono else tint
	var metal := METAL if not mono else tint
	var metal_hi := METAL_HI if not mono else tint
	var clay := CLAY if not mono else tint
	var clay_hi := CLAY_HI if not mono else tint
	var gold := GOLD if not mono else tint
	var bone := BONE if not mono else tint
	var glass := GLASS if not mono else tint
	var ink := INK if not mono else tint
	match item_id:
		"hammer": _hammer(cv, center, size, wood, wood_hi, metal, metal_hi, ink)
		"bank": _bank(cv, center, size, clay, clay_hi, bone, ink)
		"scissors": _scissors(cv, center, size, metal, metal_hi, ink)
		"hourglass": _hourglass(cv, center, size, wood, gold, glass, ink)
		"mirror": _mirror(cv, center, size, gold, glass, wood, ink)
		_: _star(cv, center, size, ink)

# ---------- 绘制原语（归一化 -1..1）----------
static func _v(c: Vector2, s: float, x: float, y: float) -> Vector2:
	return c + Vector2(x, y) * (s * 0.5)

static func _seg(cv: CanvasItem, c: Vector2, s: float, x1: float, y1: float,
		x2: float, y2: float, col: Color, w: float = 2.0) -> void:
	cv.draw_line(_v(c, s, x1, y1), _v(c, s, x2, y2), col, maxf(1.0, w * s / 22.0))

static func _poly(cv: CanvasItem, c: Vector2, s: float, pts: Array, col: Color) -> void:
	var p := PackedVector2Array()
	for pt in pts:
		p.append(_v(c, s, float(pt[0]), float(pt[1])))
	cv.draw_colored_polygon(p, col)

static func _poly_line(cv: CanvasItem, c: Vector2, s: float, pts: Array, col: Color, w: float = 1.4) -> void:
	var p := PackedVector2Array()
	for pt in pts:
		p.append(_v(c, s, float(pt[0]), float(pt[1])))
	cv.draw_polyline(p, col, maxf(1.0, w * s / 22.0))

static func _dot(cv: CanvasItem, c: Vector2, s: float, x: float, y: float, rad: float, col: Color) -> void:
	cv.draw_circle(_v(c, s, x, y), rad * s * 0.5, col)

static func _ring(cv: CanvasItem, c: Vector2, s: float, x: float, y: float, rad: float, col: Color, w: float = 1.8) -> void:
	cv.draw_arc(_v(c, s, x, y), rad * s * 0.5, 0.0, TAU, 20, col, maxf(1.0, w * s / 22.0))

static func _star(cv: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	var pts: Array = []
	for i in range(10):
		var a := -PI / 2.0 + float(i) * PI / 5.0
		var rr := 0.7 if i % 2 == 0 else 0.3
		pts.append([cos(a) * rr, sin(a) * rr])
	_poly(cv, c, s, pts, col)

# ---------- 五件道具 ----------
static func _hammer(cv: CanvasItem, c: Vector2, s: float, wood: Color, wood_hi: Color,
		metal: Color, metal_hi: Color, ink: Color) -> void:
	# 木柄（斜向右上）
	_seg(cv, c, s, -0.58, 0.80, 0.30, -0.26, ink, 6.0)
	_seg(cv, c, s, -0.58, 0.80, 0.30, -0.26, wood, 4.2)
	_seg(cv, c, s, -0.52, 0.70, 0.24, -0.20, wood_hi, 1.0)
	# 锤头（斜矩形块，垂直于柄）
	var head := [[0.02, -0.62], [0.62, -0.20], [0.80, -0.46], [0.20, -0.88]]
	_poly(cv, c, s, head, ink)
	var head_in := [[0.08, -0.63], [0.59, -0.26], [0.72, -0.45], [0.21, -0.82]]
	_poly(cv, c, s, head_in, metal)
	_seg(cv, c, s, 0.14, -0.68, 0.62, -0.34, metal_hi, 1.0)
	# 柄尾铆钉
	_dot(cv, c, s, -0.54, 0.76, 0.10, ink)

static func _bank(cv: CanvasItem, c: Vector2, s: float, clay: Color, clay_hi: Color,
		bone: Color, ink: Color) -> void:
	# 陶罐身（椭圆近似）
	var body: Array = []
	for i in range(12):
		var a := TAU * float(i) / 12.0
		body.append([cos(a) * 0.66, 0.10 + sin(a) * 0.60])
	_poly(cv, c, s, body, ink)
	var body_in: Array = []
	for i in range(12):
		var a := TAU * float(i) / 12.0
		body_in.append([cos(a) * 0.58, 0.10 + sin(a) * 0.53])
	_poly(cv, c, s, body_in, clay)
	# 罐口 + 投币缝
	_poly(cv, c, s, [[-0.26, -0.50], [0.26, -0.50], [0.20, -0.68], [-0.20, -0.68]], ink)
	_poly(cv, c, s, [[-0.21, -0.53], [0.21, -0.53], [0.17, -0.65], [-0.17, -0.65]], clay_hi)
	_seg(cv, c, s, -0.12, -0.59, 0.12, -0.59, ink, 1.6)
	# 罐身骨头纹（存钱=骨）
	_seg(cv, c, s, -0.30, 0.18, 0.30, 0.02, bone, 3.0)
	_dot(cv, c, s, -0.32, 0.19, 0.16, bone)
	_dot(cv, c, s, -0.26, 0.12, 0.13, bone)
	_dot(cv, c, s, 0.32, 0.01, 0.16, bone)
	_dot(cv, c, s, 0.26, 0.08, 0.13, bone)

static func _scissors(cv: CanvasItem, c: Vector2, s: float, metal: Color, metal_hi: Color, ink: Color) -> void:
	# 两片交叉刀刃（上尖）
	_poly(cv, c, s, [[-0.30, 0.26], [0.04, -0.86], [0.20, -0.76], [-0.08, 0.32]], ink)
	_poly(cv, c, s, [[0.30, 0.26], [-0.04, -0.86], [-0.20, -0.76], [0.08, 0.32]], ink)
	_poly_line(cv, c, s, [[-0.24, 0.18], [0.06, -0.78]], metal_hi, 1.0)
	_poly_line(cv, c, s, [[0.24, 0.18], [-0.06, -0.78]], metal_hi, 1.0)
	# 指环（下方两环）
	_ring(cv, c, s, -0.34, 0.56, 0.30, ink, 3.0)
	_ring(cv, c, s, 0.34, 0.56, 0.30, ink, 3.0)
	_ring(cv, c, s, -0.34, 0.56, 0.30, metal, 1.6)
	_ring(cv, c, s, 0.34, 0.56, 0.30, metal, 1.6)
	# 中心铆钉
	_dot(cv, c, s, 0.0, 0.06, 0.14, ink)
	_dot(cv, c, s, 0.0, 0.06, 0.08, metal_hi)

static func _hourglass(cv: CanvasItem, c: Vector2, s: float, wood: Color, sand: Color,
		glass: Color, ink: Color) -> void:
	# 上下木夹板
	_poly(cv, c, s, [[-0.72, -0.84], [0.72, -0.84], [0.72, -0.68], [-0.72, -0.68]], wood)
	_poly(cv, c, s, [[-0.72, 0.68], [0.72, 0.68], [0.72, 0.84], [-0.72, 0.84]], wood)
	_poly_line(cv, c, s, [[-0.72, -0.84], [0.72, -0.84]], ink, 1.4)
	_poly_line(cv, c, s, [[-0.72, 0.84], [0.72, 0.84]], ink, 1.4)
	# 玻璃双锥
	_poly_line(cv, c, s, [[-0.52, -0.68], [0.52, -0.68], [0.0, 0.0], [-0.52, -0.68]], glass, 2.0)
	_poly_line(cv, c, s, [[-0.52, 0.68], [0.52, 0.68], [0.0, 0.0], [-0.52, 0.68]], glass, 2.0)
	# 沙：上锥残沙 + 落沙线 + 下锥堆
	_poly(cv, c, s, [[-0.34, -0.62], [0.34, -0.62], [0.0, -0.18]], sand)
	_seg(cv, c, s, 0.0, -0.10, 0.0, 0.42, sand, 1.6)
	_poly(cv, c, s, [[-0.36, 0.60], [0.36, 0.60], [0.0, 0.22]], sand)

static func _mirror(cv: CanvasItem, c: Vector2, s: float, gold: Color, glass: Color,
		wood: Color, ink: Color) -> void:
	# 镜框 / 镜面（椭圆用多边形近似，避免 draw_ellipse API 版本差异）
	_ellipse(cv, c, s, 0.0, -0.20, 0.56, 0.66, ink)
	_ellipse(cv, c, s, 0.0, -0.20, 0.48, 0.58, gold)
	_ellipse(cv, c, s, 0.0, -0.20, 0.40, 0.50, glass)
	# 高光斜线
	_seg(cv, c, s, -0.18, -0.48, 0.10, 0.02, Color(1, 1, 1, 0.7), 1.4)
	# 手柄
	_seg(cv, c, s, 0.22, 0.30, 0.58, 0.86, ink, 6.0)
	_seg(cv, c, s, 0.22, 0.30, 0.58, 0.86, wood, 4.0)

static func _ellipse(cv: CanvasItem, c: Vector2, s: float, x: float, y: float,
		rx: float, ry: float, col: Color) -> void:
	var pts: Array = []
	for i in range(20):
		var a := TAU * float(i) / 20.0
		pts.append([x + cos(a) * rx, y + sin(a) * ry])
	_poly(cv, c, s, pts, col)
