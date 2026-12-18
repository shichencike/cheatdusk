class_name NodeEvents
extends RefCounted
## 地图非战斗节点的结算核心 —— 照搬 JS src/core/game.js 的四个节点方法，
## 数值用 JS 分支已验证的草案（蒸汽炸率 0/22.5/45/67.5、引雷 0/25/50/75、
## 上限 4 次、转移上限 2），不自己造数值。
##
## 只操作 DeckEditor 持有的牌组/背包 CardInstance 与 SigilSet；不含 UI、不含战斗。
## rng 注入以便确定性测试；难度炸率加成按设计文档 8.10（普通基准/困难小幅/极限中等）。

const LIGHTNING_DEATH_CHANCE: Array[float] = [0.0, 0.25, 0.5, 0.75]
const LIGHTNING_MAX: int = 4
const MAGIC_TRANSFER_MAX: int = 2
# 蒸汽水房爆炸概率（第 1 次索引 0 = 安全；之后 22.5/45/67.5）。
const STEAM_BOOM_CHANCE: Array[float] = [0.0, 0.225, 0.45, 0.675]
# 难度对炸率的小幅/中等加成（设计文档 8.10 只给了方向，无具体数；草案值可调）。
const DIFFICULTY_BOOM_BONUS: Dictionary = {"normal": 0.0, "hard": 0.05, "extreme": 0.1}

var _editor: DeckEditor
var _registry: SigilRegistry
var _enhancer: SigilEnhancer
var _rng: Callable = Callable()
var _logger: Node = null

## v0.107 诸神黄昏轮回账本：逐条记下每次"造物赴死→焚尽→灰烬重生新卡"的不可逆循环。
## 与原作四冥刻者"专属工具+动作+不可逆转化+感官签名"结构致敬，本作原创，非原作设定。
var cremation_ledger: Array = []

func _init(editor: DeckEditor, registry: SigilRegistry, rng: Callable = Callable(), logger: Node = null) -> void:
	_editor = editor
	_registry = registry
	_enhancer = SigilEnhancer.new(registry, logger)
	_rng = rng
	_logger = logger

func _roll() -> float:
	if _rng.is_valid():
		return clampf(float(_rng.call()), 0.0, 0.9999999)
	return randf()

## 卡牌显示名：占位 id 按流派中文名展示（不造专名，仅把已有流派名用于 UI）。
func card_display_name(card: CardInstance) -> String:
	var tid := card.template_id if card != null else ""
	if tid.contains("fuel"):
		return "燃料造物" + ("（王牌）" if tid.contains("rare") else "")
	if tid.contains("skeleton"):
		return "骷髅造物" + ("（王牌）" if tid.contains("rare") else "")
	if tid.contains("bee"):
		return "蜜蜂造物" + ("（王牌）" if tid.contains("rare") else "")
	# 兜底：查真实卡模板中文名（wolf/raven/... 等），避免结果文字漏出英文 id。
	if tid != "":
		var tpl := CardCatalog.by_id(tid)
		if not tpl.is_empty():
			return String(tpl.get("name", tid))
		return tid
	return "无名牌"

## 从牌组(pool="deck")或背包(pool="collection")取第 index 张。
func _get_card(pool: String, index: int) -> CardInstance:
	var arr: Array = _editor.deck.cards if pool == "deck" else _editor.collection.cards
	if index < 0 or index >= arr.size():
		return null
	return arr[index] as CardInstance

## 永久移除一张牌（爆炸/灰飞烟灭/献祭供体）。返回是否真的移除。
func _remove_card(pool: String, index: int) -> bool:
	if pool == "deck":
		return _editor.deck.remove_at(index) != null
	return _editor.collection.remove_at(index) != null

