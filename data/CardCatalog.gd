class_name CardCatalog
extends RefCounted
## 卡牌运行时数据表 —— 照搬 JS src/data/cards.js 的 22 张真实卡（id/名/印记/专名不变）。
##
## v0.85 起：9 种真实动物的 attack/health 按 RealWorldStats 现实基准 + 对数压缩公式推导，
## 不再照搬原作拍脑袋数值；虚构造物（石傀/骷髅/燃料/机器/衍生物/Boss/道具）保持设计值。
## 费用按现实「捕捉/驯养代价」公式推导，骨系（渡鸦/石傀）保留 bone 世界观设定。
## 每个数值可复现：见 data/RealWorldStats.gd 与 tools/test_realworld.gd 公式↔卡表一致性自检。

static func all() -> Array:
	return [
		# ---- 燃料/副牌堆基础（虚构造物，设计值，不入现实公式表）----
		# v0.86：燃料生物燃料血 1→2、骷髅亡灵 0攻→1攻（钙化坚硬却脆 1 血）。
		# 注意：献祭产血按原作固定 1/3（与血量脱钩），血量只影响生存，见 Battle.sacrifice_value。
		# v0.89：tribe 按用户规则——现实动物按现实种族；虚构/虚幻归 none。
		_card("fuel", "燃料", "fuel", null, 0, 2, [], "common", "生物燃料，无攻击但有 2 点韧性；献祭产 1 血。", TribeCatalog.NONE),
		# v0.139：用户拍板「亡灵那么脆却还能一直攻击，太强」→ 骷髅挂脆骨，攻击一次即自碎（不能持续输出）。
		_card("skeleton", "骷髅", "fuel", null, 1, 1, ["brittle"], "common", "亡灵残骨，钙化坚硬却极其脆：1 攻 1 血、脆骨——每次攻击后自己碎成骨堆（产 1 骨）。", TribeCatalog.NONE),
		_card("bee", "蜜蜂", "fuel", null, 1, 1, ["fly"], "common", "空袭单位。", TribeCatalog.INSECT),
		# ---- 基础造物（v0.85：真实动物攻/血按 RealWorldStats 现实推导，非照搬原作）----
		_card("rat", "老鼠", "creature", null, 1, 2, ["gift_box"], "common", "30g 的小型啮齿，弱小但携礼物盒。", TribeCatalog.SQUIRREL),
		_card("roach", "蟑螂", "creature", null, 1, 2, ["unkillable"], "common", "10g 几乎无害，但打不死：死后回到手中。", TribeCatalog.INSECT),
		_card("goat", "黑山羊", "creature", _cost("blood", 1), 0, 1, ["worthy_sacrifice"], "common", "最真的祭品：献祭时算作 3 点血（原作 Worthy Sacrifice）。", TribeCatalog.HOOF),
		_card("wolf", "灰狼", "creature", _cost("blood", 1), 3, 4, [], "common", "50-80kg、咬合700psi的群体猎手，强守卫。", TribeCatalog.DOG),
		_card("viper", "蝰蛇", "creature", _cost("blood", 1), 2, 2, ["wear"], "common", "毒液致命，但体型小。", TribeCatalog.REPTILE),
		_card("skunk", "臭鼬", "creature", _cost("blood", 1), 1, 3, ["intimidate"], "common", "食肉目鼬科，靠臭液自保，攻击弱。", TribeCatalog.DOG),
		_card("raven", "渡鸦", "creature", _cost("bone", 2), 2, 3, ["fly"], "rare", "1kg 的聪明飞鸟，靠俯冲而非蛮力。", TribeCatalog.FEATHER),
		_card("stag", "雄鹿", "creature", _cost("blood", 2), 3, 4, [], "rare", "200-400kg 的大型鹿，厚实但性情温和。", TribeCatalog.HOOF),
		_card("boar", "野猪", "creature", _cost("blood", 2), 4, 4, ["fatal"], "rare", "150kg 獠牙冲撞，现实中极危险。", TribeCatalog.HOOF),
		_card("moth", "飞蛾", "creature", _cost("energy", 1), 1, 1, ["fly"], "common", "<1g 无攻击器官，只能骚扰。", TribeCatalog.INSECT),
		_card("golem", "石傀", "creature", _cost("bone", 4), 4, 8, ["first_shell"], "rare", "不可献祭的高墙。", TribeCatalog.NONE, true),
		# ---- v0.90 用户拍板照搬原作：捕兽夹 Leaping Trap（0攻1血+高跳+钢夹+非献祭）----
		# 原作是捕兽人 Boss 的陷阱；本作玩家可通过事件/奖励获得，Boss 战敌方牌堆也布置。
		_card("leaping_trap", "捕兽夹", "creature", null, 0, 1, ["mightyleap", "steel_trap"], "common",
			"铁夹陷阱：0 攻 1 血，非献祭；高跳挡飞行，死亡时夹死对位并获得毛皮（原作 Leaping Trap）。", TribeCatalog.NONE, true),
		_card("pelt", "毛皮", "token", null, 0, 1, [], "token", "钢夹死亡的奖励衍生物（原作 Wolf Pelt）。", TribeCatalog.NONE),
		# ---- v0.92 照搬原作两个通用印记的原创承载卡（机制内核借原作，插画/命名全原创）----
		# 脆骨承载：原创骷髅系「骨枪兵」——高攻低血、脆骨，攻击后化作一堆骨头（产 1 骨）。
		_card("bone_lancer", "骨枪兵", "fuel", null, 3, 1, ["brittle"], "common",
			"残骨拼成的长枪兵，3 攻 1 血、脆骨：每次攻击后自己碎成骨堆（产 1 骨）。", TribeCatalog.NONE),
		# 哨兵承载：原创守场「哨戒木偶」——0 攻高血、哨兵，对位移入者免费射击 1 伤。
		_card("watch_doll", "哨戒木偶", "fuel", null, 0, 3, ["sentry"], "common",
			"钉在木桩上的警戒偶，0 攻 3 血、哨兵：有造物移入对位格便挨一记冷箭。", TribeCatalog.NONE),
		# ---- v0.94 僵尸进程：用户亲创「神卡」——脆骨 + 厌恶(原作 Repulsive) + 原地留 D进程 ----
		# 2 能量、2 攻 1 血。脆骨：攻击后自碎；厌恶：敌方造物无法主动攻击它；
		# 亡语：死亡后在原地留下一个 D进程(0/3)。命名/插画全原创，只借机制内核。
		_card("zombie_process", "僵尸进程", "creature", _cost("energy", 2), 2, 1,
			["brittle", "repulsive", "zombie_spawn"], "common",
			"不肯退出的进程：2 能量 2 攻 1 血，脆骨(攻击后自碎)、厌恶(敌方造物无法主动攻击)，死亡时在原地留下一个 D进程(0/3)。", TribeCatalog.NONE),
		_card("d_process", "D进程", "creature", null, 0, 3, [], "token",
			"僵尸进程死亡后原地残留的守护进程：0 攻 3 血，无攻击但占格挡路。", TribeCatalog.NONE),
		# ---- v0.95 灾祸：黄昏赌局「灾祸」条款塞进初始牌组的负面卡（用户亲创）----
		# 献祭 3 走本作既有 worthy_sacrifice（黑山羊同款），血量 1、0 攻。
		# rarity=special 不进 build_main_deck_ids 随机池；回合末若仍在手中，随机烧掉一张其他手牌。
		_card("calamity", "灾祸", "creature", null, 0, 1, ["worthy_sacrifice"], "special",
			"烫手的灾祸：0 攻 1 血，献祭时算作 3 点血；回合结束时若仍在手中，随机一张其他手牌将被点燃——本场战斗中消失，战后回归。", TribeCatalog.NONE),
		# ---- v0.110 虚无：死亡牌血尽后的终点形态 / 可转移的"永久删卡"印记载体 ----
		# 用户命题：0 费、0 攻 0 血、印记"虚无"——无论以何种方式获得，立即消失、移出牌组。
		# 叙事：连死亡都会死。死亡牌在战斗中被磨到 0 血→化为虚无→从牌组永久移除（衔尾蛇终点）。
		_card("void", "虚无", "creature", null, 0, 0, ["void"], "special",
			"虚无：0 费 0 攻 0 血，携带虚无印记——无论何时出现在牌组，立即消失、永久移出。死亡牌血尽后化为它，归于无。", TribeCatalog.NONE, true),
		# ---- v0.130 审判：用户亲创「伟大的卡牌」——2 能量 0 攻 3 血，双专属印记 ----
		# 仁慈先触发给全场 +1/+1；审判再秒杀所有 >0 攻造物（不分敌我、不留骨头、不触发亡语）后自毁。
		# 自毁只是本场离场，牌组真源不动——战后回归。rarity=special 不进随机池，仅特殊途径获得。
		_card("judgement", "审判", "creature", _cost("energy", 2), 0, 3,
			["mercy", "judgement"], "special",
			"审判：2 能量 0 攻 3 血。上场时仁慈先给全场造物各 +1/+1，审判再秒杀场上所有攻击>0的造物（不分敌我、不留骨头），随后自毁；战后回归。", TribeCatalog.NONE, true),
		# ---- v0.89 Terrain 地形卡：原作第一章横躺占格、挡攻击、不可献祭、不可主动打出 ----
		# 数值照原作：Grand Fir 0/3、Snowy Fir 0/4、Stump 0/4、Gold Nugget 0/2；
		# 均带 mightyleap(高跳) 原作印记（此处仅作标记，地形本身不会被打出）。
		_terrain("terrain_fir", "大树", 0, 3, "林地地形：0 攻 3 血，挡路，不可献祭。"),
		_terrain("terrain_snowfir", "雪松", 0, 4, "雪线地形：0 攻 4 血，更厚实的路障。"),
		_terrain("terrain_stump", "树墩", 0, 4, "捕兽人地形：0 攻 4 血，横躺挡路。"),
		_terrain("terrain_nugget", "金块", 0, 2, "矿工地形：0 攻 2 血，被变固定的造物。"),
		# ---- 蒸汽机器（框架示例，烧燃料上场）----
		_machine("steam_lance", "蒸汽长矛", _cost("fuel", 1), 4, 3, ["break_armor"], "rare",
			"上场献祭燃料；攻击前烧 1 燃料。", "machine", true, _cost("fuel", 1, "beforeAttack")),
		_machine("boiler", "锅炉", _cost("fuel", 1), 0, 5, ["bone_shatter"], "rare",
			"静置不烧燃料；死亡产骨。", "machine", true),
		# ---- 衍生物 ----
		_card("larva", "幼虫", "creature", null, 1, 1, [], "token", "衍生物。"),
		_card("spawn", "孳生体", "creature", null, 1, 1, [], "token", "衍生物。"),
		# v0.132 疲劳饥饿单位：牌堆耗尽后从灰烬里爬出，随空置回合变强。token 不进主牌池，
		# 只由 Battle 疲劳逻辑召唤到敌方空位；可被击杀，但饥饿本身持续到对局结束。
		_card("hunger_wraith", "饥饿", "creature", null, 1, 2, [], "token",
			"疲劳：牌堆耗尽时爬出，每 2 回合 +1/+1。太饿没力气战斗。"),
		# ---- 首领牌（用户亲创，永不进卡池，仅击败对应首领第 1 张固定奖励）----
		_boss_card("boss_war", "战争", _cost("blood", 2), 2, 3, [], "legendary", "war",
			"狂暴：击败敌方造物永久 +2 攻（本场）；击伤敌方造物 +1 临时攻（回合末消散）。"),
		_boss_card("boss_plague", "瘟疫", null, 1, 3, ["black_plague", "partner"], "legendary", "plague",
			"黑死病 + 伙伴（按携带者种族召唤一只同族造物；无族则随机择族召唤）。"),
		# v0.112 恢复用户原机制：首领牌是不可站场的道具牌——指定目标攻击，
		# 伤害=1+本场造物死亡数。禁止进入魔法阵与蒸汽水房（见 NodeScreen._card_picker 的 exclude_boss）。
		_boss_card("boss_death", "归墟", null, 0, 0, ["consume"], "legendary", "death",
			"任意造物死亡伤害 +1（初始 1）；使用时指定目标攻击。", "item"),
		_boss_card("boss_famine", "饥荒", null, 3, 4, ["hunger", "invalid"], "legendary", "famine",
			"手中仅此牌时可打出。饥饿 + 无效。"),
		# v0.97 移除命运之骰（道具牌），道具系统重构见 ItemCatalog。
	]

