class_name Battle
extends RefCounted
## 战斗系统核心 —— 照搬 JS src/core/battle.js（788 行）：4 格棋盘、回合流程、献祭召唤、
## 天平判胜、8 种天气、印记 hook、锤子、三资源（血/骨/能）、四骑士 Boss + 黄昏镜像。
## v0.97：移除宝石资源 + 命运之骰道具（道具系统重构见 ItemCatalog/ItemRuntime）。
## 纯逻辑层：不持有任何 UI 引用；视图反馈通过 signal 与方法返回值暴露。注入 rng 可确定性测试。

# ---- 战斗阶段（照搬 BATTLE_PHASE 七阶段）----
const PHASE_IDLE := "idle"
const PHASE_END_TURN := "endTurn"
const PHASE_PLAYER_ATTACK := "playerAttack"
const PHASE_ENEMY_DEPLOY := "enemyDeploy"
const PHASE_ENEMY_ATTACK := "enemyAttack"
const PHASE_START_TURN := "startTurn"
const PHASE_OVER := "over"

const LANES := 4
const SCALE_WIN := 5     # 天平净差 ≥5 玩家判胜
const SCALE_LOSE := -5   # ≤-5 判负

# ---- 配置 ----
var id: String = ""
var phase: String = PHASE_IDLE
var hook_trace: Array = []
var trace_hooks: bool = true

var player_lanes: Array = [null, null, null, null]
var enemy_lanes: Array = [null, null, null, null]
var enemy_queue: Array = [null, null, null, null]   # 预出牌区（明牌预告）
var enemy_deck: Array = []                          # cardId 数组
var hand: Array = []                                 # 归一化条目 {id, sigils, attack, health, uid}
var resources: BattleResources = BattleResources.new()
var weather: Dictionary = {}

var scale: int = 0
var turn: int = 0
var over: bool = false
var result: String = ""      # win | lose
## v0.127 本场玩家侧打上天平的溢出伤害累计（push_scale("player", dmg) 的 amount 之和）。
## 胜利时由 MapScreen 结晶成筹码入账；失败不入账。敌人侧的伤害不计入。
var chips_earned: int = 0
## v0.129 黄昏赌局「二缄」：每回合玩家从第二张能量牌起费用 +1。计数器按回合重置。
var second_card_tax: int = 0
var _cards_played_this_turn: int = 0
## v0.129 黄昏赌局「终局加注」：首领战开场召一层镜像。
var final_mirror: int = 0

var main_deck: Array = []    # 单一牌组抽弃循环（v0.65）：cardId 数组
var discard: Array = []
var hand_target: int = 5     # v0.69 用户拍板：每回合抽满 5 张

# ---- v0.132 疲劳机制（加强版原创，设计文档 5.1）----
## 牌堆与弃牌堆俱空时进入疲劳：① 饥饿单位上场并随空置回合变强；
## ② 每 2 个回合对玩家自身天平造成 1 点伤害（"太饿没力气战斗"）。
## discard 在本作从不回填（打出/死亡均不回弃牌堆），故疲劳一旦触发即持续到对局结束。
var fatigue_active: bool = false
var fatigue_turns: int = 0     # 进入疲劳后经过的回合数（每次 end_turn +1）
const FATIGUE_TICK_EVERY := 2  # 每 2 回合结算一次天平伤害 + 饥饿成长
const HUNGER_SUMMON_EVERY := 4 # 每 4 回合补一只饥饿单位（场上已有则不重复堆满）
const HUNGER_CARD_ID := "hunger_wraith"

var boss: Dictionary = {}
var boss_candles: int = 0
var boss_phase: int = 0
var player_candles: int = 2
var difficulty: String = "normal"
var mirror_active: bool = false
## v0.118 沙漏：对手下一整回合跳过（不部署、不攻击），在 resolve_turn 消费后清除。
var enemy_skip_turn: bool = false
var hammer_used_this_turn: bool = false   # 兼容旧字段：语义 = not items.can_use("hammer")
var hammer_enabled: bool = false
var items: ItemRuntime = ItemRuntime.new()   # v0.97 统一道具持有/次数管理
var _removed_this_run: Dictionary = {}
var _death_count: int = 0
var _hand_buff: int = 0
## v0.104「献祭的重量」：本场每一次献祭的账本——{name, card_id, value, turn, bone}。
## 逐条记录"永久失去了谁"，供骨坛痕迹物件化与结算文案使用；不是数字 HUD。
var sacrifice_ledger: Array = []
## v0.110 死亡牌永久损伤棘轮：uid -> {name, before_hp, before_atk, min_hp, min_atk}。
## 出牌时记战前基线；受伤/受削时记战中最低。战后由 BattleScreen 交给 GameState 写回真源。
var deathcard_vitals: Dictionary = {}
# v0.93 殉爆连锁重入守卫：同一造物在一次殉爆链里只炸一次，避免 A→B→A 无限递归。
var _detonating: Dictionary = {}
# v0.95 灾祸：本场被点燃而从手牌移除的 cardId（战后回归由牌组真源保证，此表仅作本场记录/演出）。
var burned_this_battle: Array[String] = []
# v0.137 死亡骑士死亡连锁：待处理死亡数 + 处理中守卫 + 最大清算轮数（收敛保护）。
var _death_chain_pending: int = 0
var _death_chain_resolving: bool = false
const DEATH_CHAIN_MAX_STEPS: int = 32

var rng: Callable = Callable()   # func(bound:int)->int，注入则确定性
var on_log: Callable = Callable()          # func(level:int, msg:String, data:Dictionary)
var on_event: Callable = Callable()        # func(name:String, payload:Dictionary)
var _seq: int = 0

# ---- v0.87 演出时间线 ----
## 逻辑仍同步结算（不破坏 headless 测试契约），resolve_turn 期间把每一步连同
## 结算前/后的棋盘快照与天平值记录成 fx_timeline；视图层据此逐帧回放原作式
## "预告揭示 → 敌方部署 → 生物逐格前冲撞击 → 掉血/死亡/砝码落下"的演出。
var fx_timeline: Array = []
var recording_fx: bool = false
var _fx_seq: int = 0

func _init(opts: Dictionary = {}) -> void:
	_seq += 1
	id = "b%d" % _seq
	trace_hooks = bool(opts.get("trace_hooks", true))
	enemy_deck = opts.get("enemy_deck", []).duplicate()
	main_deck = opts.get("main_deck", []).duplicate()
	hand_target = int(opts.get("hand_target", 5))
	var weather_opt: Variant = opts.get("weather", null)
	if typeof(weather_opt) == TYPE_STRING:
		weather = WeatherCatalog.by_id(String(weather_opt))
	elif typeof(weather_opt) == TYPE_DICTIONARY:
		weather = weather_opt
	else:
		weather = WeatherCatalog.roll(_rng_callable())
	if weather.is_empty():
		weather = WeatherCatalog.by_id("clear")
	scale = int(opts.get("scale", 0))
	player_candles = int(opts.get("player_candles", 2))
	difficulty = String(opts.get("difficulty", "normal"))
	hammer_enabled = bool(opts.get("hammer_enabled", false))
	var boss_id := String(opts.get("boss", ""))
	if not boss_id.is_empty():
		boss = BossCatalog.by_id(boss_id)
		boss_candles = BossCatalog.candles(boss, difficulty)
	rng = opts.get("rng", Callable())
	on_log = opts.get("on_log", Callable())
	on_event = opts.get("on_event", Callable())
	# v0.71 黄昏的赌局：资源类加注（赤字/枯脉）在开局应用。
	var start_bone := int(opts.get("start_bone", 0))
	if start_bone != 0:
		resources.bone = maxi(0, resources.bone + start_bone)
	var energy_cap_delta := int(opts.get("energy_cap_delta", 0))
	if energy_cap_delta != 0:
		resources.energy_cap = maxi(1, resources.energy_cap + energy_cap_delta)
		resources.energy = mini(resources.energy, resources.energy_cap)
	# v0.129 加注：二缄（第二张牌费用+1）+ 终局加注（首领战镜像）。
	second_card_tax = maxi(0, int(opts.get("second_card_tax", 0)))
	final_mirror = maxi(0, int(opts.get("final_mirror", 0)))
	_assemble_items(opts)

## v0.97：按本场配置装配道具持有（统一由 ItemRuntime 管理）。
## 只装配真正的物件道具（当前仅锤子，看 hammer_enabled）；
## 死亡卡是卡牌不是道具，走手牌打出路径，不进道具系统（v0.100）。
## 也支持 opts["item_ids"] 显式追加（未来新道具/存档恢复用）。
func _assemble_items(opts: Dictionary) -> void:
	items = ItemRuntime.new()
	if hammer_enabled:
		items.grant(ItemCatalog.ID_HAMMER)
	for extra in opts.get("item_ids", []):
		items.grant(String(extra))

func _rng_callable() -> Callable:
	if rng.is_valid():
		return rng
	return Callable()

func _rand(n: int) -> int:
	if rng.is_valid():
		return int(rng.call(n)) % maxi(1, n)
	return randi() % maxi(1, n)

func _randf() -> float:
	if rng.is_valid():
		# rng 契约是整数 bound；用大 bound 归一化得 [0,1)
		return float(rng.call(100000)) / 100000.0
	return randf()