## 蒸汽水房：随机 +1 攻 或 +2 血；首次安全，第 2 次起按概率炸掉整张牌。
## v0.112：强化方向不再由玩家自选，改为系统每次随机二选一（用户拍板"每次加的时候随机")。
## choice: "random"(游戏默认, 内部掷骰) | "attack" | "health"(显式, 供确定性测试)。
## 方向掷骰与爆炸掷骰分开：仅 random 分支多消耗一次 _roll，显式 choice 的 rng 序列不变。
func steam_soak(pool: String, index: int, choice: String = "random", difficulty: String = "normal", risk_bonus: float = 0.0) -> Dictionary:
	var card := _get_card(pool, index)
	if card == null:
		return {"ok": false, "reason": "没有这张牌"}
	# v0.113 死亡牌/首领牌不可浸泡：灵魂已死，不能再承受蒸汽强化（逻辑层兜底，UI 已过滤）
	if not String(card.boss).is_empty():
		return {"ok": false, "reason": "首领牌/死亡牌不可浸泡强化"}
	var soak := card.soak_count
	card.soak_count = soak + 1
	# v0.112 随机方向：0.5 概率 +1 攻 / +2 血
	var resolved := choice
	if choice == "random":
		resolved = "attack" if _roll() < 0.5 else "health"
	if resolved == "health":
		card.health += 2
	else:
		card.attack += 1
	# 第 1 次安全；之后查表 + 难度加成
	var base := 0.0
	if soak > 0:
		var ti := mini(soak, STEAM_BOOM_CHANCE.size() - 1)
		base = STEAM_BOOM_CHANCE[ti]
	var bonus := float(DIFFICULTY_BOOM_BONUS.get(difficulty, 0.0)) + risk_bonus
	var chance := clampf(base + bonus, 0.0, 1.0) if soak > 0 else 0.0
	var boom := soak > 0 and _roll() < chance
	var destroyed := false
	if boom:
		destroyed = _remove_card(pool, index)
	_log("info", "蒸汽水房：%s 第 %d 次 soak=%s 炸率=%.3f 爆炸=%s" % [
		card_display_name(card), soak + 1, resolved, chance, str(boom)])
	return {
		"ok": true, "choice": resolved, "boom": boom, "destroyed": destroyed,
		"soak_count": soak + 1, "chance": chance, "card_name": card_display_name(card),
		"attack": card.attack, "health": card.health,
	}

## 引雷针：看概率不看生命；第 n 次（0 起）按 LIGHTNING_DEATH_CHANCE 判灰飞烟灭，
## 扛过去从引雷池随机得一个印记（难度不影响）。
func lightning_strike(pool: String, index: int) -> Dictionary:
	var card := _get_card(pool, index)
	if card == null:
		return {"ok": false, "reason": "没有这张牌"}
	# v0.113 死亡牌/首领牌不可引雷承受印记：灵魂已死，承受不起印记（逻辑层兜底，UI 已过滤）
	if not String(card.boss).is_empty():
		return {"ok": false, "reason": "首领牌/死亡牌不可引雷承受印记"}
	var n := card.lightning_count
	if n >= LIGHTNING_MAX:
		return {"ok": false, "reason": "已达 4 次上限"}
	card.lightning_count = n + 1
	var chance := LIGHTNING_DEATH_CHANCE[n]
	var destroyed := _roll() < chance
	var sigil := ""
	var sigil_name := ""
	if destroyed:
		_remove_card(pool, index)
	else:
		sigil = _enhancer.lightning(card.sigils, _rng)
		if sigil != "":
			sigil_name = SigilCatalog.display_name(_registry, sigil)
	_log("info", "引雷针：第 %d 次 灰飞烟灭率=%.2f 结果=%s 印记=%s" % [
		n + 1, chance, ("毁灭" if destroyed else "扛住"), sigil_name])
	return {
		"ok": true, "destroyed": destroyed, "sigil": sigil, "sigil_name": sigil_name,
		"times": n + 1, "chance": chance,
		"next_chance": LIGHTNING_DEATH_CHANCE[n + 1] if n + 1 < LIGHTNING_MAX else -1.0,
		"card_name": card_display_name(card),
	}

