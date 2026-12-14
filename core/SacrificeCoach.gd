extends RefCounted
## v0.134 献祭引导（醒目提示、不锁操作）。
## 根因：手把手献祭教学只在 legacy 教学战（TutorialDirector），新游戏主链第一战
## 用普通 BattleScreen，从头到尾没教过献祭——玩家玩到通关都不知道。
## 本引导是"叠加在普通战斗上的醒目三步提示"，不接入任何 can_* 门控（不锁操作）：
## 玩家可无视它自由行动；三步只在"该步确实可行"时才高亮，做对一步自动进下一步。
## 纯逻辑，可 headless 测试；渲染由 BattleScreen 的 _draw 负责。

signal step_changed(new_step: int)
signal finished

# 三步：0=点场上造物选中献祭 → 1=拖带血费的手牌上场 → 2=按铃结算
const STEP_DONE := 3

var active: bool = false
var step: int = -1            # -1=未启动；0/1/2=三步；3=完成
var _seen_key: String = ""    # 诊断用：由哪个路径启动（main/tutorial）

func start(path: String = "main") -> bool:
	if active:
		return false
	active = true
	step = 0
	_seen_key = path
	step_changed.emit(step)
	return true

func stop() -> void:
	if not active:
		return
	active = false
	step = STEP_DONE
	finished.emit()

## 玩家选中献祭 → 进第 2 步（拖血费牌上场）
func on_sacrifice() -> void:
	if active and step == 0:
		step = 1
		step_changed.emit(step)

## 玩家成功打出一张牌 → 进第 3 步（按铃结算）
func on_play() -> void:
	if active and step == 1:
		step = 2
		step_changed.emit(step)

## 玩家按铃 → 引导完成
func on_bell() -> void:
	if active and step == 2:
		step = STEP_DONE
		active = false
		finished.emit()

## 当前步的醒目提示大字（供 BattleScreen 画横幅）
func hint() -> String:
	match step:
		0: return "献祭入门 ①／③：点场上的造物选中它 —— 变红 = 将献祭，换来 1 滴血"
		1: return "献祭入门 ②／③：血已到手！把带「血」费用的手牌拖到我方空格召唤它"
		2: return "献祭入门 ③／③：点桌上的铃铛结束回合，看天平往哪边沉"
		_: return ""

## 当前步要高亮的目标（供 BattleScreen 画金框脉冲，纯提示不拦截点击）
## 返回 "creature" / "hand" / "bell" / ""
func highlight_target() -> String:
	match step:
		0: return "creature"
		1: return "hand"
		2: return "bell"
		_: return ""

func is_done() -> bool:
	return step >= STEP_DONE