func _log(level: int, msg: String, data: Dictionary = {}) -> void:
	if on_log.is_valid():
		var d := data.duplicate()
		d["turn"] = turn
		d["phase"] = phase
		d["battleId"] = id
		on_log.call(level, msg, d)

func _event(name: String, payload: Dictionary = {}) -> void:
	if on_event.is_valid():
		on_event.call(name, payload)

# ---- v0.87 演出时间线录制 ----
## 棋盘快照：3 行(预告/敌/我) × 4 列，每格 {card_id,name,atk,hp,sigils} 或 null。
func _board_snapshot() -> Array:
	var out: Array = []
	for row in range(3):
		var line: Array = []
		for col in range(4):
			var c: Creature = null
			match row:
				0: c = enemy_queue[col]
				1: c = enemy_lanes[col]
				2: c = player_lanes[col]
			if c == null or c.dead:
				line.append(null)
			else:
				line.append({"card_id": c.card_id, "name": c.name,
					"atk": c.total_attack(), "hp": c.health, "sigils": c.sigils.duplicate(),
					"side": c.side, "eid": c.eid})
		out.append(line)
	return out

func _record_step(kind: String, before: Array, opts: Dictionary = {}) -> void:
	if not recording_fx:
		return
	_fx_seq += 1
	var step: Dictionary = {
		"seq": _fx_seq, "kind": kind, "before": before, "after": _board_snapshot(),
		"scale_before": int(opts.get("scale_before", scale)), "scale_after": scale,
	}
	for k in opts.keys():
		step[k] = opts[k]
	fx_timeline.append(step)

# ---- 棋盘查询 ----
func lane(side: String) -> Array:
	return player_lanes if side == "player" else enemy_lanes

func opponent_side(side: String) -> String:
	return "enemy" if side == "player" else "player"

func empty_lane(side: String) -> int:
	var l := lane(side)
	for i in range(LANES):
		if l[i] == null:
			return i
	return -1

func find_creature(eid: String) -> Creature:
	for side in ["player", "enemy"]:
		for c in lane(side):
			if c != null and c.eid == eid:
				return c
	return null

# ---- 归一化手牌条目 ----
func _normalize(x: Variant) -> Dictionary:
	if typeof(x) == TYPE_STRING:
		return {"id": String(x), "sigils": null, "attack": null, "health": null, "uid": null}
	if typeof(x) == TYPE_DICTIONARY:
		return x.duplicate()
	var d: Dictionary = x
	return d

# ---- 抽牌（v0.65 单一牌组抽弃循环 + v0.69 每回合抽满手牌）----
func draw_to_target() -> void:
	while hand.size() < hand_target:
		if main_deck.is_empty():
			if discard.is_empty():
				# 双方都空：疲劳（竭泽钩子），不再抽牌
				_event("draw_fatigue", {"which": "main"})
				_log(2, "牌堆耗尽（疲劳）", {"which": "main"})
				for side in ["player", "enemy"]:
					for c in lane(side):
						if c != null:
							_run_hooks(c, SigilDef.HOOK_DRAW_FATIGUE)
				_activate_fatigue()   # v0.132：首次进入疲劳——饥饿上场 + 启动周期结算
				break
			# 重洗弃牌堆
			main_deck = discard.duplicate()
			discard.clear()
			_shuffle(main_deck)
			_event("reshuffle", {})
		var entry := _normalize(main_deck.pop_front())
		hand.append(entry)
		_log(1, "抽牌 %s" % String(entry.get("id", "")), {"which": "main", "hand": hand.size(), "remain": main_deck.size()})
		_event("draw", {"id": String(entry.get("id", "")), "which": "main"})

## v0.132 首次进入疲劳：置位 + 召唤第一只饥饿单位。幂等，重复抽空不重复触发。
func _activate_fatigue() -> void:
	if fatigue_active:
		return
	fatigue_active = true
	fatigue_turns = 0
	_log(2, "疲劳降临：牌堆已空，天平开始被啃噬", {})
	_event("fatigue_started", {"turn": turn})
	# 饥饿不立刻上场：留到第一个结算周期（_fatigue_tick）才爬出，
	# 既贴合"随空置时间"的渐进感，也避免极小牌堆在开局就冒出饥饿打乱部署节奏。

## 召唤一只饥饿单位到敌方第一个空位。返回是否成功召唤。
## 饥饿是疲劳的具象惩罚——站敌方、可击杀，但饥饿状态本身持续到对局结束。
func _summon_hunger() -> bool:
	for i in range(LANES):
		if enemy_lanes[i] == null:
			var c := Creature.new(HUNGER_CARD_ID, "enemy")
			c.status["fatigue_hunger"] = true
			enemy_lanes[i] = c
			_log(1, "疲劳：饥饿（第 %d 格）爬上场" % i,
				{"eid": c.eid, "lane": i, "turn": turn})
			_event("hunger_summoned", {"eid": c.eid, "lane": i, "turn": turn})
			_record_step("hungerSummon", _board_snapshot(), {"lane": i})
			_event("render_board", {})
			return true
	return false

## 每个回合末调用：累计疲劳回合；每 2 回合对玩家天平 -1（走判负）+ 场上饥饿永久成长；
## 每 4 回合补一只饥饿（场上已有则不无限堆叠，只在有空位时补）。
func _fatigue_tick() -> void:
	if not fatigue_active:
		return
	fatigue_turns += 1
	if fatigue_turns % FATIGUE_TICK_EVERY != 0:
		return
	# 天平伤害：朝玩家不利方向。复用 push_scale 的判负语义但单独记日志，避免"溢出"误读。
	var before := scale
	scale -= 1
	_log(1, "疲劳：太饿没力气战斗，天平 %d → %d" % [before, scale],
		{"before": before, "scale": scale, "fatigueTurns": fatigue_turns})
	_event("fatigue_damage", {"amount": 1, "scale": scale, "fatigueTurns": fatigue_turns})
	# 场上饥饿单位随空置时间永久变强（permanent_attack 不被回合末 clear_temp 清除）
	for i in range(LANES):
		var c: Creature = enemy_lanes[i] as Creature
		if c != null and not c.dead and bool(c.status.get("fatigue_hunger", false)):
			c.permanent_attack += 1
			c.health += 1
			c.max_health += 1
			_log(1, "饥饿成长：+1/+1（攻 %d / 血 %d）" % [c.total_attack(), c.health],
				{"eid": c.eid, "lane": i})
			_event("hunger_grown", {"eid": c.eid, "lane": i,
				"attack": c.total_attack(), "health": c.health})
	# 饥饿维持：场上无任何饥饿则必召唤一只；之后每 4 回合再补一只（有空位才成功）。
	var any_hunger := false
	for i in range(LANES):
		var hc: Creature = enemy_lanes[i] as Creature
		if hc != null and not hc.dead and bool(hc.status.get("fatigue_hunger", false)):
			any_hunger = true
			break
	if not any_hunger or fatigue_turns % HUNGER_SUMMON_EVERY == 0:
		_summon_hunger()
	# 判负检查（与 push_scale 同阈值）
	if scale <= SCALE_LOSE:
		end_battle("lose")

func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rand(i + 1)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

## 兼容旧接口：抽一张（单牌组）。UI 主要通过 draw_to_target 使用。
func draw(which: String = "main") -> Dictionary:
	if main_deck.is_empty():
		_event("draw_fatigue", {"which": which})
		return {}
	var entry := _normalize(main_deck.pop_front())
	hand.append(entry)
	_event("draw", {"id": String(entry.get("id", "")), "which": which})
	return entry

