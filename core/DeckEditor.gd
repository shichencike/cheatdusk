class_name DeckEditor
extends RefCounted
## Alter Deck 编辑逻辑 —— 对齐原作第 2 章「左侧牌组 / 右侧背包，
## v0.110 虚无：from_save 读档后净化所有 void 卡（读档绕过 add，需兜底）。
## 点左卸下、点右装备」与用户拍板：只能添加背包里已有的、只能减少牌组里已装备的。
## 约束：牌组固定 20、背包上限 60；两向转移失败时回滚，绝不丢牌。
## 机制无关骨架：只做卡在两池间的移动与存档往返，不含 UI、不含战斗。

var deck: Deck
var collection: Collection

func _init(deck_inst: Deck = null, collection_inst: Collection = null) -> void:
	if deck_inst == null:
		deck = Deck.new()
	else:
		deck = deck_inst
	if collection_inst == null:
		collection = Collection.new()
	else:
		collection = collection_inst

## v0.155 效仿第1章：打赢/事件拿到的卡直接进牌组，不走背包、不需玩家装填。
## 所有奖励卡统一走此入口；牌组上限已抬到 DECK_CAP，正常一局不会满。
func grant_card(card: CardInstance) -> bool:
	if card == null or not deck.can_add():
		return false
	return deck.add(card)

## 能否把背包第 collection_index 张装备进牌组
func can_equip(collection_index: int) -> bool:
	return collection_index >= 0 and collection_index < collection.size() and not deck.is_full()

## 装备：背包 → 牌组（添加「已有的」）
func equip(collection_index: int) -> bool:
	if not can_equip(collection_index):
		return false
	var card: CardInstance = collection.remove_at(collection_index)
	if card == null:
		return false
	if not deck.add(card):
		collection.add(card)  # 回滚：牌组意外拒绝则放回背包
		return false
	return true

## 能否把牌组第 deck_index 张卸回背包
func can_unequip(deck_index: int) -> bool:
	return deck_index >= 0 and deck_index < deck.size() and not collection.is_full()

## 卸下：牌组 → 背包（减少「已装备的」）
func unequip(deck_index: int) -> bool:
	if not can_unequip(deck_index):
		return false
	var card: CardInstance = deck.remove_at(deck_index)
	if card == null:
		return false
	if not collection.add(card):
		deck.add(card)  # 回滚：背包意外拒绝则放回牌组
		return false
	return true

## 按模板 id 装备/卸下（供内容阶段与 UI 调用）
func equip_by_id(template_id: String) -> bool:
	for i in range(collection.size()):
		if collection.cards[i].template_id == template_id:
			return equip(i)
	return false

func unequip_by_id(template_id: String) -> bool:
	for i in range(deck.size()):
		if deck.cards[i].template_id == template_id:
			return unequip(i)
	return false

func to_save() -> Dictionary:
	return {
		"deck": deck.to_save_records(),
		"collection": collection.to_save_records(),
	}

const DeathCardWear := preload("res://core/DeathCardWear.gd")

static func from_save(data: Dictionary) -> DeckEditor:
	var deck_records: Array = data.get("deck", [])
	var col_records: Array = data.get("collection", [])
	var ed := DeckEditor.new(
		Deck.from_save_records(deck_records),
		Collection.from_save_records(col_records)
	)
	# v0.110：读档绕过 add，兜底净化"虚无"卡（旧档/异常档里残留的 void 立即消失）
	DeathCardWear.purge_void(ed.deck.cards, ed.collection.cards)
	return ed
