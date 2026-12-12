extends RefCounted
## 共用 3D 舞台工厂 —— 战斗与地图复用同一套低模桌面视觉语言。
## 从 v0.75 BattleStage3D 抽取的建桌/建烛/建光/建相机代码，纯静态、零外部资源。
## 设计原则（原作混合管线实证）：low-poly、程序材质、Static 烘焙光、禁动态阴影、Web/Mobile 友好。
## v0.84：桌面/书/牌堆引入 TextureForge 程序化木纹/纸张纹理，替代纯色低模——
## 依据 TapTap 美术日志「贴图做减法」+ 缸脑评测「卡牌/桌面有实体感」，而非堆精度。

const TextureForge := preload("res://core/TextureForge.gd")

const C_TABLE := Color("2a1a10")
const C_TABLE_LIGHT := Color("3a2718")
const C_WALL := Color("140c07")
const C_WALL_EDGE := Color("241108")
const C_CANDLE := Color("e8dcc0")
const C_FLAME := Color("ffb43c")
const C_BRASS := Color("9c7a33")

## 程序材质（低模纯色，可选自发光）
static func make_material(c: Color, rough: float = 0.9, emission: Color = Color(0, 0, 0, 0)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = 0.0
	if emission.a > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 1.6
	return m

## 低模方块，挂到 parent 并返回
static func make_box(parent: Node3D, pos: Vector3, size: Vector3, c: Color, emission: Color = Color(0, 0, 0, 0)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = make_material(c, 0.92, emission)
	mi.position = pos
	parent.add_child(mi)
	return mi

## 低模圆柱，挂到 parent 并返回
static func make_cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, c: Color, emission: Color = Color(0, 0, 0, 0), segments: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = segments
	mi.mesh = cm
	mi.material_override = make_material(c, 0.7, emission)
	mi.position = pos
	parent.add_child(mi)
	return mi

## 低模球，挂到 parent 并返回
static func make_sphere(parent: Node3D, pos: Vector3, radius: float, c: Color, emission: Color = Color(0, 0, 0, 0)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = 8
	sph.rings = 6
	mi.mesh = sph
	mi.material_override = make_material(c, 0.4, emission)
	mi.position = pos
	parent.add_child(mi)
	return mi

## v0.84：带程序化纹理的材质（木纹/纸张）。纹理由 TextureForge 生成并缓存，重复平铺。
static func make_textured_material(tex: Texture2D, tint: Color, rough: float = 0.92,
		uv_scale: Vector2 = Vector2(1, 1)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	if tex != null:
		m.albedo_texture = tex
		m.uv1_scale = Vector3(uv_scale.x, uv_scale.y, 1.0)
	m.roughness = rough
	m.metallic = 0.0
	return m

## 桌面 + 背景墙 + 板缝 + 桌沿，全部挂到 parent。桌面顶面 y=0。
static func make_tabletop(parent: Node3D) -> void:
	# v0.84：桌面贴程序化木纹（TextureForge.wood），替代纯色——原作木质桌面的实体质感来源。
	# 纹理平铺：桌面 26×14，木纹贴图沿 x 平铺 8 次、z 平铺 4 次，形成细长木板纹路。
	var top := make_box(parent, Vector3(0.0, -0.35, 0.0), Vector3(26.0, 0.7, 14.0), Color("ffffff"))
	var wood_tex: Texture2D = TextureForge.wood(512, 512, 7)
	if wood_tex != null:
		top.material_override = make_textured_material(wood_tex, Color("8a6b4a"), 0.95, Vector2(8.0, 4.0))
	for x in [-11.5, -9.2, -6.9, -4.6, -2.3, 0.0, 2.3, 4.6, 6.9, 9.2, 11.5]:
		make_box(parent, Vector3(x, 0.005, 0.0), Vector3(0.035, 0.02, 14.0), Color("160d07"))
	make_box(parent, Vector3(0.0, 0.02, -6.95), Vector3(26.0, 0.08, 0.12), C_TABLE_LIGHT)
	make_box(parent, Vector3(0.0, 0.02, 6.95), Vector3(26.0, 0.08, 0.12), C_TABLE_LIGHT)
	make_box(parent, Vector3(0.0, 3.4, -7.0), Vector3(26.0, 8.0, 0.4), C_WALL)
	for x in [-12.0, -9.0, -6.0, -3.0, 0.0, 3.0, 6.0, 9.0, 12.0]:
		make_box(parent, Vector3(x, 3.4, -6.78), Vector3(0.06, 8.0, 0.06), C_WALL_EDGE)

## v0.81：背景暗绿植被剪影。移除之前规整发亮的圆球（截图里像一排黑气球）——
## 原作第一章上半部是黑暗森林，只该有眼睛。灌木压到桌沿以下、贴墙、极低亮度；藤蔓保留。
static func make_foliage(parent: Node3D) -> void:
	var dark_green := Color("070d09")   # 近乎全黑，避免反光成"气球"
	var mid_green := Color("0a130d")
	# v0.81 最终：远墙灌木球全部移除。透视俯视下，远墙任何高度的球都会投影到画面上部
	# 排成一串"黑珠子"，与原作"黑暗中只有一双眼睛"相悖。改用墙沿低矮剪影条（扁平盒，不反光）。
	for i in range(9):
		var side: float = -1.0 if i < 4 else 1.0
		var idx: float = float(i % 4)
		var x: float = side * (5.0 + idx * 2.0)
		make_box(parent, Vector3(x, 0.10, -6.55), Vector3(1.6, 0.20 + fmod(idx * 0.3, 0.25), 0.3), dark_green)
	# 顶部垂落的藤蔓：保留细线（暗示森林小屋），去掉末端小叶球——
	# 那排球在原作黑暗顶部投影成一串"黑珠子"，反而破坏"只有一双眼睛"的氛围。
	for i in range(7):
		var x: float = -9.0 + float(i) * 3.0
		var drop: float = 0.9 + fmod(float(i) * 0.8, 1.4)
		make_box(parent, Vector3(x, 6.0 - drop * 0.5, -6.4), Vector3(0.04, drop, 0.04), dark_green)

## 桌角黄铜装饰（可选，战斗/地图都放）
static func make_brass_corners(parent: Node3D) -> void:
	make_cylinder(parent, Vector3(5.9, 0.06, 3.4), 0.32, 0.12, C_BRASS)
	make_cylinder(parent, Vector3(-6.0, 0.06, -3.5), 0.28, 0.12, C_BRASS)

## 一支蜡烛（底座+蜡杆+发光火焰），返回火焰节点便于动画
static func make_candle(parent: Node3D, at: Vector3) -> MeshInstance3D:
	make_cylinder(parent, at + Vector3(0, 0.08, 0), 0.34, 0.16, C_BRASS)
	make_cylinder(parent, at + Vector3(0, 0.55, 0), 0.13, 0.9, C_CANDLE)
	var flame := make_sphere(parent, at + Vector3(0, 1.12, 0), 0.11, C_FLAME, C_FLAME)
	flame.name = "Flame"
	return flame

## 环境光：主平行光 + 烛光点光，全 Static、禁阴影
static func make_lights(parent: Node3D, candle_at: Vector3 = Vector3(-5.6, 1.4, 2.9)) -> void:
	# v0.84：明暗强对比（TapTap 美术日志「昏黄灯光阴暗场景」+ 缸脑评测）。
	# 降均匀环境光到 0.28、偏冷绿——让桌面远景沉入黑暗，只留烛光聚焦的棋盘亮区。
	var dir := DirectionalLight3D.new()
	dir.light_color = Color("8fa588")   # 冷绿环境光，压暗
	dir.light_energy = 0.28
	dir.shadow_enabled = false
	dir.light_bake_mode = Light3D.BAKE_STATIC
	dir.rotation_degrees = Vector3(-42, -18, 0)
	parent.add_child(dir)
	# 主烛光：暖金，聚焦左侧蜡烛，强度提升、范围收窄 —— 明暗层次的核心。
	var omni := OmniLight3D.new()
	omni.light_color = C_FLAME
	omni.light_energy = 2.2
	omni.omni_range = 11.0
	omni.omni_attenuation = 1.6
	omni.shadow_enabled = false
	omni.light_bake_mode = Light3D.BAKE_STATIC
	omni.position = candle_at
	parent.add_child(omni)
	# 副烛光：右侧命蜡烛的暖光，弱一些，避免右侧全黑（原作右侧桌角也有一簇烛火）。
	var omni_r := OmniLight3D.new()
	omni_r.light_color = C_FLAME
	omni_r.light_energy = 1.1
	omni_r.omni_range = 7.0
	omni_r.omni_attenuation = 2.0
	omni_r.shadow_enabled = false
	omni_r.light_bake_mode = Light3D.BAKE_STATIC
	omni_r.position = Vector3(7.8, 1.4, -1.8)
	parent.add_child(omni_r)
	# 棋盘正上方极弱暖补光：保证卡面可读（否则木纹桌面吃光后卡面太暗）。
	var board_fill := OmniLight3D.new()
	board_fill.light_color = Color("d9b978")
	board_fill.light_energy = 0.55
	board_fill.omni_range = 10.0
	board_fill.shadow_enabled = false
	board_fill.light_bake_mode = Light3D.BAKE_STATIC
	board_fill.position = Vector3(0.0, 3.2, 0.5)
	parent.add_child(board_fill)

## 正交俯视相机（pitch 参数控制露出多少桌面纵深）
static func make_camera(parent: Node3D, cam_name: String = "StageCamera", size: float = 12.0, height: float = 9.0, z: float = 3.2, pitch: float = -0.06) -> Camera3D:
	var camera := Camera3D.new()
	camera.name = cam_name
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = size
	camera.position = Vector3(0.0, height, z)
	camera.look_at_from_position(camera.position, Vector3(0.0, 0.0, 0.0), Vector3.UP)
	camera.rotation.x += pitch
	camera.current = true
	parent.add_child(camera)
	return camera

# ==================== 桌上 3D 道具（原作这些是真 3D 物件） ====================

## 黄铜横秤：底座 + 立柱 + 横梁 + 双秤盘 + 砝码。返回容器，横梁通过 "Beam" 子节点可倾斜。
## 位置放在桌面上方，避开中央棋盘；正交俯视下主要看到秤盘/砝码的立体排布。
static func make_scale(parent: Node3D, at: Vector3 = Vector3(-5.4, 0.0, -1.2), s: float = 0.82) -> Node3D:
	var root := Node3D.new()
	root.name = "Scale3D"
	root.position = at
	parent.add_child(root)
	# 底座
	make_box(root, Vector3(0, 0.06 * s, 0), Vector3(1.5 * s, 0.12 * s, 0.9 * s), Color("2a1e0a"))
	make_box(root, Vector3(0, 0.14 * s, 0), Vector3(1.2 * s, 0.06 * s, 0.7 * s), C_BRASS)
	# 立柱
	make_cylinder(root, Vector3(0, 0.7 * s, 0), 0.09 * s, 1.2 * s, C_BRASS)
	# 横梁容器（绕 z 轴倾斜，俯视下表现为左右秤盘一高一低的透视）
	var beam := Node3D.new()
	beam.name = "Beam"
	beam.position = Vector3(0, 1.25 * s, 0)
	root.add_child(beam)
	make_box(beam, Vector3(0, 0, 0), Vector3(2.6 * s, 0.08 * s, 0.12 * s), C_BRASS)
	make_sphere(beam, Vector3(0, 0, 0), 0.13 * s, C_BRASS)
	# 双秤盘：吊索 + 碗状深盘（左敌红 / 右我金）；作为横梁子节点随倾斜。
	# v0.79：加高光边与盘沿，放大后仍能看出"实体黄铜碗"而非扁圆。
	for sign in [-1.0, 1.0]:
		var px: float = sign * 1.15 * s
		var pan_col: Color = Color("7a2418") if sign < 0.0 else Color("c9a54a")
		make_cylinder(beam, Vector3(px, -0.18 * s, 0), 0.035 * s, 0.36 * s, C_BRASS, Color(0, 0, 0, 0), 6)
		make_cylinder(beam, Vector3(px, -0.42 * s, 0), 0.38 * s, 0.09 * s, Color("3a2a0e"), Color(0, 0, 0, 0), 12)
		make_cylinder(beam, Vector3(px, -0.39 * s, 0), 0.34 * s, 0.07 * s, pan_col, Color(0, 0, 0, 0), 12)
		make_cylinder(beam, Vector3(px, -0.355 * s, 0), 0.30 * s, 0.012 * s, C_BRASS, Color(0, 0, 0, 0), 12)
	root.set_meta("beam", beam)
	root.set_meta("scale", s)
	return root

## 摊开的印记书/规则书：木封底 + 两片斜书页 + 书脊 + 页上墨线。
## 原作第一章规则书放在玩家左侧桌上；本作用它承载 45 印记说明（翻页由 2D 浮层负责）。
static func make_book(parent: Node3D, at: Vector3 = Vector3(-8.4, 0.0, 2.8), s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Book3D"
	root.position = at
	parent.add_child(root)
	# 木封底
	make_box(root, Vector3(0, 0.05 * s, 0), Vector3(1.9 * s, 0.1 * s, 1.3 * s), Color("3a2413"))
	# 左右书页（微斜，形成摊开感）
	var lp := make_box(root, Vector3(-0.45 * s, 0.16 * s, 0), Vector3(0.86 * s, 0.05 * s, 1.15 * s), Color("d8cfa0"))
	lp.rotation.z = deg_to_rad(7)
	var rp := make_box(root, Vector3(0.45 * s, 0.16 * s, 0), Vector3(0.86 * s, 0.05 * s, 1.15 * s), Color("e2d9ac"))
	rp.rotation.z = deg_to_rad(-7)
	# 书脊
	make_box(root, Vector3(0, 0.18 * s, 0), Vector3(0.12 * s, 0.14 * s, 1.2 * s), Color("5a3a1c"))
	# 页上墨线（每页 4 行，示意文字）
	for i in range(4):
		var lz: float = (-0.4 + float(i) * 0.26) * s
		make_box(root, Vector3(-0.46 * s, 0.21 * s, lz), Vector3(0.62 * s, 0.01 * s, 0.035 * s), Color("6a5838"))
		make_box(root, Vector3(0.46 * s, 0.21 * s, lz), Vector3(0.62 * s, 0.01 * s, 0.035 * s), Color("6a5838"))
	return root

## 通过 scale 值驱动横秤倾斜（disp∈[-5,5]，正值我领先→右盘下沉）
static func set_scale_tilt(scale_root: Node3D, disp: float) -> void:
	if scale_root == null or not scale_root.has_meta("beam"):
		return
	var beam: Node3D = scale_root.get_meta("beam") as Node3D
	if beam != null:
		# 俯视下倾斜幅度收敛，避免穿模；约 ±10°
		beam.rotation.z = deg_to_rad(clampf(disp, -5.0, 5.0) * -2.0)

## 敲击铃：铃身（倒扣钟形近似圆柱+球顶）+ 按钮手柄
static func make_bell(parent: Node3D, at: Vector3 = Vector3(-5.5, 0.0, -3.4)) -> Node3D:
	var root := Node3D.new()
	root.name = "Bell3D"
	root.position = at
	parent.add_child(root)
	make_cylinder(root, Vector3(0, 0.05, 0), 0.46, 0.1, C_BRASS)
	make_cylinder(root, Vector3(0, 0.34, 0), 0.3, 0.5, Color("b89446"), Color(0, 0, 0, 0), 12)
	make_sphere(root, Vector3(0, 0.58, 0), 0.18, Color("d8b45c"))
	make_sphere(root, Vector3(0, 0.76, 0), 0.09, Color("f0d488"))
	return root

## v0.99：道具改用 BattleScreen 的 2D 大屏，已移除桌上老虎钳实体（make_pincers）。

## 桌角烛台群（比战场烛光更靠边，纯氛围）
static func make_candle_cluster(parent: Node3D, at: Vector3 = Vector3(5.9, 0.0, 3.2)) -> Node3D:
	var root := Node3D.new()
	root.name = "CandleCluster3D"
	root.position = at
	parent.add_child(root)
	make_candle(root, Vector3(0, 0, 0))
	make_candle(root, Vector3(0.55, 0, 0.2))
	return root

# ==================== v0.77：第一人称透视桌面 ====================

## 第一人称透视相机：坐在桌前俯视桌面，近大远小产生纵深（正交相机没有立体感）。
## height 越高/z 越大越接近俯视；fov 越大纵深越强但桌面畸变也越大。
static func make_perspective_camera(parent: Node3D, cam_name: String = "StageCamera",
		height: float = 7.2, z: float = 7.6, fov: float = 48.0, look_z: float = -0.6,
		look_x: float = 0.0) -> Camera3D:
	var camera := Camera3D.new()
	camera.name = cam_name
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = fov
	camera.position = Vector3(0.0, height, z)
	camera.look_at_from_position(camera.position, Vector3(look_x, 0.0, look_z), Vector3.UP)
	camera.current = true
	parent.add_child(camera)
	return camera

## 桌对面「发话者」的抽象存在：黑暗中一对发光眼睛 + 隐约头部轮廓。
## 原作莱西是一双盯着玩家的眼睛；我们不造原作角色名，用「对坐者」抽象表达。
static func make_eye_pair(parent: Node3D, at: Vector3 = Vector3(0.0, 1.5, -4.7)) -> Node3D:
	var root := Node3D.new()
	root.name = "OpponentEyes"
	root.position = at
	parent.add_child(root)
	var eye_glow := Color("d8b25a")
	make_sphere(root, Vector3(-0.42, 0.0, 0.0), 0.13, eye_glow, eye_glow)
	make_sphere(root, Vector3(0.42, 0.0, 0.0), 0.13, eye_glow, eye_glow)
	make_sphere(root, Vector3(-0.42, 0.0, 0.02), 0.055, Color("fff2cf"), Color("fff2cf"))
	make_sphere(root, Vector3(0.42, 0.0, 0.02), 0.055, Color("fff2cf"), Color("fff2cf"))
	# v0.81：极简轮廓——原作莱西几乎只剩一双眼睛悬在黑暗里。头影压到最小、几乎与背景同色，
	# 去掉"大黑球/气球"的卡通感；肩影只留极淡一层暗示有人对坐。
	make_sphere(root, Vector3(0.0, -0.30, -0.25), 0.30, Color("0e0906"))
	make_box(root, Vector3(0.0, -0.95, -0.25), Vector3(1.5, 0.6, 0.3), Color("0d0805"))
	return root

## 天平砝码落盘：清掉旧砝码，按净差在左(敌)/右(我)盘各放 |value| 颗「牙齿砝码」。
## 原作用牙齿当砝码，这里用锥形/小球近似，数量随天平净差变化，肉眼可见。
static func set_scale_weights(scale_root: Node3D, disp: float) -> void:
	if scale_root == null or not scale_root.has_meta("beam"):
		return
	var beam: Node3D = scale_root.get_meta("beam") as Node3D
	if beam == null:
		return
	for c in beam.get_children():
		if c.has_meta("weight"):
			c.queue_free()
	var n: int = clampi(int(round(absf(disp))), 0, 5)
	if n <= 0:
		return
	var s: float = float(scale_root.get_meta("scale", 0.82))
	var my_side: bool = disp >= 0.0
	# 砝码落在下沉侧（我领先→右盘；敌领先→左盘）
	var sign: float = 1.0 if my_side else -1.0
	var col: Color = Color("d8d2b8")  # 牙齿白
	for i in range(n):
		var wx: float = sign * 1.15 * s + (i - (n - 1) * 0.5) * 0.13 * s
		var w := make_cylinder(beam, Vector3(wx, -0.42 * s, 0.02), 0.07 * s, 0.15 * s, col, Color(0, 0, 0, 0), 6)
		w.set_meta("weight", true)

## 记命蜡烛：桌边 two candles = 两条命；lives 减少时吹熄对应蜡烛（火焰节点隐藏）。
static func make_life_candles(parent: Node3D, at: Vector3 = Vector3(5.2, 0.0, 3.4)) -> Node3D:
	var root := Node3D.new()
	root.name = "LifeCandles"
	root.position = at
	parent.add_child(root)
	for i in range(2):
		var c := make_candle(root, Vector3(i * 0.62, 0, 0))
		c.set_meta("life_index", i)
	root.set_meta("flames", [])
	var flames: Array = []
	for c in root.get_children():
		if c is MeshInstance3D and c.has_meta("life_index"):
			flames.append(c)
	root.set_meta("flames", flames)
	return root

static func set_life_candle_count(root: Node3D, lives: int) -> void:
	if root == null:
		return
	var flames: Array = root.get_meta("flames") as Array if root.has_meta("flames") else []
	for f in flames:
		if f is MeshInstance3D:
			var idx: int = int((f as MeshInstance3D).get_meta("life_index", 0))
			(f as MeshInstance3D).visible = idx < clampi(lives, 0, 2)

## v0.81：桌面实体牌堆——一叠卡背（红/蓝描边）+ 少量厚度，摆在右侧桌面代替 2D 卡背面板。
## 只做视觉实体，真实剩余数由 2D 顶部 HUD/牌堆格承载；不造假数据。
static func make_deck_stack(parent: Node3D, at: Vector3, accent: Color, s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "DeckStack3D"
	root.position = at
	root.rotation.y = deg_to_rad(-8.0)
	parent.add_child(root)
	# 叠 5 层卡背制造厚度（顶大底小透视？这里等大，靠 y 堆叠）
	for i in range(5):
		var y: float = 0.02 + float(i) * 0.035
		var col: Color = Color("6e1a18") if i == 4 else Color("3a1410")
		make_box(root, Vector3(0, y, 0), Vector3(0.92 * s, 0.035, 1.32 * s), col)
	# 顶卡：羊皮底 + 描边 + 爪印形（用几块小几何示意）
	var top_y: float = 0.02 + 5.0 * 0.035
	make_box(root, Vector3(0, top_y, 0), Vector3(0.94 * s, 0.04, 1.34 * s), accent)
	make_box(root, Vector3(0, top_y + 0.025, 0), Vector3(0.80 * s, 0.02, 1.18 * s), Color("d8cfa0"))
	# 中央爪印（四趾一掌，低模圆点）
	make_cylinder(root, Vector3(0, top_y + 0.04, 0.05), 0.13 * s, 0.02, accent, Color(0, 0, 0, 0), 8)
	for dx in [-0.22, -0.08, 0.08, 0.22]:
		make_cylinder(root, Vector3(dx * s, top_y + 0.04, -0.22), 0.055 * s, 0.02, accent, Color(0, 0, 0, 0), 6)
	return root

# ==================== v0.91：节点 3D 舞台装置（引雷针 / 蒸汽水阀） ====================
# 两者均为原创程序化低模：内核来自 Grimora 电击椅 / 原作篝火，表达全原创，无原作素材。
# 与战斗道具共用低模材质/禁阴影/Web 友好原则。动画通过 meta 暴露节点给舞台脚本驱动。

## 受试立牌：立在装置前的一张小木牌，代表"正在被强化的造物"（2D 面板已有卡名/数值）。
static func make_test_plaque(parent: Node3D, at: Vector3, s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "TestPlaque"
	root.position = at
	root.rotation.x = deg_to_rad(-12)
	parent.add_child(root)
	make_box(root, Vector3(0, 0.04 * s, 0), Vector3(0.70 * s, 0.06 * s, 0.98 * s), Color("2a1c10"))
	make_box(root, Vector3(0, 0.09 * s, 0), Vector3(0.62 * s, 0.02 * s, 0.90 * s), Color("d8cfa0"))
	return root

## 引雷针：八角石座 + 铜柱 + 顶端放电球 + 缠绕铜线 + 受试立牌 + 隐藏闪电段。
## meta: tip=放电球, bolts=闪电段数组(默认隐藏), plaque=受试牌
static func make_lightning_rod(parent: Node3D, at: Vector3 = Vector3(0.0, 0.0, 0.0), s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "LightningRod3D"
	root.position = at
	parent.add_child(root)
	# 八角石座 + 铜边
	make_cylinder(root, Vector3(0, 0.16 * s, 0), 0.88 * s, 0.32 * s, Color("3a3026"), Color(0, 0, 0, 0), 8)
	make_cylinder(root, Vector3(0, 0.36 * s, 0), 0.72 * s, 0.10 * s, C_BRASS, Color(0, 0, 0, 0), 8)
	# 主铜柱
	make_cylinder(root, Vector3(0, 1.28 * s, 0), 0.12 * s, 1.76 * s, C_BRASS, Color(0, 0, 0, 0), 10)
	# 缠绕铜线（4 圈，每圈 8 段八边形）
	for i in range(4):
		var yy: float = (0.78 + float(i) * 0.32) * s
		for k in range(8):
			var ang: float = TAU * float(k) / 8.0
			var seg := make_box(root, Vector3(cos(ang) * 0.18 * s, yy, sin(ang) * 0.18 * s),
				Vector3(0.16 * s, 0.05 * s, 0.05 * s), Color("c79a3c"))
			seg.rotation.y = -ang
	# 顶端放电球（自发光，引雷时爆亮）
	var tip := make_sphere(root, Vector3(0, 2.26 * s, 0), 0.27 * s, Color("cfe6e0"), Color("4aa8b8", 0.22))
	# 受试立牌
	var plaque := make_test_plaque(root, Vector3(0, 0, 1.18 * s), s)
	# 闪电折线（顶端 → 立牌），默认隐藏，节点入树后按世界坐标 look_at 定向
	var bolts: Array = []
	var pts: Array = [
		Vector3(0, 2.26 * s, 0), Vector3(-0.52 * s, 1.58 * s, 0.34 * s),
		Vector3(0.30 * s, 0.98 * s, 0.70 * s), Vector3(-0.16 * s, 0.42 * s, 1.00 * s),
		Vector3(0, 0.14 * s, 1.18 * s),
	]
	for i in range(pts.size() - 1):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var bm := BoxMesh.new()
		bm.size = Vector3(0.095 * s, 0.095 * s, a.distance_to(b) + 0.05 * s)
		var seg := MeshInstance3D.new()
		seg.mesh = bm
		seg.material_override = make_material(Color("e6f8ff"), 0.2, Color("9fe8ff", 1.0))
		seg.position = (a + b) * 0.5
		root.add_child(seg)
		seg.look_at(root.to_global(b), Vector3.UP)  # box 长轴 z，look_at 令 -Z 指向 b
		seg.visible = false
		bolts.append(seg)
	root.set_meta("tip", tip)
	root.set_meta("bolts", bolts)
	root.set_meta("plaque", plaque)
	return root

## 蒸汽水阀：横躺铜锅炉 + 炉门 + 管道 + 可转阀门轮 + 压力表 + 蒸汽喷口 + 受试立牌。
## meta: wheel=阀门轮, steam=蒸汽球数组(默认隐藏), gauge=压力表指针, plaque=受试牌, glow=炉门辉光
static func make_steam_valve(parent: Node3D, at: Vector3 = Vector3(0.0, 0.0, 0.0), s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "SteamValve3D"
	root.position = at
	parent.add_child(root)
	# 底座
	make_box(root, Vector3(0, 0.10 * s, 0), Vector3(2.8 * s, 0.20 * s, 1.5 * s), Color("2a1e12"))
	# 横躺铜锅炉（轴从 y 转到 x）
	var boiler := make_cylinder(root, Vector3(-0.55 * s, 0.92 * s, 0), 0.62 * s, 1.6 * s, Color("4a4030"), Color(0, 0, 0, 0), 12)
	boiler.rotation.z = PI * 0.5
	for x in [-1.25 * s, -0.55 * s, 0.15 * s]:
		var hoop := make_cylinder(root, Vector3(x, 0.92 * s, 0), 0.66 * s, 0.10 * s, C_BRASS, Color(0, 0, 0, 0), 12)
		hoop.rotation.z = PI * 0.5
	# 炉门（正面，带暗红辉光，蒸汽加成时爆亮）
	var glow := make_cylinder(root, Vector3(-0.55 * s, 0.92 * s, 0.64 * s), 0.34 * s, 0.09 * s,
		Color("201209"), Color("8a3410", 0.16), 12)
	glow.rotation.x = PI * 0.5
	# 管道：罐顶竖管 → 横管 → 阀门
	make_cylinder(root, Vector3(0.55 * s, 1.22 * s, 0), 0.15 * s, 0.95 * s, C_BRASS)
	make_cylinder(root, Vector3(1.05 * s, 1.68 * s, 0), 0.15 * s, 1.1 * s, C_BRASS)
	var cross_pipe := make_cylinder(root, Vector3(1.05 * s, 1.68 * s, 0), 0.15 * s, 0.9 * s, C_BRASS)
	cross_pipe.rotation.z = PI * 0.5
	# 阀门轮（竖直，绕 z 轴转）
	var wheel := Node3D.new()
	wheel.name = "ValveWheel"
	wheel.position = Vector3(1.05 * s, 1.68 * s, 0.52 * s)
	root.add_child(wheel)
	for k in range(8):
		var ang: float = TAU * float(k) / 8.0
		var rim := make_box(wheel, Vector3(cos(ang) * 0.44 * s, sin(ang) * 0.44 * s, 0),
			Vector3(0.34 * s, 0.09 * s, 0.09 * s), C_BRASS)
		rim.rotation.z = ang
	for k in range(4):
		var ang2: float = TAU * float(k) / 4.0
		var spoke := make_box(wheel, Vector3(cos(ang2) * 0.22 * s, sin(ang2) * 0.22 * s, 0),
			Vector3(0.46 * s, 0.07 * s, 0.07 * s), Color("b89446"))
		spoke.rotation.z = ang2
	var hub := make_cylinder(wheel, Vector3(0, 0, 0.03 * s), 0.12 * s, 0.16 * s, Color("d8b45c"), Color(0, 0, 0, 0), 8)
	hub.rotation.x = PI * 0.5
	# 压力表：圆盘 + 指针
	var gauge_face := make_cylinder(root, Vector3(0.30 * s, 1.72 * s, 0.40 * s), 0.30 * s, 0.08 * s, Color("d8cfa0"), Color(0, 0, 0, 0), 12)
	gauge_face.rotation.x = PI * 0.5
	var gauge := make_box(root, Vector3(0.30 * s, 1.72 * s, 0.47 * s), Vector3(0.04 * s, 0.24 * s, 0.03 * s), Color("8a2a1a"))
	# 蒸汽球（喷口上方，默认隐藏，动画时上升放大）
	var steam: Array = []
	for i in range(6):
		var puff := make_sphere(root, Vector3(1.05 * s, 2.2 * s + float(i) * 0.08 * s, 0), 0.16 * s,
			Color("d8e2dc"), Color("b8c8c0", 0.08))
		puff.visible = false
		steam.append(puff)
	# 受试立牌
	var plaque := make_test_plaque(root, Vector3(0, 0, 1.35 * s), s)
	root.set_meta("wheel", wheel)
	root.set_meta("steam", steam)
	root.set_meta("gauge", gauge)
	root.set_meta("glow", glow)
	root.set_meta("plaque", plaque)
	return root

# ==================== v0.94：魔法阵 3D 装置 ====================
# 用户："魔法阵还是 2D，给它改成 3D"。此前 magic_circle 节点只摆一本书(make_book)，
# 没有真正的法阵实体。此处程序化低模法阵：八角石台 + 三层发光符文环 + 四方符文柱 +
# 中心悬浮水晶 + 受试立牌。原创表达，不取原作资产。动画 meta 暴露给 NodeStage3D 驱动。

## 魔法阵：桌面法阵（同心发光环）+ 四方符文柱 + 悬浮水晶 + 受试立牌。
## meta: rings=发光符文环数组(动画脉冲), runes=环上符文刻度, core=悬浮水晶, plaque=受试牌
static func make_magic_circle(parent: Node3D, at: Vector3 = Vector3(0.0, 0.0, 0.0), s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "MagicCircle3D"
	root.position = at
	parent.add_child(root)
	# 八角石台底座 + 铜边
	make_cylinder(root, Vector3(0, 0.12 * s, 0), 1.95 * s, 0.24 * s, Color("241c14"), Color(0, 0, 0, 0), 8)
	make_cylinder(root, Vector3(0, 0.25 * s, 0), 1.76 * s, 0.06 * s, C_BRASS, Color(0, 0, 0, 0), 8)
	make_cylinder(root, Vector3(0, 0.29 * s, 0), 1.62 * s, 0.02 * s, Color("101a18"), Color(0, 0, 0, 0), 16)
	# 三层同心发光符文环（TorusMesh 平放到 XZ 平面），外青 / 中金 / 内蓝
	var rings: Array = []
	var specs: Array = [[1.46, 0.055, "4fc8b4", 0.55], [1.10, 0.045, "c9a54a", 0.45], [0.74, 0.038, "7fa8d8", 0.40]]
	for spec in specs:
		var radius: float = float(spec[0]) * s
		var thick: float = float(spec[1]) * s
		var col := Color(String(spec[2]))
		var glow := Color(String(spec[2]), float(spec[3]))
		var tm := TorusMesh.new()
		tm.inner_radius = radius - thick
		tm.outer_radius = radius + thick
		tm.rings = 36
		tm.ring_segments = 6
		var mi := MeshInstance3D.new()
		mi.mesh = tm
		mi.material_override = make_material(col * 0.55, 0.45, glow)
		# TorusMesh 默认平躺在 XZ 平面（法线 +Y）——不加旋转即为地面法阵圆环。
		mi.position = Vector3(0, 0.32 * s, 0)
		root.add_child(mi)
		rings.append(mi)
	# 环上符文刻度：中环外沿 12 枚发光小方块（木刻方块，随环脉冲单独存 meta）
	var runes: Array = []
	var rune_col := Color("d8c878")
	for k in range(12):
		var ang: float = TAU * float(k) / 12.0
		var rx: float = cos(ang) * 1.28 * s
		var rz: float = sin(ang) * 1.28 * s
		var rune := make_box(root, Vector3(rx, 0.34 * s, rz),
			Vector3(0.10 * s, 0.035 * s, 0.20 * s), rune_col * 0.6, Color("c8b060", 0.5))
		rune.rotation.y = -ang
		runes.append(rune)
	# 四方符文柱（对角线方位，避开立牌）：石柱 + 顶端发光球
	for k in range(4):
		var ang2: float = TAU * float(k) / 4.0 + PI * 0.25
		var px: float = cos(ang2) * 1.62 * s
		var pz: float = sin(ang2) * 1.62 * s
		make_cylinder(root, Vector3(px, 0.55 * s, pz), 0.12 * s, 0.56 * s, Color("3a2e1c"), Color(0, 0, 0, 0), 6)
		make_sphere(root, Vector3(px, 0.90 * s, pz), 0.14 * s, Color("cfe0d8"), Color("5fd0bc", 0.45))
	# 中心悬浮水晶（发光八面体近似：竖向拉伸球），meta 供动画升腾爆亮
	var core := make_sphere(root, Vector3(0, 1.02 * s, 0), 0.30 * s, Color("bfe8de"), Color("6fd8c4", 0.6))
	core.scale = Vector3(0.72, 1.45, 0.72)
	# 受试立牌（居中偏前，2D 面板已有卡名/数值）
	var plaque := make_test_plaque(root, Vector3(0, 0, 0.62 * s), s)
	root.set_meta("rings", rings)
	root.set_meta("runes", runes)
	root.set_meta("core", core)
	root.set_meta("plaque", plaque)
	return root
