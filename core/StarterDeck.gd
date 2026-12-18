class_name StarterDeck
extends RefCounted
## 起手发卡生成器 —— 用户拍板（2026-12-06）：
## 开局三选一「流派」（骷髅/燃料/蜜蜂），选完进地图时，
## 背包（collection）里发 20 张对应流派的卡；牌组（deck）同样发 20 张对应卡。
##
## v0.69 起：三流派发真实卡（data/CardCatalog.gd，照搬 JS cards.js 22 张），
## 不再是占位 id。每流派 = 本流派基础副牌卡 + 特色造物 + 稀有卡。
## 全部卡 id 都来自 CardCatalog，不造新卡、不改数值。
##
## 奖励区分（用户拍板保留）：难度越高稀有卡越少。
## 背包恒 20 张——稀有卡被难度过滤后，用该流派普通基础卡补齐，不减总数。

const STYLES: Array[String] = ["fuel", "skeleton", "bee"]
const DIFFICULTIES: Array[String] = ["normal", "hard", "extreme"]
const STARTER_BAG: int = 20        # 副牌堆进地图发到背包的张数（用户拍板：20）
const RARE_PER_STYLE: int = 2      # 普通难度下每流派背包里的稀有卡数

## 发卡条目：{id: String, rarity: String, count: int}
## rarity: "common" | "rare"。难度降级时过滤 rare：
##   normal 全保留 / hard 保留一半 rare / extreme 不保留 rare。
const RARITY_COMMON := "common"
const RARITY_RARE := "rare"

# style -> {"deck": [条目...], "collection": [条目...]}
var _table: Dictionary = {}

func _init() -> void:
	_register_defaults()

## 真实发卡表：三流派各发 20 张到牌组、20 张到背包。
## 每张 id 都是 CardCatalog 里的真实卡（照搬 JS，不造新卡）。
## 结构：基础副牌卡（燃料/骷髅/蜜蜂）+ 流派特色造物（common）+ 稀有卡（rare，按难度递减）。
## 牌组/背包构成相同，稀有被过滤后用本流派基础副牌卡补齐到恒 20 张。
func _register_defaults() -> void:
	# 燃料流：燃料做献祭基底，配守卫/啃咬/削攻；稀有=雄鹿/野猪。
	register("fuel", "deck", _entries("fuel", ["wolf", "viper", "skunk"], ["stag", "boar"]))
	register("fuel", "collection", _entries("fuel", ["wolf", "viper", "skunk"], ["stag", "boar"]))
	# 骷髅流：骷髅产骨基底，配骨费造物（渡鸦/石傀）；稀有=石傀/渡鸦。
	register("skeleton", "deck", _entries("skeleton", ["rat", "viper"], ["golem", "raven"]))
	register("skeleton", "collection", _entries("skeleton", ["rat", "viper"], ["golem", "raven"]))
	# 蜜蜂流：蜜蜂空袭基底，配飞行/空袭造物；稀有=渡鸦/野猪。
	register("bee", "deck", _entries("bee", ["moth", "viper"], ["raven", "boar"]))
	register("bee", "collection", _entries("bee", ["moth", "viper"], ["raven", "boar"]))

## 生成某流派条目：基础副牌卡 12 张 + 特色造物各 3 张（common）+ 稀有各 1 张（rare）。
## 总数 ≥ 20，由 generate() 截取到 20；稀有被难度过滤后不足的用基础卡补齐。
func _entries(base_card: String, commons: Array, rares: Array) -> Array:
	var out: Array = []
	# 稀有卡排前，确保截取到 20 张时不被切掉（难度过滤仍按 rarity 生效）。
	for id in rares:
		out.append({"id": String(id), "rarity": RARITY_RARE, "count": 1})
	out.append({"id": base_card, "rarity": RARITY_COMMON, "count": 12})
	for id in commons:
		out.append({"id": String(id), "rarity": RARITY_COMMON, "count": 3})
	return out

## 本流派补齐用的基础卡 id（用于稀有卡被难度过滤后补位）。
func _fill_id(style: String) -> String:
	return style  # fuel / skeleton / bee 都是 CardCatalog 真实卡 id

## 注册/覆盖一个流派某池的发卡条目。
func register(style: String, pool: String, entries: Array) -> void:
	if not _table.has(style):
		_table[style] = {"deck": [], "collection": []}
	_table[style][pool] = entries.duplicate(true)

func has_style(style: String) -> bool:
	return _table.has(style)

## 难度对稀有卡的保留系数（奖励区分）。
func _rare_keep(difficulty: String) -> float:
	match difficulty:
		"hard": return 0.5
		"extreme": return 0.0
		_: return 1.0

## 展开条目列表，按难度过滤稀有卡。返回卡 id 数组。
func _expand(entries: Array, difficulty: String) -> Array:
	var out: Array = []
	var keep := _rare_keep(difficulty)
	for e in entries:
		var id := String(e.get("id", ""))
		if id.is_empty():
			continue
		var count := int(e.get("count", 0))
		if count <= 0:
			continue
		var rarity := String(e.get("rarity", RARITY_COMMON))
		if rarity == RARITY_RARE:
			count = int(floor(float(count) * keep))
		for i in range(count):
			out.append(id)
	return out

## 生成起手发卡：返回 {deck: [id...], collection: [id...]}。
## 牌组恰好 20 张；背包恒 20 张（稀有被过滤后用基础卡补齐，仍属同流派）。
## 背包上限仍受 DeckConfig.COLLECTION_CAP 约束。未知流派返回空字典。
func generate(style: String, difficulty: String = "normal", cap_override: int = 0) -> Dictionary:
	if not has_style(style):
		return {}
	if not DIFFICULTIES.has(difficulty):
		difficulty = "normal"
	var deck_ids := _expand(_table[style]["deck"], difficulty)
	var fill_id := _fill_id(style)
	while deck_ids.size() < DeckConfig.DECK_SIZE:
		deck_ids.append(fill_id)
	var deck_part: Array = deck_ids.slice(0, DeckConfig.DECK_SIZE)
	# 背包：先按难度展开稀有卡，截/补到恒 20 张，再受背包硬上限约束。
	var col_ids := _expand(_table[style]["collection"], difficulty)
	if col_ids.size() > STARTER_BAG:
		col_ids = col_ids.slice(0, STARTER_BAG)
	while col_ids.size() < STARTER_BAG:
		col_ids.append(fill_id)
	var effective_cap: int = cap_override if cap_override > 0 else DeckConfig.COLLECTION_CAP
	if col_ids.size() > effective_cap:
		col_ids = col_ids.slice(0, effective_cap)
	return {"deck": deck_part, "collection": col_ids}

## 一键生成 DeckEditor 实例（把 id 列表包成 CardInstance）。
## v0.155：效仿第1章——开局只发一副20张流派牌组，不再发背包备用池
## （原本 deck/collection 构成相同、是重复备份；砍构筑后背包无意义）。
func build_editor(style: String, difficulty: String = "normal", cap_override: int = 0) -> DeckEditor:
	var data := generate(style, difficulty, cap_override)
	var ed := DeckEditor.new()
	if data.is_empty():
		return ed
	# v0.155：开局不发背包备用池；但保留薄囊等赌局对 collection 兼容骨架的容量效果，
	# 使赌局加注内容不失效（背包玩家流程不用，仅作为效果载体保留）。
	if cap_override > 0:
		ed.collection.capacity_override = cap_override
	for id in data.get("deck", []):
		ed.deck.add(CardInstance.new(String(id)))
	return ed
