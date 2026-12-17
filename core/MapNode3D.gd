extends Node3D
## v0.147 真换本：一页沙盘的「无标签小实物」节点。
## 遗弃 v0.141/142 的石座 + 语义色环 + 文字标签那套 UI 图标观感（用户骂"杀戮尖塔式"病根）。
## 原作逐帧取证 t4974s：节点是**直接立在羊皮纸上的小物件**——骷髅/篝火/麻袋/石堆/
## 捕兽夹/枯树/图腾立柱，没有统一底座、没有彩环、没有文字。看懂靠"这物件像什么"。
## 这里按 NODE_META 的类型造不同实物造型，程序材质、零外部资源，与战斗桌面同一套木刻语言。

const F := preload("res://core/Stage3DFactory.gd")
const MapGraph := preload("res://core/MapGraph.gd")

# 低饱和木刻配色（与纸面同色系，靠造型而非鲜艳语义色区分类型）
const WOOD := Color("7c5a36")
const WOOD_D := Color("523a20")
const BONE := Color("d9cdb2")
const BONE_D := Color("a99a7c")
const STONE := Color("8d8371")
const STONE_D := Color("5f5748")
const IRON := Color("7b7d7c")
const IRON_D := Color("4d504f")
const EMBER := Color("ff8a38")
const GOLD := Color("d8b26a")
const VOID := Color("191410")
const MOSS := Color("68703f")

