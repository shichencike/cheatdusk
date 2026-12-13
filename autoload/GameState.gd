extends Node
## 全局流程状态 —— 接替 JS 版 src/core/game.js 的流程/断章部分。
## 只保留骨架契约：当前章节、断章开关、局面重置。具体战斗逻辑放 core/。

const UNLOCKED_CHAPTERS: int = 1  # 铁律：只解锁第 1 章，其余断链

var player_name: String = ""
var difficulty: String = ""
var side_deck: String = ""         # 开局流派（fuel/skeleton/bee），决定起手发卡，非战斗副牌堆
var run_mode: String = ""          # "new" / "legacy"
var chapter_index: int = 0
## v0.109 本局剩余蜡烛（跨战斗持久）：每场战败熄一烛，全熄＝本局 game over（触发死亡铭刻）。
## 由 begin_run 按难度/加注初始化，随存档往返；-1 表示尚未初始化（读旧档时按默认补）。
var run_candles: int = -1

## 地图级天气（本作原创机制，源自 JS 版 7 天气）：进每张地图前摇一次，
## 本图所有战斗（含普通战与首领战）共用同一种天气；读档沿用不换天。
## 空字典表示尚未摇（教学战在地图之前，此时为空）；由 roll_map_weather 填充。
var map_weather: Dictionary = {}

## v0.124 消耗品背包（跨战斗持久）——只放"用一次就没了"的物件道具
## （存钱罐/剪刀/沙漏/搜牌镜；锤子是常驻工具，不进此背包）。
## 背包客节点"三选一→打印图纸→焚炉"入手；每场战斗据此装配，用完从本局永久扣除。
## 与卡牌背包(DeckEditor.collection)是两个独立系统：这里存道具 id，那里存 CardInstance。
var run_items: Array = []

## v0.127 本局筹码（跨战斗持久）——原作「过量伤害=牙齿砝码」的结晶，本作改称筹码、
## 形制借鉴赌场筹码。每场战斗胜利时把打上天平的溢出伤害量结晶为筹码，累计到本局；
## 商人节点（赌场柜台）处花筹码买道具/卡牌。战败不入账；新开一局从 0 开始。
## 与 run_items（道具背包）、蜡烛（命）是三条独立资源线。随存档往返。
var run_chips: int = 0

# 当前局面的牌组与背包（单一牌组20 + 背包60）。begin_run 时按流派生成。
var deck_editor: DeckEditor = null
var _starter: StarterDeck = StarterDeck.new()

# 运行时印记注册表：启动时注册 SigilCatalog 的 45 条，供引雷池/魔法阵/事件显示名。
var sigil_registry: SigilRegistry = SigilRegistry.new()

# 黄昏的赌局：本局加注（勾选的条款与聚合效果）。叠加在难度三档之上的独立轴。
var wager: WagerRun = WagerRun.new()

# 新游戏流程中转：NewGameScreen 收集参数 → 赌局界面 → 确认后才 begin_run。
# 这样赌局效果（背包上限/发卡）能在生成牌组前生效。
var pending_name: String = ""
var pending_difficulty: String = "normal"
var pending_side: String = "fuel"

## 查询本局某加注效果；未加注返回默认值。各系统统一走这里。
func effect(key: String, default_value: Variant) -> Variant:
	return wager.get_effect(key, default_value)

## 设置本局加注（由 WagerScreen 确认时调用）。
func set_wager(w: WagerRun) -> void:
	wager = w if w != null else WagerRun.new()

func _ready() -> void:
	SigilCatalog.register_to(sigil_registry)
	SigilEffects.install(sigil_registry)
	Battle.configure_registry(sigil_registry)
	reset_run()

func reset_run() -> void:
	player_name = ""
	difficulty = ""
	side_deck = ""
	run_mode = ""
	chapter_index = 0
	map_weather = {}
	run_items = []
	run_chips = 0
	deck_editor = null
	run_candles = -1
	wager = WagerRun.new()

