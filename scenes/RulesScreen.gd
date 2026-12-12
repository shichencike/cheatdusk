extends Control
## 规则说明界面 —— 忠实迁移 JS 版 showRules()。独立菜单项常驻，随时可查。

func _ready() -> void:
	var panel := UIFactory.make_panel_layer(self)
	panel.add_child(UIFactory.title("规则", 30))

	var rules := [
		"棋盘共四格。把造物摆到场上，献祭鲜血来召唤更强的牌。",
		"每回合结束，双方造物向对面发起攻击；天平倾向谁，谁就占据上风。",
		"资源有三种：鲜血、骨头、能量。攒够资源，撑到天亮。",
	]
	for text in rules:
		panel.add_child(UIFactory.body_text(text))

	var dim := UIFactory.body_text("点「返回」回到那张牌桌。", true)
	panel.add_child(dim)

	var back := UIFactory.button("返回")
	back.name = "BackButton"
	back.pressed.connect(_on_back)
	panel.add_child(back)

func _on_back() -> void:
	SceneRouter.back()
