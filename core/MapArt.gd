class_name MapArt
extends RefCounted
## 地图木刻图形系统（纯 2D）—— 对照 js-handmade-v0.64 的 showMap 视觉：
## 羊皮纸底 + 章节主题色 + 松树散布 + 贝塞尔虚线路径 + 木刻节点图标 + 立体小兵棋子。
## 全部用 CanvasItem 的 draw_* 绘制，无 SVG/3D 依赖，可在 Web 单线程跑。

const INK := Color("241708")
const PAPER := Color("c9b184")       # 第一章雾沼：淡黄绿羊皮纸
const PAPER_EDGE := Color("7a5c32")
const TREE_LEAF := Color("33422a")
const TREE_TRUNK := Color("4a3520")
const TREE_SHADOW := Color(0, 0, 0, 0.28)
const ICO_BG := Color("e9d7ab")
const ICO_INK := Color("241708")

## v0.151 公共领域素材图标（Lorc / game-icons.net，CC BY 3.0，游戏内署名）。
## 6 类：battle/merchant/campfire/elite/unknown/boss；缓存 Texture2D，避免重复 load。
static var _icon_tex: Dictionary = {}
static func node_texture(ico: String) -> Texture2D:
	if _icon_tex.has(ico):
		return _icon_tex[ico] as Texture2D
	var path := "res://data/icons/map_%s.png" % ico
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_icon_tex[ico] = tex
	return tex

## 把节点类型映射到 6 类素材图标键。
static func node_icon_key(t: String) -> String:
	match t:
		"battle", "plague", "war": return "battle"
		"merchant": return "merchant"
		"campfire", "steam_room", "graveyard": return "campfire"
		"elite": return "elite"
		"event", "lightning", "magic_circle", "packrat", "start": return "unknown"
		"boss", "death", "famine", "final_boss": return "boss"
		_: return "unknown"

## 章节主题（第 1 章雾沼淡黄绿 / 第 2 章密林灰白枯木；v0.137 起启用前两章）
const THEMES := {
	"plague": {"paper": Color("a9ae82"), "leaf": Color("33421f")},
	"death": {"paper": Color("c2c0b6"), "leaf": Color("3b3a35")},
	"famine": {"paper": Color("c9b487"), "leaf": Color("55431f")},
	"war": {"paper": Color("bf9f83"), "leaf": Color("4a2c22")},
	"dusk": {"paper": Color("b39a78"), "leaf": Color("3a2e28")},
}