## 魔法阵：献祭供体（永久离组），把它全部印记刻到受体；受体最多接受 2 次转移。
func magic_transfer(donor_pool: String, donor_index: int, receiver_pool: String, receiver_index: int) -> Dictionary:
	if donor_pool == receiver_pool and donor_index == receiver_index:
		return {"ok": false, "reason": "供体和受体不能是同一张"}
	var donor := _get_card(donor_pool, donor_index)
	var receiver := _get_card(receiver_pool, receiver_index)
	if donor == null or receiver == null:
		return {"ok": false, "reason": "牌不存在"}
	# v0.95 首领牌豁免：首领既不能被献祭当供体，也无法承接转移来的印记。
	if not String(donor.boss).is_empty():
		return {"ok": false, "reason": "首领牌不可作为供体转移印记"}
	if not String(receiver.boss).is_empty():
		return {"ok": false, "reason": "首领牌无法承接印记"}
	if donor.sigils.count() == 0:
		return {"ok": false, "reason": "供体没有可转移的印记"}
	if not _enhancer.transfer(donor.sigils, receiver.sigils):
		return {"ok": false, "reason": "受体已达 2 次转移上限"}
	var moved := donor.sigils.all()
	var moved_names: Array = []
	for id in moved:
		moved_names.append(SigilCatalog.display_name(_registry, String(id)))
	receiver.transfer_count = receiver.sigils.transfer_count()
	var donor_name := card_display_name(donor)
	_remove_card(donor_pool, donor_index)
	# v0.110 虚无：若转移的印记里含"虚无"，受体立即化为虚无、移出牌组/背包。
	# 规则："无论以哪种方式获得携带该印记的卡牌，立即消失、移出牌组"。
	var receiver_vanished := false
	if moved.has("void"):
		var dcards := _editor.deck.cards
		var ccards := _editor.collection.cards
		for i in range(dcards.size()):
			if dcards[i] == receiver:
				dcards.remove_at(i)
				receiver_vanished = true
				break
		if not receiver_vanished:
			for i in range(ccards.size()):
				if ccards[i] == receiver:
					ccards.remove_at(i)
					receiver_vanished = true
					break
	_log("info", "魔法阵：供体 %s 献祭，转移印记 %s 给受体 %s%s" % [
		donor_name, str(moved_names), card_display_name(receiver),
		"（受体带虚无印记，立即化为虚无消失）" if receiver_vanished else ""])
	return {
		"ok": true, "moved": moved, "moved_names": moved_names,
		"donor_name": donor_name, "receiver_name": card_display_name(receiver),
		"receiver_transfer_count": receiver.transfer_count,
	}

## 商人/事件：照搬 JS resolveEventNode 的对话池，随机给牌（Godot 无蜡烛系统，统一给牌）。
## side: 开局流派，决定奖励卡 id。返回 {ok, text, granted_id, granted_name}。给牌进背包（满则不给）。
func resolve_event(node_type: String, side: String = "") -> Dictionary:
	var merchant_lines := [
		"一个戴兜帽的商人摊开手：\"皮毛、卡牌，或者一点点运气——你挑。\" 他塞给你一张牌，没要钱。",
		"\"货不多，但都是好东西。\" 商人从斗篷里摸出一张牌推到你面前。",
	]
	var event_lines := [
		"路边竖着一块褪色的木牌，上面刻着半句预言。你看不懂，但手里的牌好像变重了。",
		"林间传来窸窣声。你摸到一张不知谁留下的卡牌，转身时身后已空无一人。",
	]
	var pool: Array = merchant_lines if node_type == "merchant" else event_lines
	var text := String(pool[int(_roll() * float(pool.size()))])
	var granted_id := ""
	var granted_name := ""
	if _editor != null and _editor.deck.can_add():
		# 奖励用开局流派对应的王牌（不造新卡 id，只把已有流派卡作为奖励）
		# v0.155：直接进牌组（效仿第1章），不走背包、不需玩家装填。
		var reward_id := _pick_reward_id(side)
		var card := CardInstance.new(reward_id)
		if _editor.grant_card(card):
			granted_id = reward_id
			granted_name = card_display_name(card)
			text += "（获得卡牌：%s，已加入牌组）" % granted_name
	_log("info", "节点事件 %s：%s" % [node_type, text])
	return {"ok": true, "text": text, "granted_id": granted_id, "granted_name": granted_name}

