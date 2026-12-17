extends Node
## 全局流程状态 —— 接替 JS 版 src/core/game.js 的流程/断章部分。
## 只保留骨架契约：当前章节、断章开关、局面重置。具体战斗逻辑放 core/。

const UNLOCKED_CHAPTERS: int = 2  # v0.137：解锁第二章（死亡骑士·密林）；第三章起仍断链

var player_name: String = ""
var difficulty: String = ""
var side_deck: String = ""         # 开局流派（fuel/skeleton/bee），决定起手发卡，非战斗副牌堆
var run_mode: String = ""          # "new" / "legacy"
var chapter_index: int = 0
## v0.150 防 SL：本局种子。开局摇一次即固化进存档，全程不再摇；
## 每张图的布局 seed 由「本种子 + 章节号」确定性派生（见 MapGraph.derived_chapter_seed）。
## 读档恢复本种子 → 任何时刻重进/翻章都算出同一张图，堵死 SL 刷地图。
## 0 = 尚未播种（旧档/教学战直接进图时按历史固定布局回退）。
var run_seed: int = 0
## v0.109 本局剩余蜡烛（跨战斗持久）：每场战败熄一烛，全熄＝本局 game over（触发死亡铭刻）。
## 由 begin_run 按难度/加注初始化，随存档往返；-1 表示尚未初始化（读旧档时按默认补）。
var run_candles: int = -1
## v0.129 虚妄蜡烛（极限难度专属补偿）：不占背包格的额外容错，3 点耐久，
## 每次战败先由它挡下一次熄烛（本次判负但真烛不灭）；首领战开场清空、打赢回满。
var illusion_candles: int = 0
const ILLUSION_MAX: int = 3

## 地图级天气（本作原创机制，源自 JS 版 7 天气）：进每张地图前摇一次，
## 本图所有战斗（含普通战与首领战）共用同一种天气；读档沿用不换天。
## 空字典表示尚未摇（教学战在地图之前，此时为空）；由 roll_map_weather 填充。
var map_weather: Dictionary = {}

## v0.124 消耗品背包（跨战斗持久）——只放"用一次就没了"的物件道具
## （存钱罐/剪刀/沙漏/搜牌镜；锤子是常驻工具，不进此背包）。
## 背包客节点"三选一→打印图纸→焚炉"入手；每场战斗据此装配，用完从本局永久扣除。
## 与卡牌背包(DeckEditor.collection)是两个独立系统：这里存道具 id，那里存 CardInstance。
var run_items: Array = []

## v0.142 T5 lock-and-key 支线：本局从「陷阱/捕兽节点」获得的毛皮凭证（章节级携带物），
## 拿到后可在后续「毛皮商人」节点换一张强力卡。与原作「捕兽人毛皮→商人」同构。
## 与 run_items(消耗品)、run_chips(筹码) 是独立资源线；随存档往返。
var run_fur_tokens: int = 0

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

## v0.131 历史遗留修复：Battle 的静态 _fallback_registry 曾经强引用本 autoload 持有的
## SigilRegistry。引擎退出时静态脚本变量与 autoload 成员的释放顺序冲突，4.7.2 上会
## 在 quit() 之后触发 libc 堆损坏（malloc_consolidate/corrupted size vs prev_size），
## 让 headless 测试即使全部断言通过也以 SIGABRT(134) 退出。退出前解引用即可。
func _exit_tree() -> void:
	Battle.configure_registry(null)

func reset_run() -> void:
	player_name = ""
	difficulty = ""
	side_deck = ""
	run_mode = ""
	chapter_index = 0
	run_seed = 0
	map_weather = {}
	run_items = []
	run_chips = 0
	run_fur_tokens = 0
	deck_editor = null
	run_candles = -1
	illusion_candles = 0
	wager = WagerRun.new()

## v0.150 摇一局种子：时间戳微秒 + 随机数混合，保证每局不同且非零。
## 只在 begin_run 播种；读档时 StartScreen/MapScreen 会用存档里的 seed 覆盖。
func new_run_seed() -> int:
	var t := Time.get_unix_time_from_system()
	var s: int = int(t * 1000003.0) ^ int(randi()) ^ int(Time.get_ticks_usec())
	s = absi(s) % 2147483647  # 收进正 int 区间，避开溢出
	if s <= 0:
		s = 1
	return s

