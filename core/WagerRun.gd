class_name WagerRun
extends RefCounted
## 本次赌局（一局游戏）的加注状态：勾选了哪些条款、筹码合计、聚合效果。
## 由 WagerScreen 填写，GameState 持有，各系统通过 GameState.effects() 查询。

var level: int = 1                 # 本局挑战等级
var selected: Array = []           # 勾选的条款 id
var effects: Dictionary = {}       # 聚合后的效果（同类相加/取最小）

func _init(p_level: int = 1) -> void:
	level = p_level

func toggle(id: String) -> void:
	if selected.has(id):
		selected.erase(id)
	else:
		selected.append(id)
	_recalc()

func select(ids: Array) -> void:
	selected = ids.duplicate()
	_recalc()

func total_cost() -> int:
	var total := 0
	for id in selected:
		total += int(WagerCatalog.by_id(id).get("cost", 0))
	return total

func target() -> int:
	return WagerCatalog.target_for(level)

func meets_target() -> bool:
	return total_cost() >= target()

func _recalc() -> void:
	effects = {}
	for id in selected:
		var w := WagerCatalog.by_id(id)
		for k in w.get("effects", {}).keys():
			var v = w["effects"][k]
			if not effects.has(k):
				effects[k] = v
			elif typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
				# 负数叠加（更严苛），正数标记取最大
				if v < 0 or float(effects[k]) < 0:
					effects[k] = float(effects[k]) + float(v)
				else:
					effects[k] = max(float(effects[k]), float(v))
			else:
				effects[k] = v

## 取某效果值；未加注返回默认值。
func get_effect(key: String, default_value: Variant) -> Variant:
	return effects.get(key, default_value)

func snapshot() -> Dictionary:
	return {
		"level": level, "selected": selected.duplicate(),
		"cost": total_cost(), "target": target(), "meets": meets_target(),
		"effects": effects.duplicate(),
	}