## 绘制实心椭圆（Godot 4.7 的 draw_ellipse 是描边版且参数繁琐，这里用多边形填充）。
static func _ellipse(cv: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(20):
		var a := float(i) / 20.0 * TAU
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	cv.draw_colored_polygon(pts, col)

static func paper_color(theme: String = "plague") -> Color:
	var t: Dictionary = THEMES.get(theme, THEMES["plague"])
	return Color(t.get("paper", PAPER))

static func leaf_color(theme: String = "plague") -> Color:
	var t: Dictionary = THEMES.get(theme, THEMES["plague"])
	return Color(t.get("leaf", TREE_LEAF))

## 固定伪随机散布松树（JS 版同公式），避开主路径带。返回 [x,y,scale]（1000×620 坐标系）。
static func tree_positions(count: int = 46) -> Array:
	var out: Array = []
	for i in range(count):
		var tx := float((i * 137 + 29) % 96 + 2)
		var ty := float((i * 89 + 53) % 92 + 3)
		var sc := 0.7 + float((i * 7) % 5) * 0.12
		out.append([tx, ty, sc])
	return out

## 绘制一棵松树（三层三角叠层 + 树干 + 投影），center 为树根点。
static func draw_pine(cv: CanvasItem, center: Vector2, scale: float, leaf: Color) -> void:
	var s := scale
	# 投影
	_ellipse(cv, center + Vector2(0, 6 * s), 20 * s, 7 * s, TREE_SHADOW)
	# 树干
	cv.draw_rect(Rect2(center.x - 3 * s, center.y - 6 * s, 6 * s, 12 * s), TREE_TRUNK, true)
	# 三层叶（由小到大、由上到下叠）
	var layers := [
		[[0, -46], [-15, -14], [15, -14]],
		[[0, -34], [-19, 0], [19, 0]],
		[[0, -20], [-23, 8], [23, 8]],
	]
	for layer in layers:
		var poly := PackedVector2Array()
		for p in layer:
			poly.append(center + Vector2(float(p[0]) * s, float(p[1]) * s))
		cv.draw_colored_polygon(poly, leaf)
	# 木刻描边：每层左缘深墨线
	for layer in layers:
		var a := center + Vector2(float(layer[0][0]) * s, float(layer[0][1]) * s)
		var b := center + Vector2(float(layer[1][0]) * s, float(layer[1][1]) * s)
		cv.draw_line(a, b, Color(INK, 0.5), 1.0)

## 二次贝塞尔曲线取点
static func bezier(a: Vector2, ctrl: Vector2, b: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return u * u * a + 2.0 * u * t * ctrl + t * t * b

## 节点控制点（照 JS _pathCurve：mx+dx*0.18, my-12，在 1000×620 坐标系）
static func path_control(a: Vector2, b: Vector2) -> Vector2:
	return Vector2((a.x + b.x) / 2.0 + (b.x - a.x) * 0.18, (a.y + b.y) / 2.0 - 12.0)

## 绘制一段贝塞尔虚线路径（本地像素坐标；a/b 已是本地坐标，ctrl 由缩放比校正）
static func draw_dashed_curve(cv: CanvasItem, a: Vector2, ctrl: Vector2, b: Vector2, color: Color) -> void:
	var steps := 24
	var prev: Vector2 = bezier(a, ctrl, b, 0.0)
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var cur: Vector2 = bezier(a, ctrl, b, t)
		# 每隔一段画短划（JS 虚线感）
		if i % 2 == 1:
			cv.draw_line(prev, cur, color, 2.0)
		prev = cur

## 节点类型 → 木刻图标样式（对应 JS _nodeIconSVG）
static func draw_node_icon(cv: CanvasItem, center: Vector2, radius: float, ntype: String, dim: bool = false) -> void:
	# v0.149 兼容入口：纸上墨色剪影（无底色）。
	var ink := Color(ICO_INK, 0.42 if dim else 0.94)
	draw_node_icon_tinted(cv, center, radius, ntype, ink, PAPER)

## v0.150 原创六色：可指定墨色 + 镂空纸色的图标绘制，供色底节点调用。
static func draw_node_icon_tinted(cv: CanvasItem, center: Vector2, radius: float, ntype: String, ink: Color, paper: Color) -> void:
	var k := radius / 30.0
	var c := center
	match ntype:
		"campfire":
			cv.draw_line(c + Vector2(-12, 14) * k, c + Vector2(12, -2) * k, ink, 4.0 * k)
			cv.draw_line(c + Vector2(12, 14) * k, c + Vector2(-12, -2) * k, ink, 4.0 * k)
			var flame := PackedVector2Array([
				c + Vector2(0, -22) * k, c + Vector2(10, -10) * k, c + Vector2(10, 2) * k,
				c + Vector2(0, 10) * k, c + Vector2(-10, 2) * k, c + Vector2(-10, -10) * k])
			cv.draw_colored_polygon(flame, ink)
		"battle", "elite":
			var face := PackedVector2Array([
				c + Vector2(-13, -12) * k, c + Vector2(0, -19) * k, c + Vector2(13, -12) * k,
				c + Vector2(12, 8) * k, c + Vector2(0, 18) * k, c + Vector2(-12, 8) * k])
			cv.draw_colored_polygon(face, ink)
			cv.draw_circle(c + Vector2(-6, -4) * k, 3.0 * k, paper)
			cv.draw_circle(c + Vector2(6, -4) * k, 3.0 * k, paper)
			cv.draw_line(c + Vector2(-6, 8) * k, c + Vector2(6, 8) * k, paper, 2.0 * k)
		"boss":
			var skull := PackedVector2Array([
				c + Vector2(-15, -6) * k, c + Vector2(-12, -17) * k, c + Vector2(-5, -20) * k,
				c + Vector2(5, -20) * k, c + Vector2(12, -17) * k, c + Vector2(15, -6) * k,
				c + Vector2(11, 8) * k, c + Vector2(6, 18) * k, c + Vector2(-6, 18) * k, c + Vector2(-11, 8) * k])
			cv.draw_colored_polygon(skull, ink)
			cv.draw_circle(c + Vector2(-6, -3) * k, 3.6 * k, paper)
			cv.draw_circle(c + Vector2(6, -3) * k, 3.6 * k, paper)
			cv.draw_rect(Rect2(c.x - 5 * k, c.y + 8 * k, 10 * k, 2.0 * k), paper, true)
		"merchant":
			var sack := PackedVector2Array([
				c + Vector2(-7, -16) * k, c + Vector2(7, -16) * k, c + Vector2(13, -4) * k,
				c + Vector2(15, 12) * k, c + Vector2(8, 18) * k, c + Vector2(-8, 18) * k,
				c + Vector2(-15, 12) * k, c + Vector2(-13, -4) * k])
			cv.draw_colored_polygon(sack, ink)
			cv.draw_line(c + Vector2(-7, -16) * k, c + Vector2(-4, -22) * k, ink, 2.5 * k)
			cv.draw_line(c + Vector2(7, -16) * k, c + Vector2(4, -22) * k, ink, 2.5 * k)
			cv.draw_circle(c + Vector2(0, 4) * k, 3.2 * k, paper)
		"lightning":
			var bolt := PackedVector2Array([
				c + Vector2(4, -22) * k, c + Vector2(-10, 2) * k, c + Vector2(0, 2) * k,
				c + Vector2(-4, 20) * k, c + Vector2(12, -6) * k, c + Vector2(2, -6) * k])
			cv.draw_colored_polygon(bolt, ink)
		"magic_circle":
			cv.draw_arc(c, 16 * k, 0.0, TAU, 18, ink, 3.0 * k)
			cv.draw_line(c + Vector2(0, -22) * k, c + Vector2(0, 22) * k, ink, 2.5 * k)
			cv.draw_line(c + Vector2(-22, 0) * k, c + Vector2(22, 0) * k, ink, 2.5 * k)
		"event":
			cv.draw_arc(c, 12 * k, PI * 0.15, PI * 1.85, 12, ink, 4.0 * k)
			cv.draw_line(c + Vector2(2, 8) * k, c + Vector2(2, 12) * k, ink, 4.0 * k)
			cv.draw_circle(c + Vector2(2, 18) * k, 2.5 * k, ink)
		"start":
			cv.draw_circle(c, 8 * k, ink)
		_:
			cv.draw_circle(c, 10 * k, ink)

## 绘制当前位置的立体小兵棋子（纯 2D 分层渐变模拟体积；center 为棋子底部中心）
static func draw_pawn(cv: CanvasItem, center: Vector2, scale: float = 1.0) -> void:
	var s := scale
	# 落地投影
	_ellipse(cv, center + Vector2(0, 30 * s), 36 * s, 11 * s, Color(0, 0, 0, 0.5))
	# 底层大圆盘：侧壁 + 顶面
	cv.draw_rect(Rect2(center.x - 28 * s, center.y + 20 * s, 56 * s, 10 * s), Color("2c2012"), true)
	_ellipse(cv, center + Vector2(0, 20 * s), 28 * s, 10 * s, Color("6b5334"))
	_ellipse(cv, center + Vector2(0, 19 * s), 28 * s, 9 * s, Color("b49a6b"))
	# 第二层小盘
	cv.draw_rect(Rect2(center.x - 20 * s, center.y + 8 * s, 40 * s, 8 * s), Color("3e2e1a"), true)
	_ellipse(cv, center + Vector2(0, 8 * s), 20 * s, 7 * s, Color("cab286"))
	# 收腰柱身（梯形）
	var body := PackedVector2Array([
		center + Vector2(-13 * s, 8 * s), center + Vector2(13 * s, 8 * s),
		center + Vector2(8 * s, -18 * s), center + Vector2(-8 * s, -18 * s)])
	cv.draw_colored_polygon(body, Color("8c744c"))
	# 柱身高光
	cv.draw_line(center + Vector2(-8 * s, 6 * s), center + Vector2(-5 * s, -16 * s), Color("ecdfbd", 0.8), 2.0 * s)
	# 领圈
	_ellipse(cv, center + Vector2(0, -18 * s), 13 * s, 5 * s, Color("3e2e1a"))
	_ellipse(cv, center + Vector2(0, -19 * s), 13 * s, 4 * s, Color("cab286"))
	# 圆球头（分层 + 高光）
	cv.draw_circle(center + Vector2(0, -31 * s), 12 * s, Color("4a3820"))
	cv.draw_circle(center + Vector2(0, -31 * s), 10 * s, Color("c2aa7a"))
	cv.draw_circle(center + Vector2(-3 * s, -34 * s), 3.5 * s, Color("f6ecd6", 0.9))