# ---- 印记 hook 引擎（照搬 JS runHooks + makeCtx）----
func _make_ctx(creature: Creature, opts: Dictionary = {}) -> Dictionary:
	var ctx := {
		"self": creature,
		"battle": self,
		"damage": int(opts.get("damage", 0)),
		"debuff_type": opts.get("debuffType", ""),
		"attack_kind": String(opts.get("attackKind", "targeted")),
		"target": opts.get("target", null),
		"died_by_corrosion": bool(opts.get("diedByCorrosion", false)),
		"ignore_defense": false,
		"ignore_armor": false,
		"ignore_blocker": false,
		"target_backline": false,
		"attack_all_lanes": false,
		"blocked": false,
		"force_draw": false,
		"instant_kill_flag": false,
		"extra_hits": 0,
	}
	# 注入可执行动作（GDScript 用字典携带 Callable；印记 apply 读这些键）
	ctx["add_attack"] = func(n: int, o: Dictionary = {}):
		var cap := int(o.get("cap", 999999))
		if bool(o.get("permanent", false)):
			creature.permanent_attack = mini(cap, creature.permanent_attack + n)
		else:
			creature.temp_attack = mini(cap, creature.temp_attack + n)
	ctx["add_health"] = func(n: int):
		creature.health += n
		creature.max_health += n
	ctx["deal_self_damage"] = func(n: int, cause: String = "status"):
		damage_creature(creature, n, cause)
	ctx["grant_resource"] = func(r: String, n: int):
		resources.grant(r, n)
	ctx["grant_random_card"] = func():
		_event("grant_random_card", {})
	ctx["debuff_opponent"] = func(t: String, n: int):
		_debuff_opponent(creature, t, n)
	ctx["summon_token"] = func(side_v: String, tok_id: String, count: int = 1):
		_summon_token(side_v, tok_id, count)
	ctx["buff_adjacent"] = func(n: int):
		_buff_adjacent(creature, n)
	ctx["buff_random_hand"] = func(n: int):
		_hand_buff += n
	ctx["damage_adjacent"] = func(n: int):
		_damage_adjacent(creature, n)
	ctx["instant_kill"] = func(threshold: int):
		var t: Variant = opts.get("target", null)
		if t != null and (t as Creature).health <= threshold:
			ctx["instant_kill_flag"] = true
	ctx["try_move"] = func():
		_try_move(creature)
	ctx["remove_from_battle_this_run"] = func():
		_removed_this_run[creature.eid] = true
	# v0.86 不死之虫：死亡/献祭后把「标准卡牌条目」放回手牌（不残留场上临时 buff）。
	# v0.90：参数 strip_unkillable=酸雨致死时本场抹除不死之虫（回手牌覆盖 sigils，不动卡表真源）。
	ctx["return_to_hand"] = func(strip_unkillable: bool = false):
		_return_to_hand(creature, strip_unkillable)
	# v0.90 钢夹：死亡时对位造物一同死亡 + 获得一张毛皮。
	ctx["steel_trap_kill"] = func(): _steel_trap_kill(creature)
	# v0.92 脆骨：攻击完成后本造物死亡（走 kill_creature → 正常产骨、发死亡事件）。
	ctx["perish"] = func(cause: String = "brittle"):
		if not creature.dead:
			kill_creature(creature, cause)
	# v0.130「审判 / 仁慈」专属动作：
	# mercy：全场（含敌我）活造物各 +1 攻 +1 血。
	ctx["bless_all_field"] = func():
		_bless_all_field()
	# judgement：秒杀全场攻击>0的造物（含敌我），跳过携带者自身（它随后走 dedicated 自毁）；
	# 不留骨头、不触发亡语/殉爆、不计入击杀——审判是"抹除"而非"杀死"。
	ctx["judge_smite_field"] = func():
		_judge_smite_field(creature)
	# judgement 自毁：从场上移除（不留骨/不发死亡事件），牌组真源不动→战后回归。
	ctx["self_smite"] = func():
		_smite(creature, "judgement_self")
	# v0.92 哨兵：对「移入对位格的造物」造成 1 伤（target 由 opts.target 传入）。
	ctx["sentry_shot"] = func():
		var t: Variant = opts.get("target", null)
		if t != null and (t as Creature) != creature and not (t as Creature).dead:
			damage_creature(t as Creature, 1, "sentry")
	# v0.93 殉爆：对位(面前)+本方左右相邻各 n 伤（原作 Detonator ID52）。
	ctx["detonate_blast"] = func(n: int): _detonate_blast(creature, n)
	# v0.94 僵尸进程亡语：在死亡造物的「原地」留下衍生物（原格索引在 HOOK_DEATH 时仍可查）。
	ctx["spawn_in_place"] = func(tok_id: String, count: int = 1): _spawn_in_place(creature, tok_id, count)
	# v0.95 伙伴：按携带者种族召唤同族造物，无族则随机择族。
	ctx["summon_tribe"] = func(side_v: String, tribe: String): _summon_tribe(side_v, tribe)
	return ctx

## 不死之虫回手：放回标准卡牌条目（不残留场上临时 buff/状态），手牌上限不设（原作可无限回手）。
## strip_unkillable=true（v0.90 酸雨致死）：回手这张牌本场抹除不死之虫；卡表真源不动，战斗结束自然恢复。
func _return_to_hand(creature: Creature, strip_unkillable: bool = false) -> void:
	var entry := _normalize(creature.card_id)
	if strip_unkillable:
		var sigs: Array = []
		for s in creature.sigils:
			if String(s) != "unkillable":
				sigs.append(s)
		entry["sigils"] = sigs
		entry["_acid_stripped_unkillable"] = true
	hand.append(entry)
	_event("return_to_hand", {"cardId": creature.card_id, "side": creature.side,
		"stripped": strip_unkillable})

func _run_hooks(creature: Creature, hook: String, opts: Dictionary = {}) -> Dictionary:
	var ctx := _make_ctx(creature, opts)
	var registry: SigilRegistry = _sigil_registry()
	if registry == null:
		return ctx
	for sid in creature.sigils:
		var def := registry.get_def(sid)
		if def == null or def.hook != hook or not def.apply.is_valid():
			continue
		var before := _hook_snapshot(creature)
		def.apply.call(ctx)
		if trace_hooks and hook_trace.size() < 500:
			hook_trace.append({"turn": turn, "phase": phase, "eid": creature.eid,
				"creature": creature.name, "side": creature.side, "hook": hook, "sigil": sid,
				"changes": _hook_diff(before, _hook_snapshot(creature))})
	return ctx

func _sigil_registry() -> SigilRegistry:
	# RefCounted 无节点树访问，registry 由外部（GameState/测试）静态注入。
	return _fallback_registry

static var _fallback_registry: SigilRegistry = null
static func configure_registry(reg: SigilRegistry) -> void:
	_fallback_registry = reg

func _hook_snapshot(c: Creature) -> Dictionary:
	return {"attack": c.attack, "tempAttack": c.temp_attack, "permanentAttack": c.permanent_attack,
		"health": c.health, "maxHealth": c.max_health, "sigils": c.sigils.duplicate(),
		"dead": c.dead, "frozen": c.frozen, "scale": scale,
		"blood": resources.blood, "bone": resources.bone}

func _hook_diff(before: Dictionary, after: Dictionary) -> Dictionary:
	var d := {}
	for k in after.keys():
		var a = before.get(k)
		var b = after.get(k)
		if a != b:
			d[k] = {"from": a, "to": b}
	return d

# ---- 出牌 / 献祭 / 召唤 ----
func play_card(hand_index: int, lane_index: int, side: String = "player", sacrifice_ids: Array = []) -> bool:
	if hand_index < 0 or hand_index >= hand.size():
		return false
	var entry: Dictionary = hand[hand_index]
	var id := String(entry.get("id", ""))
	var card := CardCatalog.by_id(id)
	if card.is_empty():
		return false
	if String(card.get("kind", "")) == "item":
		hand.remove_at(hand_index)
		use_item(id, sacrifice_ids)
		return true
	var cost: Dictionary = card.get("cost", {}) if card.get("cost", null) != null else {}
	var need := int(cost.get("amount", 0))
	var res := String(cost.get("resource", ""))
	# v0.129 黄昏赌局「二缄」：玩家每回合第二张起，能量牌费用 +1（血/骨/燃料不受影响）。
	var tax := 0
	if side == "player" and second_card_tax > 0 and _cards_played_this_turn >= 1 and res == "energy" and need > 0:
		tax = second_card_tax
	if tax > 0:
		var taxed := cost.duplicate()
		taxed["amount"] = need + tax
		cost = taxed
		need += tax
	var lanes := lane(side)
	if lane_index < 0 or lane_index >= LANES or lanes[lane_index] != null:
		lane_index = empty_lane(side)
	if lane_index < 0:
		return false
	# 鲜血：献祭价值 = 选中造物的固定献祭点之和（普通1/三血印记3），与生命无关；不足整步失败不献祭
	if res == "blood":
		var sacs: Array = []
		for eid in sacrifice_ids:
			var c := find_creature(String(eid))
			if c != null and c.side == side and not c.unsacrificable and not c.dead:
				sacs.append(c)
		var value := 0
		for c in sacs:
			value += _single_sacrifice_value(c)
		if value < need:
			_event("toast", {"text": "献祭不足：需要 %d 点鲜血，选中造物仅值 %d" % [need, value]})
			return false
		for c in sacs:
			sacrifice(c)
		resources.pay(cost)
	elif res == "fuel":
		if not consume_fuel(need):
			_event("toast", {"text": "燃料不足：需要 %d 份" % need})
			return false
	elif not cost.is_empty() and not resources.pay(cost):
		_event("toast", {"text": "资源不足：需要 %s %d" % [res, need]})
		return false
	var creature := Creature.new(id, side, entry)
	lanes[lane_index] = creature
	hand.remove_at(hand_index)
	# v0.110 死亡牌永久损伤棘轮：玩家侧死亡牌登记战前基线（定制数值已由 entry 带进来）
	if side == "player" and creature.is_deathcard and not creature.uid.is_empty():
		deathcard_vitals[creature.uid] = {
			"name": creature.name,
			"before_hp": creature.max_health,
			"before_atk": creature.attack,
			"min_hp": creature.health,
			"min_atk": creature.attack,
		}
	_log(1, "出牌 %s → %s 第 %d 格" % [creature.name, side, lane_index],
		{"eid": creature.eid, "cardId": id, "side": side, "laneIndex": lane_index,
		 "attack": creature.total_attack(), "health": creature.health})
	# v0.130 审判卡首次放置事件：UI 层据此结合 MetaStore 播黄昏台词（跨局只说一次）。
	if id == "judgement" and side == "player":
		_event("judgement_placed", {"eid": creature.eid, "card_id": id})
	_run_hooks(creature, SigilDef.HOOK_PLAY)
	_event("creature_play", {"eid": creature.eid, "lane": lane_index, "side": side})
	_trigger_opposing_sentry(creature, lane_index)   # v0.92 哨兵：对位落位打 1 伤
	if side == "player":
		_cards_played_this_turn += 1
	return true

## v0.86 原作规则：普通造物献祭 = 1 血，带三血献祭印记 = 3 血——与攻击/生命完全无关。
## 旧实现错用 c.health，已按 Fandom《Blood》+purefunc wiki 更正。
func _single_sacrifice_value(c: Creature) -> int:
	return 3 if c.has_sigil("worthy_sacrifice") else 1

