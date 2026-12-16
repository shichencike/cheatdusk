class_name MapGraph
extends RefCounted
## 地图节点图 —— Godot 版接替 JS src/core/pathMap.js 的 PathMap。
## 骨架阶段只实现「图结构 + 路径约束 + 进度序列化」，不填任何具体章节布局数据。
## 铁律：4 骑士章 + 终章的内容留内容阶段；打磨期只开放第 1 章（断链守卫）。

## 已接线章节数：v0.137 解锁第二章（死亡骑士·密林），从 1 → 2。全部完成后改成 CHAPTERS 长度即一键放开。
const UNLOCKED_CHAPTERS: int = 2

## 节点类型元数据（label/icon/kind 为显示与结算分类，非内容数值）。
const NODE_META := {
	"start":        {"label": "起点",     "icon": "campfire", "kind": "start"},
	"battle":       {"label": "战斗",     "icon": "battle",   "kind": "battle"},
	"elite":        {"label": "精英",     "icon": "battle",   "kind": "battle"},
	"campfire":     {"label": "篝火",     "icon": "campfire", "kind": "node"},
	"merchant":     {"label": "商人",     "icon": "merchant", "kind": "event"},
	"event":        {"label": "未知",     "icon": "question", "kind": "event"},
	"steam_room":   {"label": "蒸汽水房", "icon": "campfire", "kind": "node"},
	"lightning":    {"label": "引雷针",   "icon": "lightning", "kind": "node"},
	"magic_circle": {"label": "魔法阵",   "icon": "magic",    "kind": "node"},
	"graveyard":    {"label": "墓园",     "icon": "campfire", "kind": "event"},
	"packrat":      {"label": "背包客",   "icon": "merchant", "kind": "event"},  # v0.124 消耗品补给：三选一→打印图纸→焚炉
	"plague":       {"label": "瘟疫骑士", "icon": "boss", "kind": "boss"},
	"death":        {"label": "死亡骑士", "icon": "boss", "kind": "boss"},
	"famine":       {"label": "饥荒骑士", "icon": "boss", "kind": "boss"},
	"war":          {"label": "战争骑士", "icon": "boss", "kind": "boss"},
	"final_boss":   {"label": "黄昏",     "icon": "boss", "kind": "final"},
}

## 确定性伪随机 [0,1)：同一 seed 生成同一张图，可复现、可分享。
static func hash01(n: float, s: float = 0.0) -> float:
	var x: float = sin(n * 127.1 + s * 311.7) * 43758.5453
	return x - floor(x)

## v0.142 T1 可读性编码：节点语义调色板（强色彩编码，治"尺寸颜色无区分"的病根）。
## 色相遵循卡牌桌游惯例且对色盲友好（避免纯红绿对撞，用金/蓝/紫分流）：
##   start 起点=暖白 / battle 战斗=钢青 / elite 精英=炽红 / campfire 休整=翠绿 /
##   merchant 商人=金币黄 / event 未知=幽紫 / 设施=靛蓝 / boss=赤金 / final=王紫金。
## 全部为高饱和对暗桌面强对比（Xbox 对比度规范 ≥4.5:1 的方向）。
const NODE_PALETTE := {
	"start":        Color("e8e0c8"),
	"battle":       Color("5a9ab0"),
	"elite":        Color("e0483a"),
	"campfire":     Color("5fbf72"),
	"steam_room":   Color("4fa89a"),
	"lightning":    Color("6fc4d8"),
	"magic_circle": Color("9a76d8"),
	"merchant":     Color("e8c04a"),
	"packrat":      Color("d8a848"),
	"event":        Color("a97fd0"),
	"graveyard":    Color("8fae7a"),
	"plague":       Color("9fc24a"),
	"death":        Color("b8c4b0"),
	"famine":       Color("d4b03c"),
	"war":          Color("d8392f"),
	"final_boss":   Color("f0d060"),
}

## v0.142 T1 尺寸分级：按节点"分量"给 3D 实体缩放基准（Boss 最大、精英次之、普通居中、小设施偏小）。
## 让"这一格重不重要"一眼可读，而不是所有节点一样大挤成蛛网。
static func node_tier(node_type: String) -> int:
	if node_type == "final_boss":
		return 3
	if node_type in ["plague", "death", "famine", "war"]:
		return 3
	if node_type == "elite":
		return 2
	if node_type in ["battle", "merchant"]:
		return 1
	return 0

