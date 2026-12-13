class_name ItemCatalog
extends RefCounted
## 统一道具数据层 —— 本作战斗道具的单一真源（v0.97 道具系统重构）。
## 只收录本作真实存在的道具；机制内核借鉴原作第一章，但名字/描述/数值/图标
## 均为原创或公共领域木刻，不搬任何原作专名或美术。
## 命运骰（dice_of_fate）与宝石（gem）已在 v0.97 移除，不再收录。
## v0.100：死亡卡回归纯卡牌身份，不占道具屏格子。
## v0.112：首领牌「归墟」恢复用户原机制＝不站场的 item 道具牌（kind=item），
## 打出走 use_item→use_death_card 指定目标攻击（伤害=1+本场造物死亡数）。
## （v0.110 曾短暂改成站场造物，被用户否决，勿再改回。）
## 本目录只收录真正的"物件道具"。v0.118 起共 5 件：
## 锤子(砸己方造物)、存钱罐(+4骨)、剪刀(删敌方一只上场造物)、
## 沙漏(对手跳过整回合)、搜牌镜(从牌组搜一张入手)。
## 名字/描述/图标/数值全原创或公共领域物件，不搬原作专名美术。

const ID_HAMMER: String = "hammer"
const ID_BANK: String = "bank"        # 存钱罐：+4 骨头
const ID_SCISSORS: String = "scissors" # 剪刀：删敌方一只已上场造物
const ID_HOURGLASS: String = "hourglass" # 沙漏：对手跳过下一整回合
const ID_MIRROR: String = "mirror"     # 搜牌镜：从牌组搜一张入手

## usage:
##   "per_turn" —— 每回合恢复 max_uses 次（如锤子，每回合 1 次）
##   "passive"  —— 被动携带，不限次数（未来若有此类物件道具可用）
## max_uses: -1 表示不限；>0 表示每周期可用次数。
## card_id: 若该道具对应一张可打出卡牌，填卡牌 id；否则留空（纯工具）。
static func all() -> Array:
	return [
		_item(ID_HAMMER, "锤子", "锤",
			"砸毁我方一只造物以腾出格位、产骨或触发亡语。每回合限 1 次。",
			"hammer", "res://data/art/hammer.webp", "b8943f", "per_turn", 1, ""),
		_item(ID_BANK, "存钱罐", "骨",
			"摔碎陶罐，立刻获得 4 点骨头。每场限 1 次。",
			"tool", "", "d9cfa8", "once", 1, ""),
		_item(ID_SCISSORS, "剪刀", "剪",
			"剪断对手一只已上场造物，将其摧毁。每场限 1 次。",
			"tool", "", "b8b8c0", "once", 1, ""),
		_item(ID_HOURGLASS, "沙漏", "沙",
			"翻转沙漏，对手下一回合既不部署也不攻击。每场限 1 次。",
			"tool", "", "c8a24a", "once", 1, ""),
		_item(ID_MIRROR, "搜牌镜", "镜",
			"照见牌组，从中挑一张牌拿到手。每场限 1 次。",
			"tool", "", "9fd0d8", "once", 1, ""),
	]

static func _item(id: String, name: String, short: String, desc: String, kind: String,
		icon: String, color_hex: String, usage: String, max_uses: int, card_id: String) -> Dictionary:
	return {
		"id": id, "name": name, "short": short, "desc": desc,
		"kind": kind, "icon": icon, "color": color_hex,
		"usage": usage, "max_uses": max_uses, "card_id": card_id,
	}

static func by_id(id: String) -> Dictionary:
	for d in all():
		if String(d.get("id", "")) == id:
			return d
	return {}

static func has(id: String) -> bool:
	return not by_id(id).is_empty()

static func ids() -> Array:
	var out: Array = []
	for d in all():
		out.append(String(d.get("id", "")))
	return out

static func count() -> int:
	return all().size()

static func display_name(id: String) -> String:
	return String(by_id(id).get("name", id))

static func short_name(id: String) -> String:
	return String(by_id(id).get("short", "?"))

static func color(id: String) -> Color:
	return Color(String(by_id(id).get("color", "b8943f")))

## v0.124 消耗品 id 全集（usage=once，用一次就没；锤子 per_turn 常驻不含）。
static func consumable_ids() -> Array:
	var out: Array = []
	for d in all():
		if String(d.get("usage", "")) == "once":
			out.append(String(d.get("id", "")))
	return out

## 背包客节点三选一候选：从消耗品池抽至多 3 件（不重复）。
## rng 为 Callable(float)->float，注入以便确定性测试；空 callable 用 randf。
static func roll_three_consumables(rng: Callable = Callable()) -> Array:
	var pool: Array = consumable_ids()
	var out: Array = []
	var n := mini(3, pool.size())
	while out.size() < n and not pool.is_empty():
		var r: float = float(rng.call()) if rng.is_valid() else randf()
		var idx := int(clampf(r, 0.0, 0.9999999) * float(pool.size()))
		out.append(pool[idx])
		pool.remove_at(idx)
	return out
