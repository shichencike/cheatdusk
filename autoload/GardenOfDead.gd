extends Node
## 永久死亡墓园 —— v0.109 用户命题："原生游戏存档只受硬盘上限，何不让新游戏死亡也铭刻卡牌？"
##
## 跨局持久：每次战败（教学战 + 新游戏）铭刻的死亡卡永久留存在独立文件 user://graveyard.json。
## 不写进 auto/backup/slot 完整存档，避免被普通存档覆盖/回滚，也避免撑爆牌组 20 张铁律。
## 每张卡是一次陨落的墓志铭——累积成 v0.107 诸神黄昏"轮回"母题的实体化。
## 铁律：只存数据、不改行为；损坏档只读失败并记日志，不崩溃；空文件＝空墓园。

const GRAVEYARD_PATH := "user://graveyard.json"
const SCHEMA_VERSION := 1

signal graveyard_changed(count: int)

var _records: Array[Dictionary] = []

func _ready() -> void:
	load_all()

func _log(level: String, message: String) -> void:
	var l := get_node_or_null("/root/Logger")
	if l != null:
		l.call("write", level, "graveyard", message)

# ---------- 存取 ----------
func load_all() -> void:
	_records.clear()
	if not FileAccess.file_exists(GRAVEYARD_PATH):
		return
	var f := FileAccess.open(GRAVEYARD_PATH, FileAccess.READ)
	if f == null:
		_log("error", "墓园读取失败: %s" % error_string(FileAccess.get_open_error()))
		return
	var raw := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(raw)
	if parsed == null or typeof(parsed) != TYPE_DICTIONARY:
		_log("error", "墓园 JSON 损坏，按空墓园处理")
		return
	if int(parsed.get("schema_version", -1)) != SCHEMA_VERSION:
		_log("error", "墓园版本不符，按空墓园处理")
		return
	var items = parsed.get("records", [])
	if typeof(items) != TYPE_ARRAY:
		return
	for it in items:
		if typeof(it) == TYPE_DICTIONARY:
			_records.append(it)
	_log("info", "墓园载入 %d 张死亡卡" % _records.size())

func _atomic_write(text: String) -> bool:
	var tmp := GRAVEYARD_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		_log("error", "墓园临时文件写入失败")
		return false
	f.store_string(text)
	f.close()
	if FileAccess.file_exists(GRAVEYARD_PATH):
		DirAccess.remove_absolute(GRAVEYARD_PATH)
	var err := DirAccess.rename_absolute(tmp, GRAVEYARD_PATH)
	if err != OK:
		_log("error", "墓园原子替换失败: %s" % error_string(err))
		DirAccess.remove_absolute(tmp)
		return false
	return true

func _persist() -> bool:
	var payload := {
		"schema_version": SCHEMA_VERSION,
		"records": _records,
	}
	var ok := _atomic_write(JSON.stringify(payload, "\t"))
	if ok:
		graveyard_changed.emit(_records.size())
	else:
		_log("error", "墓园持久化失败")
	return ok

# ---------- 公开接口 ----------
## 铭刻一张死亡卡入墓园。source: "tutorial" / "newgame"。返回写入的记录字典。
## 复用 CardInstance.to_save_record 的字段（v0.108 已含 cost/display_name）。
func add(card: CardInstance, source: String = "newgame") -> Dictionary:
	var rec: Dictionary = {}
	if card != null:
		rec = card.to_save_record()
		var nm := String(card.display_name)
		nm = nm.trim_prefix("归墟 · ").trim_prefix("死亡卡 · ")	# 新名归墟 + 旧存档兼容
		rec["name"] = nm
	else:
		# 无卡兜底（不该发生，但绝不锁死流程）
		rec = {"id": "boss_death", "name": "无名氏", "attack": 2, "health": 2,
			"sigils": ["consume"], "cost": {}, "display_name": "归墟 · 无名氏", "broken": true}
	rec["seq"] = _records.size() + 1                       # 第几次铭刻
	rec["failed_at"] = Time.get_unix_time_from_system()
	rec["source"] = source if (source == "tutorial" or source == "newgame") else "newgame"
	_records.append(rec)
	_persist()
	_log("info", "墓园铭刻第 %d 张：%s（%s）" % [int(rec["seq"]), String(rec["name"]), String(rec["source"])])
	return rec

## 从墓园随机抽最多 3 张互不相同的死亡卡（RNG 注入则确定性）。返回记录字典数组。
## 少于 3 张时返回全部（不补假卡）——调用方负责空墓园兜底。
func roll_three(rng: RandomNumberGenerator = null) -> Array[Dictionary]:
	var pool := _records.duplicate(true)
	if pool.is_empty():
		return []
	var n: int = mini(3, pool.size())
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	# Fisher-Yates 洗牌后取前 n（用注入 rng，确定性可测）
	for i in range(pool.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Dictionary = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var out: Array[Dictionary] = []
	for i in range(n):
		out.append(pool[i])
	return out

func all() -> Array[Dictionary]:
	return _records.duplicate(true)

func count() -> int:
	return _records.size()

func get_at(index: int) -> Dictionary:
	if index < 0 or index >= _records.size():
		return {}
	return _records[index]

func last() -> Dictionary:
	if _records.is_empty():
		return {}
	return _records[_records.size() - 1]

## 从记录重建死亡卡实例（墓园界面画卡面用）。
func card_at(index: int) -> CardInstance:
	var rec := get_at(index)
	if rec.is_empty():
		return null
	if not rec.has("display_name"):
		rec["display_name"] = "归墟 · " + String(rec.get("name", "无名氏"))
	return CardInstance.from_save_record(rec)

func clear_for_test() -> void:
	_records.clear()
	if FileAccess.file_exists(GRAVEYARD_PATH):
		DirAccess.remove_absolute(GRAVEYARD_PATH)
	graveyard_changed.emit(0)
