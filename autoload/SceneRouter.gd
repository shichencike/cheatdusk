extends Node
## 场景路由 —— 全局界面切换 + 返回栈 + 分平台退出。
## 接替 JS 版 view.showStart/showRules/showSettings/showNewGame/showMap 的导航职责，
## 但用 Godot 原生场景树实现：一个 key 对应一个 .tscn，切换走 change_scene_to_file。
##
## 返回栈：每个 navigate 把来源压栈，back() 弹栈回退；菜单类界面用 back()，
## 进地图/战斗时用 replace() 清空栈（游戏内流程不回退到菜单栈）。
## 退出：Web 无法关闭页面 → 回标题；桌面 → get_tree().quit()。

signal navigated(to: String, from: String)
signal back_requested(to: String)
signal app_exit_requested(platform: String)

const SCENES := {
	"start": "res://scenes/StartScreen.tscn",
	"rules": "res://scenes/RulesScreen.tscn",
	"credits": "res://scenes/CreditsScreen.tscn",   # v0.130 开发者与贡献者致谢
	"settings": "res://scenes/SettingsScreen.tscn",
	"newgame": "res://scenes/NewGameScreen.tscn",
	"wager": "res://scenes/WagerScreen.tscn",   # 黄昏的赌局（新游戏流程内，通关后解锁的加注界面）
	"map": "res://scenes/MapScreen.tscn",
	"battle": "res://scenes/BattleScreen.tscn",
	"tutorial": "res://scenes/TutorialBattleScreen.tscn",
	"fxlab": "res://scenes/FXLabScreen.tscn",
}

var _stack: Array[String] = []
var current: String = "start"
var dry_run: bool = false   # 测试用：跳过实际切场景，只测栈逻辑

func _ready() -> void:
	current = "start"
	_stack.clear()

func path_of(key: String) -> String:
	return SCENES.get(key, "")

func stack_size() -> int:
	return _stack.size()

func stack_snapshot() -> Array[String]:
	return _stack.duplicate()

func _log(level: String, message: String) -> void:
	var l := get_node_or_null("/root/Logger")
	if l != null:
		l.call("write", level, "game", message)

## 压栈式跳转：把当前界面压栈，切到 to。
func navigate(to: String) -> bool:
	var path := path_of(to)
	if path == "":
		_log("error", "场景路由：未知场景 %s" % to)
		return false
	if not ResourceLoader.exists(path):
		_log("error", "场景路由：场景文件不存在 %s" % path)
		return false
	_stack.append(current)
	var from := current
	current = to
	navigated.emit(to, from)
	_log("debug", "导航 %s → %s（栈深 %d）" % [from, to, _stack.size()])
	if not dry_run:
		get_tree().change_scene_to_file(path)
	return true

## 回退：弹栈回上一个界面。栈空则停在原地。
func back() -> bool:
	if _stack.is_empty():
		_log("debug", "返回栈空，忽略 back()")
		return false
	var to: String = String(_stack.pop_back())
	current = to
	back_requested.emit(to)
	_log("debug", "返回 → %s（栈深 %d）" % [to, _stack.size()])
	if not dry_run:
		get_tree().change_scene_to_file(path_of(to))
	return true

## 替换式跳转（进地图/战斗）：清空返回栈，避免游戏内流程退到菜单栈。
func replace(to: String) -> bool:
	var path := path_of(to)
	if path == "" or not ResourceLoader.exists(path):
		_log("error", "场景路由：replace 目标无效 %s" % to)
		return false
	_stack.clear()
	var from := current
	current = to
	navigated.emit(to, from)
	_log("debug", "替换导航 %s → %s（清栈）" % [from, to])
	if not dry_run:
		get_tree().change_scene_to_file(path)
	return true

## 分平台退出：Web 回标题（清栈），桌面退出进程。
func exit_app() -> void:
	var platform := "desktop"
	if OS.has_feature("web"):
		platform = "web"
	app_exit_requested.emit(platform)
	_log("info", "退出请求（platform=%s）" % platform)
	if dry_run:
		return
	if platform == "web":
		_stack.clear()
		current = "start"
		get_tree().change_scene_to_file(path_of("start"))
	else:
		get_tree().quit()
