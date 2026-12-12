extends Node
## 结构化分级日志 —— Godot 版接替 JS src/core/logger.js。
## 四级 debug<info<warn<error；分类；环形缓冲；订阅(信号)；查询。
## 只记录、不改游戏行为。与 CrashGuard 咬合：崩溃快照取 recent() 封存现场。

enum Level { DEBUG = 0, INFO = 1, WARN = 2, ERROR = 3 }
const LEVEL_NAMES := ["debug", "info", "warn", "error"]
const CATEGORIES := ["battle", "game", "render", "signal", "storage", "map", "crash", "system"]

const DEFAULT_CAP := 2000

var cap: int = DEFAULT_CAP
var min_level: int = Level.DEBUG
var entries: Array[Dictionary] = []
var _seq: int = 0

## 新日志到达时广播，供日志面板做实时流。
signal entry_appended(entry: Dictionary)

func _ready() -> void:
	# GDScript 的 print 走引擎日志；这里额外把 error/warn 同步到引擎侧，
	# 便于 Web 导出后在浏览器控制台看到。
	pass

func _level_of(level) -> int:
	if typeof(level) == TYPE_INT:
		return level
	return Level.get(str(level).to_upper(), Level.INFO)

func write(level, category: String, message: String, data = null) -> Dictionary:
	var lv := _level_of(level)
	if lv < min_level:
		return {}
	_seq += 1
	var e: Dictionary = {
		"seq": _seq,
		"ts": Time.get_unix_time_from_system(),
		"level": LEVEL_NAMES[lv],
		"lv": lv,
		"category": category,
		"message": String(message),
		"data": data,
	}
	entries.append(e)
	if entries.size() > cap:
		entries = entries.slice(entries.size() - cap)
	# 同步到引擎输出（Web 导出可见）
	var line := "[%s][%s] %s" % [LEVEL_NAMES[lv], category, message]
	if lv >= Level.ERROR:
		push_error(line)
	elif lv == Level.WARN:
		push_warning(line)
	else:
		print(line)
	entry_appended.emit(e)
	return e

func debug(category: String, message: String, data = null) -> Dictionary:
	return write(Level.DEBUG, category, message, data)

func info(category: String, message: String, data = null) -> Dictionary:
	return write(Level.INFO, category, message, data)

func warn(category: String, message: String, data = null) -> Dictionary:
	return write(Level.WARN, category, message, data)

func error(category: String, message: String, data = null) -> Dictionary:
	return write(Level.ERROR, category, message, data)

## 最近 n 条（从新到旧），供 CrashGuard 封存现场。
func recent(n: int = 100) -> Array:
	var start := maxi(0, entries.size() - n)
	return entries.slice(start).duplicate(true)

## 查询：min_level 最低级别、category/text 过滤、limit 条数（从新到旧）。
func query(min_level = "debug", category: String = "", text: String = "", limit: int = 200) -> Array:
	var min_lv := _level_of(min_level)
	var out: Array = []
	for i in range(entries.size() - 1, -1, -1):
		if out.size() >= limit:
			break
		var e: Dictionary = entries[i]
		if int(e["lv"]) < min_lv:
			continue
		if category != "" and String(e["category"]) != category:
			continue
		if text != "" and String(e["message"]).find(text) == -1:
			continue
		out.append(e)
	return out

func clear() -> void:
	entries.clear()
