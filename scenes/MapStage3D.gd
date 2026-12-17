extends Node3D
## 第 1 章地图的 3D 舞台 —— 低模桌面 + 两端卷起的羊皮纸卷轴 + 实体地图内容。
## v0.141 实体化重做：节点从 2D 圆片立成真正的 3D 造型（MapNode3D）、松树 3D 低模、
## 路径做成纸面刻痕、相机改俯视斜角 + 轻微景深呼吸。2D 层只保留透明点击热区 + HUD。
## 桌面/卷轴/棋子/相机等基础件沿用共用工厂，与战斗桌面同一套视觉语言。

const Factory := preload("res://core/Stage3DFactory.gd")
const PerfGuard := preload("res://core/PerfGuard.gd")
const Stage3DUtil := preload("res://core/Stage3DUtil.gd")
const MapNode3D := preload("res://core/MapNode3D.gd")
const PAPER_COLOR := Color("c9b184")

var camera: Camera3D = null
var paper_plane: MeshInstance3D = null
var pawn: Node3D = null
var _built: bool = false
var _content: Node3D = null          # v0.141 实体内容根节点（节点/松树/路径）
var _node_entities: Dictionary = {}   # id -> Node3D
var _path_segments: Array = []        # v0.142 T2：[[mesh, from_id, to_id], ...] 连线三态
var _lit_path_rate: float = 0.0       # v0.142 T2：可达路径脉冲相位
var _breath_t: float = 0.0           # 相机呼吸相位
var _breath_base_size: float = 13.0
var _breath_base_pos: Vector3 = Vector3.ZERO
# v0.142 T2 灯串入场：时间驱动（不依赖 tween，headless/低帧率/真机一致）。
var _reveal_active: bool = false
var _reveal_t: float = 0.0
var _reveal_gap: float = 0.09
var _reveal_fade: float = 0.22
var _node_reveal: Dictionary = {}   # id -> {"layer":int, "base":float}

func _ready() -> void:
	build()

func _process(delta: float) -> void:
	# v0.141：空间呼吸交给纸面微光与节点自发光（相机保持静止，避免破坏 2D 热区↔3D 对齐）。
	_breath_t += delta * 0.55
	if paper_plane != null and is_instance_valid(paper_plane):
		var mat := paper_plane.material_override as StandardMaterial3D
		if mat != null:
			mat.emission = Color("3a2a12")
			mat.emission_energy_multiplier = 0.10 + sin(_breath_t) * 0.04
	# v0.142 T2：可达路径脉冲（灯串/引导感）
	_tick_path_pulse(_breath_t)
	_tick_reveal(delta)

func build() -> void:
	if _built:
		return
	_built = true
	PerfGuard.apply_fps_cap()
	var fine := PerfGuard.show_fine_props()
	# v0.141：斜俯视（俯角约 58°）——垂直俯视下立体造型会塌成圆片，斜角才露侧面厚度。
	# 2D 热区↔3D 实体对齐靠 screen_to_world 反投影（已测往返误差 0），与相机角度无关。
	# v0.147：一页沙盘集中在纸面中央窄带，相机拉近（size 13→10.8）让这页占满画面，
	# 斜俯视约 55° 保持原作"低头看桌上纸"的机位（height 9 / z 6 已由 look_at 形成俯角）。
	camera = Factory.make_camera(self, "MapCamera", 10.8, 9.0, 6.0, -0.04)
	_breath_base_size = camera.size
	_breath_base_pos = camera.position
	Factory.make_tabletop(self)
	Factory.make_brass_corners(self)
	_build_scroll()
	# v0.148：删掉纸面左右两支穿帮白蜡烛（用户指出"两个蜡烛穿帮且不美观"）。
	# 原作暖光来自桌角氛围烛光，不是摆在游戏沙盘纸面上的道具；点光 make_lights 保留供暖色照射。
	Factory.make_lights(self)
	# v0.141：地图专用柔和天光（不改共用工厂，避免影响战斗）——整张纸面均匀可读，
	# 否则下半屏节点坐在暗桌面上、立体造型全部沉进黑里。Static 烘焙、无阴影。
	var fill := DirectionalLight3D.new()
	fill.name = "MapFillLight"
	fill.light_color = Color("ffe9c4")
	fill.light_energy = 0.42
	fill.shadow_enabled = false
	fill.light_bake_mode = Light3D.BAKE_STATIC
	fill.rotation_degrees = Vector3(-55, 20, 0)
	add_child(fill)
	# 立体棋子（初始放起点，外部可移动）
	var PawnScript: GDScript = preload("res://core/PawnMesh.gd")
	pawn = PawnScript.new() as Node3D
	pawn.name = "Pawn3D"
	pawn.position = Vector3(0.0, 0.02, 0.0)
	add_child(pawn)