func sacrifice_value(eids: Array, side: String = "player") -> int:
	var sum := 0
	for eid in eids:
		var c := find_creature(String(eid))
		if c != null and c.side == side and not c.unsacrificable and not c.dead:
			sum += _single_sacrifice_value(c)
	return sum

func consume_fuel(n: int) -> bool:
	var left := n
	for lane in player_lanes:
		if lane != null and lane.card_id == "fuel":
			damage_creature(lane, 999, "fuel")
			left -= 1
			if left <= 0:
				return true
	var idx := -1
	for i in range(hand.size()):
		if String(hand[i].get("id", "")) == "fuel":
			idx = i
			break
	if idx >= 0:
		hand.remove_at(idx)
		left -= 1
	return left <= 0

func sacrifice(creature: Creature) -> bool:
	if creature.unsacrificable or creature.dead:
		return false
	# v0.94：残留进程会在 HOOK_DESTROYED 内占据原格，先记原格供死亡动画定位。
	var home_lane := lane(creature.side).find(creature)
	var value: int = _single_sacrifice_value(creature)
	_log(1, "献祭 %s → %d 鲜血 + 1 骨" % [creature.name, value],
		{"eid": creature.eid, "cardId": creature.card_id, "value": value, "side": creature.side})
	# 三血献祭印记走 HOOK_SACRIFICE（语义查询，实际数值由 _single_sacrifice_value 算）。
	_run_hooks(creature, SigilDef.HOOK_SACRIFICE)
	resources.grant("blood", value)
	resources.grant("bone", 1)   # 原作：献祭致死给 1 骨（Fandom《Blood》）
	# v0.86 不死之虫：献祭也回手（原作速通攻略实证：sac the skink/egg 回手）。
	# 只回手，不触发其它死亡钩子（原作献祭不触发死亡亡语）。
	if creature.has_sigil("unkillable"):
		_return_to_hand(creature)
	# v0.93 用户拍板：殉爆无差别触发——献祭也引爆（造物此刻仍在场上，位置可查）。
	_run_hooks(creature, SigilDef.HOOK_DESTROYED, {"diedByCorrosion": false})
	_death_fx_event(creature, "sacrifice")
	# v0.104「献祭的重量」：永久失去一个具体造物——记账本，供视图层物件化/文案。
	var entry: Dictionary = {
		"name": creature.name, "card_id": creature.card_id,
		"value": value, "bone": 1, "turn": turn,
		"attack": creature.total_attack(), "health": creature.health,
	}
	sacrifice_ledger.append(entry)
	remove_creature(creature)
	# payload 带出名字与"第几次"，让反馈从"+N血"升级为"永别了X（第N次献祭）"。
	_event("sacrifice", {"eid": creature.eid, "value": value, "bone": 1,
		"name": creature.name, "card_id": creature.card_id,
		"count": sacrifice_ledger.size(), "ledger": sacrifice_ledger.duplicate(true)})
	return true

func hammer(eid: String) -> bool:
	# v0.97：次数由 ItemRuntime 权威管理；hammer_enabled / hammer_used_this_turn 保留为兼容镜像。
	# 兼容外部在 Battle.new() 后直接置 hammer_enabled=true（旧测试/旧调用）的场景：即时补授予。
	if hammer_enabled and not items.has(ItemCatalog.ID_HAMMER):
		items.grant(ItemCatalog.ID_HAMMER)
	if not hammer_enabled or not items.can_use(ItemCatalog.ID_HAMMER):
		hammer_used_this_turn = true
		return false
	var c := find_creature(eid)
	if c == null or c.side != "player":
		return false
	items.consume(ItemCatalog.ID_HAMMER)
	hammer_used_this_turn = not items.can_use(ItemCatalog.ID_HAMMER)
	_log(1, "锤子砸毁 %s（第 %d 格，100 伤）" % [c.name, player_lanes.find(c)], {"eid": eid})
	damage_creature(c, 100, "hammer")
	_event("toast", {"text": "锤子已使用（本回合限 1 次）"})
	return true

# ---- 伤害 / 死亡 ----
func damage_creature(target: Creature, amount: int, cause: String = "attack") -> void:
	if target == null or target.dead:
		return
	var ctx := _run_hooks(target, SigilDef.HOOK_BEFORE_DAMAGE,
		{"damage": amount, "attackKind": cause if cause != "targeted" else "targeted"})
	var dmg := int(ctx.get("damage", amount))
	if bool(ctx.get("blocked", false)):
		dmg = 0
	if dmg <= 0:
		return
	target.health -= dmg
	# v0.110：玩家侧死亡牌受伤 → 记战中最低血（棘轮写回真源用）
	if target.side == "player" and target.is_deathcard and not target.uid.is_empty() \
			and deathcard_vitals.has(target.uid):
		var v: Dictionary = deathcard_vitals[target.uid]
		v["min_hp"] = mini(int(v.get("min_hp", target.max_health)), target.health)
		deathcard_vitals[target.uid] = v
	_log(1, "%s 受到 %d 伤害（%s）" % [target.name, dmg, cause],
		{"eid": target.eid, "cardId": target.card_id, "side": target.side, "amount": dmg, "cause": cause, "healthAfter": target.health})
	_event("creature_damaged", {"eid": target.eid, "amount": dmg, "cause": cause})
	_run_hooks(target, SigilDef.HOOK_DAMAGED, {"damage": dmg})
	if target.health <= 0:
		kill_creature(target, cause)

func kill_creature(creature: Creature, cause: String) -> void:
	if creature.dead:
		return
	# v0.94：先记原格——僵尸进程亡语会在 HOOK_DEATH 内占据此格，之后 find 就取不到了。
	var home_lane := lane(creature.side).find(creature)
	creature.dead = true
	_log(1, "%s 死亡（%s）" % [creature.name, cause],
		{"eid": creature.eid, "cardId": creature.card_id, "side": creature.side, "cause": cause})
	var died_by_corrosion := cause == "acid_rain" or cause == "corrosion"
	# v0.90 用户规则：酸雨致死的造物「亡语」照常触发（HOOK_DEATH）。
	# 不死之虫照常回手，但 SigilEffects 里对酸雨致死传 strip=true，使回手牌本场抹除该印记。
	# v0.93 用户拍板：殉爆无差别触发——酸雨致死也跑 HOOK_DESTROYED（原规则 acid 不触发已废除）。
	if cause != "sacrifice":
		_run_hooks(creature, SigilDef.HOOK_DEATH, {"diedByCorrosion": died_by_corrosion})
		_run_hooks(creature, SigilDef.HOOK_DESTROYED, {"diedByCorrosion": died_by_corrosion})
		notify_death()
	# v0.92 脆骨：原作触发语"化作一堆骨头"，死亡必产 1 骨——不受 fuel kind 限制。
	if cause != "sacrifice" and (cause == "brittle" or creature.kind != "fuel"):
		resources.grant("bone", 1)
	for side in ["player", "enemy"]:
		for c in lane(side):
			if c != null and not c.dead and c != creature:
				_run_hooks(c, SigilDef.HOOK_ALLY_DEATH)
	_death_fx_event(creature, cause, home_lane)
	remove_creature(creature)
	# v0.137 死亡骑士「死亡连锁」：任意造物死亡（本函数只收非献祭死亡；献祭走 sacrifice() 不触发）
	# 都入队一次清算。守卫确保嵌套扣死只入队、不递归，主循环批量结算到队列清空。
	_death_knight_notify(creature, cause)

## v0.90 死亡动画：把死亡卡的槽位+卡面快照随事件送出，供视图层画碎裂/下沉/血迹。
## 统一供 kill_creature（攻击/酸雨/锤子致死）与 sacrifice（献祭）调用。
## v0.94 lane_hint：亡语占原格后 find 会失效，传入预先记录的原格。
func _death_fx_event(creature: Creature, cause: String, lane_hint: int = -1) -> void:
	var lane_idx := lane_hint if lane_hint >= 0 else lane(creature.side).find(creature)
	_event("creature_death", {
		"eid": creature.eid, "cause": cause, "side": creature.side, "lane": lane_idx,
		"card_id": creature.card_id, "name": creature.name,
		"attack": creature.total_attack(), "health": creature.max_health,
		"sigils": creature.sigils.duplicate(),
	})

func remove_creature(creature: Creature) -> void:
	var l := lane(creature.side)
	var i := l.find(creature)
	if i >= 0:
		l[i] = null

# ---- v0.130「审判 / 仁慈」专属结算 ----
## 仁慈：为场上所有造物（不分敌我，含携带者自身）各 +1 攻 +1 血。
func _bless_all_field() -> void:
	for side_v in ["player", "enemy"]:
		for c in lane(side_v):
			if c == null or c.dead:
				continue
			c.temp_attack += 1
			c.health += 1
			c.max_health += 1
	_event("mercy_bless", {})
	_log(1, "仁慈：全场造物 +1/+1", {})

