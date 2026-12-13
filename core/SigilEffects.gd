class_name SigilEffects
extends RefCounted
## 印记结算逻辑 —— 照搬 JS src/data/sigils.js 的 41 个 apply(ctx) 函数，逐条对应、不改机制。
## ctx 是 Battle._make_ctx 产出的字典：含 self(Creature) 与各动作 Callable。
## 用字符串 id → Callable 注册，注入到 SigilDef.apply。

static func install(registry: SigilRegistry) -> void:
	var effects := _table()
	for def in registry.all_defs():
		var d: SigilDef = def
		if effects.has(d.id):
			d.apply = effects[d.id]

static func _table() -> Dictionary:
	return {
		# ---- 攻击强化 ----
		"adjacent_fire": func(ctx: Dictionary): _add_atk(ctx, 1),
		"war_ardor": func(ctx: Dictionary): _add_atk(ctx, 1, {"permanent": true}),
		"triple_strike": func(ctx: Dictionary): ctx["extra_hits"] = 2,
		"gather_edge": func(ctx: Dictionary): _add_atk(ctx, 2),
		"break_armor": func(ctx: Dictionary): ctx["ignore_armor"] = true,
		# ---- 防御生存 ----
		"first_shell": func(ctx: Dictionary):
			var s: Creature = ctx["self"]
			if not s.first_shell_used and int(ctx.get("damage", 0)) > 0:
				s.first_shell_used = true
				ctx["damage"] = 0,
		"hard_bone": func(ctx: Dictionary): (ctx["add_health"] as Callable).call(2),
		"ember": func(ctx: Dictionary): (ctx["damage_adjacent"] as Callable).call(1),
		"cast_iron": func(ctx: Dictionary):
			if String(ctx.get("debuff_type", "")) != "damage": ctx["blocked"] = true,
		"rot_immune": func(ctx: Dictionary):
			if String(ctx.get("debuff_type", "")) == "corrosion": ctx["blocked"] = true,
		# ---- 资源产出 ----
		"blood_surge": func(ctx: Dictionary): (ctx["grant_resource"] as Callable).call("blood", 2),
		"bone_shatter": func(ctx: Dictionary): (ctx["grant_resource"] as Callable).call("bone", 2),
		"gather_energy": func(ctx: Dictionary): (ctx["grant_resource"] as Callable).call("energy", 1),
		# ---- 衍生物生成 ----
		"brood": func(ctx: Dictionary): (ctx["summon_token"] as Callable).call(ctx["self"].side, "larva", 1),
		"split": func(ctx: Dictionary):
			(ctx["summon_token"] as Callable).call(ctx["self"].side, "spawn", 1)
			(ctx["summon_token"] as Callable).call(ctx["self"].side, "spawn", 1),
		"legacy": func(ctx: Dictionary): (ctx["summon_token"] as Callable).call(ctx["self"].side, "larva", 1),
		"swarm": func(ctx: Dictionary):
			(ctx["summon_token"] as Callable).call(ctx["self"].side, "bee", 1)
			(ctx["summon_token"] as Callable).call(ctx["self"].side, "bee", 1),
		# ---- 负面施加 ----
		"intimidate": func(ctx: Dictionary): (ctx["debuff_opponent"] as Callable).call("attackDown", 1),
		"freeze": func(ctx: Dictionary): (ctx["debuff_opponent"] as Callable).call("freeze", 1),
		"wear": func(ctx: Dictionary): (ctx["debuff_opponent"] as Callable).call("wear", 1),
		"bind": func(ctx: Dictionary): (ctx["debuff_opponent"] as Callable).call("bind", 1),
		"sharpen": func(ctx: Dictionary): (ctx["debuff_opponent"] as Callable).call("attackDown", 1),
		# ---- 位移站位 ----
		"skirmish": func(ctx: Dictionary): (ctx["try_move"] as Callable).call(),
		"fly": func(ctx: Dictionary): ctx["ignore_blocker"] = true,
		"dive": func(ctx: Dictionary): ctx["target_backline"] = true,
		"leap": func(ctx: Dictionary): (ctx["try_move"] as Callable).call(),
		"pierce": func(ctx: Dictionary):
			ctx["ignore_blocker"] = true
			ctx["target_backline"] = true,
		# ---- 触发连锁 ----
		# v0.93 对齐原作 Detonator(ID52)：对位(面前)+本方左右相邻各 10 伤；献祭/锤子/正常/酸雨全触发。
		"detonate": func(ctx: Dictionary): (ctx["detonate_blast"] as Callable).call(10),
		"echo": func(ctx: Dictionary): (ctx["buff_random_hand"] as Callable).call(1),
		"funeral_glow": func(ctx: Dictionary): (ctx["buff_adjacent"] as Callable).call(1),
		"chain_death": func(ctx: Dictionary): _add_atk(ctx, 1, {"cap": 5}),
		"metamorph": func(ctx: Dictionary):
			_add_atk(ctx, 1)
			(ctx["add_health"] as Callable).call(1),
		# ---- 特殊终结 ----
		"fatal": func(ctx: Dictionary): (ctx["instant_kill"] as Callable).call(2),
		"drain": func(ctx: Dictionary): _add_atk(ctx, 1),
		"sweep": func(ctx: Dictionary): ctx["attack_all_lanes"] = true,
		"last_candle": func(ctx: Dictionary):
			_add_atk(ctx, 2)
			(ctx["add_health"] as Callable).call(2),
		"innate": func(ctx: Dictionary): ctx["force_draw"] = true,
		# ---- v1.4 转入 ----
		# v0.95 伙伴：按携带者种族召唤同族造物；无族则由 Battle 随机择族召唤一只。
		"partner": func(ctx: Dictionary):
			var c := ctx["self"] as Creature
			var tribe := String(CardCatalog.by_id(c.card_id).get("tribe", TribeCatalog.NONE))
			(ctx["summon_tribe"] as Callable).call(c.side, tribe),
		"gift_box": func(ctx: Dictionary):
			if not bool(ctx.get("died_by_corrosion", false)):
				(ctx["grant_random_card"] as Callable).call(),
		"consume": func(ctx: Dictionary): (ctx["remove_from_battle_this_run"] as Callable).call(),
		# ---- v0.86 新增（可转移）----
		"worthy_sacrifice": func(ctx: Dictionary): pass,  # 数值在 Battle._single_sacrifice_value 里算，hook 仅占位
		# v0.90：酸雨致死时亡语照常触发，但回手牌本场抹除不死之虫；普通死亡/献祭不变。
		"unkillable": func(ctx: Dictionary): (ctx["return_to_hand"] as Callable).call(bool(ctx.get("died_by_corrosion", false))),
		# v0.90 高跳：挡飞行判定在 Battle.attack_from 里硬编码（需对位格信息），hook 仅占位。
		"mightyleap": func(ctx: Dictionary): pass,
	# v0.90 钢夹：死亡时对位一同死亡 + 获得一张毛皮（动作在 Battle._steel_trap_kill）。
	"steel_trap": func(ctx: Dictionary): (ctx["steel_trap_kill"] as Callable).call(),
	# ---- v0.92 照搬原作 ----
	# 脆骨：攻击完成后死亡（含产骨/死亡事件，走 kill_creature；献祭路径不跑 HOOK_AFTER_ATTACK 故不触发）。
	"brittle": func(ctx: Dictionary): (ctx["perish"] as Callable).call("brittle"),
	# 哨兵：对移入对位的造物造成 1 伤（target 由 Battle._trigger_opposing_sentry 传入）。
	"sentry": func(ctx: Dictionary): (ctx["sentry_shot"] as Callable).call(),
	# v0.93 尘埃：覆层/扣血全在 Battle.apply_weather 的 sandstorm 分支硬编码，hook 仅占位。
	"dust": func(ctx: Dictionary): pass,
	# v0.96 寒冷：叠层在 Battle.apply_weather 的 rain 分支、延缓攻击在 _attack_side 硬编码，hook 仅占位。
	"cold": func(ctx: Dictionary): pass,
	# ---- v0.94 ----
	# 厌恶 Repulsive（原作饥饿携带）：敌方造物无法「主动攻击」此牌——造物的指明攻击伤害归零。
	# 与 invalid 同机制：只挡 targeted（造物/指定攻击），天气/闪电/自爆/范围/反伤照常。
	"repulsive": func(ctx: Dictionary):
		if String(ctx.get("attack_kind", "")) == "targeted": ctx["damage"] = 0,
	# 僵尸进程毁灭语（HOOK_DESTROYED，献祭/战死/锤/酸雨全触发）：原地留一个 D进程。
	"zombie_spawn": func(ctx: Dictionary): (ctx["spawn_in_place"] as Callable).call("d_process", 1),
	# ---- 专属 ----
	# v0.130 审判双印记：仁慈 priority=100 先触发（全场+1/+1），审判 priority=50 后触发。
	# 因仁慈把全场攻击都 +1，审判的"秒杀攻>0"将抹除场上其余全部造物——正是"不公天平"的黑色幽默。
		"mercy": func(ctx: Dictionary): (ctx["bless_all_field"] as Callable).call(),
		"judgement": func(ctx: Dictionary):
			(ctx["judge_smite_field"] as Callable).call()
			(ctx["self_smite"] as Callable).call(),
		"black_plague": func(ctx: Dictionary):
			var s: Creature = ctx["self"]
			var layers := int(s.status.get("_plague", 3))
			(ctx["deal_self_damage"] as Callable).call(layers, "plague")
			s.status["_plague"] = layers + 1,
		"invalid": func(ctx: Dictionary):
			if String(ctx.get("attack_kind", "")) == "targeted": ctx["damage"] = 0,
		"corrosion": func(ctx: Dictionary): ctx["ignore_defense"] = true,
		"hunger": func(ctx: Dictionary):
			var s: Creature = ctx["self"]
			var layers := int(s.status.get("_hunger", 0)) + 1
			s.status["_hunger"] = layers
			if layers == 8: s.attack = 0
			if layers >= 8: (ctx["deal_self_damage"] as Callable).call(1, "hunger"),
	}

static func _add_atk(ctx: Dictionary, n: int, opts: Dictionary = {}) -> void:
	(ctx["add_attack"] as Callable).call(n, opts)
