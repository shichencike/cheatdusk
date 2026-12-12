class_name SigilSet
extends RefCounted
## 卡牌实例持有的印记集合 —— 第一套印记系统的运行时载体。
## 只存 id 列表，具体效果查 SigilRegistry；重复 id 幂等（避免同一印记叠加两次）。
## 天生自带印记与转移来的印记用来源标记区分，支撑魔法阵「2 次转移上限」规则。

const DEFAULT_CAP := 8  # 单卡印记数封顶（草案；清单里「是否封顶待定」，先给保守值）

var cap: int = DEFAULT_CAP
var _ids: Array[String] = []
var _innate: Dictionary = {}      # id -> true，卡牌天生自带（不计入转移次数）
var _transfer_count: int = 0      # 被转移追加的次数（设计规则：最多 2）

func add(id: String, innate: bool = false) -> bool:
	## 追加一个印记。重复返回 false（幂等）。innate=true 标记天生自带。
	if _ids.has(id):
		return false
	if _ids.size() >= cap:
		return false
	_ids.append(id)
	if innate:
		_innate[id] = true
	return true

func remove(id: String) -> bool:
	if not _ids.has(id):
		return false
	_ids.erase(id)
	_innate.erase(id)
	return true

func has(id: String) -> bool:
	return _ids.has(id)

func is_innate(id: String) -> bool:
	return bool(_innate.get(id, false))

func all() -> Array[String]:
	return _ids.duplicate()

func count() -> int:
	return _ids.size()

func transfer_count() -> int:
	return _transfer_count

func can_accept_transfer() -> bool:
	## 受体最多接受 2 次其他造物转来的印记（天生不计入）。
	return _transfer_count < 2

func note_transfer() -> bool:
	## 记一次被转移，超出上限返回 false。
	if not can_accept_transfer():
		return false
	_transfer_count += 1
	return true

func snapshot() -> Dictionary:
	return {
		"ids": _ids.duplicate(),
		"innate": _innate.duplicate(),
		"transfer_count": _transfer_count,
	}

func restore(s: Dictionary) -> void:
	_ids.clear()
	_innate.clear()
	for id in s.get("ids", []):
		_ids.append(String(id))
	for id in s.get("innate", {}).keys():
		_innate[String(id)] = true
	_transfer_count = int(s.get("transfer_count", 0))