## v0.107 诸神黄昏·焚尽重生（造卡）——一次微型诸神黄昏：赴死→焚尽→重生。
## 内核是"毁灭即重生"的循环（rök=命运），不是"铭刻手艺"；函数名 cremate_inscribe 保留兼容。
##  irreversible：供体造物被永久烧尽（从牌组/背包真移除），灰烬中铸出新卡。
## 供体优先取自背包，其次牌组；都不存在供体时返回 ok=false，UI 走保底不锁死流程。
## side 决定铸出的新卡流派（王牌 reward id），与 resolve_event 的奖励池一致，不造新数值。
func cremate_inscribe(donor_pool: String, donor_index: int, side: String = "") -> Dictionary:
	var donor := _get_card(donor_pool, donor_index)
	if donor == null:
		return {"ok": false, "reason": "没有可投入焚炉的造物"}
	# 首领牌不可作供体（与魔法阵一致，保护剧情牌）
	if not String(donor.boss).is_empty():
		return {"ok": false, "reason": "首领牌不可投入焚炉"}
	var donor_name := card_display_name(donor)
	var donor_id := donor.template_id
	# 永久烧尽供体
	_remove_card(donor_pool, donor_index)
	# 灰烬中铸出新卡：王牌 reward id，与原给牌逻辑同池
	var new_id := _pick_reward_id(side)
	var new_card := CardInstance.new(new_id)
	var new_name := card_display_name(new_card)
	var granted := _editor.grant_card(new_card)  # v0.155：重生新卡直接进牌组
	# 账本：不可逆转化的证据
	var record := {
		"seq": cremation_ledger.size() + 1,
		"donor_name": donor_name, "donor_id": donor_id,
		"result_name": new_name, "result_id": new_id,
		"granted": granted,
	}
	cremation_ledger.append(record)
	_log("info", "诸神黄昏·焚尽重生：%s 走到终局化灰，灰烬里重生 %s（第 %d 次轮回）" % [
		donor_name, new_name, int(record["seq"])])
	return {
		"ok": true, "donor_name": donor_name, "donor_id": donor_id,
		"result_name": new_name, "result_id": new_id, "granted": granted,
		"seq": int(record["seq"]), "ledger_count": cremation_ledger.size(),
	}

## 是否具备焚尽重生条件（牌组/背包有非首领供体，且牌组能接住重生新卡）。
## v0.155：新卡直接进牌组，故改看牌组容量（上限已抬到 DECK_CAP，正常恒可）。
func can_cremate() -> bool:
	if _editor == null or not _editor.deck.can_add():
		return false
	for pool in ["collection", "deck"]:
		var arr: Array = (_editor.collection.cards if pool == "collection" else _editor.deck.cards)
		for card in arr:
			if String((card as CardInstance).boss).is_empty():
				return true
	return false

## v0.124 背包客补给：图纸经焚炉实体化后入手一件消耗品。
## items_api 为 GameState 节点（调用 grant_item），注入以便 headless 单测；
## 不重复授予（背包已有则 granted=false，UI 走保底提示）。账本记录取证。
var blueprint_ledger: Array = []

## v0.127 商人（赌场柜台）交易账本：逐条记下每次「花筹码→入手道具/卡」。
## 价格/余额/授予结果都留痕，供取证与 UI 结算文案使用。
var shop_ledger: Array = []

