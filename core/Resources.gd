class_name Resources
extends RefCounted
## 三资源数据模型 —— Godot 版接替 JS src/core/resources.js。
## v0.97 移除宝石 gem（原四资源之末，孤立无消耗途径）：鲜血 blood / 骨头 bone / 能量 energy。
## 骨架阶段只搭数据模型与通用结算接口；具体语义（上限、每回合规则、
## 哪一章用哪套资源）留到内容阶段按 v2/v3 考证修正，不在骨架里写死。

var blood: int = 0
var bone: int = 0
var energy: int = 1
var energy_cap: int = 1

func _init(blood_v: int = 0, bone_v: int = 0, energy_v: int = 1) -> void:
	blood = blood_v
	bone = bone_v
	energy = energy_v
	energy_cap = maxi(1, energy_v)

func get_value(resource: String) -> int:
	match resource:
		"blood": return blood
		"bone": return bone
		"energy": return energy
		_: return 0

func can_pay(cost: Dictionary) -> bool:
	if cost.is_empty():
		return true
	var res := String(cost.get("resource", ""))
	var amount := int(cost.get("amount", 0))
	return get_value(res) >= amount

## cost: {resource: String, amount: int}。支付失败返回 false 且不改动。
func pay(cost: Dictionary) -> bool:
	if not can_pay(cost):
		return false
	var res := String(cost.get("resource", ""))
	var amount := int(cost.get("amount", 0))
	_set_value(res, get_value(res) - amount)
	return true

func grant(resource: String, amount: int) -> bool:
	match resource:
		"blood": blood += amount
		"bone": bone += amount
		"energy": energy = mini(energy_cap, energy + amount)
		_: return false
	return true

func _set_value(resource: String, value: int) -> void:
	match resource:
		"blood": blood = value
		"bone": bone = value
		"energy": energy = value

## 回合开始：能量上限 +1（骨架暂定上限 6）、回满。
func start_turn() -> void:
	if energy_cap < 6:
		energy_cap += 1
	energy = energy_cap

## 回合末：能量清空。
func end_turn() -> void:
	energy = 0

func snapshot() -> Dictionary:
	return {
		"blood": blood, "bone": bone,
		"energy": energy, "energy_cap": energy_cap,
	}

func restore(s: Dictionary) -> void:
	blood = int(s.get("blood", blood))
	bone = int(s.get("bone", bone))
	energy = int(s.get("energy", energy))
	energy_cap = int(s.get("energy_cap", energy_cap))
	# v0.97：旧存档里的 gem 字段直接忽略（宝石系统已移除）。