## 秒杀（smite）：与 kill_creature 不同——不留骨头、不触发任何亡语/殉爆、不 notify_death、
## 不计击杀数。仅发一个专门的销毁演出事件，供视图层画"审判抹除"。牌组真源不动→战后回归。
func _smite(creature: Creature, cause: String) -> void:
	if creature == null or creature.dead:
		return
	var home_lane := lane(creature.side).find(creature)
	creature.dead = true
	_event("creature_smitten", {
		"eid": creature.eid, "card_id": creature.card_id, "name": creature.name,
		"side": creature.side, "lane": home_lane, "cause": cause,
	})
	_log(1, "%s 被审判抹除（%s，不留骨/不发亡语）" % [creature.name, cause],
		{"eid": creature.eid, "cardId": creature.card_id, "side": creature.side})
	remove_creature(creature)

## 审判：秒杀场上所有攻击>0的造物（不分敌我），跳过携带者自身（它随后自毁）。
## 判定用 total_attack()>0；先快照再逐个抹除，避免遍历中集合变化。
func _judge_smite_field(source: Creature) -> void:
	var victims: Array = []
	for side_v in ["player", "enemy"]:
		for c in lane(side_v):
			if c == null or c.dead or c == source:
				continue
			if c.total_attack() > 0:
				victims.append(c)
	for c in victims:
		_smite(c, "judgement")
	_log(1, "审判：抹除 %d 个造物（全场攻>0，不分敌我）" % victims.size(),
		{"count": victims.size()})

func notify_death() -> void:
	_death_count += 1

# ---- 印记动作辅助 ----
func _damage_adjacent(self_creature: Creature, n: int) -> void:
	# ember「余烬」：对相邻敌方造物各 n 伤（敌方队列里与自己位置对应的左右格）。
	# 修复原 bug：之前在敌方队列 find 自己永远返回 -1，只炸到第 0 格。
	var i := lane(self_creature.side).find(self_creature)
	var opp_lane := lane(opponent_side(self_creature.side))
	for j in [i - 1, i + 1]:
		if j >= 0 and j < LANES and opp_lane[j] != null:
			damage_creature(opp_lane[j], n, "explosion")

## v0.93 殉爆 Detonator(ID52)：死亡时对位(面前) + 本方左右相邻各造成 n 伤。
## 献祭/锤子/正常战死/酸雨致死全部触发（用户拍板的无差别规则）。
## 用 _detonating 重入守卫：一次殉爆链里同一造物只炸一次，避免 A→B→A 无限递归。
func _detonate_blast(self_creature: Creature, n: int) -> void:
	if _detonating.has(self_creature.eid):
		return
	_detonating[self_creature.eid] = true
	# 先快照目标，避免 damage 过程中连锁 remove 改变数组索引。
	var targets: Array[Creature] = []
	var my_lane := lane(self_creature.side)
	var i := my_lane.find(self_creature)
	if i >= 0:
		for j in [i - 1, i + 1]:
			if j >= 0 and j < LANES and my_lane[j] != null and not (my_lane[j] as Creature).dead:
				targets.append(my_lane[j] as Creature)
		var opp_lane := lane(opponent_side(self_creature.side))
		if i < opp_lane.size() and opp_lane[i] != null and not (opp_lane[i] as Creature).dead and not (opp_lane[i] as Creature).is_terrain:
			targets.append(opp_lane[i] as Creature)
	for t in targets:
		if not t.dead:
			damage_creature(t, n, "explosion")
	_detonating.erase(self_creature.eid)

func _buff_adjacent(self_creature: Creature, n: int) -> void:
	var l := lane(self_creature.side)
	var i := l.find(self_creature)
	for j in [i - 1, i + 1]:
		if j >= 0 and j < LANES and l[j] != null:
			l[j].temp_attack += n

## v0.90 钢夹 Steel Trap：携带者死亡时，对位造物一同死亡，并获得一张毛皮。
## 经 HOOK_DEATH 的 steel_trap effect 调用（死亡瞬间触发，避免连坐递归用 steel_trap 死因标记）。
func _steel_trap_kill(creature: Creature) -> void:
	var my_lane := lane(creature.side)
	var i := my_lane.find(creature)
	var opp_side := opponent_side(creature.side)
	var opp_lane := lane(opp_side)
	if i >= 0 and i < LANES:
		var victim: Creature = opp_lane[i] if i < opp_lane.size() else null
		if victim != null and not victim.dead and not victim.is_terrain:
			_log(1, "钢夹：%s 被夹死（对位 %s 触发）" % [victim.name, creature.name],
				{"eid": victim.eid, "cause": "steel_trap"})
			damage_creature(victim, 9999, "steel_trap")
	# 毛皮奖励：直接把一张 pelt 加入玩家手牌（原作 Steel Trap 给 Wolf Pelt）。
	hand.append(_normalize("pelt"))
	_event("steel_trap_pelt", {"side": creature.side, "card": "pelt"})
	_log(1, "钢夹：获得一张毛皮", {"card": "pelt"})

## v0.95 伙伴：召唤一只同族造物。携带者无族（或族无效）时随机择一个现实种族。
## 目标卡取 CardCatalog.ids_by_tribe 的普通造物（每族至少一张），落位照常触发对位哨兵。
func _summon_tribe(side_v: String, tribe: String) -> void:
	var valid: Array = [TribeCatalog.SQUIRREL, TribeCatalog.DOG, TribeCatalog.HOOF,
		TribeCatalog.REPTILE, TribeCatalog.FEATHER, TribeCatalog.INSECT]
	var t := tribe
	if not valid.has(t):
		t = String(valid[_rand(valid.size())])
	var ids := CardCatalog.ids_by_tribe(t)
	if ids.is_empty():
		return
	var tok_id := String(ids[_rand(ids.size())])
	_summon_token(side_v, tok_id, 1)
	_event("partner_summon", {"side": side_v, "tribe": t, "card": tok_id})
	_log(1, "伙伴：召唤同族造物 %s（族 %s）" % [tok_id, t],
		{"side": side_v, "tribe": t, "card": tok_id})

## v0.95 灾祸：回合结束时若手中仍有灾祸，随机烧掉一张「其他」手牌。
## 被烧的牌从本场手牌移除并记入 burned_this_battle；牌组真源不动，战后自然回归。
## 手中只有灾祸自身时不烧——避免灾祸自我解除负面。
func _resolve_calamity() -> void:
	var has_calamity := false
	for entry in hand:
		if String((entry as Dictionary).get("id", "")) == "calamity":
			has_calamity = true
			break
	if not has_calamity:
		return
	var candidates: Array = []
	for i in range(hand.size()):
		if String((hand[i] as Dictionary).get("id", "")) != "calamity":
			candidates.append(i)
	if candidates.is_empty():
		return
	var idx := int(candidates[_rand(candidates.size())])
	var entry: Dictionary = hand[idx]
	var cid := String(entry.get("id", ""))
	burned_this_battle.append(cid)
	hand.remove_at(idx)
	_event("card_burned", {"cardId": cid, "turn": turn, "source": "calamity"})
	_log(1, "灾祸：%s 被点燃，本场战斗消失（战后回归）" % cid,
		{"cardId": cid, "turn": turn, "source": "calamity"})

func _summon_token(side_v: String, tok_id: String, count: int = 1) -> void:
	var l := lane(side_v)
	for k in range(count):
		var i := empty_lane(side_v)
		if i < 0:
			break
		var tok := Creature.new(tok_id, side_v)
		l[i] = tok
		_trigger_opposing_sentry(tok, i)   # v0.92 哨兵：衍生物落位同样触发对位哨兵
	_event("summon", {"side": side_v, "card": tok_id, "count": count})

## v0.94 僵尸进程亡语：在死亡造物「原地」（原格索引）留下 count 个衍生物。
## 调用时机在 HOOK_DEATH 内、remove_creature 之前，故 find 仍能取到原格。
## 若原格在此刻被占（如殉爆连锁中的连锁亡语），退回最近空位；没有空位则放弃。
func _spawn_in_place(source: Creature, tok_id: String, count: int = 1) -> void:
	var l := lane(source.side)
	var home := l.find(source)
	_log(1, "僵尸进程：%s 死亡，原地(格%d)留下 %d 个 %s" % [source.name, home, count, tok_id],
		{"eid": source.eid, "cardId": source.card_id, "lane": home, "token": tok_id})
	for k in range(count):
		var slot := -1
		if k == 0 and home >= 0:
			# 原格一定是死亡/献祭造物自己的格（此时它可能仍占着，直接覆盖）。
			slot = home
		else:
			slot = empty_lane(source.side)
		if slot < 0:
			break
		var tok := Creature.new(tok_id, source.side)
		l[slot] = tok
		_trigger_opposing_sentry(tok, slot)
	_event("summon", {"side": source.side, "card": tok_id, "count": count, "in_place": true, "lane": home})

func _debuff_opponent(self_creature: Creature, t: String, n: int) -> void:
	var l := lane(opponent_side(self_creature.side))
	var i := l.find(self_creature)
	var target: Creature = l[i] if i >= 0 and i < LANES else null
	if target == null:
		for c in l:
			if c != null and not c.dead:
				target = c
				break
	if target == null:
		return
	if t == "attackDown":
		target.temp_attack -= n
	else:
		target.status[t] = int(target.status.get(t, 0)) + n

func _try_move(self_creature: Creature) -> void:
	var l := lane(self_creature.side)
	var i := l.find(self_creature)
	for j in [i - 1, i + 1]:
		if j >= 0 and j < LANES and l[j] == null:
			l[i] = null
			l[j] = self_creature
			_trigger_opposing_sentry(self_creature, j)
			return

