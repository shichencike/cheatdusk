extends Control
## 开发者致谢界面（v0.130）—— 从主菜单「致谢」图标进入。
## 名单真源在 data/CreditsCatalog.gd，本界面只负责呈现，避免署名遗漏/两处不一致。

var _groups: Array = []

func _ready() -> void:
	var root := VBoxContainer.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 40
	root.offset_right = -40
	root.offset_top = 24
	root.offset_bottom = -24
	add_child(root)

	root.add_child(UIFactory.title("致 谢", 30))
	root.add_child(UIFactory.body_text("每一个名字，都是这段夜路的一部分。", true))

	var scroll := ScrollContainer.new()
	scroll.name = "CreditsScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	var list := VBoxContainer.new()
	list.name = "CreditList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	_groups = CreditsCatalog.groups()
	for g in _groups:
		var gd: Dictionary = g
		list.add_child(UIFactory.body_text("— %s —" % String(gd.get("title", "")), true))
		for e in gd.get("entries", []):
			var ed: Dictionary = e
			var line := _entry_line(ed)
			var lbl := UIFactory.body_text(line, false)
			lbl.name = "Entry_%s" % String(ed.get("name", ""))
			list.add_child(lbl)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 8)
		list.add_child(gap)

	var back := UIFactory.button("返回")
	back.name = "BackButton"
	back.pressed.connect(_on_back)
	root.add_child(back)

func _entry_line(e: Dictionary) -> String:
	var name := String(e.get("name", ""))
	var role := String(e.get("role", ""))
	var note := String(e.get("note", ""))
	var line := name
	if role != "":
		line += "  ·  " + role
	if note != "":
		line += "  （%s）" % note
	return line

func _on_back() -> void:
	SceneRouter.back()

## 测试/自检接口：名单分组与条目数。
func group_count() -> int:
	return _groups.size()

func entry_count() -> int:
	return CreditsCatalog.total_entries()

func has_name(name: String) -> bool:
	for g in _groups:
		for e in (g as Dictionary).get("entries", []):
			if String((e as Dictionary).get("name", "")) == name:
				return true
	return false
