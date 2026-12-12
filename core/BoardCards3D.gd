extends Node3D
## 3D 桌面卡牌层（v0.78）—— 把棋盘场上卡从 2D 自绘搬进 3D 世界，
## 每张卡是一个「躺在桌面上的实体卡牌」：顶面贴烘焙卡面纹理 + 侧边厚度 + 接触阴影。
## 这样卡牌与天平/烛台共享同一纵深，被正确遮挡，产生原作式「卡躺在桌上」的立体感。
##
## 分工：本层只画卡面本体；选中金框/献祭红罩/hover/slam 高亮仍由 2D 层叠加
## （Godot 中 2D CanvasItem 恒盖 3D 世界，正好把 2D 当高亮层）。
## 拖拽判定仍用 2D 槽矩形，本层仅按屏幕矩形反投影贴合，不改交互。

const Baker := preload("res://core/CardFaceBaker.gd")
const Util := preload("res://core/Stage3DUtil.gd")

const CARD_Y := 0.09          # 卡面离桌面的高度（略高于桌板，避免 z-fighting）
const THICKNESS := 0.10       # 卡牌厚度（露出一圈纸牌侧边，产生实体感）
const SHADOW_Y := 0.010       # 接触阴影高度（贴桌面）

# v0.80：世界固定棋盘锚点（与 PerspectiveProbe 实测一致）。透视相机自然产生近大远小的梯形。
const COL_X := [-3.525, -1.175, 1.175, 3.525]   # 列距 2.35
const ROW_Z := [-2.6, 0.0, 2.6]                 # row0预告(远)/row1敌方(中)/row2我方(近)
const CARD_W := 1.90
const CARD_D := 2.50

## 格子世界中心（供 2D 层投影高亮/交互对齐，单一真源）。
static func slot_world_center(row: int, col: int) -> Vector3:
	return Vector3(COL_X[col], CARD_Y, ROW_Z[row])

## 格子四角世界坐标（y=CARD_Y），供 2D 反投影成屏幕包围盒。
static func slot_world_corners(row: int, col: int) -> Array:
	var c := slot_world_center(row, col)
	return [
		c + Vector3(-CARD_W/2.0, 0, -CARD_D/2.0),
		c + Vector3(CARD_W/2.0, 0, -CARD_D/2.0),
		c + Vector3(CARD_W/2.0, 0, CARD_D/2.0),
		c + Vector3(-CARD_W/2.0, 0, CARD_D/2.0),
	]

var camera: Camera3D = null
var _cards_root: Node3D = null
# 3 行 × 4 列，每格一个 {top, side, shadow, sig} 节点引用
var _slots: Array = []

func configure(cam: Camera3D) -> void:
	camera = cam
	if _cards_root == null:
		_cards_root = Node3D.new()
		_cards_root.name = "BoardCards"
		add_child(_cards_root)
	if _slots.is_empty():
		for row in range(3):
			var line: Array = []
			for col in range(4):
				line.append({"top": null, "side": null, "shadow": null, "sig": "", "is_terrain": false})
			_slots.append(line)

## 更新一张卡。screen_rect 仅保留参数兼容（v0.80 起卡面按世界固定坐标摆放，不再用它定位）。
## params=null 表示空槽（隐藏）。卡面纹理异步烘焙：命中缓存立刻贴上，新签名等烘焙完成后回填。
func set_slot(row: int, col: int, screen_rect: Rect2, params: Dictionary) -> void:
	if camera == null or row < 0 or row >= 3 or col < 0 or col >= 4:
		return
	configure(camera)
	var slot: Dictionary = _slots[row][col]
	if params.is_empty():
		_hide_slot(slot)
		return
	slot["is_terrain"] = bool(params.get("is_terrain", false))  # v0.89 地形横躺
	var sig: String = Baker.signature(params)
	var tex: Texture2D = Baker.get_cached(params)
	if tex == null:
		# 新签名：异步烘焙，完成后按 sig 回填（防止期间槽位已变）
		Baker.bake(self, params, func(t):
			if t == null:
				return
			if slot.sig == sig and slot.top != null and is_instance_valid(slot.top):
				_apply_texture(slot, t)
		)
		# 先把几何摆好，纹理稍后到
	if slot.top == null:
		_build_slot(slot)
		_position_slot(slot, row, col)
		slot.sig = sig
		_show_slot(slot)
		return
	# 缓存命中
	if slot.top == null or slot.sig != sig:
		if slot.top == null:
			_build_slot(slot)
		_apply_texture(slot, tex)
		slot.sig = sig
	_position_slot(slot, row, col)
	_show_slot(slot)

