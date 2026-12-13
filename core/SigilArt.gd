class_name SigilArt
extends RefCounted
## 印记专属木刻图案系统 —— 45 条印记一一对应 SigilCatalog。
## 纯 2D：羊皮纸小圆牌 + 分类色墨线符号，统一语言、可辨识、无外部图片依赖。
## 卡面 / 场上 / 预告 / 幽灵卡共用；分类色让「攻/防/资源/负面…」一眼可分。

const INK := Color("241708")
const INK_SOFT := Color("4a3620")
const PAPER := Color("e7d9ae")
const PAPER_DK := Color("b9a273")

const ATK := Color("a3271e")
const DEF := Color("27677a")
const RES := Color("a8761c")
const TOKEN := Color("6b4a2a")
const DEBUFF := Color("5c2b60")
const POS := Color("2e6b3a")
const TRIGGER := Color("b55a1e")
const FINISH := Color("7a1e1e")

static var _meta: Dictionary = {}

static func _ensure_meta() -> void:
	if not _meta.is_empty():
		return
	for d in SigilCatalog.all_defs():
		var def: SigilDef = d
		_meta[def.id] = def.category

static func category_of(id: String) -> String:
	_ensure_meta()
	return String(_meta.get(id, ""))

static func color_for(id: String) -> Color:
	match category_of(id):
		"attack": return ATK
		"defense": return DEF
		"resource": return RES
		"token": return TOKEN
		"debuff": return DEBUFF
		"position": return POS
		"trigger": return TRIGGER
		"finish": return FINISH
		_: return INK_SOFT

## 绘制一枚印记图标。size 为直径（像素）。center 为中心点。
static func draw_icon(cv: CanvasItem, center: Vector2, size: float, id: String) -> void:
	_ensure_meta()
	var col := color_for(id)
	var r := size * 0.5
	# 木刻小圆牌：墨边 + 羊皮纸面 + 内圈
	cv.draw_circle(center, r, INK)
	cv.draw_circle(center, r - maxf(1.0, size * 0.045), PAPER)
	cv.draw_arc(center, r - maxf(2.0, size * 0.10), 0.0, TAU, 20, Color(PAPER_DK, 0.85), maxf(0.6, size * 0.035))
	_draw_symbol(cv, center, size * 0.74, id, col)

# ---------- 绘制原语（归一化坐标 -1..1）----------
static func _v(c: Vector2, s: float, x: float, y: float) -> Vector2:
	return c + Vector2(x, y) * (s * 0.5)

static func _seg(cv: CanvasItem, c: Vector2, s: float, x1: float, y1: float, x2: float, y2: float, col: Color, w: float = 1.7) -> void:
	cv.draw_line(_v(c, s, x1, y1), _v(c, s, x2, y2), col, maxf(1.0, w * s / 18.0))

static func _poly(cv: CanvasItem, c: Vector2, s: float, pts: Array, col: Color) -> void:
	var p := PackedVector2Array()
	for pt in pts:
		p.append(_v(c, s, float(pt[0]), float(pt[1])))
	cv.draw_colored_polygon(p, col)

static func _dot(cv: CanvasItem, c: Vector2, s: float, x: float, y: float, rad: float, col: Color) -> void:
	cv.draw_circle(_v(c, s, x, y), rad * s * 0.5, col)

static func _ring(cv: CanvasItem, c: Vector2, s: float, x: float, y: float, rad: float, col: Color, w: float = 1.5) -> void:
	cv.draw_arc(_v(c, s, x, y), rad * s * 0.5, 0.0, TAU, 18, col, maxf(1.0, w * s / 18.0))

static func _tri(cv: CanvasItem, c: Vector2, s: float, x: float, y: float, rad: float, col: Color) -> void:
	_poly(cv, c, s, [[x, y - rad], [x - rad * 0.8, y + rad * 0.7], [x + rad * 0.8, y + rad * 0.7]], col)

static func _flame(cv: CanvasItem, c: Vector2, s: float, x: float, y: float, rad: float, col: Color) -> void:
	_poly(cv, c, s, [[x, y - rad], [x - rad * 0.7, y], [x - rad * 0.3, y + rad * 0.7],
		[x + rad * 0.3, y + rad * 0.7], [x + rad * 0.7, y]], col)