func grant_blueprint_item(item_id: String, items_api: Node = null) -> Dictionary:
	var def := ItemCatalog.by_id(item_id)
	if def.is_empty():
		return {"ok": false, "reason": "未知道具图纸"}
	var target := items_api
	if target == null:
		target = Engine.get_main_loop().root.get_node_or_null("GameState")
	var granted := false
	if target != null and target.has_method("grant_item"):
		granted = bool(target.call("grant_item", item_id))
	# 账本：不可重复解读为"打印次数 = 入手次数"，仅记仪式尝试与结果。
	var record := {
		"seq": blueprint_ledger.size() + 1,
		"item_id": item_id, "item_name": String(def.get("name", item_id)),
		"granted": granted,
	}
	blueprint_ledger.append(record)
	_log("info", "全息打印·焚炉实体化：图纸【%s】%s（第 %d 次）" % [
		String(record["item_name"]), "已入手" if granted else "背包已持有或未授予", int(record["seq"])])
	return {
		"ok": granted, "item_id": item_id, "item_name": String(def.get("name", item_id)),
		"icon": String(def.get("icon", "")), "color": String(def.get("color", "")),
		"desc": String(def.get("desc", "")), "seq": int(record["seq"]),
		"reason": "" if granted else "背包里已有这件，或未能入手",
	}

func _pick_reward_id(side: String) -> String:
	# v0.129 薄赏：奖励降档——王牌换成流派普通造物（纹 fire/焚炉铸卡/事件奖励同走此口）。
	if int(_run_effect("reward_tier_down", 0)) > 0:
		return _downgrade_ace(side)
	match side:
		"fuel": return "fuel_rare"
		"skeleton": return "skeleton_rare"
		"bee": return "bee_rare"
		_: return "skeleton_rare"

## 从 autoload GameState 读加注效果（供铸卡/事件等无显式 api 注入的路径）；缺省回退默认值。
func _run_effect(key: String, default_value: Variant) -> Variant:
	var ml := Engine.get_main_loop()
	var gs: Node = null
	if ml != null:
		gs = (ml as SceneTree).root.get_node_or_null("GameState")
	if gs != null and gs.has_method("effect"):
		return gs.call("effect", key, default_value)
	return default_value

func _log(level: String, message: String) -> void:
	if _logger != null:
		_logger.call("write", level, "map", message)

# ---------- v0.127 商人 · 赌场柜台（筹码买道具/卡） ----------
## 货架定价表：道具区 = 4 件消耗品（3~5 筹码，锤子常驻不卖）；
## 卡牌区 = 流派王牌 + 3 张稀有卡（7~10 筹码）。价格是"信息"不是教学（见去说教原则）。
const SHOP_ITEM_PRICES: Dictionary = {"bank": 3, "scissors": 4, "hourglass": 5, "mirror": 4}
const SHOP_CARD_POOL: Array[String] = ["raven", "stag", "boar", "golem"]
const SHOP_CARD_PRICES: Dictionary = {"raven": 7, "stag": 8, "boar": 9, "golem": 10}
## v0.128 贪婪商人：每次交易先收 2 筹码进门费；连进门费都掏不出 → 被赶出柜台。
const SHOP_ENTRY_FEE: int = 2
const SHOP_ITEM_SLOTS: int = 2