## 开始一局（新游戏/教学战共用）。记录玩家选择并按流派生成起手牌组。
## side: 开局流派；它决定发什么卡，不再是战斗里抽牌的副牌堆。
func begin_run(mode: String, name: String, diff: String, side: String) -> void:
	run_mode = mode
	player_name = name
	difficulty = diff
	side_deck = side
	chapter_index = 0
	run_items = []   # v0.124 每局消耗品背包从空开始，靠背包客节点获取
	run_chips = 0    # v0.127 每局筹码从 0 开始，靠战斗溢出伤害结晶
	# v0.109 本局蜡烛初值：普通 2 支，「独烛」加注压到 1 支（GameState.effect 读加注）。
	run_candles = maxi(1, int(wager.get_effect("candles", 2)))
	# 按流派+难度生成起手牌组（奖励区分：难度越高稀有卡越少）
	# 黄昏的赌局：加注效果在发卡前生效（薄囊压背包上限等）。
	var bag_cap := int(wager.get_effect("collection_cap", 0))
	if _starter.has_style(side):
		deck_editor = _starter.build_editor(side, diff, bag_cap)
	else:
		deck_editor = DeckEditor.new()
		if bag_cap > 0:
			deck_editor.collection.capacity_override = bag_cap
	# v0.95 黄昏赌局「灾祸」：加注后把一张灾祸塞进起手牌组。
	# 牌组恒 20 张，故替换掉一张流派基础卡（灾祸取代它），不破坏原作牌组容量铁律。
	if int(wager.get_effect("calamity_starter", 0)) > 0 and deck_editor != null:
		if deck_editor.deck.is_full() and deck_editor.deck.size() > 0:
			deck_editor.deck.remove_at(deck_editor.deck.size() - 1)
		deck_editor.deck.add(CardInstance.new("calamity"))
	var l := get_node_or_null("/root/Logger")
	if l != null:
		l.call("write", "info", "game", "开局: mode=%s name=%s diff=%s side=%s deck=%d bag=%d" % [
			mode, name, diff, side, deck_editor.deck.size(), deck_editor.collection.size()])

## 当前局面牌组的分层存档记录（未变更牌只存 id）。供写档调用。
func deck_save_data() -> Dictionary:
	if deck_editor == null:
		return {"deck": [], "collection": []}
	return deck_editor.to_save()

func card_count() -> int:
	return deck_editor.deck.size() if deck_editor != null else 0

func can_advance() -> bool:
	## 是否允许进入下一章。骨架阶段恒为 false（只解锁第 1 章）。
	return chapter_index + 1 < UNLOCKED_CHAPTERS

func enter_chapter(index: int) -> bool:
	if index < 0 or index >= UNLOCKED_CHAPTERS:
		return false
	chapter_index = index
	EventBus.chapter_entered.emit(index)
	return true

## 进地图前摇一次本图天气；已有（读档/重进）则沿用，不重复摇。
## 教学战不调用本方法，保持独立的每场随机语义。
func roll_map_weather() -> Dictionary:
	if map_weather.is_empty():
		map_weather = WeatherCatalog.roll()
	return map_weather

func map_weather_id() -> String:
	return String(map_weather.get("id", "clear"))

## v0.109 当前蜡烛数（兼容旧档：-1 时按加注默认补 2/1）。
func current_candles() -> int:
	if run_candles < 0:
		return maxi(1, int(wager.get_effect("candles", 2)))
	return run_candles

## v0.109 战败熄一烛；返回剩余（最低 0）。返回 0 即本局 game over。
func lose_candle() -> int:
	run_candles = maxi(0, current_candles() - 1)
	return run_candles

# ---------- v0.124 消耗品背包（跨战斗持久） ----------
##  backpack 只收"用一次就没"的物件道具；锤子是常驻工具，拒绝入包。
func is_consumable_item(id: String) -> bool:
	return ItemCatalog.has(id) and String(ItemCatalog.by_id(id).get("usage", "")) == "once"

## 入手一件消耗品（背包客节点焚炉后调用）。返回是否新入手；常驻工具/未知 id 拒绝。
func grant_item(id: String) -> bool:
	if not is_consumable_item(id) or run_items.has(id):
		return false
	run_items.append(String(id))
	return true

func has_item(id: String) -> bool:
	return run_items.has(id)

func item_ids() -> Array:
	return run_items.duplicate()

## 战斗结束按 Battle 的实际使用账本扣减：用到的消耗品从持久背包永久移除。
## used: Array[String]（本场用掉的消耗品 id）。返回真正被移除的 id 列表。
func consume_items(used: Array) -> Array:
	var removed: Array = []
	for id in used:
		var sid := String(id)
		if run_items.has(sid):
			run_items.erase(sid)
			removed.append(sid)
	return removed

func items_save_data() -> Array:
	return run_items.duplicate()

func restore_items(data: Variant) -> void:
	if typeof(data) != TYPE_ARRAY:
		return
	run_items = []
	for v in (data as Array):
		var sid := String(v)
		if is_consumable_item(sid) and not run_items.has(sid):
			run_items.append(sid)

# ---------- v0.127 筹码（战斗溢出伤害结晶，商人处消费） ----------
func chips() -> int:
	return maxi(0, run_chips)

## 战斗胜利入账溢出伤害结晶。amount 为本次推上天平的溢出伤害量（>0 才入账）。
func add_chips(amount: int) -> int:
	run_chips = maxi(0, run_chips + maxi(0, amount))
	return run_chips

## 花筹码。余额不足则整笔拒绝、返回 false（不做部分扣减）。
func spend_chips(cost: int) -> bool:
	var c := maxi(0, cost)
	if run_chips < c:
		return false
	run_chips -= c
	return true

func return_to_menu() -> void:
	## 通关/退出统一回主菜单，并清空局面。
	reset_run()
	EventBus.returned_to_menu.emit()
