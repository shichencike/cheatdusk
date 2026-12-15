class_name Creature
extends RefCounted
## 造物实体 —— 照搬 JS battle.js 的 Creature 类，由卡牌实例化而来。
## overrides 可覆盖持久牌组上被节点改动过的数值/印记（分层存档变更）。

var eid: String = ""
var card_id: String = ""
var name: String = ""
var side: String = ""            # player | enemy
var kind: String = ""
var attack: int = 0
var health: int = 0
var max_health: int = 0
var sigils: Array[String] = []
var temp_attack: int = 0        # 临时力量（回合末清）
var permanent_attack: int = 0   # 本场永久力量
var unsacrificable: bool = false
var frozen: int = 0
var status: Dictionary = {}      # hunger, plague, corrosion 等
var runtime_cost: Dictionary = {}
var dead: bool = false
var first_shell_used: bool = false
var is_terrain: bool = false   # v0.89 地形卡：横躺占格、不参与攻击但挡路
# v0.110 死亡牌永久损伤棘轮：uid 关联牌组真源索引，is_deathcard 标记身份。
var uid: String = ""
var is_deathcard: bool = false

static var _eid_seq: int = 0

func _init(card_id_v: String, side_v: String, overrides: Dictionary = {}) -> void:
	var card := CardCatalog.by_id(card_id_v)
	if card.is_empty():
		push_warning("Creature: 未知卡牌 %s，用空壳造物" % card_id_v)
	_eid_seq += 1
	eid = "e%d" % _eid_seq
	card_id = card_id_v
	name = String(card.get("name", card_id_v))
	side = side_v
	kind = String(card.get("kind", ""))
	# overrides 里的 null 表示"用模板默认"（照搬 JS 的 ?? 语义）
	var atk_v: Variant = overrides.get("attack", null)
	var hp_v: Variant = overrides.get("health", null)
	attack = int(atk_v) if atk_v != null else int(card.get("attack", 0))
	health = int(hp_v) if hp_v != null else int(card.get("health", 0))
	max_health = health
	var sig_v: Variant = overrides.get("sigils", null)
	var src_sigils: Array = sig_v if sig_v != null else card.get("sigils", [])
	for s in src_sigils:
		sigils.append(String(s))
	temp_attack = 0
	permanent_attack = 0
	unsacrificable = bool(card.get("unsacrificable", false))
	is_terrain = bool(card.get("terrain", false))
	frozen = 0
	status = {}
	var rc: Variant = card.get("runtimeCost", null)
	runtime_cost = rc if rc != null else {}
	dead = false
	first_shell_used = false
	# v0.110：从归一化条目继承 uid / 死亡牌身份（战后据此回写永久损伤）
	# v0.131：Godot 4 的 .get(k, default) 只在键缺失时用默认值；Battle._normalize
	# 塞的是显式 null（= 用模板默认，照搬 JS ?? 语义）。String(null)/bool(null)
	# 在 4.7.2 直接抛 "Nonexistent constructor"，与同函数 attack/health/sigils
	# 的 null 回退不一致——这里补齐，保持整段语义一致。
	var uid_v: Variant = overrides.get("uid", null)
	uid = String(uid_v) if uid_v != null else ""
	var death_v: Variant = overrides.get("is_deathcard", null)
	is_deathcard = (bool(death_v) if death_v != null else false) or card_id_v == "boss_death"

func total_attack() -> int:
	# v0.137 死亡骑士「恐惧」：status.fear>0 时力量临时 −1（回合末衰减，重置不叠加）。
	var base := attack + temp_attack + permanent_attack
	if int(status.get("fear", 0)) > 0:
		base -= 1
	return maxi(0, base)

func has_sigil(id: String) -> bool:
	return sigils.has(id)

func add_sigil(id: String) -> void:
	if not sigils.has(id):
		sigils.append(id)

func clear_temp() -> void:
	temp_attack = 0

func snapshot() -> Dictionary:
	return {"card_id": card_id, "attack": total_attack(), "health": health, "sigils": sigils.duplicate()}