func _build_scroll() -> void:
	# 羊皮纸平面：覆盖桌面中央，略抬高于桌面（y=0.02）。纸面纹理由上层 2D 绘制提供，
	# 这一层给 3D 一个"纸摊在桌上"的实体底与厚度感。
	paper_plane = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	# v0.141：纸面扩大到罩住全部 2D 节点（反投影世界范围 x∈[-6.5,6.5] z∈[-5.66,0.42]）。
	pm.size = Vector2(19.4, 10.4)
	pm.orientation = PlaneMesh.FACE_Y
	paper_plane.mesh = pm
	var paper_mat := Factory.make_material(PAPER_COLOR, 0.95)
	paper_mat.emission_enabled = true
	paper_mat.emission = Color("3a2a12")
	paper_mat.emission_energy_multiplier = 0.10
	paper_plane.material_override = paper_mat
	paper_plane.position = Vector3(0.0, 0.02, 0.7)
	paper_plane.name = "PaperPlane"
	add_child(paper_plane)
	# 两端卷起的卷轴（横轴圆柱，纸卷）
	for x in [-9.75, 9.75]:
		var roll := Factory.make_cylinder(self, Vector3(x, 0.28, 0.7), 0.30, 10.5, Color("b89e6c"), Color(0, 0, 0, 0), 14)
		roll.rotation.x = PI * 0.5  # 圆柱轴从 y 转到 z（沿纸的上下边）
		roll.name = "ScrollRoll"
	# 卷轴两端的木质轴头
	for x in [-9.75, 9.75]:
		for z in [-4.7, 6.1]:
			Factory.make_cylinder(self, Vector3(x, 0.28, z), 0.36, 0.22, Color("5a3f22"), Color(0, 0, 0, 0), 12)

## v0.141：根据章节布局一次性重建全部 3D 实体内容。
## nodes: Array[Dictionary]，每项 {id, type, theme, world: Vector3, state: String}
## 另可传 trees: Array[Vector3]（已反投影到纸面的 3D 点）、paths: Array（[[from:Vector3,to:Vector3],...]）
func build_map_content(nodes: Array, trees: Array = [], paths: Array = []) -> void:
	if camera == null:
		return
	clear_map_content()
	_content = Node3D.new()
	_content.name = "MapContent3D"
	add_child(_content)
	var fine := PerfGuard.show_fine_props()
	# v0.142 T4：章节主题（从首个节点带出）——驱动纸色/树叶/地标差异
	var theme := "plague"
	for nd in nodes:
		theme = String(nd.get("theme", "plague"))
		break
	_apply_chapter_theme(theme)
	# 路径刻痕（最先画，在最底）——v0.142 T2：nodes 里带 state，用于连线三态着色
	var edge_states := {}
	for nd in nodes:
		edge_states[String(nd.get("id", ""))] = String(nd.get("state", "locked"))
	_build_paths(paths, fine, edge_states)
	# 3D 松树（v0.142 T4：按主题换叶色）
	_build_trees(trees, fine, theme)
	# v0.142 T4：章节地标物（沼泽腐木 / 密林墓碑）
	_build_landmarks(theme, fine)
	# 节点实体
	for nd in nodes:
		var id := String(nd.get("id", ""))
		var type := String(nd.get("type", "event"))
		var node_theme := String(nd.get("theme", "plague"))
		var state := String(nd.get("state", "locked"))
		var world: Vector3 = nd.get("world", Vector3.ZERO)
		var ent := MapNode3D.create(type, node_theme, fine)
		ent.name = "Node3D_" + id
		ent.position = world
		MapNode3D.apply_state(ent, state)
		_content.add_child(ent)
		_node_entities[id] = ent
		_apply_fog(ent, state)   # v0.142 T3：初始就按状态决定是否盖暗雾
		# v0.148 原作化：节点改为画在纸上的 2D 墨符号（MapScreen 的 NodeIconButton 绘制）。
		# 3D 实体保留为坐标锚点/状态载体/测试夹具，但不再渲染——否则立体模型会从 2D 符号下穿帮。
		# 树墙/纸面/墨线/棋子仍由 3D 舞台渲染，构成原作"桌上沙盘"骨架。
		ent.visible = false

