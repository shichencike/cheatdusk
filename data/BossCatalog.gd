class_name BossCatalog
extends RefCounted
## Boss 数据表 —— 照搬 JS src/data/bosses.js 的四骑士 + 最终 Boss 黄昏，不改机制、不造专名。
## 四骑士机制全部原创，仅借天启四骑士意象。

static func all() -> Array:
	return [
		{"id": "plague", "name": "瘟疫骑士", "candles": 2, "card": "boss_plague",
		 "mechanic": "带负面状态的玩家造物死亡后变成病原；病原攻击后自毁，不带负面。", "on_turn_start": "spawnPathogen"},
		{"id": "death", "name": "死亡骑士", "candles": 2, "card": "boss_death",
		 "mechanic": "任意造物死亡时，敌方全场 +1/+1（死亡连锁）。", "on_death": "buffAllEnemies"},
		{"id": "famine", "name": "饥荒骑士", "candles": 2, "card": "boss_famine",
		 "mechanic": "开局削玩家燃料牌堆一半；给玩家造物叠饥饿（8 层抹力量）。", "on_battle_start": "halveFuelAndApplyHunger"},
		{"id": "war", "name": "战争骑士", "candles": 2, "card": "boss_war",
		 "mechanic": "养出带永久力量 + 短期减伤的强力造物。", "on_turn_end": "growWarCreature"},
	]

static func final_boss() -> Dictionary:
	return {"id": "dusk", "name": "黄昏", "candles_by_difficulty": {"normal": 3, "hard": 4, "extreme": 5},
		"mechanic": "每阶段开场随机触发一个骑士技能；最后阶段召唤镜像——复制玩家场上所有造物的攻/血/印记。",
		"final_phase": "mirror", "mirror_immune": ["attackDown", "instantKill"],
		"intro_line": "你这些造物看起来都很强大，实力不错。那要是自己打自己，会不会更加有意思？",
		"ending_line": "黄昏永不褪色，所以你想再来一把吗？如果要的话，那么就开新游戏吧。"}

static func by_id(id: String) -> Dictionary:
	for b in all():
		if String(b.get("id", "")) == id:
			return b
	if id == "dusk":
		return final_boss()
	return {}

static func candles(boss: Dictionary, difficulty: String = "normal") -> int:
	if boss.has("candles"):
		return int(boss.get("candles", 2))
	var by_diff: Dictionary = boss.get("candles_by_difficulty", {})
	return int(by_diff.get(difficulty, 3))
