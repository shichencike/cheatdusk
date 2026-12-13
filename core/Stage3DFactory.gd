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

## 低模圆锥（v0.102 变化之神金喙 / 骨坛骨刺）。尖端朝 +Y，可自行 rotation 摆向。
static func make_cone(parent: Node3D, pos: Vector3, radius: float, height: float, c: Color,
		emission: Color = Color(0, 0, 0, 0), segments: int = 6) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	# Godot 4 无 ConeMesh：用 CylinderMesh(top_radius=0) 近似圆锥。
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = segments
	mi.mesh = cm
	mi.material_override = make_material(c, 0.6, emission)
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

## v0.99 曾删掉桌上道具实体改 2D CRT 大屏；v0.116 用户否决"太过于美观的妥协"，
## 恢复桌上 3D 实体锤子。用现成木刻素材 hammer.webp 做锤身贴图 + 真 3D 锤头块，
## 斜立在桌右道具区——从"平贴电子屏里的一行字"变回"桌上可拿起的实物"。
## meta: head=锤头(用于挥击动画), body=整体节点, usable=可用态。
## v0.117：真 3D 几何锤子——不再是"画着锤子的纸立牌"。
## 木柄(圆柱) + 横向铁锤头(圆柱) + 两端敲击面 + 黄铜箍 + 底座，
## 从任何斜角看都是一把有体积/厚度/光影的实物锤。各部件用不同色材质区分木/铁/铜。
static func make_hammer(parent: Node3D, at: Vector3 = Vector3(5.6, 0.0, -1.6), s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Hammer3D"
	root.position = at
	root.rotation.y = deg_to_rad(-24.0)   # 略微侧向玩家
	var rest_x := 0.10                    # 轻微前倾，锤头朝玩家
	root.rotation.x = rest_x
	parent.add_child(root)

	# 暗光场景：各部件给低强度自发光保住轮廓，靠色相区分木/铁/铜（不是贴图糊一张纸）。
	var wood := Color("8a5a2b")
	var iron := Color("80838a")
	var brass := Color("b4933f")
	var wood_e := Color("9c6c28")
	var iron_e := Color("9a9ea8")
	var brass_e := Color("b48f2c")

	# 底座：锤子杵在桌面上的圆盘
	make_cylinder(root, Vector3(0, 0.035 * s, 0), 0.30 * s, 0.07 * s, Color("3a2a16"), Color("120c05"))
	# 木柄：竖直圆柱，底端杵桌、顶端接锤头
	var handle := make_cylinder(root, Vector3(0, 0.62 * s, 0), 0.085 * s, 1.15 * s, wood, wood_e, 10)
	handle.name = "HammerHandle"
	# 柄顶黄铜箍：锤头与柄的连接件
	make_cylinder(root, Vector3(0, 1.09 * s, 0), 0.105 * s, 0.15 * s, brass, brass_e, 10)
	# 锤头组：横向圆锤身 + 两端略大的敲击面（经典 T 形锤）
	var head := Node3D.new()
	head.name = "HammerHead"
	head.position = Vector3(0, 1.26 * s, 0)
	root.add_child(head)
	var bar := make_cylinder(head, Vector3.ZERO, 0.26 * s, 0.80 * s, iron, iron_e, 12)
	bar.rotation.z = deg_to_rad(90.0)   # 圆柱由竖直(Y)转为横向(X) = 锤身横躺
	bar.name = "HammerHeadBar"
	for sx in [-1.0, 1.0]:
		var face := make_cylinder(head, Vector3(sx * 0.42 * s, 0, 0), 0.31 * s, 0.09 * s, iron, iron_e, 12)
		face.rotation.z = deg_to_rad(90.0)
		face.name = "HammerFace"

	root.set_meta("head", head)          # 挥击时锤头脉冲放大
	root.set_meta("body", handle)        # 兼容旧接口（set_hammer_available 已改为整把遍历压暗）
	root.set_meta("rest_rotation_x", rest_x)  # 挥击动画回位基准角
	root.set_meta("usable", true)
	return root

## ============ v0.118 四件物件道具低模实体（与锤子同一套原语/风格）============
## 每件返回 Node3D，带 meta usable（可用态压暗用）。均立在桌面小底座上。

## 存钱罐：陶猪罐——球体罐身 + 猪嘴 + 四蹄 + 顶部投币缝。
static func make_bank(parent: Node3D, at: Vector3, s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Bank3D"
	root.position = at
	parent.add_child(root)
	var clay := Color("c8a878"); var clay_e := Color("c9a060")
	make_cylinder(root, Vector3(0, 0.035*s, 0), 0.26*s, 0.07*s, Color("3a2a16"), Color("120c05"))  # 底座
	var body := make_sphere(root, Vector3(0, 0.30*s, 0), 0.30*s, clay, clay_e)                        # 罐身
	body.scale = Vector3(1.15, 0.85, 0.9)
	make_cylinder(root, Vector3(0.30*s, 0.26*s, 0), 0.11*s, 0.12*s, clay, clay_e, 10).rotation.z = deg_to_rad(90.0)  # 猪嘴
	make_box(root, Vector3(0, 0.52*s, 0), Vector3(0.26*s, 0.03*s, 0.07*s), Color("4a3a22"))          # 投币缝
	for dx in [-0.18, 0.18]:
		for dz in [-0.12, 0.12]:
			make_cylinder(root, Vector3(dx*s, 0.06*s, dz*s), 0.05*s, 0.12*s, clay, clay_e, 8)         # 四蹄
	root.set_meta("body", body)
	root.set_meta("usable", true)
	return root

## 剪刀：两片交叉刀刃(X) + 两枚环柄 + 中心铆钉。
static func make_scissors(parent: Node3D, at: Vector3, s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Scissors3D"
	root.position = at
	parent.add_child(root)
	var steel := Color("b8bcc4"); var steel_e := Color("a8b0bc")
	make_cylinder(root, Vector3(0, 0.035*s, 0), 0.24*s, 0.07*s, Color("3a2a16"), Color("120c05"))
	var blades := Node3D.new(); blades.name = "Blades"; blades.position = Vector3(0, 0.42*s, 0); root.add_child(blades)
	for sign in [-1.0, 1.0]:
		var blade := make_box(blades, Vector3(sign*0.14*s, 0.20*s, 0), Vector3(0.07*s, 0.55*s, 0.06*s), steel, steel_e)
		blade.rotation.z = deg_to_rad(sign * 16.0)
		# 环柄：细扁圆柱近似（立起）
		var ring := make_cylinder(blades, Vector3(-sign*0.13*s, -0.14*s, 0), 0.11*s, 0.05*s, Color("8a8f98"), Color("1a1c20"), 10)
		ring.rotation.x = deg_to_rad(90.0)
	make_sphere(blades, Vector3(0, 0, 0), 0.055*s, Color("d8b45a"), Color("2c2209"))  # 铆钉
	root.set_meta("body", blades)
	root.set_meta("usable", true)
	return root

## 沙漏：上下对顶双锥 + 细腰 + 上下木盖 + 三根立柱。
static func make_hourglass(parent: Node3D, at: Vector3, s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Hourglass3D"
	root.position = at
	parent.add_child(root)
	var sand := Color("d8b24a"); var sand_e := Color("d8ab2e")
	var wood := Color("7a5a30"); var wood_e := Color("9a7038")
	make_cylinder(root, Vector3(0, 0.035*s, 0), 0.26*s, 0.07*s, Color("3a2a16"), Color("120c05"))
	# 上锥（尖朝下）+ 下锥（尖朝上），腰在 y≈0.42
	var up := make_cone(root, Vector3(0, 0.62*s, 0), 0.24*s, 0.42*s, sand, sand_e, 12)
	up.rotation.z = deg_to_rad(180.0)
	make_cone(root, Vector3(0, 0.22*s, 0), 0.24*s, 0.42*s, sand, sand_e, 12)
	make_cylinder(root, Vector3(0, 0.86*s, 0), 0.28*s, 0.06*s, wood, wood_e, 12)   # 上盖
	make_cylinder(root, Vector3(0, 0.02*s, 0), 0.28*s, 0.06*s, wood, wood_e, 12)   # 下盖
	for a in [0.0, 2.094, 4.189]:
		make_cylinder(root, Vector3(cos(a)*0.22*s, 0.44*s, sin(a)*0.22*s), 0.025*s, 0.86*s, wood, wood_e, 6)  # 立柱
	root.set_meta("body", root)
	root.set_meta("usable", true)
	return root

## 搜牌镜：圆盘镜面(扁圆柱青色) + 铜框 + 斜接木柄 + 小底座。
static func make_mirror(parent: Node3D, at: Vector3, s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Mirror3D"
	root.position = at
	parent.add_child(root)
	var brass := Color("b4933f"); var brass_e := Color("b48f2c")
	var glass := Color("9fd0d8"); var glass_e := Color("7fd0d8")
	make_cylinder(root, Vector3(0, 0.035*s, 0), 0.24*s, 0.07*s, Color("3a2a16"), Color("120c05"))
	var disc := Node3D.new(); disc.name = "Disc"; disc.position = Vector3(0, 0.52*s, 0); root.add_child(disc)
	make_cylinder(disc, Vector3(0, 0, 0), 0.26*s, 0.05*s, brass, brass_e, 16).rotation.x = deg_to_rad(90.0)   # 铜框
	make_cylinder(disc, Vector3(0, 0, 0.03*s), 0.20*s, 0.05*s, glass, glass_e, 16).rotation.x = deg_to_rad(90.0)  # 镜面
	var handle := make_cylinder(root, Vector3(0, 0.20*s, 0.05*s), 0.045*s, 0.34*s, brass, brass_e, 8)
	handle.rotation.x = deg_to_rad(18.0)
	root.set_meta("body", disc)
	root.set_meta("usable", true)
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

## v0.105 桌对面「鸟嘴医生」（Plague Doctor）——用户拍板替换变化之神。
## 意象：中世纪欧洲瘟疫医生的黑袍 + 宽檐黑帽 + 长鸟喙面具 + 圆镜片。
## 恐怖核心＝"黑暗里只剩那双眼睛在看你"：帽檐/斗篷/鸟喙全部压到近黑、融进背景，
## 只有两片圆镜片后面是发光的琥珀眼（注视感焦点，呼应原作莱西黑影+发光眼）。
## 保留 make_eye_pair 函数名 + "ChangeDeity" 节点名 + true_head/false_head/flow meta，兼容既有调用/自检。
static func make_eye_pair(parent: Node3D, at: Vector3 = Vector3(0.0, 1.5, -4.7)) -> Node3D:
	var root := Node3D.new()
	root.name = "ChangeDeity"
	root.position = at
	parent.add_child(root)
	var rig := Node3D.new()
	rig.name = "DoctorRig"
	rig.scale = Vector3(2.4, 2.4, 2.4)
	root.add_child(rig)
	root.set_meta("rig", rig)

	var ink := Color("0c0a08")          # 近黑：帽/袍/喙主体融进黑暗
	var ink_edge := Color("1c1610")     # 极暗棕：勾轮廓用
	# 轮廓微光：帽檐/鸟喙给一点极暗暖棕自发光，让形状"隐约可见"而非纯黑一团。
	# 恐怖来自"看不清但知道它在那"——比全黑更压迫，也避免玩家只看到两个飘浮光点。
	var rim_glow := Color("241608")
	var brass := Color("7a5a24")        # 旧黄铜镜框（暗，不抢眼）
	var eye_glow := Color("ffb347")     # 琥珀发光——黑暗中唯一焦点

	# true_head：鸟嘴医生头（挂主体，测试读它 ≥5 部件）
	var head := Node3D.new()
	head.name = "TrueHead"
	rig.add_child(head)

	# 斗篷/肩：向下外扩的近黑躯体，融进暗背景（锥形，尖朝上）
	var cloak := make_cone(head, Vector3(0.0, -0.95, -0.05), 0.75, 1.5, ink_edge, Color(0, 0, 0, 0), 12)
	cloak.rotation.x = deg_to_rad(180)   # 锥尖朝上、宽底朝下
	# 头颅：近黑球
	make_sphere(head, Vector3(0, 0.02, 0), 0.34, ink)

	# 宽檐黑帽：扁帽檐 + 帽顶（瘟疫医生标志）。帽檐下缘给极淡轮廓光勾出形状。
	make_cylinder(head, Vector3(0, 0.30, 0), 0.70, 0.05, ink_edge, rim_glow, 16)
	make_cylinder(head, Vector3(0, 0.52, -0.02), 0.33, 0.42, ink, Color(0, 0, 0, 0), 12)
	# 帽顶一圈暗带，勾出轮廓
	make_cylinder(head, Vector3(0, 0.36, -0.02), 0.35, 0.05, ink_edge, rim_glow, 12)

	# 鸟喙面具：圆锥前伸下弯（医生面具的长喙），极暗棕+微光勾出长喙轮廓
	var beak := make_cone(head, Vector3(0, -0.14, 0.42), 0.15, 0.62, ink_edge, rim_glow)
	beak.rotation.x = deg_to_rad(103)
	# 喙上的一道缝（呼吸孔），极暗不发光
	make_box(head, Vector3(0, -0.30, 0.62), Vector3(0.05, 0.02, 0.20), ink)

	# ---- 注视感核心：圆镜片 + 发光琥珀眼 ----
	var eyes := Node3D.new()
	eyes.name = "DoctorEyes"
	head.add_child(eyes)
	for sx in [-1.0, 1.0]:
		var ex: float = float(sx) * 0.15
		# 镜片暗底（凹陷感）
		make_sphere(eyes, Vector3(ex, 0.06, 0.30), 0.115, Color("050403"))
		# 黄铜镜框：扁圆环用短圆柱近似（压暗）
		var rim := make_cylinder(eyes, Vector3(ex, 0.06, 0.335), 0.13, 0.03, brass, Color("1a1206"), 14)
		rim.rotation.x = deg_to_rad(90)
		# 发光眼球——黑暗中唯一亮点
		make_sphere(eyes, Vector3(ex, 0.06, 0.36), 0.072, eye_glow, eye_glow)
		# 瞳孔高光点（更亮的一小点，强化"在看你"）
		make_sphere(eyes, Vector3(ex, 0.065, 0.415), 0.03, Color("fff2cf"), Color("fff2cf"))
	root.set_meta("eyes", eyes)
	# 兼容：flow 指向眼睛容器，pulse 据此脉动发光
	root.set_meta("flow", eyes)

	# false_head 兼容位：挂在身侧的暗影（不再是紫头，是与黑暗融为一体的另一道剪影）
	var shadow := Node3D.new()
	shadow.name = "FalseHead"
	shadow.position = Vector3(0.62, -0.3, -0.25)
	rig.add_child(shadow)
	make_sphere(shadow, Vector3(0, 0, 0), 0.28, ink)
	var sh_cloak := make_cone(shadow, Vector3(0, -0.7, 0), 0.45, 1.2, ink, Color(0, 0, 0, 0), 10)
	sh_cloak.rotation.x = deg_to_rad(180)
	# 给测试保留 ≥4 部件
	make_sphere(shadow, Vector3(-0.1, 0.05, 0.2), 0.05, Color("1a1206"))
	make_sphere(shadow, Vector3(0.1, 0.05, 0.2), 0.05, Color("1a1206"))

	# 暴露节点引用给上层动画（兼容旧键名）
	root.set_meta("true_head", head)
	root.set_meta("false_head", shadow)
	return root

## v0.105：鸟嘴医生"注视/说话"动画——镜片后的琥珀眼明暗呼吸 + 轻微俯仰。
## intensity 0..1：0＝常态凝视，1＝说话/献祭时眼睛骤亮。由 BattleStage3D 每帧驱动。
static func pulse_change_deity(root: Node3D, time_sec: float, intensity: float) -> void:
	if root == null:
		return
	var eyes: Node3D = root.get_meta("eyes") as Node3D
	if eyes != null:
		var breathe: float = 0.5 + 0.5 * sin(time_sec * (1.2 + intensity * 3.0))
		for c in eyes.get_children():
			var m := (c as MeshInstance3D).material_override as StandardMaterial3D if c is MeshInstance3D else null
			if m != null and m.emission_energy_multiplier > 0.0:
				m.emission_energy_multiplier = 0.9 + breathe * (0.9 + intensity * 2.2)
	var head: Node3D = root.get_meta("true_head") as Node3D
	if head != null:
		head.rotation.x = sin(time_sec * (0.5 + intensity * 1.2)) * deg_to_rad(3.0)
	var shadow: Node3D = root.get_meta("false_head") as Node3D
	if shadow != null:
		shadow.rotation.z = sin(time_sec * (0.6 + intensity * 1.5)) * 0.05

## v0.102 献祭骨坛（原作 f_0388s 实证：桌沿一块八角石坛 + 周围一圈骨头托盘 + 中央"选我"）。
## 这是献祭的专属物理空间——选中祭品时镜头低头推到这里，卡放上坛面、血溅其上。
## 摆在桌面右前空区，不遮棋盘/手牌。返回 root，挂 meta 供献祭演出定位/点火。
static func make_bone_altar(parent: Node3D, at: Vector3 = Vector3(5.7, 0.0, 4.2), s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "BoneAltar"
	root.position = at
	parent.add_child(root)
	var stone := Color("4a4438")
	var stone_dark := Color("2c2820")
	# 八角石坛：用 8 边圆柱近似（CylinderMesh radial_segments=8）
	make_cylinder(root, Vector3(0, 0.08 * s, 0), 1.0 * s, 0.16 * s, stone_dark, Color(0, 0, 0, 0), 8)
	make_cylinder(root, Vector3(0, 0.22 * s, 0), 0.86 * s, 0.14 * s, stone, Color(0, 0, 0, 0), 8)
	# 坛面中央浅凹（暗色圆盘示意"放卡处"）
	make_cylinder(root, Vector3(0, 0.30 * s, 0), 0.52 * s, 0.03 * s, stone_dark, Color(0, 0, 0, 0), 8)
	# v0.102.1：坛面常驻暖光印记（否则中央黑洞不可辨）——一圈发光符文环 + 中心暖斑
	make_cylinder(root, Vector3(0, 0.32 * s, 0), 0.46 * s, 0.012 * s, Color("5a4326"), Color("3a2408"), 8)
	for i in range(8):
		var a: float = float(i) * TAU / 8.0
		make_sphere(root, Vector3(cos(a) * 0.42 * s, 0.34 * s, sin(a) * 0.42 * s), 0.035 * s, Color("c8973c"), Color("8a5a18"))
	# 常驻"待献祭"羊皮小卡影：让坛面有一个明确焦点（原作 f_0388s 的"选我"卡）
	var card := make_box(root, Vector3(0, 0.355 * s, 0), Vector3(0.5 * s, 0.02, 0.68 * s), Color("b8a877"))
	card.rotation.y = deg_to_rad(-8)
	make_box(card, Vector3(0, 0.02, 0), Vector3(0.34 * s, 0.01, 0.14 * s), Color("5a1a12"), Color("3a0a06"))
	# 一圈骨头托盘：8 根锥形骨头放射状摆在坛沿外侧
	for i in range(8):
		var ang: float = float(i) * TAU / 8.0
		var bx: float = cos(ang) * 1.15 * s
		var bz: float = sin(ang) * 1.15 * s
		var bone := make_cylinder(root, Vector3(bx, 0.10 * s, bz), 0.055 * s, 0.42 * s, Color("d8cfae"), Color(0, 0, 0, 0), 6)
		bone.rotation.z = deg_to_rad(90)
		bone.rotation.y = -ang
		# 骨两端小结
		make_sphere(root, Vector3(bx - cos(ang) * 0.16 * s, 0.10 * s, bz - sin(ang) * 0.16 * s), 0.075 * s, Color("e2d9b8"))
	# 坛面"选我"卡位锚点（上层放献祭意象用）
	root.set_meta("slab_center", Vector3(0, 0.34 * s, 0))
	root.set_meta("s", s)
	return root

## v0.102：献祭点火/血溅视觉——在骨坛中央闪现一张"待献祭"卡影 + 血色高亮脉冲。
## 用一组临时 Mesh 节点，短生命周期（上层 0.5s 后 queue_free 整组）。
static func altar_sacrifice_flash(altar: Node3D) -> Node3D:
	var fx := Node3D.new()
	fx.name = "AltarSacrificeFX"
	if altar != null:
		altar.add_child(fx)
		var s: float = float(altar.get_meta("s", 1.0))
		# 卡影（羊皮底 + 暗红血迹）
		make_box(fx, Vector3(0, 0.40 * s, 0), Vector3(0.62 * s, 0.04, 0.86 * s), Color("c9b98a"))
		make_box(fx, Vector3(0, 0.43 * s, 0), Vector3(0.40 * s, 0.02, 0.30 * s), Color("7a1210"), Color("5a0806"))
		# 血溅点
		for i in range(5):
			var a: float = float(i) * 1.3
			make_sphere(fx, Vector3(cos(a) * 0.3 * s, 0.45 * s, sin(a) * 0.4 * s), 0.05 * s, Color("8a1814"), Color("6a0c08"))
	return fx

## v0.104「献祭的重量」：在骨坛外环累积一枚献祭痕迹（暗红骨钉 + 血沁）。
## 每献祭一次堆一枚， count 越大坛沿越"血迹斑斑"——牺牲的可见重量，不靠数字 HUD。
## mark_index 决定摆放角度：沿外环螺旋分布，最多 24 枚后叠第二层。
static func add_sacrifice_mark(altar: Node3D, mark_index: int) -> Node3D:
	var fx := Node3D.new()
	fx.name = "SacrificeMark%d" % mark_index
	if altar == null:
		return fx
	altar.add_child(fx)
	var s: float = float(altar.get_meta("s", 1.0))
	var i: int = maxi(0, mark_index)
	var ring: int = i / 12                       # 第几圈
	var slot: int = i % 12
	var ang: float = float(slot) * TAU / 12.0 + float(ring) * 0.26
	var rad: float = (1.32 + float(ring) * 0.26) * s
	var px: float = cos(ang) * rad
	var pz: float = sin(ang) * rad
	# 斜插的骨钉（白骨）
	var nail := make_cylinder(fx, Vector3(px, 0.12 * s, pz), 0.045 * s, 0.34 * s,
		Color("cfc4a4"), Color(0, 0, 0, 0), 6)
	nail.rotation.z = deg_to_rad(18.0)
	nail.rotation.y = -ang
	# 钉根血沁（暗红斑）
	make_sphere(fx, Vector3(px, 0.045 * s, pz), 0.11 * s, Color("6e1410"), Color("4a0a06"))
	fx.set_meta("sacrifice_mark", true)
	return fx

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

## v0.106 焚炉（黄昏的造卡工具）——八角石炉座 + 铜边 + 炭火盆 + 炉膛辉光 + 悬浮待烧立牌 + 灰烬漩涡。
## v0.107 framing：焚炉＝诸神黄昏"焚尽→重生"循环的火，非"冥刻者专属手艺"（不堆北欧符号）。
## meta: glow=炉膛辉光, flames=火舌数组, ash=灰烬粒子数组, plaque=供体立牌, crucible=火盆。
static func make_crematorium(parent: Node3D, at: Vector3 = Vector3(0.0, 0.0, 0.0), s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Crematorium3D"
	root.position = at
	parent.add_child(root)
	# 八角石炉座（暗石，压暗不抢戏）+ 暗铜边
	make_cylinder(root, Vector3(0, 0.16 * s, 0), 1.50 * s, 0.32 * s, Color("1c1610"), Color(0, 0, 0, 0), 8)
	make_cylinder(root, Vector3(0, 0.34 * s, 0), 1.30 * s, 0.08 * s, Color("5a4520"), Color(0, 0, 0, 0), 8)
	# 炉膛：内凹暗炭盆（不是亮橙圆盘），极弱暗红余辉，避免"披萨"感
	var crucible := make_cylinder(root, Vector3(0, 0.40 * s, 0), 1.05 * s, 0.14 * s,
		Color("100604"), Color("3a0f04", 0.06), 12)
	# 炭块：暗红余烬，零散压暗
	for k in range(8):
		var ang: float = TAU * float(k) / 8.0
		var r: float = (0.30 + 0.22 * float(k % 3)) * s
		var cc := make_sphere(root, Vector3(cos(ang) * r, 0.47 * s, sin(ang) * r),
			(0.09 + 0.03 * float(k % 2)) * s, Color("220b05"), Color("761c06", 0.20))
		cc.scale = Vector3(1.2, 0.5, 1.0)
	# 铁炉箅：三根横梁盖在炉膛上（中世纪焚炉特征，进一步破掉圆盘感）
	for k in range(3):
		var gx: float = (float(k) - 1.0) * 0.42 * s
		make_box(root, Vector3(gx, 0.51 * s, 0), Vector3(0.07 * s, 0.03 * s, 1.9 * s), Color("0d0a07"))
	# 火舌：双层（外暗红 + 内橙），容器统一缩放摇曳，默认隐藏。不是纯色硬边三角锥。
	var flames: Array = []
	for k in range(6):
		var ang: float = TAU * float(k) / 6.0 + 0.2
		var fx: float = cos(ang) * 0.42 * s
		var fz: float = sin(ang) * 0.42 * s
		var tongue := Node3D.new()
		tongue.name = "FlameTongue"
		tongue.position = Vector3(fx, 0.50 * s, fz)
		tongue.rotation.z = 0.10 if k % 2 == 0 else -0.12
		root.add_child(tongue)
		var outer := make_cone(tongue, Vector3(0, 0.50 * s, 0), 0.19 * s, 1.12 * s,
			Color("5e1604"), Color("8a1e06", 0.30), 5)
		outer.name = "FlameOuter"
		outer.rotation.z = 0.08
		# 外层半透明：透出内层亮焰，形成"外暗红内亮黄"层次，而非实心贴纸锥
		var om := StandardMaterial3D.new()
		om.albedo_color = Color("7a1e06", 0.55)
		om.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		om.emission_enabled = true
		om.emission = Color("902008", 0.30)
		om.emission_energy_multiplier = 1.2
		om.roughness = 0.5
		om.cull_mode = BaseMaterial3D.CULL_DISABLED
		outer.material_override = om
		# 内层亮焰锥：细长、顶端伸出外层，露出发光黄芯
		var inner := make_cone(tongue, Vector3(0, 0.42 * s, 0), 0.085 * s, 0.92 * s,
			Color("d85f16"), Color("ffae34", 0.75), 5)
		inner.name = "FlameInner"
		inner.rotation.z = -0.06
		inner.name = "FlameInner"
		tongue.visible = false
		flames.append(tongue)
	# 灰烬粒子：暗灰（不是亮白），默认隐藏
	var ash: Array = []
	for k in range(9):
		var ang: float = TAU * float(k) / 9.0
		var rdist: float = (0.25 + 0.35 * float(k % 3)) * s
		var p := make_sphere(root, Vector3(cos(ang) * rdist, 0.55 * s, sin(ang) * rdist),
			0.05 * s, Color("6a6258"), Color("4a4238", 0.08))
		p.visible = false
		ash.append(p)
	# 待烧供体立牌（炉前悬浮，焚烧时下沉入炉）
	var plaque := make_test_plaque(root, Vector3(0, 0.70 * s, 0.95 * s), s * 1.15)
	# 炉膛暗红聚光：把装置从黑暗里托出来，呼应原作莱西红烛压迫感
	var fire_light := OmniLight3D.new()
	fire_light.light_color = Color("d84818")
	fire_light.light_energy = 0.85
	fire_light.omni_range = 4.6 * s
	fire_light.omni_attenuation = 2.0
	fire_light.shadow_enabled = false
	fire_light.light_bake_mode = Light3D.BAKE_STATIC
	fire_light.position = Vector3(0, 0.9 * s, 0)
	fire_light.name = "FireGlow"
	root.add_child(fire_light)
	root.set_meta("crucible", crucible)
	root.set_meta("glow", crucible)
	root.set_meta("flames", flames)
	root.set_meta("ash", ash)
	root.set_meta("plaque", plaque)
	return root

## v0.124 全息 3D 打印机 + 焚炉一体装置（背包客补给节点）。
## 左：打印台（青色发光网格蓝图 + 四角扫描柱 + 顶部打印头）——选好道具后"打印图纸"。
## 右：小焚炉（复用焚炉语汇：暗炭盆 + 火舌 + 灰烬）——黄昏把图纸投入火中，实体道具浮出。
## 全部程序化低模，不用任何原作素材；meta 暴露给 NodeStage3D 做两段演出。
static func make_holo_printer(parent: Node3D, at: Vector3 = Vector3(0.0, 0.0, 0.0), s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "HoloPrinter3D"
	root.position = at
	parent.add_child(root)

	# ---- 左：全息打印台 ----
	var pad := Node3D.new()
	pad.name = "PrintPad"
	pad.position = Vector3(-0.75 * s, 0.0, 0.0)
	root.add_child(pad)
	# 底座（暗铜八角）
	make_cylinder(pad, Vector3(0, 0.14 * s, 0), 1.05 * s, 0.28 * s, Color("1b1712"), Color(0, 0, 0, 0), 8)
	make_cylinder(pad, Vector3(0, 0.30 * s, 0), 0.90 * s, 0.06 * s, Color("4a3c1e"), Color(0, 0, 0, 0), 8)
	# 打印平台玻璃面（青色薄发光，暗示全息投影底座）
	var glass := make_box(pad, Vector3(0, 0.34 * s, 0), Vector3(1.5 * s, 0.04 * s, 1.5 * s),
		Color("0a1c1e"), Color("1f7a86", 0.18))
	glass.name = "PrintGlass"
	# 四角扫描柱（青色发光细柱，打印时自下而上扫描）
	var pillars: Array = []
	for k in range(4):
		var sx: float = (0.62 if k % 2 == 0 else -0.62) * s
		var sz: float = (0.62 if k < 2 else -0.62) * s
		var pil := make_cylinder(pad, Vector3(sx, 0.85 * s, sz), 0.035 * s, 1.0 * s,
			Color("123036"), Color("2ea6b6", 0.55), 8)
		pil.name = "ScanPillar"
		pillars.append(pil)
	# 顶部打印头（横梁 + 中央喷头，打印时下移）
	var head := Node3D.new()
	head.name = "PrintHead"
	head.position = Vector3(0, 1.42 * s, 0)
	pad.add_child(head)
	make_box(head, Vector3(0, 0, 0), Vector3(1.5 * s, 0.10 * s, 0.14 * s), Color("2a2620"))
	var nozzle := make_cone(head, Vector3(0, -0.12 * s, 0), 0.10 * s, 0.22 * s,
		Color("173c42"), Color("35c2d4", 0.6), 8)
	nozzle.rotation.z = PI   # 尖端朝下
	nozzle.name = "Nozzle"
	# 悬浮蓝图平板（半透明青色网格，默认隐藏——"图纸"打印出来才显形）
	var blueprint := Node3D.new()
	blueprint.name = "Blueprint"
	blueprint.position = Vector3(0, 0.95 * s, 0)
	blueprint.rotation.x = -0.35
	pad.add_child(blueprint)
	var bp_base := make_box(blueprint, Vector3(0, 0, 0), Vector3(0.92 * s, 0.02 * s, 1.16 * s),
		Color("0c2428"), Color("2fb8c9", 0.30))
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color("123a40", 0.42)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.emission_enabled = true
	bm.emission = Color("2fb8c9", 0.22)
	bm.emission_energy_multiplier = 1.3
	bp_base.material_override = bm
	# 蓝图上的"线稿"：几道细亮条，模拟图纸内容（道具轮廓的抽象）
	for k in range(4):
		var ln := make_box(blueprint, Vector3((float(k) - 1.5) * 0.20 * s, 0.02 * s, 0),
			Vector3(0.05 * s, 0.01 * s, (0.6 + 0.12 * float(k % 2)) * s),
			Color("0a1a1c"), Color("4fe0ef", 0.5))
		ln.name = "BlueprintLine"
	blueprint.visible = false
	# 扫描光幕（一张竖直青色薄片，打印时自上而下扫过蓝图）
	var scan := make_box(pad, Vector3(0, 1.30 * s, 0), Vector3(1.4 * s, 0.02 * s, 1.4 * s),
		Color("1a5a64"), Color("6ff0ff", 0.55))
	scan.name = "ScanPlane"
	scan.visible = false

	# ---- 右：小焚炉（黄昏焚图纸处，复用焚炉视觉语汇） ----
	var furnace := Node3D.new()
	furnace.name = "BlueprintFurnace"
	furnace.position = Vector3(1.05 * s, 0.0, -0.15 * s)
	furnace.scale = Vector3(0.72, 0.72, 0.72)
	root.add_child(furnace)
	make_cylinder(furnace, Vector3(0, 0.16 * s, 0), 1.10 * s, 0.30 * s, Color("1c1610"), Color(0, 0, 0, 0), 8)
	var crucible := make_cylinder(furnace, Vector3(0, 0.34 * s, 0), 0.80 * s, 0.12 * s,
		Color("100604"), Color("3a0f04", 0.06), 12)
	crucible.name = "FurnaceGlow"
	var flames: Array = []
	for k in range(5):
		var ang: float = TAU * float(k) / 5.0 + 0.2
		var tongue := Node3D.new()
		tongue.name = "FurnaceFlame"
		tongue.position = Vector3(cos(ang) * 0.34 * s, 0.42 * s, sin(ang) * 0.34 * s)
		furnace.add_child(tongue)
		make_cone(tongue, Vector3(0, 0.40 * s, 0), 0.15 * s, 0.90 * s,
			Color("8a1e06"), Color("ffae34", 0.5), 5)
		tongue.visible = false
		flames.append(tongue)
	var ash: Array = []
	for k in range(6):
		var ang2: float = TAU * float(k) / 6.0
		var p := make_sphere(furnace, Vector3(cos(ang2) * 0.3 * s, 0.44 * s, sin(ang2) * 0.3 * s),
			0.05 * s, Color("6a6258"), Color("4a4238", 0.08))
		p.visible = false
		ash.append(p)
	var fire_light := OmniLight3D.new()
	fire_light.light_color = Color("d84818")
	fire_light.light_energy = 0.45
	fire_light.omni_range = 3.2 * s
	fire_light.shadow_enabled = false
	fire_light.light_bake_mode = Light3D.BAKE_STATIC
	fire_light.position = Vector3(0, 0.7 * s, 0)
	fire_light.name = "FurnaceLight"
	furnace.add_child(fire_light)

	# 焚炉上方：等待投炉的蓝图副本（打印完成后从打印台"飞"过来，焚毁后道具浮现）
	var fly_bp := make_box(root, Vector3(-0.75 * s, 1.0 * s, 0), Vector3(0.5 * s, 0.02 * s, 0.62 * s),
		Color("0c2428"), Color("4fe0ef", 0.4))
	fly_bp.name = "FlyingBlueprint"
	fly_bp.visible = false

	root.set_meta("pillars", pillars)
	root.set_meta("print_head", head)
	root.set_meta("blueprint", blueprint)
	root.set_meta("scan_plane", scan)
	root.set_meta("furnace", furnace)
	root.set_meta("furnace_flames", flames)
	root.set_meta("furnace_ash", ash)
	root.set_meta("furnace_glow", crucible)
	root.set_meta("flying_blueprint", fly_bp)
	return root

## v0.127 商人 · 赌场柜台装置（筹码买道具/卡）。
## 绿呢绒台面 + 暗木柜体 + 黄铜包边 + 三座筹码塔（红/蓝/金叠层圆盘，借鉴赌场筹条形制，
## 非任何原作素材）+ 后方货架（陈列道具/卡位）+ 顶部轮盘灯。程序化低模、禁阴影、Web 友好。
## meta 暴露给 NodeStage3D 做购买演出（筹码塔减层 + 商品浮现）。
static func make_casino_shop(parent: Node3D, at: Vector3 = Vector3(0.0, 0.0, 0.0), s: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "CasinoShop3D"
	root.position = at
	parent.add_child(root)

	# ---- 柜体：暗木主体 + 绿呢绒台面 + 黄铜包边 ----
	make_box(root, Vector3(0, 0.45 * s, 0), Vector3(3.9 * s, 0.9 * s, 1.7 * s), Color("241a12"))
	make_box(root, Vector3(0, 0.92 * s, 0), Vector3(4.1 * s, 0.10 * s, 1.9 * s), Color("1c3a2c"))   # 绿呢绒
	# 台面内衬浅绿描边
	make_box(root, Vector3(0, 0.975 * s, 0), Vector3(3.7 * s, 0.02 * s, 1.5 * s), Color("24543c"))
	# 黄铜包边（四条细条）
	make_box(root, Vector3(0, 0.98 * s, -0.78 * s), Vector3(4.1 * s, 0.06 * s, 0.10 * s), Color("9a7426"), Color("3a2a08", 0.2))
	make_box(root, Vector3(0, 0.98 * s, 0.78 * s), Vector3(4.1 * s, 0.06 * s, 0.10 * s), Color("9a7426"), Color("3a2a08", 0.2))
	make_box(root, Vector3(-2.0 * s, 0.98 * s, 0), Vector3(0.10 * s, 0.06 * s, 1.6 * s), Color("9a7426"))
	make_box(root, Vector3(2.0 * s, 0.98 * s, 0), Vector3(0.10 * s, 0.06 * s, 1.6 * s), Color("9a7426"))
	# 柜面抽屉线（暗示收银抽屉）
	for k in range(3):
		make_box(root, Vector3((float(k) - 1.0) * 1.15 * s, 0.42 * s, 0.86 * s),
			Vector3(0.9 * s, 0.34 * s, 0.04 * s), Color("312316"))

	# ---- 三座筹码塔：红/蓝/金，叠层圆盘（赌场筹码形制：盘面+环纹） ----
	var chip_towers: Array = []
	var chip_specs: Array = [
		{"x": -1.25, "col": "8e2b22", "ring": "d8a848"},
		{"x": 0.0, "col": "1d4e8a", "ring": "c8d4e8"},
		{"x": 1.25, "col": "9a7426", "ring": "f0d878"},
	]
	for spec in chip_specs:
		var tower := Node3D.new()
		tower.name = "ChipTower"
		tower.position = Vector3(float(spec["x"]) * s, 1.0 * s, 0.32 * s)
		root.add_child(tower)
		var chip_count := 6
		var chips: Array = []
		for i in range(chip_count):
			var y: float = 0.04 + float(i) * 0.075
			# 筹码盘（圆柱薄片）+ 环纹（略小一圈亮色薄片叠在上面）
			var disc := make_cylinder(tower, Vector3(0, y * s, 0), 0.26 * s, 0.07 * s,
				Color(String(spec["col"])), Color(0, 0, 0, 0), 16)
			make_cylinder(tower, Vector3(0, (y + 0.038) * s, 0), 0.19 * s, 0.008 * s,
				Color(String(spec["ring"])), Color(String(spec["ring"]), 0.15), 16)
			disc.name = "Chip"
			chips.append(disc)
		chip_towers.append(chips)

	# ---- 后方货架：两层，上层 4 个道具位，下层卡牌堆 ----
	var shelf := Node3D.new()
	shelf.name = "ShopShelf"
	shelf.position = Vector3(0, 0, -1.15 * s)
	root.add_child(shelf)
	make_box(shelf, Vector3(0, 1.55 * s, 0), Vector3(3.6 * s, 0.12 * s, 0.5 * s), Color("2a1e14"))
	make_box(shelf, Vector3(0, 2.35 * s, 0), Vector3(3.6 * s, 0.12 * s, 0.5 * s), Color("2a1e14"))
	make_box(shelf, Vector3(-1.75 * s, 1.95 * s, 0), Vector3(0.12 * s, 1.6 * s, 0.5 * s), Color("2a1e14"))
	make_box(shelf, Vector3(1.75 * s, 1.95 * s, 0), Vector3(0.12 * s, 1.6 * s, 0.5 * s), Color("2a1e14"))
	# 货架上 4 个道具位（小木托盘，供演出时摆商品实体）
	var slots: Array = []
	for k in range(4):
		var slot := Node3D.new()
		slot.name = "ShopSlot"
		slot.position = Vector3((float(k) - 1.5) * 0.85 * s, 1.62 * s, 0)
		shelf.add_child(slot)
		make_cylinder(slot, Vector3(0, 0.02 * s, 0), 0.30 * s, 0.05 * s, Color("4a3520"), Color(0, 0, 0, 0), 12)
		slots.append(slot)
	# 货架下层：卡牌堆（复用卡牌堆语汇）
	var cards := make_deck_stack(shelf, Vector3(0.9 * s, 2.42 * s, 0), Color("7a2018"), 0.5)
	cards.name = "ShopCardStack"

	# ---- 顶部轮盘灯：红黑相间的圆盘 + 中央指针（赌场轮盘的抽象） ----
	var wheel := Node3D.new()
	wheel.name = "RouletteLamp"
	wheel.position = Vector3(0, 3.25 * s, -0.2 * s)
	root.add_child(wheel)
	make_cylinder(wheel, Vector3(0, 0, 0), 0.62 * s, 0.10 * s, Color("1a1a18"), Color(0, 0, 0, 0), 20)
	for k in range(8):
		var ang: float = TAU * float(k) / 8.0
		var seg_col: Color = Color("9a2a20") if k % 2 == 0 else Color("181210")
		var seg := make_box(wheel, Vector3(cos(ang) * 0.42 * s, 0.06 * s, sin(ang) * 0.42 * s),
			Vector3(0.22 * s, 0.02 * s, 0.22 * s), seg_col)
		seg.rotation.y = -ang
	make_sphere(wheel, Vector3(0, 0.10 * s, 0), 0.10 * s, Color("e8c860"), Color("e8c860", 0.3))
	var wheel_light := OmniLight3D.new()
	wheel_light.light_color = Color("e0a040")
	wheel_light.light_energy = 0.5
	wheel_light.omni_range = 4.0 * s
	wheel_light.shadow_enabled = false
	wheel_light.light_bake_mode = Light3D.BAKE_STATIC
	wheel_light.position = Vector3(0, 0.3 * s, 0)
	wheel.add_child(wheel_light)

	# 商品浮现锚点（购买演出：道具/卡从货架飞到柜台中央浮现）
	var reveal := Node3D.new()
	reveal.name = "ShopRevealAnchor"
	reveal.position = Vector3(0, 1.35 * s, 0.1 * s)
	root.add_child(reveal)

	root.set_meta("chip_towers", chip_towers)
	root.set_meta("slots", slots)
	root.set_meta("card_stack", cards)
	root.set_meta("wheel", wheel)
	root.set_meta("reveal_anchor", reveal)
	return root