## 生成货架：道具区（未持有的消耗品）+ 卡牌区（王牌 1 + 稀有 3），
## 每项带 price/affordable/owned。chips_api 为 GameState（读 chips），可空（默认 0）。
## side 决定王牌 id。用 _rng 洗卡池顺序以便确定性测试。
func shop_offers(side: String = "", chips_api: Node = null) -> Array:
	var balance := 0
	if chips_api != null and chips_api.has_method("chips"):
		balance = int(chips_api.call("chips"))
	# v0.129 重税道：货价按加注比例上调（进门费不跟着涨），写进 offer.price 供展示与结算共用。
	var markup := _shop_markup(chips_api)
	var offers: Array = []
	# 道具区：从 4 件消耗品里随机抽 2 件（v0.128：不再全摆，两个随机）
	var item_pool: Array = ItemCatalog.consumable_ids()
	for i in range(item_pool.size() - 1, 0, -1):
		var j := int(_roll() * float(i + 1))
		var tmp: String = item_pool[i]
		item_pool[i] = item_pool[j]
		item_pool[j] = tmp
	for k in range(mini(SHOP_ITEM_SLOTS, item_pool.size())):
		var iid := String(item_pool[k])
		var def := ItemCatalog.by_id(iid)
		if def.is_empty():
			continue
		var price := _marked_price(int(SHOP_ITEM_PRICES.get(iid, 5)), markup)
		offers.append({
			"kind": "item", "id": iid,
			"name": String(def.get("name", iid)), "short": String(def.get("short", "")),
			"desc": String(def.get("desc", "")), "color": String(def.get("color", "")),
			"price": price, "affordable": balance >= price + SHOP_ENTRY_FEE,
			"owned": _item_owned(iid, chips_api),
		})
	# 卡牌区：流派王牌（必在）+ 3 张稀有卡（洗牌取 3）
	var ace_id := _pick_reward_id(side)
	var ace_sub := "ace"
	# v0.129 薄赏：奖励降档——本流派王牌换成普通卡（"薄赏"= 赏你一张平平无奇的牌）。
	if int(_effect(chips_api, "reward_tier_down", 0)) > 0:
		ace_id = _downgrade_ace(side)
		ace_sub = "card"
	offers.append(_card_offer(ace_id, 8, balance, ace_sub, markup))
	var pool := SHOP_CARD_POOL.duplicate()
	# 用注入 rng 洗牌（确定性）
	for i in range(pool.size() - 1, 0, -1):
		var j := int(_roll() * float(i + 1))
		var tmp: String = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	for cid in pool:
		offers.append(_card_offer(cid, int(SHOP_CARD_PRICES.get(cid, 8)), balance, "card", markup))
	return offers

## v0.129 加注效果读取：effects_api 为 GameState（有 effect 方法），可空。
func _effect(effects_api: Node, key: String, default_value: Variant) -> Variant:
	if effects_api != null and effects_api.has_method("effect"):
		return effects_api.call("effect", key, default_value)
	return default_value

func _shop_markup(chips_api: Node) -> float:
	return clampf(float(_effect(chips_api, "merchant_markup", 0.0)), 0.0, 2.0)

func _marked_price(base: int, markup: float) -> int:
	return maxi(1, int(roundf(float(base) * (1.0 + markup))))

## 薄赏：王牌降级为同流派普通造物（不造新卡 id，取流派基础副牌）。
func _downgrade_ace(side: String) -> String:
	match side:
		"fuel": return "wolf"
		"skeleton": return "rat"
		"bee": return "moth"
		_: return "rat"

func _card_offer(card_id: String, price: int, balance: int, sub_kind: String, markup: float = 0.0) -> Dictionary:
	var tpl := CardCatalog.by_id(card_id)
	# 王牌 id（如 skeleton_rare）不在 CardCatalog，走 card_display_name 得中文名。
	var nm := card_display_name(CardInstance.new(card_id))
	var desc := String(tpl.get("desc", ""))
	if desc == "":
		desc = "流派的王牌造物，值得为它花一把筹码。"
	var final_price := _marked_price(price, markup)
	return {
		"kind": "card", "sub": sub_kind, "id": card_id,
		"name": nm, "short": nm.substr(0, 1),
		"desc": desc, "color": "b8943f",
		"price": final_price, "affordable": balance >= final_price + SHOP_ENTRY_FEE,
		"owned": false,
	}

func _item_owned(item_id: String, chips_api: Node) -> bool:
	if chips_api != null and chips_api.has_method("has_item"):
		return bool(chips_api.call("has_item", item_id))
	return false

