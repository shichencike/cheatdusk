extends Control
## 规则说明界面 —— 忠实迁移 JS 版 showRules()。独立菜单项常驻，随时可查。

func _ready() -> void:
	var panel := UIFactory.make_panel_layer(self)
	panel.add_child(UIFactory.title("规则", 30))

	var rules := [
		"棋盘共四格。把造物摆到场上，献祭鲜血来召唤更强的牌。",
		"每回合结束，双方造物向对面发起攻击；天平倾向谁，谁就占据上风。",
		"资源有三种：鲜血、骨头、能量。攒够资源，撑到天亮。",
		"打上天平的溢出伤害会凝成筹码；赌场柜台用它换道具与牌。",
	]
	for text in rules:
		panel.add_child(UIFactory.body_text(text))

	# v0.121 音乐署名：六首均为 OpenGameArt 真人作曲、CC0 公共领域作品。
	panel.add_child(UIFactory.body_text("— 音乐（真人作曲 · CC0）—", true))
	var credits := [
		"标题 · Meadow Thoughts — Écrivain",
		"地图 · Dark Forest Theme — cynicmusic",
		"战斗 · Insistent — yd",
		"首领 · Determined Pursuit — Emma_MA",
		"节点 · The Old Tower Inn — RandomMind",
		"仪式 · Vampire's Piano — TAD",
	]
	for text in credits:
		panel.add_child(UIFactory.body_text(text, true))

	var dim := UIFactory.body_text("点「返回」回到那张牌桌。", true)
	panel.add_child(dim)

	var back := UIFactory.button("返回")
	back.name = "BackButton"
	back.pressed.connect(_on_back)
	panel.add_child(back)

func _on_back() -> void:
	SceneRouter.back()
