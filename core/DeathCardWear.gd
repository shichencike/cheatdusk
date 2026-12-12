class_name DeathCardWear
extends RefCounted
## v0.110 死亡牌「破碎风格 + 永久损伤棘轮 + 虚无」核心逻辑（纯逻辑，确定性可测）。
## 【v0.112 注】首领牌已恢复 item 道具身份、不站场，故"永久损伤棘轮"在现行机制下不触发
##   （deathcard_vitals 账本为空）；ratchet/battle_entry/apply_report 等纯函数保留以备用，破碎视觉仍生效。
##
## 用户命题三条：
##  ① 死亡牌比原作更逆天——因为已经死过一次，卡面要有「破碎风格」。
##  ② 战斗中削弱的数值直接保留：6 血被打到 2 血，战后就剩 2 血；
##     但若战中增益超过战前，则按战前保存（只固化损伤，不固化增益）。
##  ③ 新增「虚无」牌：0 费 / 0 攻 / 0 血 / 印记「虚无」，
##     无论以何种方式获得，立即消失、移出牌组。
##
## 反原作取证：Fandom《Health》明确原作「血量归零→回牌组时复原」。所以本规则是
## 刻意反原作的原创——死亡牌的伤永远刻在身上，是「死过一次」的重量（见设计档案 §2）。
##
## 本类只做数据计算，不碰 UI / 存档节点：
##  - ratchet()          棘轮：战后值 = min(战前, 战中最低)，保证只减不增
##  - battle_entry()     把 CardInstance 定制数值编码成战斗归一化条目（修复"定制数值没进战斗"缺口）
##  - is_deathcard()/is_void()  身份判定
##  - apply_report()     战后把损伤写回牌组真源，血量归零者「化为虚无」永久移除

const DEATH_ID := "boss_death"
const VOID_ID := "void"
const VOID_SIGIL := "void"

## 棘轮核心：只固化损伤、不固化增益。
## before=战前值，during_min=战斗中达到过的最低值（未受伤时 == before）。
## 返回 mini，因此战中若被 buff 到更高也不会带出战斗。
static func ratchet(before: int, during_min: int) -> int:
	return mini(before, during_min)

static func is_deathcard(card_id: String) -> bool:
	return card_id == DEATH_ID

## 一张牌是否「虚无」：自身是虚无牌，或带虚无印记（可被转移贴到任意牌）。
static func is_void(card: CardInstance) -> bool:
	if card == null:
		return false
	if card.template_id == VOID_ID:
		return true
	return card.sigils.has(VOID_SIGIL)

## 把 CardInstance 编码成 Battle 归一化手牌条目，携带定制攻/血/印记/uid/身份。
## uid 用 "d<index>"（牌组索引），战后据此定位真源写回。
static func battle_entry(card: CardInstance, uid: String) -> Dictionary:
	var death := is_deathcard(card.template_id)
	var e: Dictionary = {
		"id": card.template_id,
		"sigils": card.sigils.all(),
		"attack": card.attack,
		"health": card.health,
		"uid": uid,
		"is_deathcard": death,
	}
	return e

## 战后写回：把 wear_report 应用到牌组真源。
## report 形如 {uid: {name, before_hp, before_atk, min_hp, min_atk}}
##  - 被磨损：card.health/attack = ratchet(before, min)，永久损伤
##  - 归零：该牌「化为虚无」——从牌组永久移除（虚无牌出现即消失的叙事落点）
## 返回 {damaged:[{uid,name,hp,atk}], voided:[{uid,name}], touched:int}
## 虚无净化：从牌组/背包移除所有"虚无"卡（自身 void 或带 void 印记）。
## 规则"无论以哪种方式获得，立即消失、移出牌组"——统一在入库后调用本函数兜底。
## deck_cards / collection_cards 为 Array[CardInstance]，会被原地修改。返回被移除的名字列表。
static func purge_void(deck_cards: Array, collection_cards: Array = []) -> Array:
	var removed: Array = []
	var di := deck_cards.size() - 1
	while di >= 0:
		var c := deck_cards[di] as CardInstance
		if is_void(c):
			removed.append(c.display_name if c != null and not c.display_name.is_empty() else "虚无")
			deck_cards.remove_at(di)
		di -= 1
	var ci := collection_cards.size() - 1
	while ci >= 0:
		var c2 := collection_cards[ci] as CardInstance
		if is_void(c2):
			removed.append(c2.display_name if c2 != null and not c2.display_name.is_empty() else "虚无")
			collection_cards.remove_at(ci)
		ci -= 1
	return removed

static func apply_report(deck_cards: Array, report: Dictionary) -> Dictionary:
	var damaged: Array = []
	var voided: Array = []
	# 倒序收集待移除索引，避免删牌时索引漂移
	var remove_idx: Array = []
	for i in range(deck_cards.size()):
		var uid := "d%d" % i
		if not report.has(uid):
			continue
		var card := deck_cards[i] as CardInstance
		if card == null:
			continue
		var rec: Dictionary = report[uid]
		var before_hp := int(rec.get("before_hp", card.health))
		var before_atk := int(rec.get("before_atk", card.attack))
		var min_hp := int(rec.get("min_hp", before_hp))
		var min_atk := int(rec.get("min_atk", before_atk))
		var hp := ratchet(before_hp, min_hp)
		var atk := ratchet(before_atk, min_atk)
		var nm := String(rec.get("name", card.display_name))
		if hp <= 0:
			# 血被磨尽 → 化为虚无 → 从牌组永久消失（连死亡本身都归于虚无）
			voided.append({"uid": uid, "name": nm})
			remove_idx.append(i)
			continue
		if hp != card.health or atk != card.attack:
			card.health = hp
			card.attack = atk
			damaged.append({"uid": uid, "name": nm, "hp": hp, "atk": atk})
	for i in remove_idx:
		deck_cards.remove_at(i as int)
	return {"damaged": damaged, "voided": voided, "touched": damaged.size() + voided.size()}
