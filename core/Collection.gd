class_name Collection
extends RefCounted
## 背包 / 收藏池 —— 对应原作第 2 章 Alter Deck 右侧的 inventory。
## 原作收藏池无限；本作按用户拍板封顶 60 张，防存档膨胀。
## 「添加已有的、减少已装备的」中的「已有」即指此池中的卡。
## 机制无关骨架，不写任何具体卡牌内容。

const CAPACITY: int = DeckConfig.COLLECTION_CAP
const DeathCardWear := preload("res://core/DeathCardWear.gd")

var cards: Array[CardInstance] = []
var capacity_override: int = 0   # 黄昏的赌局「薄囊」可压低上限；0=用默认 CAPACITY

func capacity() -> int:
	return capacity_override if capacity_override > 0 else CAPACITY

func size() -> int:
	return cards.size()

func is_full() -> bool:
	return cards.size() >= capacity()

func can_add() -> bool:
	return cards.size() < capacity()

func add(card: CardInstance) -> bool:
	if card == null or not can_add():
		return false
	# v0.110 虚无：携带 void 印记的卡无论以何种方式获得，立即消失、不入背包。
	if DeathCardWear.is_void(card):
		return false
	cards.append(card)
	return true

func remove_at(index: int) -> CardInstance:
	if index < 0 or index >= cards.size():
		return null
	var card: CardInstance = cards[index]
	cards.remove_at(index)
	return card

func remove_by_id(template_id: String) -> CardInstance:
	for i in range(cards.size()):
		if cards[i].template_id == template_id:
			return remove_at(i)
	return null

func has_id(template_id: String) -> bool:
	for card in cards:
		if card.template_id == template_id:
			return true
	return false

func count_id(template_id: String) -> int:
	var n: int = 0
	for card in cards:
		if card.template_id == template_id:
			n += 1
	return n

func clear() -> void:
	cards.clear()

func to_save_records() -> Array:
	var out: Array = []
	for card in cards:
		out.append(card.to_save_record())
	return out

static func from_save_records(records: Array, strict: bool = false) -> Collection:
	var c := Collection.new()
	for rec in records:
		var card: CardInstance = CardInstance.from_save_record(rec)
		if card == null:
			continue
		if strict and c.cards.size() >= CAPACITY:
			continue
		c.cards.append(card)
	return c
