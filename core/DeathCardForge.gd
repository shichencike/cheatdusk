class_name DeathCardForge
extends RefCounted
## v0.108 冥刻死亡牌 · 三选一锻造（核心逻辑，确定性可测）
## 致敬原作 Inscryption 第一章死亡卡制作：
##   从失败时牌组抽三张选费用 → 抽三张选攻/血 → 抽三张选印记 → 命名 → 玩家被"做成"卡。
## 本类只做数据锻造，不做演出；演出在 DeathCardRitual。
## 牌不足时按原作 Leshy 补全规则用默认补全；RNG 由外部传入以保证确定性。
##
## 【命名约定 · 必读】首领这张牌正式定名「归墟」(id 仍为 boss_death 以兼容存档)。
##   「归墟」= 首领死亡牌：v0.112 恢复用户原机制＝不站场的 item 道具牌，
##     打出时指定目标攻击，伤害=1+本场造物死亡数；破碎视觉保留；禁入魔法阵/蒸汽水房。
##     （v0.110 曾被我擅自改成站场造物，被用户否决，勿再改回去。）
##   「虚无」= 另一张 0费/0攻/0血、携带虚无印记(获得即消失)的删卡工具牌。
##   两者是不同的东西，勿再混称。玩家可见名前缀统一为"归墟 · "，旧档"死亡卡 · "仍兼容剥离。

const DEFAULT_ATTACK := 2
const DEFAULT_HEALTH := 2
const NAME_MAX := 16
const DEATH_ID := "boss_death"
const IDENTITY_SIGIL := "consume"   # 本作死亡卡身份印记；继承第三张印记时保留
## v0.110 破碎风格：死亡卡都带"死过一次"的破碎视觉（裂纹/缺角/炭边），比原作更逆天。
## 用 _broken 标记持久化到存档，卡面绘制据此叠加破碎层。
const BROKEN_FLAG := "_broken"

## 三次各抽最多 3 张候选（每次独立从全牌组不放回抽，轮次间可重复——与原作一致）。
## 排除其他死亡卡（原作：死亡卡不可作供体）。
static func roll_choices(deck_cards: Array, rng: RandomNumberGenerator) -> Dictionary:
	var pool: Array = []
	for c in deck_cards:
		var card := c as CardInstance
		if card == null:
			continue
		if card.template_id == DEATH_ID:
			continue
		pool.append(card)
	return {
		"cost": _pick_three(pool, rng),
		"stats": _pick_three(pool, rng),
		"sigils": _pick_three(pool, rng),
	}

## 不放回抽 n 张（Fisher-Yates 部分洗牌），n = min(3, 牌池大小)。
static func _pick_three(cards: Array, rng: RandomNumberGenerator) -> Array:
	var n: int = mini(3, cards.size())
	if n <= 0:
		return []
	var idx: Array = []
	for i in range(cards.size()):
		idx.append(i)
	for i in range(n):
		var j: int = i + int(rng.randi_range(0, cards.size() - i - 1))
		var tmp: int = int(idx[i])
		idx[i] = idx[j]
		idx[j] = tmp
	var out: Array = []
	for i in range(n):
		out.append(cards[int(idx[i])])
	return out

## 锻造死亡卡。
## cost_pick/stat_pick/sigil_pick 为 CardInstance（可为 null → 用默认，对齐 Leshy 补全）。
## 印记 = consume 身份 + 继承第三张全部（去重）；费用毛皮/空＝0费；命名最长16字。
static func forge(cost_pick, stat_pick, sigil_pick, name: String = "") -> CardInstance:
	var dc := CardInstance.new(DEATH_ID)
	# 费用：继承第一张；空 / 毛皮(pelt) → 0 费
	dc.cost = {}
	if cost_pick != null and cost_pick is CardInstance:
		var src: Dictionary = (cost_pick as CardInstance).cost
		if not src.is_empty() and String(src.get("resource", "")) != "pelt":
			dc.cost = src.duplicate(true)
	# 攻/血：继承第二张；无 → 默认 2/2
	if stat_pick != null and stat_pick is CardInstance:
		dc.attack = (stat_pick as CardInstance).attack
		dc.health = (stat_pick as CardInstance).health
	else:
		dc.attack = DEFAULT_ATTACK
		dc.health = DEFAULT_HEALTH
	# 印记：consume 身份 + 继承第三张（去重）
	var sig: Array[String] = [IDENTITY_SIGIL]
	if sigil_pick != null and sigil_pick is CardInstance:
		for s in (sigil_pick as CardInstance).sigils.all():
			var sid := String(s)
			if not sid.is_empty() and not sig.has(sid):
				sig.append(sid)
	dc.set_sigils(sig, [])
	# 命名
	var nm := name.strip_edges()
	if nm.is_empty():
		nm = "无名氏"
	if nm.length() > NAME_MAX:
		nm = nm.substr(0, NAME_MAX)
	dc.display_name = "归墟 · " + nm	# v0.111 首领牌正式定名"归墟"，与虚无牌区分
	# v0.110 破碎风格：死过一次的卡，卡面永久带裂纹/缺角/炭边
	dc.broken = true
	return dc