func clear_map_content() -> void:
	_reveal_active = false
	_node_reveal.clear()
	_path_segments.clear()
	if _content != null and is_instance_valid(_content):
		_content.queue_free()
	_content = null
	_node_entities.clear()

func _build_paths(paths: Array, fine: bool, edge_states: Dictionary = {}) -> void:
	# v0.147 真换本：原作路径 = **粗黑短虚线刻痕**（像墨线/刻在纸上的短划）。
	# 整页暖光全可见，路径不发光、不染金；已走只是墨色略深、可达略浓，语义靠虚实强弱，
	# 仍保留三态但都在"墨色"范畴内（发光金线是 StS 病根，已删除）。
	# 路径段格式 [from_world, to_world, from_id, to_id]（后两项可选，兼容旧两段格式）。
	_path_segments.clear()
	var col_locked := Color("4a3720", 0.55)     # 淡墨刻痕
	var col_lit := Color("241708", 0.95)        # 可达：浓墨
	var col_done := Color("3a2a16", 0.80)       # 已走：中墨
	# v0.148：用户反馈"路间隔太长、不像路"——旧法是每个贝塞尔小段画62%留38%，
	# 段太碎、间隔随节点距离拉大。新法：把传入的小段按顺序连成折线，沿折线累计弧长，
	# 每 DASH_PITCH 世界单位落一笔 DASH_LEN 的墨划——间隔恒定、连成一条清晰的小路。
	var DASH_PITCH := 0.26   # 相邻墨划中心距（世界单位）
	var DASH_LEN := 0.17     # 每划长度（留白约 0.09，短促密集=原作墨虚线）
	var polyline: Array = []          # [Vector3...]
	var edge_state_flags: Array = []  # 每个折线点对应的 lit 标记（画划时取段中点状态）
	for seg in paths:
		if not (seg is Array) or seg.size() < 2:
			continue
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var to_id := String(seg[3]) if seg.size() > 3 else ""
		var ts := String(edge_states.get(to_id, "locked"))
		if polyline.is_empty():
			polyline.append(a)
			edge_state_flags.append(ts == "reachable")
		if (b - polyline[polyline.size() - 1]).length() > 0.001:
			polyline.append(b)
			edge_state_flags.append(ts == "reachable")
	# 沿折线均匀落墨划：dist_to_next 跨段累积，保证整条路的划间距恒定。
	var dist_to_next := 0.0
	for i in range(1, polyline.size()):
		var p0: Vector3 = polyline[i - 1]
		var p1: Vector3 = polyline[i]
		var seg_len := (p1 - p0).length()
		if seg_len < 0.001:
			continue
		var dir := (p1 - p0) / seg_len
		var lit := bool(edge_state_flags[i])
		var d := dist_to_next
		while d <= seg_len:
			var center := p0 + dir * d
			var col := col_lit if lit else col_locked
			var m := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(DASH_LEN, 0.006, 0.032)
			m.mesh = box
			var mat := Factory.make_material(col, 0.92)
			mat.emission_enabled = false   # 墨线不发光
			m.material_override = mat
			m.position = Vector3(center.x, 0.026, center.z)
			m.rotation.y = -atan2(dir.z, dir.x)
			_content.add_child(m)
			_path_segments.append([m, lit])
			d += DASH_PITCH
		dist_to_next = d - seg_len

## v0.147：可达墨线只做极轻微的呼吸浓淡（不发光）——原作是静态墨痕，
## 保留一丝呼吸仅作"下一步从这里走"的软引导，绝不恢复 StS 式发光灯串。
func _tick_path_pulse(t: float) -> void:
	var a := 0.88 + sin(t * 2.0) * 0.10
	for entry in _path_segments:
		if not (entry is Array) or entry.size() < 2:
			continue
		if not bool(entry[1]):
			continue
		var m: MeshInstance3D = entry[0]
		if m == null or not is_instance_valid(m):
			continue
		var mat := m.material_override as StandardMaterial3D
		if mat != null:
			var c: Color = mat.albedo_color
			mat.albedo_color = Color(c.r, c.g, c.b, a)

