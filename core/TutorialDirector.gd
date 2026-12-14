class_name TutorialDirector
extends RefCounted
## 教学战导演（元叙事旧存档「继续」进入的编排必输战）——手把手 + 固定剧本。
## 把 BattleScreen 输入门控、DialogueDirector 分段对话、Battle 固定牌序串成一条可推进流程：
## 玩家照提示做指定动作才进下一阶段；快赢时主持人强制添牌；输了引死亡卡。
## 只发信号/调注入接口，不直接持有 UI 节点；可 headless 测试。

signal stage_changed(stage: String, hint: String)
signal tutorial_finished(result: String)   # lose（必输，引死亡卡）

const S_SIT := "sit"
const S_SACRIFICE := "sacrifice"
const S_BONE := "bone"
const S_SCALE := "scale"
const S_POSITION := "position"
const S_PLAY := "play"
const S_FORCED := "forced"
const S_DEFEAT := "defeat"

var battle: Battle = null
var screen: Object = null      # BattleScreen（_set_hint / queue_redraw / _refresh_all）
var dialogue: Node = null      # DialogueDirector
var stage: String = ""
var turn_in_stage: int = 0
var forced_used: bool = false
var death_card_name: String = "无名氏"
var _done: bool = false

# 当前阶段期望出的牌 id（固定剧本），空=不限制
var _expect_play_id: String = ""
# 期望玩家先献祭（献祭阶段）
var _expect_sacrifice: bool = false

func _init(p_battle: Battle, p_screen: Object, p_dialogue: Node) -> void:
	battle = p_battle
	screen = p_screen
	dialogue = p_dialogue

## 开局：接管战斗事件 → 落座对话。
func begin() -> void:
	if battle == null:
		return
	battle.on_event = _on_battle_event
	# v0.134：教学战是献祭引导唯一落点（新游戏玩家已在教学战走过，主链不叠加）。
	# 引导只是叠加的醒目视觉提示，不改本导演的门控——玩家仍须照剧本献祭/出牌/按铃。
	if screen != null and screen.has_method("start_coach_for_tutorial"):
		screen.call("start_coach_for_tutorial")
	_enter(S_SIT)

## 播一段对话，播完调用 cb(sid, act)。无对话系统时直接回调（保证流程不卡）。
func _say(stage_id: String, cb: Callable) -> void:
	if dialogue != null and dialogue.has_method("play_stage"):
		if bool(dialogue.call("play_stage", "tutorial", stage_id)):
			if dialogue.has_signal("dialogue_finished") and not dialogue.dialogue_finished.is_connected(cb):
				dialogue.dialogue_finished.connect(cb, CONNECT_ONE_SHOT)
				return
	cb.call("", "")

func _enter(next: String) -> void:
	stage = next
	turn_in_stage = 0
	match stage:
		S_SIT:
			_hint("黄昏坐下了。点击继续听他说。")
			_say(S_SIT, _after_sit)
		S_SACRIFICE:
			_expect_sacrifice = true
			_expect_play_id = "wolf"
			_hint("教学①：先点场上的【老鼠】选中它（变红=将献祭，+1血），再把【灰狼】拖到我方空格。")
			# v0.101：此前只有 sit/defeat 段放对话，献祭段的台词从未播出。补上，
			# 让"点老鼠→换血→打灰狼"的引导真正被玩家听到（播完不切阶段，等玩家操作）。
			_say(S_SACRIFICE, func(_s = "", _a = ""): pass)
		S_BONE:
			_expect_play_id = "skeleton"
			_hint("教学②：把【骷髅】摆上场——它死后会留下骨头。")
		S_SCALE:
			_expect_play_id = ""
			_hint("教学③：看左边的天平。按铃结算，观察砝码往哪边沉。")
		S_POSITION:
			_hint("教学④：牌摆在哪就打向哪；空着的一格能直击对手。")
		S_PLAY:
			_hint("自由出牌。但记住——这一夜你会输。按铃继续。")
		S_FORCED:
			_hint("他好像不在乎输赢了。按铃看看会发生什么。")
		S_DEFEAT:
			_hint("这一夜结束了。")
			_say(S_DEFEAT, _after_defeat)
	stage_changed.emit(stage, _hint_msg)