## 造一个无标签实物节点。type 用原始 node_type；theme 仅给首领配色微调。
static func create(type: String, theme: String = "plague", fine: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "NodeEntity"
	root.set_meta("node_type", type)              # 供 apply_state 尺寸分级读取
	# 贴地接触淡影：只是"物件坐在纸上"的落影，不是底座、不是光环。
	var shadow := F.make_cylinder(root, Vector3(0, 0.010, 0), 0.20, 0.004, Color("1a1108", 0.38), Color(0,0,0,0), 12)
	shadow.name = "ContactShadow"
	match type:
		"start":                _build_sack(root, fine)          # 近端起点的布袋
		"battle":               _build_mask(root, false, fine)   # 木雕面具伏击点
		"elite":                _build_beartrap(root, fine)      # 捕兽夹
		"campfire":             _build_campfire(root, fine)
		"steam_room":           _build_barrel(root, fine)        # 木桶水房
		"lightning":            _build_rod(root, fine)           # 引雷针
		"magic_circle":         _build_totem(root, fine)         # 图腾石
		"merchant", "packrat":  _build_stall(root, fine)         # 麻袋摊位
		"graveyard":            _build_gravestone(root, fine)    # 小墓碑
		"event":                _build_stonepile(root, fine)     # 石堆/木雕
		"plague", "death", "famine", "war", "final_boss": _build_boss(root, type, theme, fine)
		_:                      _build_stonepile(root, fine)
	# StateRing 现在不是彩色金环，而是物件脚下一圈**柔和暖白接触光斑**
	# （原作暖光下物件自然亮起；只指示当前/可达，不压暗任何节点）。
	var glow := F.make_cylinder(root, Vector3(0, 0.016, 0), 0.34, 0.006,
		Color("ffe0a0", 0.0), Color(0,0,0,0), 18)
	glow.name = "TypeRing"   # 沿用节点名兼容探针；语义已从"色环"改为"暖光脚斑"
	var gm := glow.material_override as StandardMaterial3D
	if gm != null:
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return root

## 起点：束口麻袋（近端布袋状物）
static func _build_sack(root: Node3D, fine: bool) -> void:
	var sack := F.make_sphere(root, Vector3(0, 0.20, 0), 0.20, Color("b9a077"))
	sack.scale = Vector3(1.0, 0.92, 0.85)
	F.make_cylinder(root, Vector3(0, 0.33, 0), 0.10, 0.09, Color("a08860"), Color(0,0,0,0), 8)
	# 束口袋口的褶皱瓣
	for i in range(5):
		var a := float(i) / 5.0 * TAU
		var petal: MeshInstance3D = F.make_cone(root, Vector3(cos(a) * 0.08, 0.39, sin(a) * 0.08), 0.045, 0.10, Color("c4ab80"))
		petal.rotation.z = cos(a) * 0.35
		petal.rotation.x = sin(a) * 0.35
	if fine:
		# 袋口系绳
		F.make_cylinder(root, Vector3(0, 0.37, 0), 0.11, 0.02, WOOD_D, Color(0,0,0,0), 10)

## 战斗/精英：插在纸上的木雕面具（苍白脸 + 黑洞眼 + 缝合嘴 + 枯藤），精英加骨牙项圈。
static func _build_mask(root: Node3D, elite: bool, fine: bool) -> void:
	F.make_cylinder(root, Vector3(0, 0.17, 0), 0.042, 0.34, WOOD_D, Color(0,0,0,0), 6)  # 木桩
	var head := F.make_sphere(root, Vector3(0, 0.43, 0), 0.19, BONE)
	head.scale = Vector3(0.62, 1.0, 0.42)
	head.rotation.x = -0.12
	var jaw := F.make_cone(root, Vector3(0, 0.29, 0.01), 0.11, 0.19, BONE_D)
	jaw.rotation.x = PI
	for sx in [-1.0, 1.0]:
		F.make_sphere(root, Vector3(sx * 0.085, 0.46, -0.10), 0.052, VOID)
		if elite:
			F.make_sphere(root, Vector3(sx * 0.085, 0.46, -0.124), 0.024, EMBER, EMBER)
	F.make_box(root, Vector3(0, 0.34, -0.105), Vector3(0.16, 0.017, 0.012), VOID)
	if fine:
		for i in range(3):
			var st: MeshInstance3D = F.make_box(root, Vector3(-0.05 + i * 0.05, 0.34, -0.112), Vector3(0.010, 0.055, 0.010), BONE_D)
			st.rotation.z = 0.5 if i % 2 == 0 else -0.5
	# 头顶枯藤双角
	for sx in [-1.0, 1.0]:
		var horn: MeshInstance3D = F.make_cone(root, Vector3(sx * 0.10, 0.64, 0), 0.042, 0.18 if elite else 0.12, MOSS)
		horn.rotation.z = sx * -0.42
	if elite:
		for i in range(7):
			var a := float(i) / 7.0 * TAU
			F.make_cone(root, Vector3(cos(a) * 0.16, 0.29, sin(a) * 0.16), 0.024, 0.085, BONE)

## 精英：铁捕兽夹（两片颚 + 齿 + 踏板）
static func _build_beartrap(root: Node3D, fine: bool) -> void:
	F.make_cylinder(root, Vector3(0, 0.03, 0), 0.24, 0.04, IRON_D, Color(0,0,0,0), 14)  # 底板
	for sx in [-1.0, 1.0]:
		var jaw: MeshInstance3D = F.make_box(root, Vector3(sx * 0.16, 0.11, 0), Vector3(0.05, 0.15, 0.42), IRON)
		jaw.rotation.z = sx * 0.9
		if fine:
			for k in range(4):
				F.make_cone(root, Vector3(sx * 0.22, 0.15, -0.15 + k * 0.10), 0.022, 0.09, BONE)
	F.make_cylinder(root, Vector3(0, 0.055, 0), 0.07, 0.02, STONE, Color(0,0,0,0), 10)  # 触发踏板

## 篝火：石圈 + 交叉柴 + 火
static func _build_campfire(root: Node3D, fine: bool) -> void:
	var ring_n := 6 if fine else 4
	for i in range(ring_n):
		var a := float(i) / float(ring_n) * TAU
		F.make_box(root, Vector3(cos(a) * 0.20, 0.055, sin(a) * 0.20), Vector3(0.085, 0.07, 0.085), STONE)
	for sgn in [-1.0, 1.0]:
		var log := F.make_box(root, Vector3(0, 0.09, 0), Vector3(0.32, 0.05, 0.05), WOOD_D)
		log.rotation.y = sgn * 0.7
	F.make_cone(root, Vector3(0, 0.20, 0), 0.10, 0.26, EMBER, EMBER, 7)
	F.make_cone(root, Vector3(0, 0.29, 0), 0.055, 0.16, GOLD, GOLD, 7)

## 木桶水房
static func _build_barrel(root: Node3D, fine: bool) -> void:
	F.make_cylinder(root, Vector3(0, 0.22, 0), 0.17, 0.40, WOOD, Color(0,0,0,0), 10)
	for yy in [0.10, 0.22, 0.34]:
		F.make_cylinder(root, Vector3(0, yy, 0), 0.18, 0.025, IRON_D, Color(0,0,0,0), 10)
	if fine:
		F.make_cylinder(root, Vector3(0, 0.43, 0), 0.15, 0.02, Color("3a4a52"), Color(0,0,0,0), 10)  # 水面

## 引雷针：细金属杆 + 顶球
static func _build_rod(root: Node3D, fine: bool) -> void:
	F.make_cylinder(root, Vector3(0, 0.30, 0), 0.045, 0.56, IRON, Color(0,0,0,0), 8)
	F.make_sphere(root, Vector3(0, 0.62, 0), 0.075, IRON)
	if fine:
		F.make_box(root, Vector3(0, 0.30, -0.10), Vector3(0.03, 0.44, 0.03), IRON_D)

## 图腾石：叠石 + 刻痕
static func _build_totem(root: Node3D, fine: bool) -> void:
	F.make_cylinder(root, Vector3(0, 0.16, 0), 0.15, 0.30, STONE, Color(0,0,0,0), 7)
	F.make_cylinder(root, Vector3(0, 0.36, 0), 0.12, 0.18, STONE_D, Color(0,0,0,0), 7)
	F.make_cone(root, Vector3(0, 0.52, 0), 0.10, 0.14, STONE, Color(0,0,0,0), 6)
	if fine:
		F.make_box(root, Vector3(0, 0.20, -0.15), Vector3(0.12, 0.02, 0.01), VOID)

## 商人摊位：矮木桌 + 麻袋 + 几枚铜板
static func _build_stall(root: Node3D, fine: bool) -> void:
	F.make_box(root, Vector3(0, 0.14, 0), Vector3(0.40, 0.06, 0.28), WOOD)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			F.make_box(root, Vector3(sx * 0.16, 0.07, sz * 0.10), Vector3(0.035, 0.14, 0.035), WOOD_D)
	var sack := F.make_sphere(root, Vector3(-0.10, 0.24, 0), 0.11, Color("b9a077"))
	sack.scale = Vector3(1.0, 0.9, 0.9)
	if fine:
		for k in range(3):
			F.make_cylinder(root, Vector3(0.06 + k * 0.05, 0.19, 0.03), 0.028, 0.012, GOLD, Color(0,0,0,0), 10)

## 小墓碑
static func _build_gravestone(root: Node3D, fine: bool) -> void:
	var st: MeshInstance3D = F.make_box(root, Vector3(0, 0.22, 0), Vector3(0.24, 0.40, 0.08), STONE)
	st.rotation.z = 0.09
	F.make_box(root, Vector3(0, 0.26, -0.045), Vector3(0.05, 0.24, 0.01), STONE_D)
	if fine:
		F.make_box(root, Vector3(0, 0.30, -0.045), Vector3(0.16, 0.045, 0.01), STONE_D)

## 石堆 / 木雕（未知物件）
static func _build_stonepile(root: Node3D, fine: bool) -> void:
	F.make_sphere(root, Vector3(-0.08, 0.09, 0.03), 0.13, STONE).scale = Vector3(1.0, 0.8, 0.9)
	F.make_sphere(root, Vector3(0.10, 0.07, -0.02), 0.11, STONE_D).scale = Vector3(1.0, 0.7, 0.9)
	F.make_sphere(root, Vector3(0.02, 0.18, 0), 0.09, STONE).scale = Vector3(1.0, 0.85, 1.0)
	if fine:
		F.make_cone(root, Vector3(0.18, 0.10, 0.10), 0.05, 0.16, WOOD_D)  # 一段断木

## 首领：远端骷髅图腾立柱（明显更高，一眼是这页尽头的东西）
static func _build_boss(root: Node3D, type: String, theme: String, fine: bool) -> void:
	var tint := _boss_tint(theme, type)
	F.make_cylinder(root, Vector3(0, 0.40, 0), 0.13, 0.66, WOOD_D, Color(0,0,0,0), 8)       # 立柱
	F.make_box(root, Vector3(0, 0.72, 0), Vector3(0.32, 0.08, 0.22), STONE_D)
	var skull := F.make_sphere(root, Vector3(0, 0.87, 0), 0.17, BONE)
	skull.scale = Vector3(0.9, 1.0, 0.8)
	F.make_cone(root, Vector3(0, 0.72, 0.02), 0.10, 0.18, BONE_D).rotation.x = PI
	for sx in [-1.0, 1.0]:
		F.make_sphere(root, Vector3(sx * 0.065, 0.89, -0.13), 0.05, VOID)
		F.make_sphere(root, Vector3(sx * 0.065, 0.89, -0.165), 0.022, tint, tint)  # 主题色眼窝微光
	if type == "final_boss":
		F.make_cone(root, Vector3(0, 1.14, 0), 0.09, 0.20, GOLD, GOLD, 6)
	if fine:
		for sx in [-1.0, 1.0]:
			var horn: MeshInstance3D = F.make_cone(root, Vector3(sx * 0.14, 1.04, 0), 0.045, 0.20, BONE_D)
			horn.rotation.z = sx * -0.5

static func _boss_tint(theme: String, type: String) -> Color:
	match theme:
		"death": return Color("a9b6a4")
		"famine": return Color("cbb05a")
		"war": return Color("c8564a")
		"dusk": return Color("f0d488")
	match type:
		"plague": return Color("93ac52")
		"final_boss": return Color("f0d488")
	return Color("9a8f78")

## 状态表现：暖光全可见——绝不压暗任何节点。current/reachable/visited/locked
## 只做轻微抬升与缩放分级 + 脚下暖光脚斑；位置主要靠棋子指示（原作点选式）。
static func apply_state(root: Node3D, state: String) -> void:
	var scale_mul := 1.0
	var glow_a := 0.0
	match state:
		"current":  scale_mul = 1.10; glow_a = 0.34
		"reachable":scale_mul = 1.04; glow_a = 0.18
		"visited":  scale_mul = 0.97
		"locked":   scale_mul = 0.94
		"dim":      scale_mul = 0.97                 # 兼容旧调用：不再压黑，等同普通
	var t := String(root.get_meta("node_type", "event"))
	var base := MapGraph.node_scale(t)
	root.scale = Vector3.ONE * (base * scale_mul)
	var glow := root.get_node_or_null("TypeRing") as MeshInstance3D
	if glow != null:
		var gm := glow.material_override as StandardMaterial3D
		if gm != null:
			gm.albedo_color = Color("ffe0a0", glow_a)
			gm.emission_enabled = glow_a > 0.0
			gm.emission = Color("ffcf88")
			gm.emission_energy_multiplier = glow_a * 1.2
