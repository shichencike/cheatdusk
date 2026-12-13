class_name WagerCatalog
extends RefCounted
## 黄昏的赌局 —— 加注条款数据层。
## 抽象机制参照凯西模组（自选负面换点数→达标升级→解锁），
## 但叙事、条款名、点数表、解锁表全部本作原创，不照搬任何专名/数值。
## 设计哲学沿用设计文档 8.10：加注压缩玩家的选择空间与容错，不堆敌人数值。

## 等级目标筹码：Lv1=5，其后 Lv(n)=5×n（Lv2=10 … Lv9=45）。9 级封顶。
const MAX_LEVEL: int = 9

static func target_for(level: int) -> int:
	return 5 * maxi(1, level)

## 加注条款。字段：
## id / name / desc / cost（筹码）/ unlock（多少级可选，0=默认）
## effects（Dictionary）：对 GameState.effects() 的贡献。
## 每条都写明是否真正生效（implemented），未生效的在界面标注"叙事加注"。
static func all() -> Array:
	return [
		# ---- Lv0 默认可选 ----
		_w("thin_pouch", "薄囊", "60 → 40", 5, 0,
			{"collection_cap": 40}, true,
			"背包上限压缩到 40 张。"),
		_w("tipped_scale", "失衡的秤", "每场战斗开局天平 −1", 5, 0,
			{"initial_scale": -1}, true,
			"天平开局先向判负方向偏 1 点。"),
		_w("single_candle", "独烛", "蜡烛上限压到 1 根", 7, 0,
			{"candles": 1}, true,
			"全局只有 1 根蜡烛, 无法点亮第二根。"),
		_w("hungry_hand", "饿手", "每回合抽 5 → 4 张", 6, 0,
			{"hand_size": 4}, true,
			"每回合少抽 1 张手牌。"),
		# ---- Lv2 解锁 ----
		_w("lean_reward", "薄赏", "焚炉铸卡/事件奖励降一档", 6, 2,
			{"reward_tier_down": 1}, true,
			"原本能铸出/捡到流派王牌的地方，只配得到普通造物——赏薄，怨不得人。"),
		_w("red_marker", "赤字", "开局骨髓资源 −1", 5, 2,
			{"start_bone": -1}, true,
			"每场战斗开局骨头资源减少 1 点（最低 0）。"),
		# ---- Lv3 解锁 ----
		_w("marked_battle", "全签战", "普通战斗使用首领级敌方卡池", 8, 3,
			{"enemy_pool_tier": 1}, true,
			"普通战斗的敌方卡池换成更强的一组。"),
		_w("dry_vein", "枯脉", "开局能量上限 −1", 6, 3,
			{"energy_cap_delta": -1}, true,
			"每场战斗能量上限减少 1 点（最低 1）。"),
		# ---- Lv4 解锁 ----
		_w("brittle_oath", "脆誓", "蒸汽水房炸率上调一档", 8, 4,
			{"node_risk_bonus": 0.1}, true,
			"蒸汽水房强化失败的概率增加。"),
		_w("toll_road", "重税道", "商人售价上调三成", 7, 4,
			{"merchant_markup": 0.3}, true,
			"柜台老板认钱不认人：所有货价按三成加收（进门费不跟着涨）。"),
		# ---- Lv5 解锁 ----
		_w("calamity", "灾祸", "初始卡组塞入一张灾祸", 9, 5,
			{"calamity_starter": 1}, true,
			"起手牌组里混进一张灾祸：0 攻 1 血、献祭值 3；回合结束时若仍在手中，随机烧掉一张其他手牌（本场消失，战后回归）。"),
		_w("cursed_start", "诅咒起手", "起手牌组混入一张灾祸", 9, 5,
			{"cursed_starter": 1}, true,
			"发牌时多塞一张灾祸：0 攻 1 血，回合末赖在手里就烧掉你另一张牌。"),
		_w("second_silence", "二缄", "每回合第二张牌费用 +1", 8, 5,
			{"second_card_tax": 1}, true,
			"嘴封住一半：每回合从第二张开始，能量牌的费用悄悄多收 1 点。"),
		# ---- Lv6 解锁 ----
		_w("long_night", "长夜", "地图多了 6 个节点", 10, 6,
			{"map_extra_nodes": 6}, true,
			"路变长了——天亮前你得走过更多张牌桌，每一张都在耗你的命。"),
		_w("final_wager", "终局加注", "首领战多一层镜像", 12, 6,
			{"final_mirror": 1}, true,
			"首领开场便召出一面黑镜：照着你在场造物的攻血与印记，立一个对手。"),
	]

static func _w(id: String, name: String, tag: String, cost: int, unlock: int,
		effects: Dictionary, implemented: bool, desc: String) -> Dictionary:
	return {
		"id": id, "name": name, "tag": tag, "cost": cost, "unlock": unlock,
		"effects": effects, "implemented": implemented, "desc": desc,
	}

static func by_id(id: String) -> Dictionary:
	for w in all():
		if String(w.get("id", "")) == id:
			return w
	return {}

## 某等级可选的全部条款。
static func available_at(level: int) -> Array:
	var out: Array = []
	for w in all():
		if int(w.get("unlock", 0)) <= level:
			out.append(w)
	return out

## 达到 level 后新解锁的条款（level 从 1 起；level=0 返回默认条款）。
static func unlocked_at(level: int) -> Array:
	var out: Array = []
	for w in all():
		if int(w.get("unlock", 0)) == level:
			out.append(w)
	return out
