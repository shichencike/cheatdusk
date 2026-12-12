extends CanvasLayer
## 轻量 CRT / 暗角后处理层：把 3D 物件与 2D 卡牌焊成"老显示器里的画面"（原作混合管线的招）。
## 极轻强度，保证文字可读；layer 高，叠在所有 2D 之上；mouse_filter=IGNORE 不吞点击。
## 可一键关闭：set_enabled(false) 或强度调 0。

const SHADER := preload("res://core/crt_overlay.gdshader")

var _rect: ColorRect = null
var _material: ShaderMaterial = null

func _init(enabled: bool = true, strength: float = 0.35) -> void:
	layer = 100
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("strength", strength)
	_material = mat
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.material = mat
	_rect = r
	add_child(r)
	set_enabled(enabled)

func set_enabled(on: bool) -> void:
	if _rect != null:
		_rect.visible = on

func set_strength(v: float) -> void:
	if _material != null:
		_material.set_shader_parameter("strength", clampf(v, 0.0, 1.0))
