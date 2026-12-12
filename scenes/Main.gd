extends Control
## 骨架主场景：仅验证 Godot 项目在浏览器能加载并渲染。
## 第一阶段不放入游戏内容；菜单/地图/战斗在后续阶段接入。

@onready var title: Label = $Center/Title
@onready var status: Label = $Center/Status

func _ready() -> void:
	title.text = "黎 善 明 夜"
	status.text = "Godot %s · 骨架就绪" % Engine.get_version_info()["string"].substr(0, 12)
	EventBus.emit_log(0, "Main scene ready")
