class_name ItemRuntime
extends RefCounted
## 统一道具持有/使用/次数管理 —— 每场战斗持有自己的一份实例（v0.97 道具系统重构）。
## 数据定义来自 ItemCatalog；本类只负责"本场携带哪些道具、还剩几次用、用了没有"。
## 真正的效果派发仍由 Battle 依据 kind 执行（hammer → 砸毁；死亡卡是卡牌，
## 走手牌打出路径不经本运行时，见 Battle.use_item），这样纯逻辑层可用 headless 自检。
##
## 次数模型：
##   per_turn —— uses_left 每回合 reset_turn() 恢复到 max_uses；用一次扣一次。
##   passive  —— 不限次数（max_uses=-1），uses_left 恒为 -1，不计消耗；
##               携带与否由 Battle 初始化时按牌组/配置 grant 决定。
##   once     —— 每场战斗限用 1 次，用完不随回合回满（v0.118 存钱罐/剪刀/沙漏/搜牌镜）。
## reset_turn 只对 per_turn 回满；once/passive 跨回合保持。

var _held: Dictionary = {}       # id -> {uses_left:int, used_total:int}
var _order: Array = []           # 稳定的持有顺序（≤3 道具格）

func _init(item_ids: Array = []) -> void:
	for id in item_ids:
		grant(String(id))

## 授予一件道具（幂等）。未知 id 忽略。返回是否为新授予。
func grant(id: String) -> bool:
	if not ItemCatalog.has(id) or _held.has(id):
		return false
	var def := ItemCatalog.by_id(id)
	_held[id] = {
		"uses_left": int(def.get("max_uses", -1)),
		"used_total": 0,
	}
	_order.append(id)
	return true

func has(id: String) -> bool:
	return _held.has(id)

## 是否可用：持有 且（不限次数 或 尚有次数）。
func can_use(id: String) -> bool:
	if not _held.has(id):
		return false
	return int(_held[id].get("uses_left", 0)) != 0

## 记录一次使用：per_turn 扣 1 次；passive 只累计不扣。返回是否成功。
func consume(id: String) -> bool:
	if not can_use(id):
		return false
	_held[id]["used_total"] = int(_held[id].get("used_total", 0)) + 1
	var left := int(_held[id].get("uses_left", -1))
	if left > 0:
		_held[id]["uses_left"] = left - 1
	return true

## 每回合开始：所有 per_turn 道具次数回满，passive 不变。
func reset_turn() -> void:
	for id in _held.keys():
		var def := ItemCatalog.by_id(id)
		if String(def.get("usage", "")) == "per_turn":
			_held[id]["uses_left"] = int(def.get("max_uses", 1))

func uses_left(id: String) -> int:
	if not _held.has(id):
		return 0
	return int(_held[id].get("uses_left", 0))

func used_total(id: String) -> int:
	if not _held.has(id):
		return 0
	return int(_held[id].get("used_total", 0))

## 当前持有的道具 id（稳定顺序）。
func held_ids() -> Array:
	return _order.duplicate()

func count() -> int:
	return _order.size()

func is_empty() -> bool:
	return _order.is_empty()

func snapshot() -> Dictionary:
	var h: Dictionary = {}
	for id in _held.keys():
		h[id] = _held[id].duplicate()
	return {"held": h.duplicate(), "order": _order.duplicate()}

func restore(s: Dictionary) -> void:
	_order = []
	_held = {}
	var h: Dictionary = s.get("held", {})
	var order: Array = s.get("order", [])
	if order.is_empty():
		order = h.keys()
	for id in order:
		if h.has(id):
			_held[id] = (h[id] as Dictionary).duplicate()
			_order.append(String(id))