## v0.92 哨兵 Sentry：造物移入某方 lane 后，检查对位格是否有带 sentry 的造物，
## 有则让其对新落位者造成 1 伤（原作 "takes a free shot"）。地形卡不触发/不受伤。
func _trigger_opposing_sentry(entrant: Creature, lane_index: int) -> void:
	if entrant == null or entrant.dead or entrant.is_terrain or lane_index < 0 or lane_index >= LANES:
		return
	var opp := lane(opponent_side(entrant.side))
	if opp[lane_index] == null or opp[lane_index].dead:
		return
	var sentry: Creature = opp[lane_index]
	if not sentry.has_sigil("sentry"):
		return
	_log(1, "哨兵：%s 对移入的 %s 造成 1 伤" % [sentry.name, entrant.name],
		{"sentry": sentry.eid, "entrant": entrant.eid, "lane": lane_index})
	_event("sentry_shot", {"sentry": sentry.eid, "target": entrant.eid, "lane": lane_index})
	_run_hooks(sentry, SigilDef.HOOK_OPPOSED, {"target": entrant})

func grant_random_card() -> void:
	_event("grant_random_card", {})

# ---- 敌方部署 ----
## v0.87 原作第一章节奏：每回合只补 1 张进预备区（明牌预告维持小窗口），
## 且预备区的牌要隔一回合才进入正式上阵区参战——不再一次补满 4 格把桌面堆满。
func refill_enemy_queue(max_count: int = 1) -> void:
	var before_q := _board_snapshot()
	var added := 0
	for i in range(LANES):
		if added >= max_count:
			break
		if enemy_queue[i] == null and not enemy_deck.is_empty():
			var card_id: String = String(enemy_deck.pop_front())
			var c := Creature.new(card_id, "enemy")
			enemy_queue[i] = c
			added += 1
	if added > 0:
		_record_step("queue", before_q, {"lane": -1, "count": added})
	_event("render_board", {})

## v0.87：每回合最多 1 张从预备区转入正式上阵区（原作"预告一回合后参战"）。
func deploy_enemy_queue(max_count: int = 1) -> void:
	var before_d := _board_snapshot()
	var placed := 0
	for i in range(LANES):
		if placed >= max_count:
			break
		if enemy_lanes[i] == null and enemy_queue[i] != null:
			enemy_lanes[i] = enemy_queue[i]
			enemy_queue[i] = null
			placed += 1
			_trigger_opposing_sentry(enemy_lanes[i], i)   # v0.92 哨兵：敌方上场触发对位哨兵
	if placed > 0:
		_record_step("deploy", before_d, {"lane": -1, "count": placed, "side": "enemy"})
	_event("render_board", {})

## v0.89 地形卡：战斗/事件把地形横躺放到某方某格（占格、挡攻击、不可献祭）。
## terrain_id 必须是 CardCatalog 里 terrain=true 的卡；目标格已有造物则放置失败。
func place_terrain(terrain_id: String, side: String, lane: int) -> bool:
	var card := CardCatalog.by_id(terrain_id)
	if card.is_empty() or not bool(card.get("terrain", false)):
		push_warning("place_terrain: 非地形卡 %s" % terrain_id)
		return false
	if lane < 0 or lane >= LANES:
		return false
	var dest: Array = player_lanes if side == "player" else enemy_lanes
	if dest[lane] != null and not (dest[lane] as Creature).dead:
		return false   # 格子被占，横躺失败
	var t := Creature.new(terrain_id, side)
	dest[lane] = t
	_log(0, "地形横躺 %s → %s %d格" % [t.name, side, lane], {"terrain": terrain_id, "side": side, "lane": lane})
	_event("terrain_placed", {"terrain": terrain_id, "side": side, "lane": lane})
	_event("render_board", {})
	return true

func setup_first_turn() -> void:
	refill_enemy_queue(1)
	deploy_enemy_queue(1)
	refill_enemy_queue(1)
	turn = 1
	_cards_played_this_turn = 0
	# v0.129 终局加注：首领开场召一层镜像（玩家尚未出牌时用默认强度）。
	if final_mirror > 0 and not boss.is_empty():
		activate_mirror()
	_event("turn_start", {"turn": 1})
	draw_to_target()   # v0.69：首回合起手抽满 5 张（单一牌组，不再二选一）
	_event("render_board", {})

func start_turn() -> void:
	turn += 1
	_cards_played_this_turn = 0
	items.reset_turn()
	hammer_used_this_turn = not items.can_use(ItemCatalog.ID_HAMMER)
	resources.start_turn()
	refill_enemy_queue(1)
	_log(1, "回合 %d 开始" % turn, {"turn": turn, "energy": resources.energy,
		"energyCap": resources.energy_cap, "scale": scale})
	_event("turn_start", {"turn": turn})
	draw_to_target()   # 每回合抽满 5 张
	_event("render_board", {})

# ---- 统一回合引擎 ----
func resolve_turn() -> void:
	if over:
		return
	# v0.87：录制演出时间线（同步结算照旧，测试契约不变）。
	fx_timeline.clear()
	_fx_seq = 0
	recording_fx = true
	_set_phase(PHASE_END_TURN)
	end_turn()
	if over:
		_finish_resolution()
		return
	_set_phase(PHASE_PLAYER_ATTACK)
	player_attack()
	if over:
		_finish_resolution()
		return
	_set_phase(PHASE_ENEMY_DEPLOY)
	# v0.118 沙漏：对手跳过整回合——不部署、不攻击，仅记录跳过并清标志。
	if enemy_skip_turn:
		_log(1, "沙漏生效：对手跳过本回合（不部署不攻击）", {})
		_event("enemy_skip_turn", {})
		_record_step("enemySkip", _board_snapshot(), {})
		enemy_skip_turn = false
	else:
		deploy_enemy_queue(1)   # v0.87：原作每回合仅 1 张预备→上场
		_set_phase(PHASE_ENEMY_ATTACK)
		enemy_attack()
	if over:
		_finish_resolution()
		return
	_set_phase(PHASE_START_TURN)
	start_turn()
	_set_phase(PHASE_IDLE)
	_finish_resolution()

func _finish_resolution() -> void:
	recording_fx = false
	# 末尾追加终态，供回放收尾时对齐棋盘（含抽牌后的手牌/天平）。
	var final: Dictionary = {"seq": _fx_seq + 1, "kind": "final",
		"before": _board_snapshot(), "after": _board_snapshot(),
		"scale_before": scale, "scale_after": scale, "balance": scale}
	fx_timeline.append(final)
	_event("turn_resolved", {"timeline": fx_timeline, "turn": turn})

func _set_phase(p: String) -> void:
	phase = p
	_log(0, "阶段 → %s" % p, {"phase": p})

# ---- 天气 ----
func apply_weather() -> void:
	var wid := String(weather.get("id", ""))
	match wid:
		"rain":
			# v0.96 恢复设计文档 4.5 的「雨」（与 acid_rain 酸雨是两种独立天气）。
			# 每回合末给双方造物叠 1 层寒冷并挂 cold 印记；满 5 层的延缓在 _attack_side 处理。
			# v0.96.1：移除设计文档里的「清燃烧 2 层」——本作无燃烧造物印记，是死代码。
			for side in ["player", "enemy"]:
				for c in lane(side):
					if c == null:
						continue
					c.status["cold"] = int(c.status.get("cold", 0)) + 1
					c.add_sigil("cold")
		"acid_rain":
			for side in ["player", "enemy"]:
				for c in lane(side):
					if c != null:
						c.status["corrosion"] = int(c.status.get("corrosion", 0)) + 1
						_run_hooks(c, SigilDef.HOOK_BEFORE_DEBUFF, {"debuffType": "corrosion"})
		"hail":
			for side in ["player", "enemy"]:
				for c in lane(side):
					if c != null:
						c.frozen = 1
		"sandstorm":
			# v0.93 原 1 点范围伤害保留（可命中无效造物）。
			for side in ["player", "enemy"]:
				for c in lane(side):
					if c != null:
						damage_creature(c, 1, "area")
			# v0.93 尘埃：先扣「上一回合已覆」的层（ceil(层/2) 伤、层 -1），再覆本回合新层。
			# 先扣后覆的顺序天然实现「隔一回合再扣」：本回合覆的层下回合才被扣。
			for side in ["player", "enemy"]:
				for c in lane(side):
					if c == null:
						continue
					var layers := int(c.status.get("dust", 0))
					if layers > 0:
						var tick := int(ceil(float(layers) / 2.0))
						c.status["dust"] = layers - 1
						_log(1, "%s 尘埃侵蚀 %d 伤（层 %d→%d）" % [c.name, tick, layers, layers - 1],
							{"eid": c.eid, "amount": tick, "layersAfter": layers - 1})
						_event("dust_tick", {"eid": c.eid, "amount": tick, "layersBefore": layers, "layersAfter": layers - 1})
						damage_creature(c, tick, "dust")
			# 覆层：已有尘埃印记（层数>0）再 +3，否则首次覆 3 层并挂印记。
			for side in ["player", "enemy"]:
				for c in lane(side):
					if c == null:
						continue
					var layers := int(c.status.get("dust", 0))
					c.status["dust"] = layers + 3
					c.add_sigil("dust")
		"thunderstorm":
			var all: Array = []
			for side in ["player", "enemy"]:
				for c in lane(side):
					if c != null:
						all.append(c)
			if not all.is_empty():
				damage_creature(all[_rand(all.size())], 2, "lightning")
		"blizzard":
			for side in ["player", "enemy"]:
				for c in lane(side):
					if c != null:
						c.temp_attack -= 1
		"tornado":
			# v0.140 用户亲创天气「龙卷风」：回合末给所有造物挂空袭(fly/凌空)，
			# 再全场 1 点伤害；带空袭者额外再 1 点。挂印记在前→此时全体都带空袭→每只固定 2 点
			# （用户拍板"全体固定2点"）。先收集列表，避免击杀触发亡语改动格子导致漏结算。
			var all: Array = []
			for side in ["player", "enemy"]:
				for c in lane(side):
					if c != null and not c.dead:
						all.append(c)
			# ① 全体挂空袭印记（原作 Airborne；本作 id=fly、中文"凌空"，无视对位造物攻击）
			for c in all:
				c.add_sigil("fly")
			_event("tornado_strike", {"count": all.size()})
			# ② 全场 1 点伤害
			for c in all:
				damage_creature(c, 1, "tornado")
			# ③ 带空袭者额外 1 点（此刻全体都带 fly，故全体各吃第 2 下；dead 守卫自动跳过第一击致死者）
			for c in all:
				if c.dead:
					continue
				if c.has_sigil("fly"):
					damage_creature(c, 1, "tornado")
		_:
			pass