## 购买第 index 件货架商品。chips_api=GameState（扣筹码/查持有），items_api=GameState（授予道具）。
## v0.128 贪婪商人：每次交易先收 SHOP_ENTRY_FEE=2 筹码进门费，与货价一并扣。
## 校验顺序：index 有效 → 连进门费都没有(expelled，被赶走) → 货价不够(普通拒绝) →
## 不重复持有 → 授予成功才扣款（原子：授予失败不扣）。
## 返回 {ok, expelled, kind, id, name, price, entry_fee, total, balance, reason, seq}。
func shop_buy(index: int, side: String, offers: Array, chips_api: Node = null, items_api: Node = null) -> Dictionary:
	if index < 0 or index >= offers.size():
		return {"ok": false, "reason": "货架无此商品"}
	var offer: Dictionary = offers[index]
	var price := int(offer.get("price", 0))
	var kind := String(offer.get("kind", ""))
	var iid := String(offer.get("id", ""))
	var nm := String(offer.get("name", iid))
	var total := price + SHOP_ENTRY_FEE
	# 取 GameState（注入优先，兜底 autoload）
	var gs := chips_api
	if gs == null:
		gs = Engine.get_main_loop().root.get_node_or_null("GameState")
	var bal := int(gs.call("chips")) if gs != null and gs.has_method("chips") else 0
	# 贪婪商人：连 2 筹码进门费都掏不出 → 愤怒赶客（不扣、不授予，UI 负责演出赶走）
	if bal < SHOP_ENTRY_FEE:
		var expel_rec := {
			"seq": shop_ledger.size() + 1, "kind": "expel", "id": "", "name": nm,
			"price": price, "entry_fee": SHOP_ENTRY_FEE, "granted": false,
			"balance_after": bal, "expelled": true,
		}
		shop_ledger.append(expel_rec)
		_log("info", "商人愤怒：余额 %d 连 %d 筹码进门费都掏不出，赶客（第 %d 笔）" % [
			bal, SHOP_ENTRY_FEE, int(expel_rec["seq"])])
		return {
			"ok": false, "expelled": true, "kind": kind, "id": iid, "name": nm,
			"price": price, "entry_fee": SHOP_ENTRY_FEE, "total": total,
			"balance": bal, "seq": int(expel_rec["seq"]),
			"reason": "商人愤怒：连进门费都掏不出，被赶出柜台",
		}
	# 能进门但货价不够（普通拒绝，不赶客）
	if bal < total:
		return {
			"ok": false, "expelled": false, "kind": kind, "id": iid, "name": nm,
			"price": price, "entry_fee": SHOP_ENTRY_FEE, "total": total, "balance": bal,
			"reason": "筹码不够（含 2 筹码进门费）",
		}
	# 授予（先授予，成功再扣筹码，避免"扣了钱没拿到货"）
	var granted := false
	if kind == "item":
		var target := items_api if items_api != null else gs
		if target != null and target.has_method("grant_item"):
			granted = bool(target.call("grant_item", iid))
	elif kind == "card":
		if _editor != null and _editor.deck.can_add():
			granted = _editor.grant_card(CardInstance.new(iid))  # v0.155：买的卡直接进牌组
	# 扣筹码：进门费 + 货价（授予成功才扣）
	var new_bal := bal
	if granted and gs != null and gs.has_method("spend_chips"):
		gs.call("spend_chips", total)
		new_bal = int(gs.call("chips"))
	var record := {
		"seq": shop_ledger.size() + 1, "kind": kind, "id": iid, "name": nm,
		"price": price, "entry_fee": SHOP_ENTRY_FEE, "granted": granted,
		"balance_after": new_bal, "expelled": false,
	}
	shop_ledger.append(record)
	_log("info", "商人交易：花 %d 筹码（货价 %d + 进门费 %d）买【%s】%s（余额 %d，第 %d 笔）" % [
		total, price, SHOP_ENTRY_FEE, nm, "成功" if granted else "失败", new_bal, int(record["seq"])])
	return {
		"ok": granted, "expelled": false, "kind": kind, "id": iid, "name": nm,
		"price": price, "entry_fee": SHOP_ENTRY_FEE, "total": total,
		"balance": new_bal, "seq": int(record["seq"]),
		"reason": "" if granted else "背包/牌组已满，或已持有该道具",
	}
