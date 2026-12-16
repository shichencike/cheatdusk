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
var _breath_t: float = 0.0           # 相机呼吸相位
var _breath_base_size: float = 13.0
var _breath_base_pos: Vector3 = Vector3.ZERO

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

func build() -> void:
	if _built:
		return
	_built = true
	PerfGuard.apply_fps_cap()
	var fine := PerfGuard.show_fine_props()
	# v0.141：斜俯视（俯角约 58°）——垂直俯视下立体造型会塌成圆片，斜角才露侧面厚度。
	# 2D 热区↔3D 实体对齐靠 screen_to_world 反投影（已测往返误差 0），与相机角度无关。
	camera = Factory.make_camera(self, "MapCamera", 13.0, 9.0, 6.0, -0.04)
	_breath_base_size = camera.size
	_breath_base_pos = camera.position
	Factory.make_tabletop(self)
	Factory.make_brass_corners(self)
	_build_scroll()
	Factory.make_candle(self, Vector3(-5.8, 0.0, 3.0))
	if fine:
		Factory.make_candle(self, Vector3(5.8, 0.0, 3.0))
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
	# 路径刻痕（最先画，在最底）
	_build_paths(paths, fine)
	# 3D 松树
	_build_trees(trees, fine)
	# 节点实体
	for nd in nodes:
		var id := String(nd.get("id", ""))
		var type := String(nd.get("type", "event"))
		var theme := String(nd.get("theme", "plague"))
		var state := String(nd.get("state", "locked"))
		var world: Vector3 = nd.get("world", Vector3.ZERO)
		var ent := MapNode3D.create(type, theme, fine)
		ent.name = "Node3D_" + id
		ent.position = world
		MapNode3D.apply_state(ent, state)
		_content.add_child(ent)
		_node_entities[id] = ent

func clear_map_content() -> void:
	if _content != null and is_instance_valid(_content):
		_content.queue_free()
	_content = null
	_node_entities.clear()

func _build_paths(paths: Array, fine: bool) -> void:
	# 纸面刻痕：一段段细长扁盒贴纸面，暗金色；比 2D 虚线更有"刻在羊皮纸上"的实体感。
	var mark_mat := Factory.make_material(Color("8a6c34", 0.75), 0.95)
	for seg in paths:
		if not (seg is Array) or seg.size() < 2:
			continue
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var mid := (a + b) * 0.5
		var dir := b - a
		var len := dir.length()
		if len < 0.01:
			continue
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(len, 0.006, 0.022)
		m.mesh = box
		m.material_override = mark_mat
		m.position = Vector3(mid.x, 0.026, mid.z)
		m.rotation.y = -atan2(dir.z, dir.x)
		_content.add_child(m)

func _build_trees(trees: Array, fine: bool) -> void:
	# 3D 低模松树：三层锥叠 + 树干，主题由调用方配色（这里用暗绿，符合雾沼/密林）。
	var leaf := Color("33422a")
	var trunk := Color("4a3520")
	var count := trees.size()
	if not fine:
		count = mini(count, 24)
	for i in range(count):
		var w: Vector3 = trees[i]
		var s := 0.72 + float(i % 5) * 0.09
		var t := Node3D.new()
		t.name = "Pine3D_%d" % i
		t.position = Vector3(w.x, 0.02, w.z)
		Factory.make_cylinder(t, Vector3(0, 0.10 * s, 0), 0.035 * s, 0.20 * s, trunk, Color(0,0,0,0), 6)
		Factory.make_cone(t, Vector3(0, 0.30 * s, 0), 0.15 * s, 0.28 * s, leaf, Color(0,0,0,0), 7)
		Factory.make_cone(t, Vector3(0, 0.42 * s, 0), 0.12 * s, 0.24 * s, leaf, Color(0,0,0,0), 7)
		Factory.make_cone(t, Vector3(0, 0.54 * s, 0), 0.09 * s, 0.20 * s, leaf, Color(0,0,0,0), 7)
		_content.add_child(t)

## 更新单个节点状态（走格/读档后刷新），不重建整张图。
func set_node_state(id: String, state: String) -> void:
	if not _node_entities.has(id):
		return
	var ent: Node3D = _node_entities[id]
	if ent != null and is_instance_valid(ent):
		MapNode3D.apply_state(ent, state)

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
