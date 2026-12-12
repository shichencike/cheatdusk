class_name CardInstance
extends RefCounted
## 卡牌实例 —— 模板 + 变更字段，承载印记集合，是分层存档的枢纽。
## 对应设计文档 8.4：未变更牌只存 ID；变更牌存 ID + 变更字段
## （攻击/血量/印记，以及引雷/浸泡/转移次数）。读档按 ID 查模板叠加变更重建。
## 骨架阶段只做数据模型与变更判定，不写任何具体卡牌内容。

var template_id: String = ""      # 指向 card 注册表的 id
var attack: int = 0
var health: int = 0
var sigils: SigilSet = SigilSet.new()

# 真实卡模板字段（v0.69：从 CardCatalog 注入，供战斗系统读取）
var kind: String = ""             # creature | item | fuel | machine
var cost: Dictionary = {}         # {resource, amount, timing} 或空
var rarity: String = ""
var unsacrificable: bool = false
var runtime_cost: Dictionary = {}
var boss: String = ""
var display_name: String = ""

# 变更计数：由强化链路写入，存档时只记「与模板不同」的量
var lightning_count: int = 0      # 引雷次数
var soak_count: int = 0           # 蒸汽水房浸泡次数
var transfer_count: int = 0       # 魔法阵转移次数（受体侧）
var _base_attack: int = 0
var _base_health: int = 0
var _base_sigils: Array[String] = []
# v0.108 死亡卡三选一：cost/display_name 也需持久化，记基线供 is_modified 判定
var _base_cost: Dictionary = {}
var _base_display_name: String = ""
# v0.110 破碎风格：死亡牌"死过一次"的卡面标记（裂纹/缺角/炭边）。默认 false，非变更项。
var broken: bool = false
var _base_broken: bool = false

func _init(template: String = "", atk: int = 0, hp: int = 0) -> void:
	template_id = template
	# 查真实卡模板注入数值；未查到（骨架占位 id）则沿用传入 atk/hp，保持兼容。
	var tpl := CardCatalog.by_id(template)
	if not tpl.is_empty():
		kind = String(tpl.get("kind", ""))
		cost = tpl.get("cost", {}) if tpl.get("cost", null) != null else {}
		rarity = String(tpl.get("rarity", ""))
		unsacrificable = bool(tpl.get("unsacrificable", false))
		runtime_cost = tpl.get("runtimeCost", {}) if tpl.get("runtimeCost", null) != null else {}
		boss = String(tpl.get("boss", ""))
		display_name = String(tpl.get("name", template))
		attack = int(tpl.get("attack", 0))
		health = int(tpl.get("health", 0))
		# v0.97 移除命运骰的 innate 硬编码特判；卡牌固有印记完全由模板 sigils 决定。
		set_sigils(tpl.get("sigils", []), [])
	else:
		attack = atk
		health = hp
		display_name = template
	_base_attack = attack
	_base_health = health
	_base_cost = cost.duplicate(true)
	_base_display_name = display_name
	_base_broken = broken

func set_sigils(ids: Array, innate_ids: Array = []) -> void:
	sigils = SigilSet.new()
	for id in ids:
		sigils.add(String(id))
	for id in innate_ids:
		if sigils.has(String(id)):
			# 标记天生：移除再加，保持顺序
			sigils.remove(String(id))
			sigils.add(String(id), true)
	_base_sigils.clear()
	for id in ids:
		_base_sigils.append(String(id))

func is_modified() -> bool:
	## 变更判定：攻击/血量/印记任一与模板不同即算变更；计数 >0 也算。
	if attack != _base_attack or health != _base_health:
		return true
	if lightning_count > 0 or soak_count > 0 or transfer_count > 0:
		return true
	var cur := sigils.all()
	if cur.size() != _base_sigils.size():
		return true
	for i in range(cur.size()):
		if cur[i] != _base_sigils[i]:
			return true
	# v0.108 死亡卡三选一：费用/名字变化也算修改，否则读档会丢失
	if cost != _base_cost or display_name != _base_display_name:
		return true
	# v0.110 破碎风格：破碎标记变化也算修改
	if broken != _base_broken:
		return true
	return false

## 分层存档记录：未变更只返回 id 字符串；变更返回 id + 变更字段。
func to_save_record() -> Variant:
	if not is_modified():
		return template_id
	return {
		"id": template_id,
		"attack": attack,
		"health": health,
		"sigils": sigils.snapshot(),
		"lightning_count": lightning_count,
		"soak_count": soak_count,
		"transfer_count": transfer_count,
		"cost": cost.duplicate(true),          # v0.108 死亡卡三选一：费用持久化
		"display_name": display_name,          # v0.108 死亡卡命名持久化
		"broken": broken,                      # v0.110 破碎风格持久化
	}

static func from_save_record(rec: Variant) -> CardInstance:
	if typeof(rec) == TYPE_STRING:
		return CardInstance.new(String(rec))
	if typeof(rec) != TYPE_DICTIONARY:
		return null
	var c := CardInstance.new(String(rec.get("id", "")))
	# 用存档实际数值回填（_init 已按模板注入基线，这里覆盖为变更后的当前值）
	c.attack = int(rec.get("attack", c.attack))
	c.health = int(rec.get("health", c.health))
	if rec.has("sigils"):
		c.sigils.restore(rec.get("sigils", {}))
	c.lightning_count = int(rec.get("lightning_count", 0))
	c.soak_count = int(rec.get("soak_count", 0))
	c.transfer_count = int(rec.get("transfer_count", 0))
	# v0.108 死亡卡三选一：回填费用/名字；旧存档无这两字段则用模板默认（安全兼容）
	if rec.has("cost"):
		var rc: Variant = rec.get("cost")
		if typeof(rc) == TYPE_DICTIONARY:
			c.cost = (rc as Dictionary).duplicate(true)
	if rec.has("display_name"):
		c.display_name = String(rec.get("display_name", c.display_name))
	# v0.110 破碎风格：旧存档无此字段则保持 false（安全兼容）
	if rec.has("broken"):
		c.broken = bool(rec.get("broken", false))
	# 基线 = 模板原值（_init 已设），这样 is_modified 能正确反映"此牌被改过"。
	var tpl_sigils: Array = CardCatalog.by_id(c.template_id).get("sigils", [])
	var base_sigils: Array[String] = []
	for s in tpl_sigils:
		base_sigils.append(String(s))
	c._base_sigils = base_sigils
	return c