func end_turn() -> void:
	_resolve_calamity()   # v0.95 灾祸：回合末若仍在手中，随机烧掉一张其他手牌
	apply_weather()
	for side in ["player", "enemy"]:
		for c in lane(side):
			if c == null or c.dead:
				continue
			if int(c.status.get("wear", 0)) > 0:
				damage_creature(c, int(c.status.get("wear", 0)), "wear")
			_run_hooks(c, SigilDef.HOOK_TURN_END)
			# v0.137 恐惧衰减：附加强度 −1 最多 3 回合，回合末 −1 层，归零则移除。
			if int(c.status.get("fear", 0)) > 0:
				var f := int(c.status.get("fear", 0)) - 1
				if f <= 0:
					c.status.erase("fear")
				else:
					c.status["fear"] = f
			c.clear_temp()
	resources.end_turn()
	resources.blood = 0
	_log(0, "回合 %d 结束" % turn, {"turn": turn, "scale": scale, "weather": weather.get("id", "")})
	_event("turn_end", {})
	# v0.132 疲劳：每 2 回合自伤天平 + 饥饿成长；若因此判负则不再跑 Boss 技能。
	_fatigue_tick()
	if over:
		return
	# Boss 回合末技能（养战争造物等）
	if not boss.is_empty() and String(boss.get("on_turn_end", "")) == "growWarCreature":
		_grow_war_creature()

func player_attack() -> void:
	_attack_side("player")

func enemy_attack() -> void:
	_attack_side("enemy")

## v0.87：逐格攻击并录制演出步骤（攻击者槽位/卡/攻，目标槽位，天平前后，目标是否死亡）。
func _attack_side(side_v: String) -> void:
	for i in range(LANES):
		var l := lane(side_v)
		var c: Creature = l[i]
		if c == null or c.dead:
			continue
		if c.is_terrain:
			continue   # v0.89 地形卡横躺，不主动攻击
		if c.frozen > 0:
			c.frozen -= 1
			continue
		# v0.96 寒冷：满 5 层则本次攻击延缓到下回合（跳过攻击 + 清零），与冻结同为跳过范式。
		if int(c.status.get("cold", 0)) >= 5:
			c.status["cold"] = 0
			_log(1, "%s 寒冷满层，攻击延缓到下回合" % c.name,
				{"eid": c.eid, "side": side_v, "lane": i})
			_event("cold_delay", {"eid": c.eid, "side": side_v, "lane": i})
			continue
		var def: String = opponent_side(side_v)
		var def_lane := lane(def)
		var target: Creature = def_lane[i] if i < LANES else null
		var before := _board_snapshot()
		var scale_b := scale
		var atk_snap := c.total_attack()
		attack_from(c, i)
		if recording_fx:
			var target_died := target != null and target.dead
			var target_eid := String(target.eid) if target != null else ""
			_record_step("attack", before, {
				"side": side_v, "lane": i, "card_id": c.card_id, "name": c.name,
				"attack": atk_snap, "target_lane": i,
				"target_eid": target_eid, "target_had": target != null,
				"target_died": target_died,
				"scale_before": scale_b, "scale_after": scale,
			})

func attack_from(attacker: Creature, lane_index: int) -> void:
	var defender_side := opponent_side(attacker.side)
	var defenders := lane(defender_side)
	# 机器攻击前烧燃料
	if String(attacker.runtime_cost.get("timing", "")) == "beforeAttack":
		if not consume_fuel(int(attacker.runtime_cost.get("amount", 1))):
			return
	var ctx := _run_hooks(attacker, SigilDef.HOOK_ATTACK, {"target": defenders[lane_index], "attackKind": "targeted"})
	var dmg := attacker.total_attack()
	if bool(ctx.get("attack_all_lanes", false)):
		for d in defenders:
			if d != null and not d.dead:
				damage_creature(d, dmg, "targeted")
	elif bool(ctx.get("ignore_blocker", false)) or bool(ctx.get("target_backline", false)):
		# v0.90 高跳 Mighty Leap：飞行造物攻击时，若对位造物带高跳则被其替挡，不掉天平。
		# 原作「A card bearing this sigil will block an opposing creature bearing the Airborne sigil」。
		# 仅挡飞行（ignore_blocker），不挡潜渊（target_backline）。
		var high_jumper: Creature = defenders[lane_index] if lane_index < LANES else null
		if bool(ctx.get("ignore_blocker", false)) and high_jumper != null and not high_jumper.dead and high_jumper.has_sigil("mightyleap"):
			_log(1, "高跳：%s 替挡了 %s 的飞行攻击" % [high_jumper.name, attacker.name],
				{"blocker": high_jumper.eid, "attacker": attacker.eid})
			_event("mightyleap_block", {"blocker": high_jumper.eid, "attacker": attacker.eid, "amount": dmg})
			damage_creature(high_jumper, dmg, "mightyleap")
		else:
			var target: Creature = defenders[lane_index] if lane_index < LANES and defenders[lane_index] != null else null
			if target == null:
				for d in defenders:
					if d != null and not d.dead:
						target = d
						break
			if target != null:
				damage_creature(target, dmg, "targeted")
			else:
				push_scale(attacker.side, dmg)
	else:
		var target: Creature = defenders[lane_index] if lane_index < LANES else null
		if target != null and not target.dead:
			damage_creature(target, dmg, "targeted")
			if target.has_sigil("thorns"):
				damage_creature(attacker, 1, "thorns")
		else:
			push_scale(attacker.side, dmg)
	# 绝命秒杀
	if bool(ctx.get("instant_kill_flag", false)):
		var t: Variant = ctx.get("target", null)
		if t != null:
			damage_creature(t, 999, "execute")
	# 多段打击
	var extra := int(ctx.get("extra_hits", 0))
	for k in range(extra):
		var t: Variant = defenders[lane_index] if lane_index < LANES else null
		if t != null and not (t as Creature).dead:
			damage_creature(t, dmg, "targeted")
	_run_hooks(attacker, SigilDef.HOOK_ADJACENT_ATTACK)
	# v0.92 脆骨：一次攻击完成后本造物死亡（即使被挡也算攻击；反伤致死者由 perish 的 dead 守卫去重）。
	_run_hooks(attacker, SigilDef.HOOK_AFTER_ATTACK)

# ---- 天平 ----
func push_scale(side_v: String, amount: int) -> void:
	var before := scale
	scale += amount if side_v == "player" else -amount
	# v0.127 玩家侧溢出伤害结晶为筹码候选（胜利才兑现；此处只累计）。
	if side_v == "player":
		chips_earned += maxi(0, amount)
	_log(1, "天平 %d → %d（%s 溢出 %d）" % [before, scale, side_v, amount],
		{"side": side_v, "amount": amount, "scaleBefore": before, "scaleAfter": scale})
	_event("scale_changed", {"scale": scale})
	if scale >= SCALE_WIN:
		end_battle("win")
	elif scale <= SCALE_LOSE:
		end_battle("lose")

# ---- 卡牌/道具派发 ----
# 手牌里 kind="item" 的卡牌（当前仅死亡卡 boss_death）打出时走此入口。
# 道具系统（ItemCatalog/ItemRuntime）只管物件道具（锤子），其派发在 hammer() 内。
func use_item(card_id: String, sacrifice_ids: Array = []) -> void:
	# 死亡卡是卡牌不是道具：直接按 id 派发，不经 ItemCatalog 反查（v0.100）。
	if card_id == "boss_death":
		if not sacrifice_ids.is_empty():
			use_death_card(String(sacrifice_ids[0]))
	# 其余 item 类卡牌在此扩展。

func use_death_card(target_eid: String) -> void:
	var dmg := 1 + _death_count
	var target := find_creature(target_eid)
	if target != null:
		damage_creature(target, dmg, "targeted")

## v0.124：本场真正用掉的消耗品 id（usage=once 且 used_total>0；锤子 per_turn 不算）。
## 战斗结束由 MapScreen 据此从 GameState 持久背包永久扣除——"用一次就没了"。
func consumed_items() -> Array:
	var out: Array = []
	for id in items.held_ids():
		var sid := String(id)
		if String(ItemCatalog.by_id(sid).get("usage", "")) != "once":
			continue
		if items.used_total(sid) > 0:
			out.append(sid)
	return out

