extends Node
## 完整存档系统 —— Godot 版接替 JS src/core/storage.js（双存储层）。
##
## 语义对齐设计文档 8.4：
##   - 分层存储：牌组不整包存实例，未变更牌只存 ID，变更牌存 ID+变更字段（CardInstance 负责）；
##   - 一份覆盖式备份：每次自动存档把上一份 main 挤到 backup，永不滚出 G 级历史；
##   - 轻量 meta 由 MetaStore（user://meta.json）承担，本模块只管完整存档。
##   - 用户拍板：自动存档 + 手动槽位并存。
##
## 可靠性：版本化 payload + checksum 校验 + 临时文件原子替换（写 tmp 再 rename）。
## 铁律：存档只存数据、不改行为；损坏档只读失败并记日志，不崩溃。

const SCHEMA_VERSION: int = 1
const SAVE_DIR := "user://saves"
const AUTO_FILE := "user://saves/auto.json"
const BACKUP_FILE := "user://saves/backup.json"
const SLOT_FILE := "user://saves/slot_%d.json"
const MANUAL_SLOTS: int = 3

signal save_written(slot: String, path: String)
signal save_loaded(slot: String, path: String)
signal save_failed(slot: String, reason: String)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)

func _log(level: String, message: String) -> void:
	var l := get_node_or_null("/root/Logger")
	if l != null:
		l.call("write", level, "storage", message)

# ---------- 路径 ----------
func _slot_path(slot: String) -> String:
	match slot:
		"auto": return AUTO_FILE
		"backup": return BACKUP_FILE
		_:
			var idx := int(slot.trim_prefix("slot_"))
			return SLOT_FILE % clampi(idx, 1, MANUAL_SLOTS)

func _is_manual(slot: String) -> bool:
	return slot.begins_with("slot_")

# ---------- 文件格式 ----------
## 首行 = 正文 JSON 文本的校验和；其后 = 正文 JSON（含 schema_version/saved_at/summary/state）。
## 校验和直接对「原始正文文本」求 hash，读取时不重新序列化，彻底避开
## JSON 解析后的数字类型/浮点精度漂移（实测重序列化会导致 checksum 误判损坏档）。
## summary 约定：{player_name, difficulty, chapter_index, node_id, card_count}
## state 由上层注入（地图/牌组/资源等），本模块不解释其结构。

func _build_body(state: Dictionary, summary: Dictionary) -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"saved_at": Time.get_unix_time_from_system(),
		"summary": summary.duplicate(true),
		"state": state.duplicate(true),
	}

func _frame(body_text: String) -> String:
	return "%d\n%s" % [body_text.hash(), body_text]