func _build_slot(slot: Dictionary) -> void:
	# 顶面卡面 quad（PlaneMesh 默认躺在 XZ 平面，法线 +Y）
	var top := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	top.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED  # 卡面不被灯光染色，保持纸面清晰
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	top.material_override = mat
	_cards_root.add_child(top)
	slot.top = top
	# 侧边厚度：薄盒垫在卡面下，模拟纸牌厚度（暗棕边）
	var side := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1, THICKNESS, 1)
	side.mesh = bm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color("3a2c18")
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	side.material_override = smat
	_cards_root.add_child(side)
	slot.side = side
	# 接触阴影：略大于卡面的半透明黑 quad，贴桌面
	var shadow := MeshInstance3D.new()
	var spm := PlaneMesh.new()
	spm.size = Vector2(1, 1)
	shadow.mesh = spm
	var shmat := StandardMaterial3D.new()
	shmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shmat.albedo_color = Color(0, 0, 0, 0.42)
	shmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shadow.material_override = shmat
	_cards_root.add_child(shadow)
	slot.shadow = shadow

func _apply_texture(slot: Dictionary, tex: Texture2D) -> void:
	if slot.top == null or not is_instance_valid(slot.top):
		return
	var mat: StandardMaterial3D = slot.top.material_override as StandardMaterial3D
	if mat != null:
		mat.albedo_texture = tex

func _position_slot(slot: Dictionary, row: int, col: int) -> void:
	# v0.80：世界固定坐标摆放，透视相机自然产生梯形纵深（近大远小）。
	var center: Vector3 = slot_world_center(row, col)
	var terrain: bool = bool(slot.get("is_terrain", false))
	if slot.top != null and is_instance_valid(slot.top):
		slot.top.position = center
		if terrain:
			# v0.89 地形横躺：卡面绕 Y 轴转 90°，像原作那样横放在格子里
			slot.top.rotation = Vector3(0, deg_to_rad(90), 0)
			slot.top.scale = Vector3(CARD_D, 1.0, CARD_W)
		else:
			slot.top.rotation = Vector3.ZERO
			# PlaneMesh 顶点在 XZ 平面：局部 x→世界 x，局部 z→世界 z，故 scale=(宽,1,深)
			slot.top.scale = Vector3(CARD_W, 1.0, CARD_D)
	if slot.side != null and is_instance_valid(slot.side):
		slot.side.position = Vector3(center.x, CARD_Y - THICKNESS * 0.5, center.z)
		slot.side.rotation = Vector3(0, deg_to_rad(90), 0) if terrain else Vector3.ZERO
		var sb: BoxMesh = slot.side.mesh as BoxMesh
		if sb != null:
			sb.size = Vector3(CARD_D, THICKNESS, CARD_W) if terrain else Vector3(CARD_W, THICKNESS, CARD_D)
	if slot.shadow != null and is_instance_valid(slot.shadow):
		# 接触阴影：卡面上抬 CARD_Y，阴影落桌面 y=SHADOW_Y，从边缘露出暗边
		slot.shadow.position = Vector3(center.x + 0.10, SHADOW_Y, center.z - 0.08)
		slot.shadow.rotation = Vector3(0, deg_to_rad(90), 0) if terrain else Vector3.ZERO
		slot.shadow.scale = (Vector3(CARD_D * 1.04, 1.0, CARD_W * 1.04) if terrain
			else Vector3(CARD_W * 1.04, 1.0, CARD_D * 1.04))

func _show_slot(slot: Dictionary) -> void:
	if slot.top != null: slot.top.visible = true
	if slot.side != null: slot.side.visible = true
	if slot.shadow != null: slot.shadow.visible = true

func _hide_slot(slot: Dictionary) -> void:
	if slot.top != null and is_instance_valid(slot.top): slot.top.visible = false
	if slot.side != null and is_instance_valid(slot.side): slot.side.visible = false
	if slot.shadow != null and is_instance_valid(slot.shadow): slot.shadow.visible = false
	slot.sig = ""

func clear_all() -> void:
	for row in range(3):
		for col in range(4):
			_hide_slot(_slots[row][col])

func scene_report() -> Dictionary:
	var visible_cards := 0
	for row in range(3):
		for col in range(4):
			var s: Dictionary = _slots[row][col]
			if s.top != null and is_instance_valid(s.top) and (s.top as MeshInstance3D).visible:
				visible_cards += 1
	return {"has_layer": _cards_root != null, "slot_count": _slots.size(), "visible_cards": visible_cards}