func _build_trees(trees: Array, fine: bool, theme: String = "plague") -> void:
	# v0.147 真换本：原作松树是**浅黄褐低模尖锥**、密集成墙夹出窄通道（t3168s/t4974s），
	# 颜色与纸面同色系（不是深绿背景点缀）。少量深褐枯树做层次。树坐标由 MapScreen
	# 生成成两道墙传入，这里只负责造型与配色。
	var leaf_a := Color("bfa063")   # 浅黄褐松针（与羊皮纸同色系但略深，显出锯齿墙）
	var leaf_b := Color("9c7f45")   # 深一档，深浅交替造层次
	var trunk := Color("5c4426")
	if theme == "death":
		leaf_a = Color("b9b49c")    # 密林灰白枯叶
		leaf_b = Color("9e9a84")
		trunk = Color("554f42")
	elif theme == "famine":
		leaf_a = Color("cbb168")
	elif theme == "war":
		leaf_a = Color("b89666")
	var count := trees.size()
	if not fine:
		count = mini(count, 80)   # 树墙是核心质感，低配也保留大部分密度
	for i in range(count):
		var w: Vector3 = trees[i]
		# 交替深浅 + 高低，避免整墙一个色一块砖；靠 seed 式 i 扰动。
		var leaf := leaf_a if i % 3 != 0 else leaf_b
		var s := 0.90 + float(i % 4) * 0.11
		var t := Node3D.new()
		t.name = "Pine3D_%d" % i
		t.position = Vector3(w.x, 0.02, w.z)
		Factory.make_cylinder(t, Vector3(0, 0.10 * s, 0), 0.035 * s, 0.20 * s, trunk, Color(0,0,0,0), 6)
		Factory.make_cone(t, Vector3(0, 0.30 * s, 0), 0.17 * s, 0.30 * s, leaf, Color(0,0,0,0), 6)
		Factory.make_cone(t, Vector3(0, 0.46 * s, 0), 0.13 * s, 0.26 * s, leaf, Color(0,0,0,0), 6)
		Factory.make_cone(t, Vector3(0, 0.60 * s, 0), 0.09 * s, 0.22 * s, leaf, Color(0,0,0,0), 6)
		_content.add_child(t)

## 更新单个节点状态（走格/读档后刷新），不重建整张图。
## v0.142 T4：章节主题——改纸面底色 + 补光色，拉开雾沼/密林两章的氛围差。
func _apply_chapter_theme(theme: String) -> void:
	if paper_plane != null and is_instance_valid(paper_plane):
		var mat := paper_plane.material_override as StandardMaterial3D
		if mat != null:
			match theme:
				"death":   mat.albedo_color = Color("b9b7ac")
				"famine":  mat.albedo_color = Color("c2ad7c")
				"war":     mat.albedo_color = Color("b5967c")
				"dusk":    mat.albedo_color = Color("a89270")
				_:         mat.albedo_color = PAPER_COLOR
	var fill := get_node_or_null("MapFillLight") as DirectionalLight3D
	if fill != null:
		match theme:
			"death":   fill.light_color = Color("c8d4dc")   # 密林冷月光
			"war":     fill.light_color = Color("ffc9a0")   # 战火暖光
			_:         fill.light_color = Color("ffe9c4")   # 雾沼烛光

## v0.142 T4：章节地标物——放在纸面边角留白处，给地图"地点感"（对应原作每个节点背后有个角色）。
func _build_landmarks(theme: String, fine: bool) -> void:
	if _content == null:
		return
	# 四个边角锚点（纸面 x∈[-9.7,9.7] z∈[-4.5,5.9]，节点带居中，角上留白安全）
	var spots := [Vector3(-8.3, 0.02, -3.2), Vector3(8.3, 0.02, -3.2),
		Vector3(-8.3, 0.02, 4.6), Vector3(8.3, 0.02, 4.6)]
	if not fine:
		spots = [spots[0], spots[3]]
	for i in range(spots.size()):
		var lm := Node3D.new()
		lm.name = "Landmark_%d" % i
		lm.position = spots[i]
		if theme == "death":
			_build_gravestone(lm)   # 密林：歪斜墓碑 + 枯枝
		else:
			_build_rotwood(lm)      # 雾沼：腐木桩 + 苔藓
		_content.add_child(lm)