# ---------- 原子写入 ----------
func _atomic_write(path: String, text: String) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		_log("error", "存档临时文件写入失败: %s (%s)" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(text)
	f.close()
	# rename 在目标存在时行为不一：先移除再替换，保证覆盖。
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		_log("error", "存档原子替换失败: %s (%s)" % [path, error_string(err)])
		DirAccess.remove_absolute(tmp)
		return false
	return true

## 写存档。slot: "auto" / "slot_1".."slot_3"。
## 自动存档额外把上一份 main 挤到 backup（一份覆盖式）。
func write(slot: String, state: Dictionary, summary: Dictionary) -> bool:
	var path := _slot_path(slot)
	var body_text := JSON.stringify(_build_body(state, summary), "\t")
	var text := _frame(body_text)
	# 备份：仅自动存档触发，写主档「之前」把上一份 main 挤到 backup（永远只有一份）。
	# 首次没有上一份时，用本次内容作初始备份，保证 backup 始终可用。
	if slot == "auto":
		var prev_text := text
		if FileAccess.file_exists(AUTO_FILE):
			prev_text = FileAccess.get_file_as_string(AUTO_FILE)
		if not _atomic_write(BACKUP_FILE, prev_text):
			_log("warn", "备份写入失败，但主存档继续写入")
	if not _atomic_write(path, text):
		save_failed.emit(slot, "原子写入失败")
		return false
	_log("info", "存档写入 %s（%d 字节）" % [slot, text.length()])
	save_written.emit(slot, path)
	return true

## v0.150 防 SL：新地图诞生（开局/翻章）时封存——写 auto 后把 backup 也刷成同一份新档，
## 抹掉可能残留的上一张图。这样玩家读 backup 也回不到旧图，只能拿到当前这张。
## 普通节点推进仍走 write("auto")，保留「上一份 main」的兜底语义不变。
func seal_new_map(state: Dictionary, summary: Dictionary) -> bool:
	if not write("auto", state, summary):
		return false
	var body_text := JSON.stringify(_build_body(state, summary), "\t")
	var text := _frame(body_text)
	if not _atomic_write(BACKUP_FILE, text):
		_log("warn", "新图封存时备份刷新失败，但主存档已写入")
	return true

func read(slot: String) -> Dictionary:
	var path := _slot_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_log("error", "存档读取失败: %s" % path)
		return {}
	var raw := f.get_as_text()
	f.close()
	var nl := raw.find("\n")
	if nl == -1:
		_log("error", "存档格式损坏（缺校验行）: %s" % path)
		return {}
	var checksum_line := raw.substr(0, nl)
	var body_text := raw.substr(nl + 1)
	if not checksum_line.is_valid_int() or int(checksum_line) != body_text.hash():
		_log("error", "存档校验失败（checksum 不匹配）: %s" % path)
		return {}
	var parsed = JSON.parse_string(body_text)
	if parsed == null or typeof(parsed) != TYPE_DICTIONARY:
		_log("error", "存档 JSON 损坏: %s" % path)
		return {}
	if int(parsed.get("schema_version", -1)) != SCHEMA_VERSION:
		_log("error", "存档版本不符: %s" % path)
		return {}
	save_loaded.emit(slot, path)
	_log("info", "存档读取 %s" % slot)
	return parsed

func has(slot: String) -> bool:
	return FileAccess.file_exists(_slot_path(slot))

func summary(slot: String) -> Dictionary:
	var data := read(slot)
	if data.is_empty():
		return {}
	var s: Dictionary = data.get("summary", {})
	return {
		"slot": slot,
		"saved_at": int(data.get("saved_at", 0)),
		"player_name": String(s.get("player_name", "")),
		"difficulty": String(s.get("difficulty", "")),
		"chapter_index": int(s.get("chapter_index", 0)),
		"node_id": String(s.get("node_id", "")),
		"card_count": int(s.get("card_count", 0)),
	}

func list_slots() -> Array:
	var out: Array = []
	for slot in ["auto", "backup"]:
		if has(slot):
			out.append(summary(slot))
	for i in range(1, MANUAL_SLOTS + 1):
		var slot := "slot_%d" % i
		if has(slot):
			out.append(summary(slot))
	return out

func delete(slot: String) -> bool:
	var path := _slot_path(slot)
	if not FileAccess.file_exists(path):
		return false
	var ok := DirAccess.remove_absolute(path) == OK
	_log("info", "删除存档 %s" % slot)
	return ok

# ---------- 导出 / 导入（跨设备迁移，对应设计文档 11.x）----------
## 导出完整存档为字符串（沿用「首行 checksum + 正文」格式），供 UI 写文件/下载。
func export_to_string(slot: String = "auto") -> String:
	var path := _slot_path(slot)
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)

## 从外部字符串导入存档：校验格式后覆写到 auto 槽。
## 校验复用 read 的同一套逻辑——写临时文件再 read，成功才正式落盘。
func import_from_string(text: String) -> bool:
	if text.is_empty():
		return false
	var tmp := "user://saves/_import.tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	# 借 read 的校验路径：临时写一个槽位再读回验证
	var probe_slot := "slot_%d" % MANUAL_SLOTS
	var probe_path := _slot_path(probe_slot)
	var had_original := FileAccess.file_exists(probe_path)
	var original := FileAccess.get_file_as_string(probe_path) if had_original else ""
	if not _atomic_write(probe_path, text):
		return false
	var verified := read(probe_slot)
	if verified.is_empty():
		# 校验失败：恢复原槽位
		if had_original:
			_atomic_write(probe_path, original)
		else:
			DirAccess.remove_absolute(probe_path)
		_log("error", "导入存档校验失败，已回滚")
		return false
	# 校验通过：写入 auto 槽（作为可读取的当前档），再恢复探针槽
	_atomic_write(AUTO_FILE, text)
	if had_original:
		_atomic_write(probe_path, original)
	else:
		DirAccess.remove_absolute(probe_path)
	DirAccess.remove_absolute(tmp)
	_log("info", "存档导入成功")
	return true

## 仅测试用：清空全部存档。
func clear_all_for_test() -> void:
	for slot in ["auto", "backup"]:
		if FileAccess.file_exists(_slot_path(slot)):
			DirAccess.remove_absolute(_slot_path(slot))
	for i in range(1, MANUAL_SLOTS + 1):
		var path := _slot_path("slot_%d" % i)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
