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
				node_type = "campfire" if c % 2 == 0 else "steam_room"
			else:
				node_type = NODE_TYPES[(li * 7 + c * 3 + seed) % NODE_TYPES.size()]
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