static func _card(id: String, name: String, kind: String, cost: Variant, attack: int, health: int,
		sigils: Array, rarity: String, desc: String, tribe: String = TribeCatalog.NONE, unsacrificable: bool = false) -> Dictionary:
	return {"id": id, "name": name, "kind": kind, "cost": cost, "attack": attack, "health": health,
		"sigils": sigils, "rarity": rarity, "desc": desc, "tribe": tribe,
		"unsacrificable": unsacrificable, "runtimeCost": null, "boss": "", "terrain": false}

## v0.89 地形卡：横躺占格、不可献祭、不可主动打出。用 kind="terrain" + terrain=true 标记，
## 不进玩家牌堆（build_main_deck_ids 过滤），只由战斗/事件按地形规则布置到棋盘。
static func _terrain(id: String, name: String, attack: int, health: int, desc: String) -> Dictionary:
	var d := _card(id, name, "terrain", null, attack, health, [], "terrain", desc, TribeCatalog.NONE, true)
	d["terrain"] = true
	return d

static func _machine(id: String, name: String, cost: Variant, attack: int, health: int,
		sigils: Array, rarity: String, desc: String, tribe: String, unsacrificable: bool,
		runtime_cost: Variant = null) -> Dictionary:
	var d := _card(id, name, "machine", cost, attack, health, sigils, rarity, desc, tribe, unsacrificable)
	d["runtimeCost"] = runtime_cost
	return d

