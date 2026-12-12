class_name Deck
extends RefCounted
## 单一牌组 —— 推翻原「主牌堆+副牌堆」双堆设计，对齐用户拍板与原作第 2 章：
## 只有一副牌组，固定 20 张；无副牌堆、无侧牌堆。
## 机制无关骨架：只管容量约束与卡牌实例存取，不写任何具体卡牌内容。
## 卡牌实例用 CardInstance，复用其分层存档（未变更只存 id）。

const CAPACITY: int = DeckConfig.DECK_SIZE
const DeathCardWear := preload("res://core/DeathCardWear.gd")

var cards: Array[CardInstance] = []

func capacity() -> int:
	return CAPACITY

func size() -> int:
	return cards.size()

func is_full() -> bool:
	return cards.size() >= CAPACITY

func can_add() -> bool:
	return cards.size() < CAPACITY

func add(card: CardInstance) -> bool:
	if card == null or not can_add():
		return false
	# v0.110 虚无：携带 void 印记的卡无论以何种方式获得，立即消失、不入牌组。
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

func contains_id(template_id: String) -> bool:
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

## 分层存档：每张牌只存 id 或 id+变更字段（CardInstance 负责）
func to_save_records() -> Array:
	var out: Array = []
	for card in cards:
		out.append(card.to_save_record())
	return out

## 读档绕过容量校验（信任存档）；容量异常由上层校验环节处理。
static func from_save_records(records: Array, strict: bool = false) -> Deck:
	var d := Deck.new()
	for rec in records:
		var card: CardInstance = CardInstance.from_save_record(rec)
		if card == null:
			continue
		if strict and d.cards.size() >= CAPACITY:
			continue
		d.cards.append(card)
	return d