## 开始一局（新游戏/教学战共用）。记录玩家选择并按流派生成起手牌组。
## side: 开局流派；它决定发什么卡，不再是战斗里抽牌的副牌堆。
func begin_run(mode: String, name: String, diff: String, side: String) -> void:
	run_mode = mode
	player_name = name
	difficulty = diff
	side_deck = side
	chapter_index = 0
	run_seed = new_run_seed()
	run_items = []   # v0.124 每局消耗品背包从空开始，靠背包客节点获取
	run_chips = 0    # v0.127 每局筹码从 0 开始，靠战斗溢出伤害结晶
	run_fur_tokens = 0  # v0.142 lock-key 支线：毛皮凭证从 0 开始
	# v0.109 本局蜡烛初值：普通/困难 2 支，「独烛」加注压到 1 支。
	# v0.129 极限难度：真烛锁死 1 根（设计文档 8.10），无法点亮第二根。
	run_candles = maxi(1, int(wager.get_effect("candles", 2)))
	if diff == "extreme":
		run_candles = 1
	# v0.129 虚妄蜡烛：极限难度开局赠送 3 点耐久（额外容错，不占背包）。
	illusion_candles = ILLUSION_MAX if diff == "extreme" else 0
	# 按流派+难度生成起手牌组（奖励区分：难度越高稀有卡越少）
	# 黄昏的赌局：加注效果在发卡前生效（薄囊压背包上限等）。
	var bag_cap := int(wager.get_effect("collection_cap", 0))
	if _starter.has_style(side):
		deck_editor = _starter.build_editor(side, diff, bag_cap)
	else:
		deck_editor = DeckEditor.new()
		if bag_cap > 0:
			deck_editor.collection.capacity_override = bag_cap
	# v0.95 黄昏赌局「灾祸」+ v0.129「诅咒起手」：加注后把灾祸塞进起手牌组。
	# 牌组恒 20 张，故替换掉一张流派基础卡（灾祸取代它），不破坏原作牌组容量铁律。
	# 两个条款都勾则各替换一张（两张灾祸）；只从末尾替换基础卡，不碰稀有/王牌。
	var curses := int(wager.get_effect("calamity_starter", 0)) + int(wager.get_effect("cursed_starter", 0))
	for _c in range(mini(curses, 3)):
		if deck_editor == null:
			break
		# 从牌头移除一张基础卡；不从尾部移除，否则会把上一轮刚塞入的灾祸又抠掉（两张条款叠加只剩一张）。
		if deck_editor.deck.size() > 0:
			deck_editor.deck.remove_at(0)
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
## v0.129 虚妄蜡烛：若还有耐久，本次战败由它挡下——真烛不灭、耐久 -1。
func lose_candle() -> int:
	if illusion_candles > 0:
		illusion_candles -= 1
		return current_candles()   # 真烛不变 → 通常 >0，回地图可继续
	run_candles = maxi(0, current_candles() - 1)
	return run_candles

## 首领战开场：虚妄蜡烛无论剩多少耐久全部熄灭（清空）。
func clear_illusion_for_boss() -> void:
	illusion_candles = 0

## 打赢首领战后：虚妄蜡烛回满（供极限难度后续"/下局"叙事，本作第一章此处即通关）。
func restore_illusion() -> void:
	if difficulty == "extreme":
		illusion_candles = ILLUSION_MAX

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

## v0.142 T5 lock-key：毛皮凭证的存取（随存档往返）。
func add_fur_token(amount: int = 1) -> int:
	run_fur_tokens = maxi(0, run_fur_tokens + maxi(0, amount))
	return run_fur_tokens

func spend_fur_token() -> bool:
	if run_fur_tokens <= 0:
		return false
	run_fur_tokens -= 1
	return true

func fur_tokens() -> int:
	return maxi(0, run_fur_tokens)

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