static func node_scale(node_type: String) -> float:
	match node_tier(node_type):
		3: return 1.55
		2: return 1.28
		1: return 1.10
		_: return 0.98

static func node_color(node_type: String) -> Color:
	return NODE_PALETTE.get(node_type, Color("a97fd0"))

## 图例数据（给 MapScreen 画紧凑图例，治 StS"必须加图例"的 design smell——
## 这里不是被动补救，而是把颜色词汇做成桌面上的"牌局说明卡"）。
static func legend() -> Array:
	return [
		{"color": node_color("battle"), "label": "战斗"},
		{"color": node_color("elite"), "label": "精英"},
		{"color": node_color("campfire"), "label": "休整"},
		{"color": node_color("merchant"), "label": "商人"},
		{"color": node_color("event"), "label": "未知"},
		{"color": node_color("plague"), "label": "首领"},
	]

## 骑士章中间可用节点类型（移植自 JS 分支 pathMap.js，非新造）。
## boss 前一层强制强化（篝火/蒸汽水房），对应原作 boss 区前有营地。
const NODE_TYPES: Array[String] = [
	"battle", "battle", "event", "campfire", "merchant", "battle", "elite",
	"battle", "steam_room", "lightning", "magic_circle", "event", "battle", "graveyard",
	"packrat", "packrat",  # v0.124 消耗品补给节点（权重 2/16，保证多数地图能遇到）
]

## 生成一张骑士章地图（移植已验证的 genLayout）：10 层，33 节点，分叉≥2，
## boss 前一层汇合到唯一 boss。坐标是 1000×620 纸内的百分比，格式同 layout。
## extra_nodes>0（黄昏赌局「长夜」）：把额外节点摊到中间层，路更长；默认 0 保持 33 节点原样。
static func gen_layout(prefix: String, boss_type: String, seed: int, extra_nodes: int = 0) -> Array:
	var rows := [1, 4, 4, 4, 4, 4, 4, 4, 3, 1]
	if extra_nodes > 0:
		var mid := rows.size() - 2   # 不碰首尾（起点 1 / boss 前一层 3 / boss 1）
		var per := extra_nodes / maxi(1, mid - 1)
		var rem := extra_nodes % maxi(1, mid - 1)
		for li in range(1, mid):
			rows[li] += per + (1 if li <= rem else 0)
	var y_bot := 88.0
	var y_top := 15.0
	var layout: Array = []
	var ids_by_row: Array = []
	var n := 0
	for li in range(rows.size()):
		var cnt: int = rows[li]
		var y: float = snappedf(y_bot - (y_bot - y_top) * float(li) / float(rows.size() - 1), 0.1)
		var ids: Array = []
		# v0.142 T5 反连续RNG：距上次 event 越久，中间层出 event 的概率越高（出后归零）。
		# 与 StS 的 pity 系统同理——避免"全是事件"或"整章没事件"的坏 streak。
		var event_drought: int = 0
		for c in range(cnt):
			var id := "%s%d" % [prefix, n]
			n += 1
			ids.append(id)
			var x := 50.0
			if cnt != 1:
				x = snappedf(12.0 + (76.0 / float(cnt - 1)) * float(c)
					+ (hash01(float(li * 17 + c), float(seed)) - 0.5) * 5.0, 0.1)
			var node_type := ""
			if li == 0:
				node_type = "start"
			elif li == rows.size() - 1:
				node_type = boss_type
			elif li == rows.size() - 2:
				node_type = "campfire" if c % 2 == 0 else "steam_room"   # v0.142 T5：Boss 前强制休整
			else:
				# v0.142 T5 固定层约束：前 2 层无精英/精英保护期（贴新手节奏）。
				var rolled := NODE_TYPES[(li * 7 + c * 3 + seed) % NODE_TYPES.size()]
				if li <= 2 and rolled == "elite":
					rolled = "battle"
				# 反连续：干旱越久，event 挤掉一个普通战斗的概率越高（上限 0.6）。
				var event_chance: float = mini(0.6, float(event_drought) * 0.15)
				if rolled == "battle" and hash01(float(li * 41 + c), float(seed) + 7.3) < event_chance:
					rolled = "event"
				if rolled == "event":
					event_drought = 0
				else:
					event_drought += 1
				node_type = rolled
			layout.append([id, node_type, x, y, []])
		ids_by_row.append(ids)
	# 填 next：每个节点连下一层最近 + 相邻节点（分叉≥2）；boss 前一层汇合到 boss。
	for li in range(rows.size()):
		if li == rows.size() - 1:
			continue
		var cnt: int = rows[li]
		var next_cnt: int = rows[li + 1]
		var next_ids: Array = ids_by_row[li + 1]
		for c in range(cnt):
			var r := 0.5 if cnt == 1 else float(c) / float(cnt - 1)
			var t := int(round(r * float(next_cnt - 1)))
			var targets := {}
			targets[t] = true
			if next_cnt > 1:
				var go_up := hash01(float(li * 31 + c), float(seed)) > 0.4
				var alt := t + 1 if go_up else t - 1
				if alt < 0 or alt >= next_cnt:
					alt = t - 1 if go_up else t + 1
				if alt >= 0 and alt < next_cnt:
					targets[alt] = true
			var row_id := String(ids_by_row[li][c])
			for entry in layout:
				if String(entry[0]) == row_id:
					entry[4] = []
					for ti in targets.keys():
						(entry[4] as Array).append(next_ids[ti])
					break
	# v0.142 T5 lock-and-key 支线：靠前的一个 campfire 给「古旧毛皮」token，
	# 靠后的一个 merchant 认这个 token（换强卡）。原作"捕兽人毛皮→商人"的路线博弈。
	# 用 layout entry 第 6 项（index 5）存 token 标记，不改既有 5 项格式。
	var grant_id := ""
	var shop_id := ""
	for entry in layout:
		if grant_id == "" and String(entry[1]) == "campfire" and float(entry[3]) < 60.0:
			grant_id = String(entry[0])
		if String(entry[1]) == "merchant" and float(entry[3]) < 45.0:
			shop_id = String(entry[0])   # 取最靠后的一个（遍历覆盖）
	for entry in layout:
		if String(entry[0]) == grant_id:
			if entry.size() < 6:
				entry.append("")
			entry[5] = "grant_fur"
		elif String(entry[0]) == shop_id:
			if entry.size() < 6:
				entry.append("")
			entry[5] = "shop_fur"
	return layout

