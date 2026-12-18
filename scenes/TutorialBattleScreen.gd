extends Control
## 元叙事教学战（点「继续」无存档时进入）——编排必输 + 手把手 + 固定牌序。
## 内嵌 BattleScreen 复用全部木刻视觉；用 TutorialDirector 门控玩家操作、分段对话；
## 输掉后生成一张死亡卡加入牌组写档，然后按元叙事规则回主菜单（新游戏解锁）。
## 纯 2D，无 3D。

signal tutorial_done(result: String)

const DIR := preload("res://core/TutorialDirector.gd")

var _battle_screen: Control = null
var _director: TutorialDirector = null
var _dialogue_box: CanvasLayer = null
var _battle: Battle = null
var _over: bool = false

func _ready() -> void:
	_build()

func _build() -> void:
	# 内嵌战斗界面（铺满）
	_battle_screen = (load("res://scenes/BattleScreen.tscn") as PackedScene).instantiate() as Control
	add_child(_battle_screen)

	# 固定剧本：玩家手牌按阶段发，敌方固定弱牌（编排可控）
	var player_deck := ["skeleton", "wolf", "fuel", "fuel", "wolf", "skeleton", "fuel", "fuel",
		"wolf", "skeleton", "fuel", "fuel"]
	# 编排：前期敌方全是弱小的老鼠（1攻1血），保证玩家学完献祭/骨头/天平前不会被打死；
	# 必输靠导演在快赢时强制添强牌+推天平实现，而非靠敌方硬实力。
	var enemy_deck := ["rat", "rat", "rat", "rat", "rat", "rat", "rat", "rat"]
	_battle = Battle.new({
		"main_deck": player_deck, "enemy_deck": enemy_deck,
		"weather": {}, "hammer_enabled": false, "difficulty": "normal",
		"hand_target": 5, "scale": 1,  # 起手天平略偏玩家，容错教学
	})
	_battle.setup_first_turn()
	# 起手固定：灰狼/骷髅/燃料/灰狼/骷髅（覆盖随机抽牌，保证教学顺序）
	_battle.hand.clear()
	for cid in ["wolf", "skeleton", "fuel", "wolf", "skeleton"]:
		_battle.hand.append(_battle._normalize(cid))
	# v0.101：教学①献祭死结修复——灰狼费用 1 血，但开局场上空无一物，玩家无从献祭，
	# 教学卡在"点场上造物"却没得点。预置一只老鼠作为第一个祭品，让"献祭→出血"闭环真正成立。
	_battle.player_lanes[1] = Creature.new("rat", "player")
	_battle_screen.call("setup", _battle)

	# 对话字幕层（原作式近全透明逐字浮现）
	# 注意：DialogueBox.tscn 根节点是 CanvasLayer，不是 Control——转型写错会得到 null，
	# add_child(null) 在 Web 导出下报 "rp_child is null"。headless stub 测试不会覆盖此处。
	_dialogue_box = (load("res://scenes/DialogueBox.tscn") as PackedScene).instantiate() as CanvasLayer
	add_child(_dialogue_box)

	# 导演：门控 + 分段教学 + 编排必输
	_director = DIR.new(_battle, _battle_screen, get_node_or_null("/root/DialogueDirector"))
	_battle_screen.set("tutorial", _director)
	_director.tutorial_finished.connect(_on_tutorial_finished)
	# 战斗失败也可能直接由天平判负触发（不经导演 battle_over 回调时兜底）
	if _battle_screen.has_signal("battle_over"):
		_battle_screen.connect("battle_over", _on_battle_over)

	_director.begin()

func _on_battle_over(result: String) -> void:
	if result == "lose" and not _over:
		# 导演已在 _on_battle_event 里进入 defeat 段；这里只做去重兜底
		pass

func _on_tutorial_finished(_result: String) -> void:
	if _over:
		return
	_over = true
	# v0.108 冥刻死亡牌：对话播完 → 三选一 + 命名 + 光火转化仪式 → 发卡 → 回主菜单。
	# 候选取自本局牌组（教学固定牌序）；仪式层自包含，forged 回调携带定制死亡卡。
	var ritual_script: GDScript = load("res://scenes/DeathCardRitual.gd") as GDScript
	var ritual: Control = ritual_script.new() as Control
	add_child(ritual)
	ritual.set_anchors_preset(Control.PRESET_FULL_RECT)
	var pool: Array = []
	if _battle != null:
		for cid in _battle.main_deck:
			pool.append(CardInstance.new(String(cid)))
	ritual.call("setup", pool, _director.death_card_name)
	if ritual.has_signal("forged"):
		ritual.connect("forged", func(card, _name):
			_on_deathcard_forged(card))

## 仪式完成：用定制卡发牌/写档/保存名字，再回主菜单（元叙事：天快亮了，去歇着吧）。
func _on_deathcard_forged(card: CardInstance) -> void:
	if card != null and _director != null:
		_director.set_death_card_name(card.display_name.replace("归墟 · ", "").replace("死亡卡 · ", ""))
	# v0.109：教学战死亡卡也入永久墓园（source=tutorial），与后续新局共享墓园
	if card != null:
		var garden := get_node_or_null("/root/GardenOfDead")
		if garden != null:
			garden.call("add", card, "tutorial")
	_grant_death_card(card)
	# 停留片刻再回主菜单（元叙事：天快亮了，去歇着吧）
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.finished.connect(func():
		tutorial_done.emit("lose")
		var router := get_node_or_null("/root/SceneRouter")
		if router != null:
			router.call("replace", "start")
	)

## 元叙事规则（设计文档 8.2）：只有教学战失败才发一张死亡卡用于纪念。
## v0.108：接收三选一锻造出的定制卡（兼容 null → 旧默认卡，保证既有测试调用安全）。
func _grant_death_card(forged_card: CardInstance = null) -> void:
	if GameState.deck_editor == null:
		return
	var dc: CardInstance = forged_card
	if dc == null:
		dc = CardInstance.new("boss_death")
		dc.display_name = "归墟 · %s" % (_director.death_card_name if _director != null else "无名氏")
	GameState.deck_editor.grant_card(dc)  # v0.155：死亡牌直接进牌组，不走背包
	# 写档（保留 legacy 标记，供后续新游戏继承这张死亡卡）
	var save := get_node_or_null("/root/SaveStore")
	if save != null:
		var loadout: Dictionary = GameState.deck_save_data()
		var state := {
			"run_mode": "legacy", "player_name": _director.death_card_name,
			"difficulty": "normal", "side_deck": "fuel",
			"chapter_index": 0, "node_id": "", "run_seed": GameState.run_seed,
			"deck": loadout.get("deck", []), "collection": loadout.get("collection", []),
		}
		var summary := {
			"player_name": _director.death_card_name, "difficulty": "normal",
			"chapter_index": 0, "node_id": "", "card_count": GameState.card_count(),
		}
		save.call("write", "auto", state, summary)
	var logger := get_node_or_null("/root/Logger")
	if logger != null:
		logger.call("write", "info", "tutorial", "教学战失败，发放死亡卡用于纪念")
