class_name Registry
extends RefCounted
## 注册表 —— Godot 版接替 JS src/core/registry.js。
## 所有可 mod 扩展的数据（卡牌/印记/天气/Boss）注册到这里。
## 约定：id 冲突快速失败；支持 enabled 开关与 order 排序；批量注册失败整体回滚。

var name: String
var _items: Dictionary = {}   # id -> record
var _order: Array[String] = [] # 稳定注册顺序

func _init(reg_name: String = "registry") -> void:
	name = reg_name

## 注册一条记录。id 非空且唯一；冲突直接抛错（快速失败）。
func register(record: Dictionary) -> Dictionary:
	var id = record.get("id", "")
	if typeof(id) != TYPE_STRING or String(id).is_empty():
		push_error("[Registry:%s] 记录必须有非空字符串 id" % name)
		return {}
	if _items.has(id):
		push_error("[Registry:%s] id 冲突：\"%s\" 已存在，拒绝注册（快速失败）" % [name, id])
		return {}
	var normalized: Dictionary = {
		"enabled": true,
		"order": _order.size(),
	}
	for k in record.keys():
		normalized[k] = record[k]
	_items[id] = normalized
	_order.append(id)
	return normalized

## 批量注册：遇失败回滚本次新增，避免半注册状态。
func register_all(records: Array) -> bool:
	var added: Array[String] = []
	for r in records:
		if typeof(r) != TYPE_DICTIONARY:
			_rollback(added)
			return false
		var id = String(r.get("id", ""))
		var before := _items.size()
		register(r)
		if _items.size() == before: # 注册失败
			_rollback(added)
			return false
		added.append(id)
	return true

func _rollback(added: Array) -> void:
	for id in added:
		_items.erase(id)
		_order.erase(id)

func get_record(id: String) -> Dictionary:
	return _items.get(id, {})

func has(id: String) -> bool:
	return _items.has(id)

## 启用中的记录，按 order 升序（稳定）。
func all() -> Array:
	var out: Array = []
	for id in _order:
		var r: Dictionary = _items.get(id, {})
		if r.get("enabled", false):
			out.append(r)
	out.sort_custom(func(a, b):
		var oa := int(a.get("order", 0)); var ob := int(b.get("order", 0))
		if oa != ob: return oa < ob
		return String(a.get("id", "")) < String(b.get("id", "")))
	return out

## 全部记录（含禁用），供管理界面。
func all_including_disabled() -> Array:
	var out: Array = []
	for id in _order:
		out.append(_items[id])
	return out

func size() -> int:
	return _items.size()

func clear() -> void:
	_items.clear()
	_order.clear()