static func _boss_card(id: String, name: String, cost: Variant, attack: int, health: int,
		sigils: Array, rarity: String, boss: String, desc: String, kind: String = "creature") -> Dictionary:
	var d := _card(id, name, kind, cost, attack, health, sigils, rarity, desc)
	d["boss"] = boss
	return d

static func _item(id: String, name: String, sigils: Array, rarity: String, desc: String) -> Dictionary:
	return _card(id, name, "item", null, 0, 0, sigils, rarity, desc)

static func _cost(resource: String, amount: int, timing: String = "") -> Dictionary:
	return {"resource": resource, "amount": amount, "timing": timing}

static func by_id(id: String) -> Dictionary:
	for c in all():
		if String(c.get("id", "")) == id:
			return c
	return {}

## v0.95 伙伴：按种族取可召唤的普通造物 id（排除 token/legendary/special/terrain/机器）。
## 供 Battle._summon_tribe 使用；每个现实种族至少有一张普通造物。
static func ids_by_tribe(tribe: String) -> Array:
	var out: Array = []
	for c in all():
		if String(c.get("tribe", TribeCatalog.NONE)) != tribe:
			continue
		if String(c.get("kind", "")) != "creature":
			continue
		if ["token", "legendary", "special", "terrain"].has(String(c.get("rarity", ""))):
			continue
		out.append(String(c.get("id", "")))
	return out

static func has(id: String) -> bool:
	return not by_id(id).is_empty()

static func display_name(id: String) -> String:
	var c := by_id(id)
	return String(c.get("name", id)) if not c.is_empty() else id

## 主牌堆构建：按稀有度过滤（不含 token/legendary/special，不含 machine）。照搬 JS buildMainDeck。
static func build_main_deck_ids() -> Array:
	var out: Array = []
	for c in all():
		var rarity := String(c.get("rarity", ""))
		if ["token", "legendary", "special", "terrain"].has(rarity):
			continue
		if String(c.get("kind", "")) == "machine":
			continue
		if bool(c.get("terrain", false)):
			continue
		out.append(String(c.get("id", "")))
	return out

static func boss_card_id(boss: String) -> String:
	for c in all():
		if String(c.get("boss", "")) == boss:
			return String(c.get("id", ""))
	return ""
