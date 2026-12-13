class_name SigilCatalog
extends RefCounted
## 印记运行时数据表 —— 照搬 JS src/data/sigils.js 的 45 条 + v0.86~v0.94 追加条目，
## id/name/category/desc/hook/exclusive/environmental 按原表移植；追加项均标注来源。
## 作用：给引雷池（thunder_pool）、魔法阵转移、节点对话显示印记名提供运行时数据。
## 战斗结算 apply 仍留空 Callable（战斗系统打磨中）；本表只提供定义与语义查询。

## 单例目录，供全局取用（GameState 启动时注册到 SigilRegistry）。
static func all_defs() -> Array:
	var out: Array = []
	# ---- 攻击强化 ----
	out.append(_def("adjacent_fire", "邻火", SigilDef.CAT_ATTACK, "相邻友方造物攻击时 +1", SigilDef.HOOK_ADJACENT_ATTACK))
	out.append(_def("war_ardor", "战意", SigilDef.CAT_ATTACK, "每次击败造物永久 +1 攻（本场）", SigilDef.HOOK_KILL))
	out.append(_def("triple_strike", "三途击", SigilDef.CAT_ATTACK, "攻击时额外多段打击", SigilDef.HOOK_ATTACK))
	out.append(_def("gather_edge", "蓄锋", SigilDef.CAT_ATTACK, "静置一回合后攻击 +2（下回合打出）", SigilDef.HOOK_TURN_END))
	out.append(_def("break_armor", "破坚", SigilDef.CAT_ATTACK, "攻击时无视对方减伤", SigilDef.HOOK_ATTACK))
	# ---- 防御生存 ----
	out.append(_def("first_shell", "初壳", SigilDef.CAT_DEFENSE, "首次受到的伤害完全无效（每场 1 次）", SigilDef.HOOK_BEFORE_DAMAGE))
	out.append(_def("hard_bone", "硬骨", SigilDef.CAT_DEFENSE, "上场时生命 +2", SigilDef.HOOK_PLAY))
	out.append(_def("ember", "余烬", SigilDef.CAT_DEFENSE, "死亡时对相邻敌方造物各 1 伤", SigilDef.HOOK_DEATH))
	out.append(_def("cast_iron", "铸铁身", SigilDef.CAT_DEFENSE, "免疫状态类负面（削攻/冻结/耗损/缚足），照常受伤", SigilDef.HOOK_BEFORE_DEBUFF))
	out.append(_def("rot_immune", "蚀免", SigilDef.CAT_DEFENSE, "免疫腐蚀（酸雨破防）", SigilDef.HOOK_BEFORE_DEBUFF))
	# ---- 资源产出 ----
	out.append(_def("blood_surge", "涌血", SigilDef.CAT_RESOURCE, "此造物死亡时产 2 血", SigilDef.HOOK_DEATH))
	out.append(_def("bone_shatter", "碎骨", SigilDef.CAT_RESOURCE, "此造物死亡时产 2 骨", SigilDef.HOOK_DEATH))
	out.append(_def("gather_energy", "聚能", SigilDef.CAT_RESOURCE, "上场时产 1 能量", SigilDef.HOOK_PLAY))
	# ---- 衍生物生成 ----
	out.append(_def("brood", "孵卵", SigilDef.CAT_TOKEN, "受伤时召唤一只衍生物", SigilDef.HOOK_DAMAGED))
	out.append(_def("split", "裂殖", SigilDef.CAT_TOKEN, "死亡时分裂出两个衍生物", SigilDef.HOOK_DEATH))
	out.append(_def("legacy", "遗嗣", SigilDef.CAT_TOKEN, "死亡时召唤一只幼虫", SigilDef.HOOK_DEATH))
	out.append(_def("swarm", "蜂拥", SigilDef.CAT_TOKEN, "上场时召唤两只衍生物", SigilDef.HOOK_PLAY))
	# ---- 负面施加 ----
	out.append(_def("intimidate", "怯敌", SigilDef.CAT_DEBUFF, "对位造物攻击 -1", SigilDef.HOOK_ATTACK))
	out.append(_def("freeze", "冰封", SigilDef.CAT_DEBUFF, "对位造物下回合无法攻击", SigilDef.HOOK_ATTACK))
	out.append(_def("wear", "耗损", SigilDef.CAT_DEBUFF, "对位造物每回合末 -1 生命", SigilDef.HOOK_TURN_END))
	out.append(_def("bind", "缚足", SigilDef.CAT_DEBUFF, "对位造物无法移动", SigilDef.HOOK_ATTACK))
	out.append(_def("sharpen", "夺锐", SigilDef.CAT_DEBUFF, "对位造物攻击永久 -1（本场）", SigilDef.HOOK_ATTACK))
	# ---- 位移站位 ----
	out.append(_def("skirmish", "游走", SigilDef.CAT_POSITION, "攻击后可移动到相邻空位", SigilDef.HOOK_ATTACK))
	out.append(_def("fly", "凌空", SigilDef.CAT_POSITION, "无视对位造物直接攻击对方", SigilDef.HOOK_ATTACK))
	out.append(_def("dive", "潜渊", SigilDef.CAT_POSITION, "可越过前排攻击后排", SigilDef.HOOK_ATTACK))
	out.append(_def("leap", "跃袭", SigilDef.CAT_POSITION, "攻击后可跳到相邻格", SigilDef.HOOK_ATTACK))
	out.append(_def("pierce", "穿阵", SigilDef.CAT_POSITION, "无视对位直接攻击，且忽略阻挡", SigilDef.HOOK_ATTACK))
	# ---- 触发连锁 ----
	out.append(_def("detonate", "殉爆", SigilDef.CAT_TRIGGER, "死亡时对位(面前)+本方左右相邻各 10 伤；献祭/锤子/战死/酸雨全触发", SigilDef.HOOK_DESTROYED))
	out.append(_def("echo", "回响", SigilDef.CAT_TRIGGER, "死亡时随机 1 张手牌 +1 攻", SigilDef.HOOK_DEATH))
	out.append(_def("funeral_glow", "献祭余辉", SigilDef.CAT_TRIGGER, "被献祭时相邻友方 +1 攻", SigilDef.HOOK_SACRIFICE))
	out.append(_def("chain_death", "连锁亡语", SigilDef.CAT_TRIGGER, "每个友方死亡本造物 +1 攻（上限 +5）", SigilDef.HOOK_ALLY_DEATH))
	out.append(_def("metamorph", "蜕变", SigilDef.CAT_TRIGGER, "在场撑过 1 回合永久 +1/+1", SigilDef.HOOK_TURN_END))
	# ---- 特殊终结 ----
	out.append(_def("fatal", "绝命", SigilDef.CAT_FINISH, "攻击生命 ≤2 的对位造物时直接秒杀", SigilDef.HOOK_ATTACK))
	out.append(_def("drain", "竭泽", SigilDef.CAT_FINISH, "牌堆抽空后每抽 1 张本造物 +1 攻", SigilDef.HOOK_DRAW_FATIGUE))
	out.append(_def("sweep", "横扫", SigilDef.CAT_FINISH, "攻击时同时打敌方全场 4 格", SigilDef.HOOK_ATTACK))
	out.append(_def("last_candle", "终烛", SigilDef.CAT_FINISH, "蜡烛熄灭进入最后机会时 +2/+2", SigilDef.HOOK_LAST_CANDLE))
	out.append(_def("innate", "固有", SigilDef.CAT_FINISH, "摸手牌时必定摸到这张", SigilDef.HOOK_DRAW))
	# ---- v1.4 转入的普通印记 ----
	out.append(_def("partner", "伙伴", SigilDef.CAT_TOKEN,
		"上场时召唤一只同族造物；携带者无族则随机择一个现实种族召唤（v0.95 按用户规则重做）", SigilDef.HOOK_PLAY))
	out.append(_def("gift_box", "礼物盒", SigilDef.CAT_TRIGGER, "携带者死亡时玩家获得随机一张卡；酸雨腐蚀致死不给", SigilDef.HOOK_DEATH))
	out.append(_def("consume", "消耗", SigilDef.CAT_FINISH, "使用后/死亡后本场不再出现，战斗结束回归", SigilDef.HOOK_USE))
	# ---- v0.110 虚无：死亡牌血尽终点 / 永久删卡的印记载体 ----
	# "无论以哪种方式获得携带该印记的卡牌，立即消失、移出牌组；出现在牌组时也立即移除"。
	# 效果不在战斗 hook，而在入组层（Deck/Collection.add + 战后写回）拦截；此处提供定义/显示名。
	out.append(_def("void", "虚无", SigilDef.CAT_FINISH,
		"携带此印记的卡牌无论何时出现在牌组，立即消失、永久移出（死亡牌血尽后化为虚无）",
		SigilDef.HOOK_USE))
	# ---- v0.86 用户纠错后新增（查证 Fandom/purefunc/speedrun.com，均非专属可转移）----
	# 三血献祭 Worthy Sacrifice：献祭时算 3 血而非 1 血（黑山羊等）。
	out.append(_def("worthy_sacrifice", "三血献祭", SigilDef.CAT_RESOURCE,
		"此造物被献祭时算作 3 点血，而非 1 点", SigilDef.HOOK_SACRIFICE))
	# 不死之虫 Unkillable：死亡（含献祭）后回手。蟑螂只是两大来源之一（另一为衔尾蛇），
	# 可经图腾/篝火转移到别的卡上——所以非 exclusive，能进池、可转移。
	out.append(_def("unkillable", "不死之虫", SigilDef.CAT_FINISH,
		"死亡后回到手牌，可再次打出（献祭也回手）；可转移到其他卡", SigilDef.HOOK_DEATH, false, false))
	# ---- v0.90 用户拍板照搬原作的两个印记（Fandom/purefunc/Fextralife 查证）----
	# 高跳 Mighty Leap：原作是「挡飞行」防御印记（codeName Reach），不是跳格。
	# 本作已有的 leap「跃袭」=攻击后跳格，是不同机制，保留不动；此条新增，id 用 mightyleap 区分。
	out.append(_def("mightyleap", "高跳", SigilDef.CAT_DEFENSE,
		"对位飞行造物攻击时由本造物替挡，天平不掉血（原作 Mighty Leap）", SigilDef.HOOK_BEFORE_DAMAGE, false, false))
	# 钢夹 Steel Trap：原作「死亡时对位造物一同死亡，并获得一张毛皮」。
	out.append(_def("steel_trap", "钢夹", SigilDef.CAT_TRIGGER,
		"本造物死亡时对位造物一同死亡，并获得一张毛皮（原作 Steel Trap）", SigilDef.HOOK_DEATH, false, false))
	# ---- v0.92 照搬原作的两个通用印记（purefunc/Fandom/Fextralife 查证，均可转移、非专属）----
	# 脆骨 Brittle（ID35，SP -2）：攻击后本造物死亡，"化作一堆骨头"。骷髅/亡灵系常带，产骨流核心。
	# 原作即使被 Repulsive 挡着没造成伤害仍会死；v0.94 起本作已有 Repulsive（厌恶），攻击发生即触发。
	out.append(_def("brittle", "脆骨", SigilDef.CAT_TRIGGER,
		"完成攻击后本造物死亡，并产 1 骨（原作 Brittle；献祭不触发）", SigilDef.HOOK_AFTER_ATTACK, false, false))
	# 哨兵 Sentry（ID62，SP 3）：有造物移入对位格时，对其造成 1 伤。
	# 原作叫 Sentry Drone 的 0/1 科技卡是第二/三章的具体表达，不搬；只搬通用印记内核。
	out.append(_def("sentry", "哨兵", SigilDef.CAT_TRIGGER,
		"有造物移入本造物对位格时，对其造成 1 伤（原作 Sentry）", SigilDef.HOOK_OPPOSED, false, false))
	# ---- v0.94 照搬原作 Repulsive（愤怒/厌恶情绪，ID21）——疲劳惩罚「饥饿」所带印记 ----
	# 原作：敌方造物不会主动攻击带此印记的牌；道具/尖刺反伤/天气/自爆仍能打到。
	# 与已有「无效」机制近似（都挡 targeted 指定攻击），但依用户点名独立为原作印记，非专属可转移。
	out.append(_def("repulsive", "厌恶", SigilDef.CAT_DEFENSE,
		"敌方造物无法主动攻击此牌（原作 Repulsive/厌恶情绪，饥饿携带）；天气/自爆/范围/反伤仍生效",
		SigilDef.HOOK_BEFORE_DAMAGE, false, false))
	# 僵尸进程专属毁灭语：死亡/献祭/锤击后在原地留下一个 D进程（0/3）。
	# 挂 HOOK_DESTROYED 而非 HOOK_DEATH——前者在献祭+战死+锤+酸雨全部毁灭路径都跑（v0.93 无差别规则）。
	out.append(_def("zombie_spawn", "残留进程", SigilDef.CAT_TRIGGER,
		"僵尸进程死亡/献祭时在原地（同一格）留下一个 D进程(0/3)（专属）",
		SigilDef.HOOK_DESTROYED, true, false))
	# ---- 专属印记（exclusive，不进池/不可转移/镜像不复制）----
	out.append(_def("black_plague", "黑死病", SigilDef.CAT_DEBUFF,
		"击杀者感染 3 层；回合末扣当前层数血后 +1 层；病死断链", SigilDef.HOOK_TURN_END, true, false))
	out.append(_def("invalid", "无效", SigilDef.CAT_DEBUFF,
		"精准指定的普通攻击无法命中；天气/闪电/自爆/范围/反伤仍生效", SigilDef.HOOK_BEFORE_DAMAGE, true, false))
	# ---- 环境/Boss 施加的专属状态 ----
	# v0.93 沙尘暴特有：覆 3 层尘埃，每回合末扣 ceil(层数/2) 伤后层数 -1（隔一回合生效）。
	out.append(_def("dust", "尘埃", SigilDef.CAT_DEBUFF,
		"沙尘暴特有：覆上时 3 层，每回合末扣 ceil(层数/2) 伤后减 1 层；已有则再覆 3 层", SigilDef.HOOK_TURN_END, true, true))
	out.append(_def("corrosion", "腐蚀", SigilDef.CAT_DEBUFF,
		"酸雨叠层；层数 >0 时一切防御无效", SigilDef.HOOK_BEFORE_DAMAGE, true, true))
	# v0.96 雨专属：每回合末叠1层寒冷；满5层时该造物延缓攻击到下回合（清零重计）。
	out.append(_def("cold", "寒冷", SigilDef.CAT_DEBUFF,
		"雨天气专属：每回合末叠1层；满5层时延缓攻击到下回合并清零", SigilDef.HOOK_TURN_END, true, true))
	out.append(_def("hunger", "饥饿", SigilDef.CAT_DEBUFF,
		"每回合 +1 层，满 8 层抹掉全部力量，此后每回合扣 1 血", SigilDef.HOOK_TURN_END, true, true))
	# ---- v0.130「审判」双专属印记（用户亲创 · 全原创）----
	# 仁慈优先级高于审判：同在 HOOK_PLAY 时须先给全场 +1/+1，审判再秒杀 >0 攻造物。
	out.append(_def("mercy", "仁慈", SigilDef.CAT_TRIGGER,
		"专属：携带多印记时优先触发——为场上所有造物（不分敌我）各 +1 攻 +1 血",
		SigilDef.HOOK_PLAY, true, false, 100))
	out.append(_def("judgement", "审判", SigilDef.CAT_FINISH,
		"专属：上场时秒杀场上所有攻击>0的造物（不分敌我、不留骨头、不触发亡语），随后自毁；战后回归牌组",
		SigilDef.HOOK_PLAY, true, false, 50))
	return out

static func _def(id: String, name: String, category: String, desc: String, hook: String,
		exclusive: bool = false, environmental: bool = false, priority: int = 0) -> SigilDef:
	return SigilDef.new(id, name, category, desc, hook, exclusive, environmental, Callable(), priority)

## 印记显示名：从 SigilRegistry 查；未注册时退回 id 本身。
static func display_name(registry: SigilRegistry, id: String) -> String:
	var def := registry.get_def(id)
	if def != null and not def.name.is_empty():
		return def.name
	return id

## 一次性注册到给定注册表（GameState 启动时调用）。
static func register_to(registry: SigilRegistry) -> bool:
	return registry.register_all(all_defs())
