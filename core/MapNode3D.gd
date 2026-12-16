extends Node3D
## v0.141 实体地图节点工厂 —— 把原来 2D 圆片图标立成真正的低模 3D 实体。
## 按节点类型生成不同造型（剑碑/篝火/帐篷/法阵/骷髅图腾…），程序材质、零外部资源。
## 复用 Stage3DFactory 的 make_* 家族，与战斗桌面同一套视觉语言。俯视斜角下靠
## 顶面造型 + 侧面厚度 + 自发光 + 石座投影体现实体感。

const F := preload("res://core/Stage3DFactory.gd")
const MapGraph := preload("res://core/MapGraph.gd")

# 主题色（与 MapArt.THEMES 对齐）——v0.141 提亮：暗桌面上石座必须比背景亮才跳得出。
const STONE := Color("8a8172")
const STONE_D := Color("655d50")
const WOOD := Color("8a6238")
const WOOD_D := Color("63421f")
const IRON := Color("c2c8ce")
const GOLD := Color("e0bc54")
const GOLD_HI := Color("ffd97a")
const EMBER := Color("ff7b2e")
const RUBY := Color("d8392f")
const AMETHYST := Color("a978d8")
const BONE := Color("efe6cc")

## 建一个节点实体。type 用 MapGraph 的原始 node_type；theme 用于首领/主题着色。
static func create(type: String, theme: String = "plague", fine: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "NodeEntity"
	root.set_meta("node_type", type)              # v0.142 T1：供 apply_state 尺寸分级读取
	var tint: Color = MapGraph.node_color(type)   # v0.142 T1：节点语义色
	# 通用石座（俯视下先看到它，给"钉在纸上的实体"感）——加微弱自发光，暗桌面上仍可辨。
	F.make_cylinder(root, Vector3(0, 0.055, 0), 0.30, 0.11, STONE_D, Color("2a2418"), 10)
	F.make_cylinder(root, Vector3(0, 0.12, 0), 0.255, 0.03, STONE, Color("3a3224"), 10)
	# v0.142 T1：主题色座环——俯视第一眼靠颜色分辨节点类型（治"尺寸颜色无区分"）。
	var ring := F.make_cylinder(root, Vector3(0, 0.14, 0), 0.285, 0.014, tint, tint, 14)
	ring.name = "TypeRing"
	var ring_mat := ring.material_override as StandardMaterial3D
	if ring_mat != null:
		ring_mat.emission_enabled = true
		ring_mat.emission = tint
		ring_mat.emission_energy_multiplier = 0.55
	# 投影暗盘（贴纸面，强化坐落感）
	var shadow := F.make_cylinder(root, Vector3(0, 0.021, 0), 0.34, 0.006, Color("1a1108", 0.55), Color(0,0,0,0), 12)
	shadow.name = "Shadow"
	match type:
		"start":     _build_start(root)
		"battle":    _build_swords(root, false)
		"elite":     _build_swords(root, true)
		"campfire", "steam_room", "graveyard": _build_campfire(root, type)
		"lightning": _build_lightning(root)
		"magic_circle": _build_magic_circle(root)
		"merchant", "packrat": _build_tent(root)
		"event":     _build_question(root)
		"plague", "death", "famine", "war", "final_boss": _build_boss(root, type, theme)
		_:           _build_question(root)
	if fine:
		_fine_details(root, type)
	# v0.142 T1：顶部主题色标识（俯视下"这格是什么"一眼可读，对应原作戴面具的角色感）。
	_add_tint_crest(root, type, tint)
	return root

## 节点顶部的语义色小旗/宝珠——不同 tier 用不同高度，强化分量差异。
static func _add_tint_crest(root: Node3D, type: String, tint: Color) -> void:
	var tier := MapGraph.node_tier(type)
	var y := 0.70 + float(tier) * 0.10
	if tier >= 2:
		# 精英/首领：顶部悬一颗主题色宝珠（发光）
		F.make_sphere(root, Vector3(0, y, 0), 0.055, tint, tint)
	else:
		# 普通格：一面小型主题色三角旗，斜插在石座侧
		var flag := F.make_box(root, Vector3(0.0, 0.62, 0.0), Vector3(0.13, 0.10, 0.02), tint, tint)
		flag.rotation.z = 0.18

static func _build_start(root: Node3D) -> void:
	F.make_cylinder(root, Vector3(0, 0.30, 0), 0.10, 0.36, STONE, Color(0,0,0,0), 8)
	F.make_box(root, Vector3(0, 0.52, 0), Vector3(0.04, 0.16, 0.10), GOLD, GOLD_HI.darkened(0.5))
	F.make_box(root, Vector3(0.09, 0.52, 0), Vector3(0.18, 0.11, 0.012), GOLD_HI, GOLD)

static func _build_swords(root: Node3D, elite: bool) -> void:
	# 交叉双剑：细长铁刃 + 木柄 + 护手，俯视呈 X
	for sgn in [-1.0, 1.0]:
		var blade := F.make_box(root, Vector3(sgn * 0.09, 0.34, 0), Vector3(0.045, 0.42, 0.03), IRON)
		blade.rotation.z = sgn * 0.42
		var grip := F.make_box(root, Vector3(sgn * 0.17, 0.16, 0), Vector3(0.035, 0.14, 0.035), WOOD_D)
		grip.rotation.z = sgn * 0.42
		F.make_box(root, Vector3(sgn * 0.13, 0.235, 0), Vector3(0.12, 0.028, 0.045), GOLD if elite else STONE_D)
	if elite:
		F.make_sphere(root, Vector3(0, 0.62, 0), 0.075, RUBY, RUBY)

static func _build_campfire(root: Node3D, _type: String) -> void:
	# 石圈 + 交叉木柴 + 火焰锥 + 自发光
	for i in range(6):
		var a := float(i) / 6.0 * TAU
		F.make_box(root, Vector3(cos(a) * 0.21, 0.155, sin(a) * 0.21), Vector3(0.09, 0.07, 0.09), STONE)
	for sgn in [-1.0, 1.0]:
		var log := F.make_box(root, Vector3(0, 0.20, 0), Vector3(0.34, 0.055, 0.055), WOOD_D)
		log.rotation.y = sgn * 0.7
	F.make_cone(root, Vector3(0, 0.34, 0), 0.11, 0.30, EMBER, EMBER, 7)
	F.make_cone(root, Vector3(0, 0.44, 0), 0.06, 0.18, GOLD_HI, GOLD_HI, 7)

static func _build_lightning(root: Node3D) -> void:
	F.make_cylinder(root, Vector3(0, 0.30, 0), 0.085, 0.34, STONE_D, Color(0,0,0,0), 6)
	# 折线闪电（三段错开的自发光盒）
	F.make_box(root, Vector3(0.03, 0.56, 0), Vector3(0.07, 0.18, 0.03), GOLD_HI, GOLD_HI)
	F.make_box(root, Vector3(-0.03, 0.46, 0), Vector3(0.09, 0.07, 0.03), GOLD_HI, GOLD_HI)
	F.make_box(root, Vector3(0.02, 0.37, 0), Vector3(0.07, 0.07, 0.03), GOLD_HI, GOLD_HI)

static func _build_magic_circle(root: Node3D) -> void:
	# 石环 + 中心紫水晶
	for i in range(8):
		var a := float(i) / 8.0 * TAU
		F.make_box(root, Vector3(cos(a) * 0.20, 0.16, sin(a) * 0.20), Vector3(0.07, 0.06, 0.07), STONE)
	F.make_cone(root, Vector3(0, 0.34, 0), 0.10, 0.34, AMETHYST, AMETHYST, 6)

static func _build_tent(root: Node3D) -> void:
	# 摊位帐篷：四角柱 + 顶篷锥 + 台面
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			F.make_box(root, Vector3(sx * 0.19, 0.27, sz * 0.19), Vector3(0.035, 0.28, 0.035), WOOD_D)
	F.make_cone(root, Vector3(0, 0.52, 0), 0.30, 0.24, Color("8c3a2e"), Color(0,0,0,0), 4)
	F.make_box(root, Vector3(0, 0.20, 0.14), Vector3(0.40, 0.05, 0.12), WOOD)
	F.make_sphere(root, Vector3(-0.10, 0.27, 0.14), 0.045, GOLD, GOLD)

static func _build_question(root: Node3D) -> void:
	# 木牌立杆 + 牌面 + 问号点（俯视看牌面）
	F.make_cylinder(root, Vector3(0, 0.32, 0), 0.035, 0.40, WOOD_D, Color(0,0,0,0), 6)
	F.make_box(root, Vector3(0, 0.55, 0), Vector3(0.30, 0.22, 0.035), WOOD)
	F.make_sphere(root, Vector3(0, 0.62, 0.03), 0.035, GOLD_HI, GOLD_HI)
	F.make_box(root, Vector3(0, 0.52, 0.03), Vector3(0.035, 0.07, 0.02), GOLD_HI)

static func _build_boss(root: Node3D, type: String, theme: String) -> void:
	# 骷髅图腾柱：石柱 + 骨首 + 主题色眼窝 + 两侧烛火（首领明显更高）
	var tint := _boss_tint(theme, type)
	F.make_cylinder(root, Vector3(0, 0.42, 0), 0.13, 0.60, STONE_D, Color(0,0,0,0), 8)
	F.make_box(root, Vector3(0, 0.74, 0), Vector3(0.34, 0.08, 0.22), tint)
	F.make_sphere(root, Vector3(0, 0.90, 0), 0.16, BONE)
	# 眼窝（发光主题色）
	F.make_box(root, Vector3(-0.06, 0.92, 0.13), Vector3(0.05, 0.05, 0.02), tint, tint)
	F.make_box(root, Vector3(0.06, 0.92, 0.13), Vector3(0.05, 0.05, 0.02), tint, tint)
	if type == "final_boss":
		F.make_cone(root, Vector3(0, 1.16, 0), 0.09, 0.22, GOLD_HI, GOLD_HI, 6)
	for sx in [-1.0, 1.0]:
		F.make_cylinder(root, Vector3(sx * 0.24, 0.20, 0.12), 0.045, 0.16, BONE)
		F.make_cone(root, Vector3(sx * 0.24, 0.32, 0.12), 0.035, 0.10, EMBER, EMBER, 6)

static func _boss_tint(theme: String, type: String) -> Color:
	match theme:
		"death": return Color("9fb0a0")
		"famine": return Color("c9a544")
		"war": return RUBY
		"dusk": return GOLD_HI
	match type:
		"plague": return Color("7f9b3a")
		"death": return Color("9fb0a0")
		"famine": return Color("c9a544")
		"war": return RUBY
		"final_boss": return GOLD_HI
	return Color("8a7f6b")

static func _fine_details(root: Node3D, type: String) -> void:
	# 精细档给石座加一圈铜钉，强化"实体锻造"感
	for i in range(6):
		var a := float(i) / 6.0 * TAU
		F.make_sphere(root, Vector3(cos(a) * 0.27, 0.145, sin(a) * 0.27), 0.022, GOLD)

## 状态表现：current 抬升+金环，reachable 呼吸金环，visited 常亮，locked 压暗。
## 返回供 tick 做呼吸用的节点（光环 mesh）。
static func apply_state(root: Node3D, state: String) -> void:
	var ring := root.get_node_or_null("StateRing")
	if ring == null:
		ring = F.make_cylinder(root, Vector3(0, 0.028, 0), 0.40, 0.012, GOLD_HI, GOLD_HI, 16)
		ring.name = "StateRing"
	var mat := ring.material_override as StandardMaterial3D
	match state:
		"current":
			ring.visible = true
			mat.albedo_color = GOLD_HI
			mat.emission = GOLD_HI
			mat.emission_energy_multiplier = 2.2
		"reachable":
			ring.visible = true
			mat.albedo_color = GOLD
			mat.emission = GOLD
			mat.emission_energy_multiplier = 1.2
		"visited":
			ring.visible = true
			mat.albedo_color = Color("6a5a3a")
			mat.emission = Color(0,0,0,0)
			mat.emission_energy_multiplier = 0.0
		_:
			ring.visible = false
	# v0.142 T1：尺寸分级——Boss/精英显著更大，一眼看出分量（治所有节点一样大的蛛网感）。
	var type_str := String(root.get_meta("node_type", "event"))
	var base := 1.22 * MapGraph.node_scale(type_str)
	root.scale = Vector3.ONE * (base * 1.08 if state == "current" else (base if state == "reachable" else base * 0.93))