## 第一章（瘟疫骑士·雾沼）章节数据。
static func chapter_one(extra_nodes: int = 0) -> Dictionary:
	return {
		"id": "ch_plague", "name": "第一章 · 雾沼",
		"subtitle": "瘟疫骑士在腐水里游荡", "boss": "plague", "theme": "plague",
		"layout": gen_layout("a", "plague", 3, extra_nodes),
	}

## v0.137 第二章（死亡骑士·密林）：独立前缀 b + seed 7 → 与第一章不同的 33 节点图。
## 主题 death；章末 boss=death（死亡连锁），打完因 UNLOCKED_CHAPTERS=2 走通关结算。
static func chapter_two(extra_nodes: int = 0) -> Dictionary:
	return {
		"id": "ch_death", "name": "第二章 · 密林",
		"subtitle": "死亡骑士在枯枝间低语", "boss": "death", "theme": "death",
		"layout": gen_layout("b", "death", 7, extra_nodes),
	}

## 已接线章节数据（按顺序），供 MapScreen/存档统一注入。
static func unlocked_chapters(extra_nodes: int = 0) -> Array:
	var out: Array = []
	if UNLOCKED_CHAPTERS >= 1:
		out.append(chapter_one(extra_nodes))
	if UNLOCKED_CHAPTERS >= 2:
		out.append(chapter_two(extra_nodes))
	return out

var chapters: Array = []          # 章节数据，由内容阶段注入（每章含 id/layout/boss）
var chapter_index: int = 0
var current_id: String = ""
var visited: Dictionary = {}      # id -> true
var _logger: Node = null

func _init(chapter_data: Array = [], logger: Node = null) -> void:
	chapters = chapter_data
	_logger = logger
	if chapters.size() > 0:
		_reset_to_chapter(0)

func _reset_to_chapter(index: int) -> void:
	chapter_index = index
	var ch: Dictionary = chapters[index]
	var layout: Array = ch.get("layout", [])
	if layout.size() > 0:
		current_id = String(layout[0][0])
	else:
		current_id = ""
	visited = {}
	if current_id != "":
		visited[current_id] = true

func chapter() -> Dictionary:
	if chapter_index < chapters.size():
		return chapters[chapter_index]
	return {}

func node_count() -> int:
	return chapter().get("layout", []).size()

