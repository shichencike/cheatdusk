class_name SigilDef
extends RefCounted
## 单条印记定义 —— 对应《黎善明夜-印记清单.md》的一条记录。
## 骨架阶段只定义字段与约束，不注册任何具体印记内容（41 可获得 + 4 专属留内容阶段）。
## 铁律：机制内核可借、表达全原创；专属是例外，必须显式声明（归属通则 v1.6）。

# ---- hook 触发时机（与 JS src/data/sigils.js 对齐，机制无关的字符串契约）----
const HOOK_PLAY := "onPlay"
const HOOK_ATTACK := "onAttack"
const HOOK_ADJACENT_ATTACK := "onAdjacentAttack"
const HOOK_KILL := "onKill"
const HOOK_TURN_END := "onTurnEnd"
const HOOK_BEFORE_DAMAGE := "onBeforeDamage"
const HOOK_DAMAGED := "onDamaged"
const HOOK_DEATH := "onDeath"
const HOOK_DESTROYED := "onDestroyed"
const HOOK_SACRIFICE := "onSacrifice"
const HOOK_ALLY_DEATH := "onAllyDeath"
const HOOK_DRAW := "onDraw"
const HOOK_DRAW_FATIGUE := "onDrawFatigue"
const HOOK_LAST_CANDLE := "onLastCandle"
const HOOK_USE := "onUse"
const HOOK_BEFORE_DEBUFF := "onBeforeDebuff"
# ---- v0.92 新增两个时机 ----
# HOOK_AFTER_ATTACK：本造物完成一次攻击后（brittle「攻击后死亡」用）。
const HOOK_AFTER_ATTACK := "onAfterAttack"
# HOOK_OPPOSED：有造物移入本造物的对位格（sentry「对位落位打 1 伤」用）。
# 触发主体是「对位格上的 sentry 造物」，新落位造物作为 opts.target 传入。
const HOOK_OPPOSED := "onOpposed"

const ALL_HOOKS: Array[String] = [
	HOOK_PLAY, HOOK_ATTACK, HOOK_ADJACENT_ATTACK, HOOK_KILL, HOOK_TURN_END,
	HOOK_BEFORE_DAMAGE, HOOK_DAMAGED, HOOK_DEATH, HOOK_DESTROYED,
	HOOK_SACRIFICE, HOOK_ALLY_DEATH, HOOK_DRAW, HOOK_DRAW_FATIGUE,
	HOOK_LAST_CANDLE, HOOK_USE, HOOK_BEFORE_DEBUFF,
	HOOK_AFTER_ATTACK, HOOK_OPPOSED,
]

# ---- 分类（8 类，对齐印记清单）----
const CAT_ATTACK := "attack"
const CAT_DEFENSE := "defense"
const CAT_RESOURCE := "resource"
const CAT_TOKEN := "token"
const CAT_DEBUFF := "debuff"
const CAT_POSITION := "position"
const CAT_TRIGGER := "trigger"
const CAT_FINISH := "finish"

var id: String = ""
var name: String = ""
var category: String = ""
var desc: String = ""
var hook: String = ""
## exclusive：专属，不进引雷池、不可魔法阵转移、镜像不复制。
## environmental：环境/Boss 施加的状态（腐蚀/饥饿），同样不进池。
var exclusive: bool = false
var environmental: bool = false
## 内容阶段注入的结算函数，签名 func(ctx: Dictionary) -> void，原地改 ctx。
## 骨架阶段保持 Callable() 空实现，不写任何具体效果。
var apply: Callable = Callable()
## 同一 hook 内的触发优先级（大者先触发）。默认 0，保持既有顺序不变。
## v0.130「仁慈」须先于「审判」结算，否则审判先秒杀全场、仁慈的 +1/+1 就落空。
var priority: int = 0

func _init(
	id_v: String = "",
	name_v: String = "",
	category_v: String = "",
	desc_v: String = "",
	hook_v: String = "",
	exclusive_v: bool = false,
	environmental_v: bool = false,
	apply_v: Callable = Callable(),
	priority_v: int = 0
) -> void:
	id = id_v
	name = name_v
	category = category_v
	desc = desc_v
	hook = hook_v
	exclusive = exclusive_v
	environmental = environmental_v
	apply = apply_v
	priority = priority_v

func is_obtainable() -> bool:
	## 玩家可主动获得：非专属、非环境状态。引雷池/魔法阵/镜像按此过滤。
	return not exclusive and not environmental

func is_valid() -> bool:
	return not id.is_empty() and ALL_HOOKS.has(hook)

func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "category": category, "desc": desc,
		"hook": hook, "exclusive": exclusive, "environmental": environmental,
		"priority": priority,
	}

static func from_dict(d: Dictionary) -> SigilDef:
	return SigilDef.new(
		String(d.get("id", "")),
		String(d.get("name", "")),
		String(d.get("category", "")),
		String(d.get("desc", "")),
		String(d.get("hook", "")),
		bool(d.get("exclusive", false)),
		bool(d.get("environmental", false)),
		Callable(),
		int(d.get("priority", 0))
	)
