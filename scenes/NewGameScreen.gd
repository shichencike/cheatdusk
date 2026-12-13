extends Control
## 新游戏难度选择界面 —— 忠实迁移 JS 版 showNewGame() + 设计文档 3.2/8.10。
## 名字输入 + 难度三档（实质差异）+ 开局流派三选一 → 按流派发卡 → 进入地图。
## 三选一重定义为「开局流派」：决定进地图时发什么卡，不是战斗里抽牌的副牌堆。

const DIFFICULTIES := ["normal", "hard", "extreme"]
const DIFF_LABELS := {"normal": "普通", "hard": "困难", "extreme": "极限"}
const SIDE_DECKS := ["fuel", "skeleton", "bee"]
const SIDE_LABELS := {"fuel": "燃料流", "skeleton": "骷髅流", "bee": "蜜蜂流"}

var _difficulty: String = "normal"
var _side_deck: String = "fuel"
var _diff_buttons: Dictionary = {}
var _side_buttons: Dictionary = {}
var _name_edit: LineEdit = null
var _diff_desc: Label = null

func _ready() -> void:
	var panel := UIFactory.make_panel_layer(self)
	panel.add_child(UIFactory.title("新游戏", 30))

	# 名字
	panel.add_child(UIFactory.body_text("你的名字", true))
	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.max_length = 12
	_name_edit.placeholder_text = "输入名字"
	_name_edit.custom_minimum_size = Vector2(480, 42)
	panel.add_child(_name_edit)

	# 难度
	panel.add_child(UIFactory.body_text("难度", true))
	var diff_row: Array = UIFactory.choice_group(DIFFICULTIES, DIFF_LABELS, _difficulty)
	panel.add_child(diff_row[0])
	_diff_buttons = diff_row[1]
	for v in _diff_buttons.keys():
		_diff_buttons[v].pressed.connect(_on_difficulty.bind(v))
	UIFactory.mark_selected(_diff_buttons, _difficulty)

	_diff_desc = UIFactory.body_text(_difficulty_desc(_difficulty), true)
	panel.add_child(_diff_desc)

	# 开局流派（决定进地图时发的卡，非战斗副牌堆）
	panel.add_child(UIFactory.body_text("开局流派（决定起手卡牌）", true))
	var side_row: Array = UIFactory.choice_group(SIDE_DECKS, SIDE_LABELS, _side_deck)
	panel.add_child(side_row[0])
	_side_buttons = side_row[1]
	for v in _side_buttons.keys():
		_side_buttons[v].pressed.connect(_on_side.bind(v))
	UIFactory.mark_selected(_side_buttons, _side_deck)

	panel.add_child(UIFactory.body_text("难度只压缩你的选择空间，不改变世界规则。", true))

	var start := UIFactory.button("进入地图")
	start.name = "StartButton"
	start.pressed.connect(_on_start)
	panel.add_child(start)

	var back := UIFactory.button("返回")
	back.name = "BackButton"
	back.pressed.connect(func(): SceneRouter.back())
	panel.add_child(back)

func _difficulty_desc(diff: String) -> String:
	match diff:
		"hard":
			return "困难：稀有卡大幅减少、战斗更难、奖励降一档、天平开局 −1。"
		"extreme":
			return "极限：稀有卡全数剔除、天平开局 −1、真烛锁死 1 根——但虚妄蜡烛替你挡下三次熄灭。"
		_:
			return "普通：完整的选择空间，没有额外负面。"

func _on_difficulty(value: String) -> void:
	_difficulty = value
	UIFactory.mark_selected(_diff_buttons, value)
	_diff_desc.text = _difficulty_desc(value)

func _on_side(value: String) -> void:
	_side_deck = value
	UIFactory.mark_selected(_side_buttons, value)

func _on_start() -> void:
	var name := _name_edit.text.strip_edges()
	if name.is_empty():
		name = "无名氏"
	# v0.71 黄昏的赌局：先把参数暂存，赌局界面确认后才 begin_run+写档，
	# 这样加注效果（背包上限/发卡等）能在生成牌组前生效。
	GameState.pending_name = name
	GameState.pending_difficulty = _difficulty
	GameState.pending_side = _side_deck
	MetaStore.set_player_name(name)
	SceneRouter.replace("wager")