func _node(id: String) -> Dictionary:
	for entry in chapter().get("layout", []):
		if String(entry[0]) == id:
			var t := String(entry[1])
			var meta: Dictionary = NODE_META.get(t, {"label": t, "icon": "question", "kind": "event"})
			return {
				"id": String(entry[0]),
				"type": t,
				"x": float(entry[2]),
				"y": float(entry[3]),
				"next": entry[4],
				"label": meta.get("label", t),
				"icon": meta.get("icon", "question"),
				"kind": meta.get("kind", "event"),
				"color": node_color(t),
				"tier": node_tier(t),
				"scale": node_scale(t),
				"token": String(entry[5]) if entry.size() > 5 else "",   # v0.142 T5 lock-key
			}
	return {}

func current() -> Dictionary:
	return _node(current_id)

func reachable() -> Array:
	## 当前节点的后继；已访问的不再可点（路径不回头）。
	var cur := current()
	if cur.is_empty():
		return []
	var out: Array = []
	for id in cur.get("next", []):
		var nid := String(id)
		if not visited.has(nid):
			out.append(_node(nid))
	return out

func is_reachable(id: String) -> bool:
	for n in reachable():
		if String(n.get("id", "")) == id:
			return true
	return false

## v0.142 T5 部分揭示 + T3 暗灯：返回应被照亮（不盖雾）的节点 id 集合。
## 规则（对应原作"只照亮前面几步"）：已访问 + 当前 + 当前节点的后继（下一层），
## 再往后 2 层只揭开轮廓（这里仍算 locked 但由调用方决定半亮）。
## 返回 {"lit": [...], "dim": [...]}——lit 全亮，dim 半亮（后两层），其余沉入暗处。
func revealed_sets() -> Dictionary:
	var lit: Array = []
	var dim: Array = []
	for id in visited.keys():
		lit.append(String(id))
	if current_id != "" and not lit.has(current_id):
		lit.append(current_id)
	var frontier: Array = []
	for id in reachable():
		frontier.append(String(id.get("id", "")))
	for id in frontier:
		if not lit.has(id):
			lit.append(id)
	# 从 frontier 再往前 2 层 = dim（半亮轮廓）
	var layer_ids: Array = frontier.duplicate()
	for _step in range(2):
		var nxt: Array = []
		for id in layer_ids:
			var nd := _node(id)
			for nid in nd.get("next", []):
				var s := String(nid)
				if not lit.has(s) and not dim.has(s) and not nxt.has(s):
					nxt.append(s)
		for id in nxt:
			if not dim.has(id):
				dim.append(id)
		layer_ids = nxt
	return {"lit": lit, "dim": dim}

## v0.142 T5：本局是否已持有古旧毛皮 token（走 lock-and-key 支线的前置）。
func has_fur_token() -> bool:
	# 通过 GameState 全局道具判断；纯数据测试可注入 _fur_held。
	return _fur_held

var _fur_held: bool = false
func set_fur_token(v: bool) -> void:
	_fur_held = v

func enter(id: String) -> bool:
	if not is_reachable(id):
		_log("debug", "拒绝进入不可达节点 %s（当前 %s）" % [id, current_id])
		return false
	var from := current_id
	current_id = id
	visited[id] = true
	_log("info", "进入节点 %s（%s → %s）" % [id, from, id])
	return true

func at_chapter_boss() -> bool:
	var cur := current()
	var boss := String(chapter().get("boss", ""))
	return not cur.is_empty() and String(cur.get("type", "")) == boss

func can_advance() -> bool:
	## 打磨期断链：只有已接线开放的下一章才允许翻页。
	return (
		chapter_index + 1 < chapters.size()
		and chapter_index + 1 < UNLOCKED_CHAPTERS
	)

func advance_chapter() -> bool:
	if not can_advance():
		_log("info", "翻章被拒（断链或已是终章）")
		return false
	_reset_to_chapter(chapter_index + 1)
	_log("info", "翻章 → 第 %d 章" % (chapter_index + 1))
	return true

func serialize() -> Dictionary:
	return {
		"chapter_index": chapter_index,
		"current_id": current_id,
		"visited": visited.keys(),
	}

func restore(data: Dictionary, chapter_data: Array) -> void:
	chapters = chapter_data
	var ci := int(data.get("chapter_index", 0))
	if ci < 0 or ci >= chapters.size():
		ci = 0
	_reset_to_chapter(ci)
	var cid := String(data.get("current_id", ""))
	if cid != "" and not _node(cid).is_empty():
		current_id = cid
		visited[cid] = true
	for v in data.get("visited", []):
		visited[String(v)] = true

func _log(level: String, message: String) -> void:
	if _logger != null:
		_logger.call("write", level, "map", message)
