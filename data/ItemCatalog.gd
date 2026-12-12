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
## 本目录只收录真正的"物件道具"，当前仅锤子。

const ID_HAMMER: String = "hammer"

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
