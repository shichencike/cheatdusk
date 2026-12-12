extends Node3D
## 第 1 章地图的 3D 舞台 —— 低模桌面 + 两端卷起的羊皮纸卷轴 + 正交俯视相机。
## 忠实原作：地图是摊在 3D 桌上的羊皮纸卷轴；纸面内容（松树/路径）由上层 2D MapCanvas 实时绘制盖在上面，
## 立体棋子（PawnMesh）走在 3D 纸面上。环境/卷轴/棋子是 3D，纸面图文是 2D 贴图——原作混合管线。

const Factory := preload("res://core/Stage3DFactory.gd")
const PerfGuard := preload("res://core/PerfGuard.gd")
const PAPER_COLOR := Color("c9b184")

var camera: Camera3D = null
var paper_plane: MeshInstance3D = null
var pawn: Node3D = null
var _built: bool = false

func _ready() -> void:
	build()

func build() -> void:
	if _built:
		return
	_built = true
	PerfGuard.apply_fps_cap()
	var fine := PerfGuard.show_fine_props()
	# 地图相机：比战斗更俯、更正，露出整张摊开的纸
	camera = Factory.make_camera(self, "MapCamera", 13.0, 10.0, 2.2, -0.03)
	Factory.make_tabletop(self)
	Factory.make_brass_corners(self)
	_build_scroll()
	Factory.make_candle(self, Vector3(-5.8, 0.0, 3.0))
	if fine:
		Factory.make_candle(self, Vector3(5.8, 0.0, 3.0))
	Factory.make_lights(self)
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
	pm.size = Vector2(10.6, 6.4)
	pm.orientation = PlaneMesh.FACE_Y
	paper_plane.mesh = pm
	paper_plane.material_override = Factory.make_material(PAPER_COLOR, 0.95)
	paper_plane.position = Vector3(0.0, 0.02, -0.6)
	paper_plane.name = "PaperPlane"
	add_child(paper_plane)
	# 两端卷起的卷轴（横轴圆柱，纸卷）
	for x in [-5.45, 5.45]:
		var roll := Factory.make_cylinder(self, Vector3(x, 0.28, -0.6), 0.30, 6.5, Color("b89e6c"), Color(0, 0, 0, 0), 14)
		roll.rotation.x = PI * 0.5  # 圆柱轴从 y 转到 z（沿纸的上下边）
		roll.name = "ScrollRoll"
	# 卷轴两端的木质轴头
	for x in [-5.45, 5.45]:
		for z in [-3.9, 2.7]:
			Factory.make_cylinder(self, Vector3(x, 0.28, z), 0.36, 0.22, Color("5a3f22"), Color(0, 0, 0, 0), 12)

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
	return {
		"built": _built,
		"has_camera": camera != null and camera.current,
		"orthogonal": camera != null and camera.projection == Camera3D.PROJECTION_ORTHOGONAL,
		"mesh_count": meshes,
		"light_count": lights,
		"has_paper": paper_plane != null,
		"has_pawn": pawn != null,
		"all_static_no_shadow": _check_lights_static(),
	}

func _check_lights_static() -> bool:
	for c in get_children():
		if c is Light3D:
			var l := c as Light3D
			if l.shadow_enabled or l.light_bake_mode != Light3D.BAKE_STATIC:
				return false
	return true
