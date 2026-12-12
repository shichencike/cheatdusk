extends Node
## 崩溃快照 —— Godot 版接替 JS src/core/crashGuard.js（「核心转储」）。
##
## 与 JS 版的差异（联网核实 docs.godotengine.org/tutorials/scripting/logging.html）：
##   - GDScript 没有 window.onerror 那种全局异常钩子，也不能在崩溃当下写脚本。
##   - 因此本模块不「捕获异常」，而是：
##       (a) 提供显式 capture()，由战斗/流程代码在检测到异常状态时主动调用；
##       (b) 用 Engine.capture_script_backtraces()（4.5+，本项目 4.7 实测可用）抓调用栈；
##       (c) 快照写入 user://crash/，下次启动检测并提示导出报告。
##   - 引擎级崩溃由 Godot 自带文件日志负责；本模块只管「逻辑异常现场」。
## 只记录、不改变游戏流程。

const CRASH_DIR := "user://crash"
const PENDING_FILE := "user://crash/.pending"

signal pending_report_detected(path: String)

var enabled: bool = true
var _has_pending: bool = false

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(CRASH_DIR)
	_check_pending()


func _logger() -> Node:
	return get_node_or_null("/root/Logger")

func _log(level: String, category: String, message: String) -> void:
	var l := _logger()
	if l != null:
		l.call("write", level, category, message)

func _check_pending() -> void:
	if FileAccess.file_exists(PENDING_FILE):
		_has_pending = true
		var f := FileAccess.open(PENDING_FILE, FileAccess.READ)
		var path := f.get_line() if f else ""
		if f: f.close()
		pending_report_detected.emit(path)
		_log("info", "crash", "检测到上次崩溃报告待导出: %s" % path)

func has_pending_report() -> bool:
	return _has_pending

## 主动抓取现场。reason 说明触发原因；context 由调用方注入（战斗/棋盘/进度等）。
## 返回快照落盘路径，失败返回空串。
func capture(reason: String, context: Dictionary = {}) -> String:
	if not enabled:
		return ""
	var ts := Time.get_unix_time_from_system()
	var stamp := Time.get_datetime_string_from_unix_time(ts, true).replace(":", "-").replace(" ", "_")
	var path := "%s/snapshot_%s.json" % [CRASH_DIR, stamp]

	var snapshot: Dictionary = {
		"reason": reason,
		"ts": ts,
		"engine": Engine.get_version_info(),
		"context": _safe(context),
		"recent_logs": _logger().recent(200) if _logger() != null else [],
		"backtraces": _capture_backtraces(),
	}

	var f := FileAccess.open(path, FileAccess.WRITE)
	if not f:
		_log("error", "crash", "崩溃快照写入失败: %s" % error_string(FileAccess.get_open_error()))
		return ""
	f.store_string(JSON.stringify(snapshot, "\t"))
	f.close()

	# 标记待导出
	var p := FileAccess.open(PENDING_FILE, FileAccess.WRITE)
	if p:
		p.store_string(path)
		p.close()
	_has_pending = true

	_log("error", "crash", "已封存崩溃快照: %s" % path)
	return path

## 读取待导出的报告原文（供 UI 导出按钮/复制）。
func read_pending_report() -> String:
	var f := FileAccess.open(PENDING_FILE, FileAccess.READ)
	if not f:
		return ""
	var path := f.get_line()
	f.close()
	if path == "" or not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)

## 玩家导出后清除待办标记。
func clear_pending() -> void:
	if FileAccess.file_exists(PENDING_FILE):
		DirAccess.remove_absolute(PENDING_FILE)
	_has_pending = false

func _capture_backtraces() -> Array:
	if not Engine.has_method("capture_script_backtraces"):
		return []
	var bts = Engine.capture_script_backtraces()
	var out: Array = []
	if bts is Array:
		for bt in bts:
			if bt is ScriptBacktrace:
				var frames: Array = []
				var lang := String(bt.get_language_name())
				for i in range(bt.get_frame_count()):
					frames.append({
						"language": lang,
						"file": String(bt.get_frame_file(i)),
						"function": String(bt.get_frame_function(i)),
						"line": bt.get_frame_line(i),
					})
				out.append(frames)
	return out

## 安全序列化：处理循环引用/不可序列化值，避免快照写入时二次崩溃。
func _safe(v, depth: int = 0, seen: Dictionary = {}) -> Variant:
	if depth > 6:
		return "[deep]"
	match typeof(v):
		TYPE_NIL, TYPE_INT, TYPE_FLOAT, TYPE_BOOL, TYPE_STRING:
			return v
		TYPE_ARRAY:
			if seen.has(v): return "[circular]"
			seen[v] = true
			var out := []
			for x in v: out.append(_safe(x, depth + 1, seen))
			return out
		TYPE_DICTIONARY:
			if seen.has(v): return "[circular]"
			seen[v] = true
			var out := {}
			for k in v.keys():
				var key := String(k)
				if key.begins_with("_") and key != "_removedThisRun": continue
				out[key] = _safe(v[k], depth + 1, seen)
			return out
		TYPE_OBJECT:
			if v is RefCounted and v.has_method("to_dict"):
				return _safe(v.call("to_dict"), depth + 1, seen)
			return "[Object:%s]" % v.get_class()
		_:
			return str(v)