# ---------------- 门控（BattleScreen 调用）----------------
func can_grab_hand(_index: int) -> bool:
	return not _done and stage != "" and stage != S_SIT and stage != S_DEFEAT

func can_sacrifice() -> bool:
	# 手把手：仅献祭阶段允许点场上造物选献祭
	return not _done and stage == S_SACRIFICE

func can_bell() -> bool:
	return not _done and stage != "" and stage != S_SIT and stage != S_DEFEAT

func can_hammer() -> bool:
	return not _done and stage == S_PLAY

# ---------------- 监听（BattleScreen 调用）----------------
func on_sacrifice(_eid: String) -> void:
	if stage == S_SACRIFICE and _expect_sacrifice:
		_expect_sacrifice = false
		_hint("很好，献祭换来 1 滴血。现在把【灰狼】拖到我方空格（消耗这滴血）。")

func on_play(_hand_index: int, _lane: int) -> void:
	if stage == S_SACRIFICE and _expect_play_id == "wolf":
		_enter(S_BONE)
	elif stage == S_BONE and _expect_play_id == "skeleton":
		_enter(S_SCALE)

func on_bell() -> void:
	turn_in_stage += 1
	match stage:
		S_SCALE:
			_enter(S_POSITION)
		S_POSITION:
			_enter(S_PLAY)
		S_PLAY, S_FORCED:
			_check_forced()

func on_grab_hand(_index: int) -> void:
	pass

## 强制手段（编排必输）：玩家天平领先到 +3 以上时，主持人从暗处添牌并推回劣势。
func _check_forced() -> void:
	if forced_used or battle == null or _done:
		return
	if battle.scale < 3:
		return
	forced_used = true
	_enter(S_FORCED)
	_say(S_FORCED, _after_forced)

func _after_forced(_sid: String = "", _act: String = "") -> void:
	if battle == null or _done:
		return
	var strong := ["golem", "stag", "boar"]
	var i := 0
	for lane in range(4):
		if battle.enemy_lanes[lane] == null and i < strong.size():
			battle.enemy_lanes[lane] = Creature.new(strong[i], "enemy")
			i += 1
	# 压过玩家，确保天平越过 -5 判负（编排必输）
	var need := (battle.scale + 6)  # 从当前 scale 推到 -6
	battle.push_scale("enemy", maxi(6, need))
	_refresh_view()
	_hint("他从暗处摸出几张牌。天平猛地朝他那边沉下去。")

## 战斗事件转发（按铃结算后触发）。
func _on_battle_event(name: String, payload: Dictionary) -> void:
	match name:
		"battle_over":
			if _done:
				return
			if String(payload.get("result", "")) == "win":
				# 玩家意外先赢：编排必输兜底——强制添牌并把天平压回判负
				if not forced_used:
					forced_used = true
					_enter(S_FORCED)
					_after_forced()
				else:
					_enter(S_DEFEAT)
					_say(S_DEFEAT, _after_defeat)
			elif String(payload.get("result", "")) == "lose":
				_enter(S_DEFEAT)
				_say(S_DEFEAT, _after_defeat)
		"scale_changed":
			if stage == S_PLAY:
				_check_forced()

func _refresh_view() -> void:
	if screen != null and screen.has_method("queue_redraw"):
		screen.call("queue_redraw")
	if screen != null and screen.has_method("_refresh_all"):
		screen.call("_refresh_all")

func _after_sit(_sid: String = "", _act: String = "") -> void:
	if stage == S_SIT:
		_enter(S_SACRIFICE)

func _after_defeat(_sid: String = "", _act: String = "") -> void:
	if _done:
		return
	_done = true
	tutorial_finished.emit("lose")

var _hint_msg: String = ""
func _hint(msg: String) -> void:
	_hint_msg = msg
	if screen != null and screen.has_method("_set_hint"):
		screen.call("_set_hint", msg)

func set_death_card_name(n: String) -> void:
	death_card_name = n