func _build_gravestone(root: Node3D) -> void:
	# 歪斜石碑 + 十字刻痕，灰白主题
	var stone: MeshInstance3D = Factory.make_box(root, Vector3(0, 0.28, 0), Vector3(0.30, 0.52, 0.10), Color("8d8b82"), Color("6b6960"))
	stone.rotation.z = 0.10
	Factory.make_box(root, Vector3(0, 0.34, 0.055), Vector3(0.06, 0.30, 0.012), Color("4a4840"))
	Factory.make_box(root, Vector3(0, 0.38, 0.055), Vector3(0.20, 0.055, 0.012), Color("4a4840"))
	# 旁侧枯枝
	var twig: MeshInstance3D = Factory.make_cylinder(root, Vector3(0.28, 0.22, 0), 0.02, 0.44, Color("3a3630"), Color(0,0,0,0), 5)
	twig.rotation.z = 0.35
	Factory.make_cone(root, Vector3(0.40, 0.40, 0), 0.10, 0.20, Color("4a4640"), Color(0,0,0,0), 5)

func _build_rotwood(root: Node3D) -> void:
	# 腐蚀木桩 + 苔藓顶 + 两根断枝，雾沼主题
	Factory.make_cylinder(root, Vector3(0, 0.22, 0), 0.20, 0.44, Color("4a3822"), Color("2a1e10"), 8)
	Factory.make_cylinder(root, Vector3(0, 0.45, 0), 0.205, 0.03, Color("5c6b34"), Color(0,0,0,0), 8)  # 苔藓顶
	var b1: MeshInstance3D = Factory.make_cylinder(root, Vector3(0.22, 0.34, 0), 0.035, 0.34, Color("3e2e1a"), Color(0,0,0,0), 5)
	b1.rotation.z = 0.6
	var b2: MeshInstance3D = Factory.make_cylinder(root, Vector3(-0.20, 0.30, 0.08), 0.03, 0.28, Color("3e2e1a"), Color(0,0,0,0), 5)
	b2.rotation.z = -0.7

func set_node_state(id: String, state: String) -> void:
	if not _node_entities.has(id):
		return
	var ent: Node3D = _node_entities[id]
	if ent != null and is_instance_valid(ent):
		MapNode3D.apply_state(ent, state)
		_apply_fog(ent, state)

## v0.147 真换本：删暗灯压黑。原作逐帧取证（t3168s/t4974s/t4992s）确认——
## **没有暗灯**：整页纸被暖橙烛光全照亮，四周只有自然暗角，所有实物都看得见。
## 未知感来自"这物件是什么/下页翻出什么"，不是"节点藏在哪"。
## 保留函数签名供 set_node_state 兼容调用，但刻意 no-op：绝不再压暗任何节点。
func _apply_fog(_ent: Node3D, _state: String) -> void:
	pass

## level: 0=全亮, 1=半亮轮廓, 2=沉暗。
func _dim_materials_recursive(node: Node, level: int) -> void:
	for ch in node.get_children():
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			# 状态环由 apply_state 独占管理（locked 时直接隐藏），暗灯不碰，避免职责打架。
			# 类型环(TypeRing)参与暗灯——它是"未揭示节点不该泄露的信息"。
			if mi.name == "StateRing":
				continue
			var mat := mi.material_override as StandardMaterial3D
			if mat == null:
				continue
			# 首次记录原始 albedo/emission 到 meta，避免反复压暗叠加
			if not mi.has_meta("orig_albedo"):
				mi.set_meta("orig_albedo", mat.albedo_color)
			if not mi.has_meta("orig_emission_energy"):
				mi.set_meta("orig_emission_energy", mat.emission_energy_multiplier)
			var orig: Color = mi.get_meta("orig_albedo")
			var orig_e: float = float(mi.get_meta("orig_emission_energy"))
			var is_ring := (mi.name == "TypeRing")
			var ak := 1.0
			var ek := 1.0
			if level == 2:
				# 沉暗：主体×0.38；语义色环几乎熄灭×0.22 自发光×0.08——
				# 远处连类型色都看不出，才有原作"走近才认出是精英/事件"的未知感。
				ak = 0.22 if is_ring else 0.38
				ek = 0.08 if is_ring else 0.25
			elif level == 1:
				# 半亮轮廓：前路再两层只揭形状与淡淡色相，仍读不清细节。
				ak = 0.52 if is_ring else 0.64
				ek = 0.34 if is_ring else 0.45
			mat.albedo_color = Color(orig.r * ak, orig.g * ak, orig.b * ak, orig.a)
			mat.emission_energy_multiplier = orig_e * ek
		_dim_materials_recursive(ch, level)