static func _drop(cv: CanvasItem, c: Vector2, s: float, x: float, y: float, rad: float, col: Color) -> void:
	_dot(cv, c, s, x, y + rad * 0.25, rad * 0.72, col)
	_tri(cv, c, s, x, y - rad * 0.35, rad * 0.85, col)

static func _star(cv: CanvasItem, c: Vector2, s: float, x: float, y: float, rad: float, col: Color) -> void:
	var pts: Array = []
	for i in range(10):
		var a := -PI / 2.0 + float(i) * PI / 5.0
		var rr := rad if i % 2 == 0 else rad * 0.45
		pts.append([x + cos(a) * rr, y + sin(a) * rr])
	_poly(cv, c, s, pts, col)

static func _shield(cv: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	_poly(cv, c, s, [[-0.85, -0.75], [0.85, -0.75], [0.75, 0.3], [0, 0.95], [-0.75, 0.3]], col)

# ---------- 45 个印记图案 ----------
static func _draw_symbol(cv: CanvasItem, c: Vector2, s: float, id: String, col: Color) -> void:
	match id:
		# 攻击
		"adjacent_fire":
			_flame(cv, c, s, -0.42, 0.1, 0.65, col)
			_flame(cv, c, s, 0.42, -0.05, 0.75, col)
		"war_ardor":
			_seg(cv, c, s, -0.6, 0.8, 0.55, -0.75, col, 2.6)
			_seg(cv, c, s, 0.2, -0.8, 0.7, -0.8, col, 2.0)
			_star(cv, c, s, 0.62, -0.72, 0.4, col)
		"triple_strike":
			for i in range(3):
				var oy := -0.55 + float(i) * 0.55
				_seg(cv, c, s, -0.75, oy + 0.25, 0.7, oy - 0.25, col, 2.0)
		"gather_edge":
			_seg(cv, c, s, -0.7, 0.65, 0.35, -0.6, col, 3.0)
			_seg(cv, c, s, 0.1, 0.75, 0.62, 0.2, col, 1.8)
			_dot(cv, c, s, -0.72, 0.68, 0.35, col)
		"break_armor":
			_shield(cv, c, s, col)
			_seg(cv, c, s, -0.45, -0.6, 0.4, 0.7, PAPER, 2.2)
		# 防御
		"first_shell":
			_dot(cv, c, s, 0, 0, 1.4, col)
			_ring(cv, c, s, 0, 0, 0.9, PAPER, 1.6)
			_seg(cv, c, s, 0, 0, 0.55, -0.55, PAPER, 1.6)
		"hard_bone":
			_seg(cv, c, s, -0.7, -0.7, 0.7, 0.7, col, 3.2)
			_seg(cv, c, s, -0.7, 0.7, 0.7, -0.7, col, 3.2)
			for p in [[-0.78, -0.78], [-0.78, 0.78], [0.78, -0.78], [0.78, 0.78]]:
				_dot(cv, c, s, float(p[0]), float(p[1]), 0.45, col)
		"ember":
			_flame(cv, c, s, 0, -0.1, 0.8, col)
			_dot(cv, c, s, -0.6, 0.55, 0.3, INK_SOFT)
			_dot(cv, c, s, 0.6, 0.55, 0.3, INK_SOFT)
		"cast_iron":
			_poly(cv, c, s, [[-0.8, -0.5], [0.8, -0.5], [0.8, 0.55], [-0.8, 0.55]], col)
			_seg(cv, c, s, -0.8, 0.1, 0.8, 0.1, PAPER, 1.6)
			_seg(cv, c, s, 0, -0.5, 0, 0.55, PAPER, 1.6)
		"rot_immune":
			_shield(cv, c, s, col)
			_seg(cv, c, s, -0.7, 0.7, 0.7, -0.7, INK, 2.4)
		# 资源
		"blood_surge":
			_drop(cv, c, s, -0.4, -0.1, 0.6, col)
			_drop(cv, c, s, 0.42, 0.2, 0.6, col)
		"bone_shatter":
			_seg(cv, c, s, 0, 0, -0.7, -0.6, col, 2.6)
			_seg(cv, c, s, 0, 0, 0.7, -0.5, col, 2.6)
			_seg(cv, c, s, 0, 0, 0.1, 0.8, col, 2.6)
			_dot(cv, c, s, 0, 0, 0.45, col)
		"gather_energy":
			_poly(cv, c, s, [[0.1, -0.9], [-0.6, 0.05], [-0.05, 0.05], [-0.25, 0.9], [0.65, -0.1], [0.05, -0.1]], col)
		# 衍生
		"brood":
			_dot(cv, c, s, 0, 0.05, 1.3, col)
			_seg(cv, c, s, -0.45, -0.35, -0.1, 0.05, PAPER, 1.5)
			_seg(cv, c, s, -0.1, 0.05, -0.4, 0.4, PAPER, 1.5)
		"split":
			_poly(cv, c, s, [[-0.9, -0.7], [-0.15, -0.7], [-0.25, 0.7], [-0.9, 0.7]], col)
			_poly(cv, c, s, [[0.15, -0.7], [0.9, -0.7], [0.9, 0.7], [0.25, 0.7]], col)
		"legacy":
			_dot(cv, c, s, 0, 0.15, 1.0, col)
			_seg(cv, c, s, -0.25, -0.5, -0.55, -0.85, col, 1.6)
			_seg(cv, c, s, 0.25, -0.5, 0.55, -0.85, col, 1.6)
		"swarm":
			for p in [[-0.5, -0.35], [0.5, -0.35], [0, 0.5]]:
				_dot(cv, c, s, float(p[0]), float(p[1]), 0.55, col)
		"partner":
			_ring(cv, c, s, -0.42, 0, 0.62, col, 2.0)
			_ring(cv, c, s, 0.42, 0, 0.62, col, 2.0)
			_seg(cv, c, s, -0.2, 0, 0.2, 0, col, 2.0)
		# 负面
		"intimidate":
			for x in [-0.5, 0, 0.5]:
				_seg(cv, c, s, x, -0.7, x, 0.45, col, 2.0)
				_tri(cv, c, s, x, 0.7, 0.3, col)
		"freeze":
			for i in range(3):
				var a := float(i) * PI / 3.0
				var dx := cos(a) * 0.85
				var dy := sin(a) * 0.85
				_seg(cv, c, s, -dx, -dy, dx, dy, col, 1.8)
		"wear":
			_poly(cv, c, s, [[-0.65, -0.85], [0.65, -0.85], [0, -0.1]], col)
			_poly(cv, c, s, [[-0.65, 0.85], [0.65, 0.85], [0, 0.1]], col)
			_seg(cv, c, s, -0.25, 0.7, 0.25, 0.7, PAPER, 1.4)
		"bind":
			_ring(cv, c, s, -0.4, 0, 0.6, col, 2.2)
			_ring(cv, c, s, 0.4, 0, 0.6, col, 2.2)
		"sharpen":
			_seg(cv, c, s, -0.7, -0.8, 0.1, 0.05, col, 2.8)
			_seg(cv, c, s, 0.25, 0.25, 0.75, 0.8, col, 2.8)
			_dot(cv, c, s, 0.17, 0.15, 0.25, col)
		"black_plague":
			_dot(cv, c, s, 0, -0.05, 1.2, col)
			_dot(cv, c, s, -0.35, -0.15, 0.3, PAPER)
			_dot(cv, c, s, 0.35, -0.15, 0.3, PAPER)
			_seg(cv, c, s, -0.3, 0.45, 0.3, 0.45, PAPER, 1.4)
		"invalid":
			_ring(cv, c, s, 0, 0, 0.85, col, 2.4)
			_seg(cv, c, s, -0.65, 0.65, 0.65, -0.65, col, 2.4)
		"corrosion":
			_poly(cv, c, s, [[-0.3, -0.85], [0.3, -0.85], [0.15, -0.15], [-0.15, -0.15]], col)
			_drop(cv, c, s, 0, 0.5, 0.6, col)
		"hunger":
			_ring(cv, c, s, 0, 0, 0.85, col, 2.0)
			for i in range(4):
				var a := -PI / 2.0 + float(i) * PI / 2.0 + 0.39
				_seg(cv, c, s, cos(a) * 0.5, sin(a) * 0.5, cos(a) * 0.85, sin(a) * 0.85, col, 1.6)
		# v0.93 沙尘暴特有：飞扬的尘粒 + 向下沉积的横线。
		"dust":
			for p in [[-0.6, -0.55, 0.16], [-0.15, -0.75, 0.12], [0.45, -0.5, 0.18],
					[0.7, -0.1, 0.12], [-0.5, 0.05, 0.14], [0.15, -0.2, 0.1]]:
				_dot(cv, c, s, float(p[0]), float(p[1]), float(p[2]), col)
			_seg(cv, c, s, -0.75, 0.55, 0.75, 0.55, col, 1.8)
			_seg(cv, c, s, -0.5, 0.78, 0.5, 0.78, col, 1.6)
		# v0.96 雨天气专属：六角雪花（中心 + 六条辐条 + 尖上小分枝）。
		"cold":
			_dot(cv, c, s, 0, 0, 0.1, col)
			for k in range(6):
				var a: float = TAU * float(k) / 6.0
				var ex: float = cos(a) * 0.82
				var ey: float = sin(a) * 0.82
				_seg(cv, c, s, 0, 0, ex, ey, col, 1.7)
				# 辐条 2/3 处一对斜分枝
				var bx: float = cos(a) * 0.55
				var by: float = sin(a) * 0.55
				var ba: float = a + 0.6
				_seg(cv, c, s, bx, by, bx + cos(ba) * 0.28, by + sin(ba) * 0.28, col, 1.4)
				ba = a - 0.6
				_seg(cv, c, s, bx, by, bx + cos(ba) * 0.28, by + sin(ba) * 0.28, col, 1.4)
		# 位移
		"skirmish":
			_seg(cv, c, s, -0.75, 0.55, -0.1, 0.1, col, 2.0)
			_seg(cv, c, s, -0.1, 0.1, 0.35, -0.2, col, 2.0)
			_seg(cv, c, s, 0.35, -0.2, 0.75, -0.65, col, 2.0)
			_tri(cv, c, s, 0.78, -0.7, 0.3, col)
		"fly":
			_poly(cv, c, s, [[0, 0.1], [-0.9, -0.55], [-0.65, 0.35], [0, 0.65]], col)
			_poly(cv, c, s, [[0, 0.1], [0.9, -0.55], [0.65, 0.35], [0, 0.65]], col)
		"dive":
			_seg(cv, c, s, 0, -0.8, 0, 0.55, col, 2.8)
			_tri(cv, c, s, 0, 0.75, 0.35, col)
		"leap":
			_seg(cv, c, s, -0.8, 0.6, -0.2, -0.2, col, 2.0)
			_seg(cv, c, s, -0.2, -0.2, 0.3, -0.35, col, 2.0)
			_seg(cv, c, s, 0.3, -0.35, 0.8, 0.6, col, 2.0)
			_dot(cv, c, s, -0.8, 0.6, 0.3, col)
		"pierce":
			_shield(cv, c, s, col)
			_seg(cv, c, s, -0.9, 0.75, 0.75, -0.7, PAPER, 2.4)
			_tri(cv, c, s, 0.78, -0.72, 0.3, PAPER)
		# 触发
		"detonate":
			_dot(cv, c, s, 0, 0, 0.7, col)
			for i in range(8):
				var a := float(i) * PI / 4.0
				_seg(cv, c, s, cos(a) * 0.5, sin(a) * 0.5, cos(a) * 0.95, sin(a) * 0.95, col, 1.8)
		"echo":
			_ring(cv, c, s, 0, 0, 0.35, col, 1.8)
			_ring(cv, c, s, 0, 0, 0.7, col, 1.8)
			_ring(cv, c, s, 0, 0, 1.0, col, 1.8)
		"funeral_glow":
			_flame(cv, c, s, 0, -0.35, 0.6, col)
			_seg(cv, c, s, -0.4, 0.25, 0.4, 0.25, col, 2.0)
			_seg(cv, c, s, 0, 0.25, 0, 0.8, col, 2.0)
		"chain_death":
			_ring(cv, c, s, -0.55, -0.15, 0.5, col, 2.0)
			_ring(cv, c, s, 0.15, -0.15, 0.5, col, 2.0)
			_ring(cv, c, s, 0.8, 0.45, 0.5, col, 2.0)
		"metamorph":
			_poly(cv, c, s, [[0, 0], [-0.85, -0.6], [-0.4, 0.35], [0, 0.55]], col)
			_poly(cv, c, s, [[0, 0], [0.85, -0.6], [0.4, 0.35], [0, 0.55]], col)
			_seg(cv, c, s, 0, -0.6, 0, 0.5, INK, 1.4)
		"gift_box":
			_poly(cv, c, s, [[-0.7, -0.35], [0.7, -0.35], [0.7, 0.7], [-0.7, 0.7]], col)
			_seg(cv, c, s, 0, -0.35, 0, 0.7, PAPER, 2.0)
			_seg(cv, c, s, -0.7, 0.1, 0.7, 0.1, PAPER, 2.0)
			_ring(cv, c, s, -0.2, -0.5, 0.22, col, 1.8)
			_ring(cv, c, s, 0.2, -0.5, 0.22, col, 1.8)
		# 终结
		"fatal":
			_ring(cv, c, s, 0, 0, 0.85, col, 2.2)
			_seg(cv, c, s, -0.95, 0, 0.95, 0, col, 1.8)
			_seg(cv, c, s, 0, -0.95, 0, 0.95, col, 1.8)
			_dot(cv, c, s, 0, 0, 0.35, col)
		"drain":
			_seg(cv, c, s, -0.7, -0.5, 0.2, -0.1, col, 2.0)
			_seg(cv, c, s, 0.2, -0.1, -0.3, 0.3, col, 2.0)
			_seg(cv, c, s, -0.3, 0.3, 0.6, 0.6, col, 2.0)
			_tri(cv, c, s, 0.65, 0.62, 0.3, col)
		"sweep":
			for y in [-0.45, 0, 0.45]:
				_seg(cv, c, s, -0.8, y, 0.65, y, col, 2.0)
				_tri(cv, c, s, 0.72, y, 0.24, col)
		"last_candle":
			_poly(cv, c, s, [[-0.25, 0.15], [0.25, 0.15], [0.25, 0.75], [-0.25, 0.75]], col)
			_flame(cv, c, s, 0, -0.4, 0.55, col)
			_seg(cv, c, s, -0.45, 0.8, 0.45, 0.8, col, 2.0)
		"innate":
			_star(cv, c, s, 0, 0, 0.95, col)
		"consume":
			_ring(cv, c, s, 0, 0, 0.8, col, 2.0)
			_tri(cv, c, s, 0.85, -0.3, 0.32, col)
			_seg(cv, c, s, -0.1, -0.85, 0.5, -0.65, col, 2.0)
		# v0.86 新增：三血献祭=三滴血；不死之虫=循环箭头（回手）
		"worthy_sacrifice":
			for dx in [-0.42, 0.0, 0.42]:
				_poly(cv, c + Vector2(dx * s, 0.0), s, [[0.0, -0.7], [0.28, 0.15], [-0.28, 0.15]], col)
			_seg(cv, c, s, -0.7, 0.55, 0.7, 0.55, col, 1.8)
		"unkillable":
			_ring(cv, c, s, 0, 0, 0.7, col, 2.2)
			_tri(cv, c, s, 0.62, -0.45, 0.3, col)
			_poly(cv, c, s, [[-0.18, -0.34], [0.18, -0.34], [0.0, 0.34]], col)  # 虫身
			_seg(cv, c, s, -0.3, -0.42, 0.3, -0.42, col, 1.6)
		# v0.90：高跳=向上撑起的挡箭弧（挡飞行）；钢夹=两片夹齿+中轴
		"mightyleap":
			_seg(cv, c, s, -0.85, 0.6, -0.35, -0.1, col, 2.4)
			_seg(cv, c, s, -0.35, -0.1, 0.0, -0.8, col, 2.4)
			_seg(cv, c, s, 0.0, -0.8, 0.35, -0.1, col, 2.4)
			_seg(cv, c, s, 0.35, -0.1, 0.85, 0.6, col, 2.4)
			_seg(cv, c, s, -0.7, 0.62, 0.7, 0.62, col, 3.2)  # 挡线
		"steel_trap":
			_seg(cv, c, s, -0.8, -0.55, -0.15, 0.15, col, 2.6)
			_seg(cv, c, s, 0.8, -0.55, 0.15, 0.15, col, 2.6)
			_seg(cv, c, s, -0.15, 0.15, 0.15, 0.15, col, 3.0)
			for dx in [-0.6, -0.35, 0.35, 0.6]:
				_tri(cv, c, s, dx, 0.15, 0.22, col)
			_dot(cv, c, s, 0, -0.55, 0.28, col)
		# v0.92：脆骨=断裂的骨头化作骨堆；哨兵=对位飞来的箭矢
		"brittle":
			_seg(cv, c, s, -0.7, -0.7, 0.55, 0.25, col, 3.0)   # 长骨
			_dot(cv, c, s, -0.7, -0.7, 0.22, col)
			_dot(cv, c, s, 0.55, 0.25, 0.22, col)
			for dx in [-0.5, 0.0, 0.5]:
				_seg(cv, c, s, dx, 0.55, dx + 0.15, 0.82, col, 2.0)  # 坠落骨片
			_dot(cv, c, s, -0.55, 0.78, 0.18, col)
			_dot(cv, c, s, 0.65, 0.78, 0.18, col)
		"sentry":
			_ring(cv, c, s, 0, 0.05, 0.75, col, 2.4)             # 警戒圆
			_dot(cv, c, s, 0, 0.05, 0.3, col)                    # 瞳
			_seg(cv, c, s, -0.85, -0.6, 0.75, 0.35, col, 2.4)    # 箭杆
			_tri(cv, c, s, 0.78, 0.37, 0.3, col)                 # 箭头
			_seg(cv, c, s, -0.85, -0.6, -0.55, -0.2, col, 2.0)   # 尾羽
		# v0.94：厌恶=弹开的攻击箭头（敌方造物无法主动攻击）；残留进程=骷髅旁新生方块进程
		"repulsive":
			_poly(cv, c, s, [[-0.1, -0.85], [0.75, -0.4], [0.75, 0.3], [-0.1, 0.85], [-0.55, 0.0]], col)  # 盾
			_seg(cv, c, s, -0.85, 0.75, -0.25, 0.2, col, 2.6)    # 来箭
			_tri(cv, c, s, -0.25, 0.2, 0.28, col)
			_seg(cv, c, s, 0.2, -0.5, 0.6, -0.5, col, 2.0)      # 弹开裂纹
			_seg(cv, c, s, 0.35, -0.7, 0.45, -0.3, col, 2.0)
		"zombie_spawn":
			_dot(cv, c, s, -0.32, -0.2, 0.30, col)               # 骷髅头
			_seg(cv, c, s, -0.5, 0.1, -0.14, 0.1, col, 2.2)
			_poly(cv, c, s, [[0.15, -0.45], [0.78, -0.45], [0.78, 0.5], [0.15, 0.5]], col)  # D进程方块
			_seg(cv, c, s, 0.15, -0.05, 0.78, -0.05, col, 1.6)
			_seg(cv, c, s, -0.05, 0.75, 0.5, 0.75, col, 1.6)    # 地面
		# v0.130 审判双专属：仁慈=心+洒落恩泽；审判=倾斜天平+落刃
		"mercy":
			_poly(cv, c, s, [[0, 0.55], [-0.62, -0.05], [-0.38, -0.5], [0, -0.22],
				[0.38, -0.5], [0.62, -0.05]], col)                # 心形
			for dx in [-0.7, -0.35, 0.35, 0.7]:
				_seg(cv, c, s, dx, -0.72, dx, -0.95, col, 1.8)    # 天降恩泽线
			_dot(cv, c, s, 0, 0.05, 0.12, col)
		"judgement":
			_seg(cv, c, s, -0.8, -0.35, 0.8, 0.15, col, 2.2)     # 倾斜横梁
			_seg(cv, c, s, 0, -0.25, 0, 0.7, col, 2.4)           # 立柱
			_seg(cv, c, s, -0.4, 0.75, 0.4, 0.75, col, 2.2)      # 底座
			_seg(cv, c, s, -0.7, -0.35, -0.7, 0.0, col, 1.6)     # 左盘吊线
			_seg(cv, c, s, -0.95, 0.0, -0.45, 0.0, col, 1.8)
			_seg(cv, c, s, 0.7, -0.21, 0.7, 0.25, col, 1.6)      # 右盘吊线
			_seg(cv, c, s, 0.45, 0.25, 0.95, 0.25, col, 1.8)
			_tri(cv, c, s, 0.0, -0.95, 0.28, col)                # 上方落刃
		_:
			_star(cv, c, s, 0, 0, 0.7, INK_SOFT)
