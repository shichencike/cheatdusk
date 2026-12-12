extends Node3D
## 程序化低模「国际象棋兵」棋子 —— 呼应 MapArt.draw_pawn 的 2D 造型，做成立体网格。
## 底座圆盘 + 收腰柱 + 领圈 + 球头，纯程序材质、零外部模型。Web/Mobile 友好。
## 净色可随「我方/敌方/当前」切换（棋子始终是我方，故用暖木+烛金高光）。

const Factory := preload("res://core/Stage3DFactory.gd")

const C_BODY := Color("d9c79a")     # 象牙白棋子
const C_BODY_D := Color("a89263")   # 暗部
const C_BASE := Color("7a5c32")     # 木质底座

var _body_parts: Array[MeshInstance3D] = []

func _init(tint: Color = C_BODY) -> void:
	_build(tint)

func _build(tint: Color) -> void:
	# 底座：两层圆盘
	Factory.make_cylinder(self, Vector3(0, 0.06, 0), 0.34, 0.12, C_BASE, Color(0, 0, 0, 0), 14)
	Factory.make_cylinder(self, Vector3(0, 0.15, 0), 0.27, 0.07, tint, Color(0, 0, 0, 0), 14)
	# 收腰柱：向上收窄的圆柱
	var waist := Factory.make_cylinder(self, Vector3(0, 0.42, 0), 0.13, 0.44, tint, Color(0, 0, 0, 0), 12)
	_body_parts.append(waist)
	# 领圈
	Factory.make_cylinder(self, Vector3(0, 0.66, 0), 0.19, 0.08, C_BODY_D, Color(0, 0, 0, 0), 12)
	# 球头
	var head := Factory.make_sphere(self, Vector3(0, 0.86, 0), 0.17, tint)
	_body_parts.append(head)
	# 顶部小尖（兵的标志性）
	Factory.make_sphere(self, Vector3(0, 1.02, 0), 0.07, tint)

func set_tint(c: Color) -> void:
	for part in _body_parts:
		var mat := part.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color = c