# ---- v0.118 物件道具统一派发 ----
## UI 点桌上实体道具 → 调本入口。arg 语义按 id 不同：
##   bank/hourglass：忽略；scissors：目标 eid；mirror：牌组下标 int。
## 统一在这里 consume 次数（各效果方法只管效果，便于 headless 单测）。
## 返回是否成功（次数不足/目标非法/牌组越界均失败且不扣次数）。
func use_world_item(id: String, arg: Variant = null) -> bool:
	if not items.has(id) or not items.can_use(id):
		return false
	match id:
		ItemCatalog.ID_BANK:
			items.consume(id)
			resources.grant("bone", 4)
			_log(1, "存钱罐：摔碎陶罐 +4 骨头", {"bone": resources.bone})
			_event("item_bank", {"bone": 4})
		ItemCatalog.ID_SCISSORS:
			var target := find_creature(String(arg))
			if target == null or target.side != "enemy" or target.dead:
				return false   # 非法目标不扣次数
			items.consume(id)
			_log(1, "剪刀：剪断敌方 %s" % target.name, {"eid": target.eid})
			kill_creature(target, "scissors")
			_event("item_scissors", {"eid": target.eid, "name": target.name})
		ItemCatalog.ID_HOURGLASS:
			items.consume(id)
			enemy_skip_turn = true
			_log(1, "沙漏：对手下一整回合跳过", {})
			_event("item_hourglass", {})
		ItemCatalog.ID_MIRROR:
			var idx := int(arg)
			if idx < 0 or idx >= main_deck.size():
				return false   # 越界不扣次数
			items.consume(id)
			var entry := _normalize(main_deck[idx])
			main_deck.remove_at(idx)
			hand.append(entry)
			_log(1, "搜牌镜：从牌组取回 %s" % String(entry.get("id", "")), {"id": entry.get("id", "")})
			_event("item_mirror", {"id": entry.get("id", "")})
		_:
			return false
	return true

## 搜牌镜用：牌组当前可搜的牌（去重前的原始条目，UI 展示卡名/攻血/印记）。
func mirror_deck_entries() -> Array:
	return main_deck.duplicate(true)

# ---- Boss ----
func _grow_war_creature() -> void:
	var best: Creature = null
	for c in enemy_lanes:
		if c != null and not c.dead and (best == null or c.total_attack() > best.total_attack()):
			best = c
	if best != null:
		best.permanent_attack += 1
		best.max_health += 1
		best.health += 1
		_event("boss_grow", {"eid": best.eid})

# ---- v0.137 死亡骑士「死亡连锁」----
## 设计文档 8.5.2：任意造物死亡（敌我皆算）→ 敌方全场 +1/+1 无上限；
## 同时给所有玩家造物各扣 1 血 + 附「恐惧」（力量 −1，3 回合，重置不叠加）；
## 被扣死的玩家造物再触发，一路连锁到玩家造物全灭。
## 收敛：嵌套死亡只 _death_chain_pending += 1，不递归；主循环按轮批量清算，
## 每轮清空 pending 再处理，DEATH_CHAIN_MAX_STEPS 兜底防病态循环。
func _death_knight_notify(creature: Creature, cause: String) -> void:
	if boss.is_empty() or String(boss.get("on_death", "")) != "buffAllEnemies":
		return
	if over:
		return
	_death_chain_pending += 1
	_log(1, "死亡连锁入队：%s（%s），待清算 %d" % [creature.name, cause, _death_chain_pending],
		{"eid": creature.eid, "side": creature.side, "cause": cause, "pending": _death_chain_pending})
	_death_chain_resolve()

func _death_chain_resolve() -> void:
	if _death_chain_resolving:
		return   # 嵌套调用只入队，由外层主循环继续清算
	_death_chain_resolving = true
	var steps := 0
	while _death_chain_pending > 0 and steps < DEATH_CHAIN_MAX_STEPS and not over:
		steps += 1
		var batch := _death_chain_pending
		_death_chain_pending = 0
		_death_chain_step(batch, steps)
	_death_chain_resolving = false
	if _death_chain_pending > 0:
		_log(2, "死亡连锁达上限 %d 步，强制收敛（残留 %d）" % [steps, _death_chain_pending],
			{"steps": steps, "pending": _death_chain_pending})

## 单轮死亡连锁：敌方全场永久 +1/+1、玩家全场各扣 1 血并附恐惧 3 回合。
## 快照存活列表再操作，避免 damage_creature 内 kill→remove 改变数组。
func _death_chain_step(batch: int, step: int) -> void:
	var enemy_alive: Array[Creature] = []
	for c in enemy_lanes:
		if c != null and not c.dead:
			enemy_alive.append(c)
	for c in enemy_alive:
		c.permanent_attack += 1
		c.max_health += 1
		c.health += 1
	var player_alive: Array[Creature] = []
	for c in player_lanes:
		if c != null and not c.dead:
			player_alive.append(c)
	for c in player_alive:
		if c.dead:
			continue
		c.status["fear"] = 3   # 重置为 −1 并重新计 3 回合，不叠加
		damage_creature(c, 1, "death_chain")
	_event("death_chain", {"batch": batch, "step": step,
		"enemyBuffed": enemy_alive.size(), "playerHit": player_alive.size()})
	_log(1, "死亡连锁第 %d 轮：敌方 %d 只 +1/+1，玩家 %d 只各 −1 血 + 恐惧" % [
		step, enemy_alive.size(), player_alive.size()],
		{"step": step, "batch": batch, "enemyBuffed": enemy_alive.size(), "playerHit": player_alive.size()})

func activate_mirror() -> void:
	mirror_active = true
	var pc: Array = []
	for c in player_lanes:
		if c != null and not c.dead:
			pc.append(c)
	var atk := 2
	var hp := 2   # v0.129 开场召镜像时玩家尚未出牌：给一组基线数值，保证镜像可见。
	var all_sigils: Array = []
	if not pc.is_empty():
		atk = 0
		hp = 0
		for c in pc:
			atk += (c as Creature).total_attack()
			hp += (c as Creature).health
		atk = maxi(1, roundi(float(atk) / pc.size()))
		hp = maxi(1, roundi(float(hp) / pc.size()))
		for c in pc:
			for s in (c as Creature).sigils:
				if not all_sigils.has(s):
					all_sigils.append(s)
	var registry := _sigil_registry()
	for i in range(LANES):
		var m := Creature.new("larva", "enemy")
		m.name = "镜像"
		m.attack = atk
		m.health = hp
		m.max_health = hp
		for s in all_sigils:
			if registry != null:
				var def := registry.get_def(String(s))
				if def != null and def.exclusive:
					continue
			m.add_sigil(String(s))
		m.status["mirror_guard"] = true
		enemy_lanes[i] = m
		enemy_queue[i] = null
	_event("render_board", {})

## v0.110 死亡牌永久损伤报告：供视图层战后写回牌组真源。
## 棘轮规则：战后值 = min(战前, 战中最低)；增益（战中>战前）不固化。
func deathcard_wear_report() -> Dictionary:
	var out := {}
	for uid in deathcard_vitals.keys():
		var v: Dictionary = deathcard_vitals[uid]
		var bh := int(v.get("before_hp", 0))
		var mh := int(v.get("min_hp", bh))
		out[uid] = {
			"name": String(v.get("name", "")),
			"before_hp": bh,
			"before_atk": int(v.get("before_atk", 0)),
			"min_hp": mini(bh, mh),
			"min_atk": int(v.get("min_atk", 0)),
		}
	return out

## v0.127 本场可结晶的筹码数：仅胜利兑现，失败返回 0。
func earned_chips() -> int:
	return chips_earned if result == "win" else 0

func end_battle(result_v: String, meta: Dictionary = {}) -> void:
	if over:
		return
	over = true
	result = result_v
	_set_phase(PHASE_OVER)
	_log(1, "战斗%s" % ("胜利" if result_v == "win" else "失败"),
		{"result": result_v, "meta": meta, "turn": turn, "scale": scale, "boss": boss.get("id", "")})
	_event("battle_over", {"result": result_v, "meta": meta})

func snapshot() -> Dictionary:
	var p: Array = []
	var e: Array = []
	var q: Array = []
	for c in player_lanes:
		p.append(c.snapshot() if c != null else null)
	for c in enemy_lanes:
		e.append(c.snapshot() if c != null else null)
	for c in enemy_queue:
		q.append(c.snapshot() if c != null else null)
	return {"id": id, "phase": phase, "scale": scale, "turn": turn,
		"weather": weather.get("id", ""), "player": p, "enemy": e, "enemyQueue": q,
		"resources": resources.snapshot(), "hand": hand.duplicate(true),
		"items": items.snapshot(),
		"burnedThisBattle": burned_this_battle.duplicate(),
		"over": over, "result": result, "boss": boss.get("id", ""),
		"bossCandles": boss_candles, "bossPhase": boss_phase,
		"mirrorActive": mirror_active, "enemySkipTurn": enemy_skip_turn,
		"fatigueActive": fatigue_active, "fatigueTurns": fatigue_turns,
		"deathChainPending": _death_chain_pending,
		"hookTrace": hook_trace.slice(-80)}