## v0.142 T2 灯串入场：按 layer 顺序逐层揭示节点（淡入+起雾→散雾），
## 由外部在展开动画完成后调用。每层间隔 layer_gap 秒，单节点淡入 fade 秒。
func reveal_by_layers(layer_of: Dictionary, layer_count: int, layer_gap: float = 0.09, fade: float = 0.22) -> void:
	# v0.142 T2：时间驱动（不用 tween）——记录每个节点的目标缩放与服务层，
	# 由 _process 按真实经过时间推进，headless/低帧率/真机表现一致，绝不卡在缩零态。
	_reveal_active = true
	_reveal_t = 0.0
	_reveal_gap = layer_gap
	_reveal_fade = fade
	_node_reveal.clear()
	for id in _node_entities.keys():
		var ent: Node3D = _node_entities[id]
		if ent == null or not is_instance_valid(ent):
			continue
		_node_reveal[id] = {"layer": int(layer_of.get(id, 0)), "base": ent.scale.x}
		ent.scale = Vector3.ZERO

## 灯串入场逐帧驱动：按 layer 延迟 + 淡入，轻微 back 过冲；播完自动停用。
func _tick_reveal(delta: float) -> void:
	if not _reveal_active:
		return
	_reveal_t += delta
	var all_done := true
	for id in _node_reveal.keys():
		var info: Dictionary = _node_reveal[id]
		var ent: Node3D = _node_entities.get(id) as Node3D
		if ent == null or not is_instance_valid(ent):
			continue
		var start := float(info.get("layer", 0)) * _reveal_gap
		var p := clampf((_reveal_t - start) / maxf(0.001, _reveal_fade), 0.0, 1.0)
		if p < 1.0:
			all_done = false
		# back-ease 过冲：先冲过 1 再回落，灯串"啪"地点亮的手感
		var e := 1.0 + 2.70158 * pow(p - 1.0, 3.0) + 1.70158 * pow(p - 1.0, 2.0)
		var base := float(info.get("base", 1.0))
		ent.scale = Vector3.ONE * (base * maxf(0.0, e))
	if all_done:
		_reveal_active = false
		_node_reveal.clear()

## 移动立体棋子到纸面上的 3D 坐标（外部用 Stage3DUtil 映射 2D 节点位置得到）
func move_pawn(to: Vector3) -> void:
	if pawn != null:
		pawn.position = Vector3(to.x, 0.02, to.z)

func scene_report() -> Dictionary:
	var meshes := 0
	var lights := 0
	for c in get_children():
		if c is MeshInstance3D:
			meshes += 1
		elif c is Light3D:
			lights += 1
	var content_meshes := 0
	if _content != null and is_instance_valid(_content):
		for d in _content.get_children():
			content_meshes += _count_meshes(d)
	return {
		"built": _built,
		"has_camera": camera != null and camera.current,
		"orthogonal": camera != null and camera.projection == Camera3D.PROJECTION_ORTHOGONAL,
		"mesh_count": meshes + content_meshes,
		"light_count": lights,
		"has_paper": paper_plane != null,
		"has_pawn": pawn != null,
		"all_static_no_shadow": _check_lights_static(),
		"node_entity_count": _node_entities.size(),
		"has_content": _content != null and is_instance_valid(_content),
		"camera_size": camera.size if camera != null else 0.0,
	}

func _count_meshes(n: Node) -> int:
	var c := 0
	if n is MeshInstance3D:
		c += 1
	for ch in n.get_children():
		c += _count_meshes(ch)
	return c

func _check_lights_static() -> bool:
	for c in get_children():
		if c is Light3D:
			var l := c as Light3D
			if l.shadow_enabled or l.light_bake_mode != Light3D.BAKE_STATIC:
				return false
	return true
