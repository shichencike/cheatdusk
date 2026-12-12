class_name BattleResources
extends RefCounted
## 三资源系统 —— 照搬 JS src/core/resources.js：鲜血/骨头/能量。
## v0.97 移除宝石 gem（孤立无消耗途径）；燃料 fuel 是本作蒸汽机器的战斗资源，保留。
## Blood 献祭获得当回合有效；Bone 死亡产出跨回合累积；Energy 每回合上限+1最高6。

var blood: int = 0
var bone: int = 0
var energy: int = 1
var energy_cap: int = 1
var fuel: int = 0   # 本作蒸汽机器烧燃料，燃料作为战斗资源（JS 用场上燃料牌，此处显式计数由 Battle 管理）

func get_amount(resource: String) -> int:
	match resource:
		"blood": return blood
		"bone": return bone
		"energy": return energy
		"fuel": return fuel
		_: return 0

func can_pay(cost: Dictionary) -> bool:
	if cost.is_empty():
		return true
	return get_amount(String(cost.get("resource", ""))) >= int(cost.get("amount", 0))

func pay(cost: Dictionary) -> bool:
	if cost.is_empty():
		return true
	if not can_pay(cost):
		return false
	var res := String(cost.get("resource", ""))
	var amt := int(cost.get("amount", 0))
	match res:
		"blood": blood -= amt
		"bone": bone -= amt
		"energy": energy -= amt
		"fuel": fuel -= amt
	return true

func grant(resource: String, amount: int) -> void:
	match resource:
		"blood": blood += amount
		"bone": bone += amount
		"energy": energy = mini(energy_cap, energy + amount)
		"fuel": fuel += amount

func start_turn() -> void:
	if energy_cap < 6:
		energy_cap += 1
	energy = energy_cap

func end_turn() -> void:
	energy = 0

func snapshot() -> Dictionary:
	return {"blood": blood, "bone": bone, "energy": energy, "energy_cap": energy_cap, "fuel": fuel}
