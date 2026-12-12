class_name SigilEnhancer
extends RefCounted
## 第二套印记系统 —— 地图强化印记链路（印记的「获得/转移」来源）。
## 三种来源对应设计文档的三条印记获取途径：
##   ① 引雷针：随机获得一个可获得印记（不分级、闪电不可控）；
##   ② 魔法阵：供体印记全转给受体，供体永久离开本局，受体最多接受 2 次；
##   ③ 图腾追加：按族群给整族卡牌追加印记（数值/族群映射属内容阶段）。
## 骨架阶段只实现流程约束，不写死概率/风险数值（留内容阶段按 v2/v3 考证定夺）。

var _registry: SigilRegistry
var _logger: Node = null

func _init(registry: SigilRegistry, logger: Node = null) -> void:
	_registry = registry
	_logger = logger

## 引雷针：从引雷池随机抽一个印记加到 sigils。
## rng: Callable -> float，返回 [0,1)；注入以便确定性测试。
## 返回获得的 id，池空/容量满返回空串。
func lightning(sigils: SigilSet, rng: Callable = Callable()) -> String:
	var pool: Array[String] = _registry.thunder_pool()
	if pool.is_empty():
		_log("warn", "引雷池为空，无法引雷")
		return ""
	# 排除已持有的，避免重复（重复处理策略待定，骨架先去重）
	var candidates: Array[String] = []
	for id in pool:
		if not sigils.has(id):
			candidates.append(id)
	if candidates.is_empty():
		return ""
	var roll := 0.0
	if rng.is_valid():
		roll = clampf(float(rng.call()), 0.0, 0.9999999)
	else:
		roll = randf()
	var idx := int(roll * float(candidates.size()))
	var picked := candidates[idx]
	if not sigils.add(picked):
		return ""
	_log("info", "引雷获得印记: %s" % picked)
	return picked

## 魔法阵：供体印记「全部」转给受体；供体永久离开本局由调用方处理（本类不碰牌组）。
## 受体最多接受 2 次转移；天生自带不计入。返回是否成功。
func transfer(donor: SigilSet, receiver: SigilSet) -> bool:
	if donor.count() == 0:
		_log("warn", "魔法阵供体无印记，拒绝转移")
		return false
	if not receiver.can_accept_transfer():
		_log("warn", "魔法阵受体已达 2 次上限，拒绝转移")
		return false
	for id in donor.all():
		receiver.add(id)  # 幂等：受体已有的跳过
	if not receiver.note_transfer():
		return false
	_log("info", "魔法阵转移 %d 个印记给受体" % donor.count())
	return true

## 图腾追加：按族群给 sigils 追加一批印记（族群->印记映射属内容阶段，这里只收 id 列表）。
## 返回实际新增数。
func totem_append(sigils: SigilSet, sigil_ids: Array) -> int:
	var added := 0
	for raw in sigil_ids:
		var id := String(raw)
		if not _registry.has(id):
			_log("warn", "图腾含未注册印记 %s，跳过" % id)
			continue
		if sigils.add(id):
			added += 1
	_log("info", "图腾追加 %d 个印记" % added)
	return added

func _log(level: String, message: String) -> void:
	if _logger != null:
		_logger.call("write", level, "map", message)
