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

## v0.147 真换本：原作式「一页纸沙盘」骨架。
## 遗弃 v0.144 的 Perlin Worm 33 节点长路（那是 StS 式一眼看穿、被用户骂"换汤不换药"的病根）。
## 原作一页 = 一小段路 + 菱形岔 + 几个无标签小实物，一页看完（见 t4974s/t3168s/t4992s 三帧交叉）。
## 这里把「一章」定义为「一页」：全页节点压缩在纸面中央 30~70 的窄带，y 从底 88 到顶 12；
## 两侧 x<28 / x>72 留给密林墙。拓扑：起点→直路→菱形岔(左右两支)→汇合→boss，一眼看全。
## 保留上层全部契约：id/type/x/y/next 五元组 + entry[5] token、boss 前休整、lock-key、确定性 seed。
## 节点总数从 33 降到 ~12（一页装得下）；测试断言随之更新。
static func gen_layout(prefix: String, boss_type: String, seed: int, extra_nodes: int = 0) -> Array:
	# 一页沙盘的手工骨架：每项是 [type, x%, y%, nextId后缀数组, token, scalePreset]
	# x 集中在 30~70 窄带（留出两侧树墙），y 底(88)→顶(12)。菱形岔：c2 分左右，c9 汇合。
	# 物件角色由 seed 决定性分配，让两章的"这页摆什么"不同，但拓扑恒定（原作手工单元+程序连接）。
	var skel: Array = []
	var mirror := hash01(float(seed) * 0.37, 7.1) > 0.5
	var fork_y := 54.0 + hash01(float(seed), 3.3) * 4.0   # 岔口高度微扰
	# v0.148：用户反馈"节点太少 + 路间隔太长"——一页从 10 节点扩到 16 节点，
	# 把主路和两条岔支都拉长、间距压短，节点连成一条清晰可见的路（不是稀疏孤岛）。
	# 0起点 1路面 2岔口(骷髅) 3-6左支 7-10右支 11汇合 12-14主路 15boss(远端图腾)
	skel.append(["start",     50, 90, [1], "", 0.95])
	skel.append(["event",     50, 81, [2], "", 0.92])          # 路面小物：石堆/麻袋
	skel.append(["event",     50, 70, [3, 7], "", 1.05])       # 菱形岔起点：骷髅 → 左a3/右a7
	# 左支（x≈34）：面具伏击 → 篝火 → 石堆 → 面具 → 汇合a11
	skel.append(["battle",    36, 61, [4], "", 1.0])
	skel.append(["campfire",  30, 52, [5], "", 0.9])
	skel.append(["event",     36, 43, [6], "", 0.92])
	skel.append(["battle",    43, 34, [11], "", 1.0])
	# 右支（x≈66）：麻袋商人 → 捕兽夹 → 图腾石 → 墓碑 → 汇合a11
	skel.append(["merchant",  64, 61, [8], "", 1.0])
	skel.append(["elite",     70, 52, [9], "", 1.1])
	skel.append(["magic_circle", 64, 43, [10], "", 0.95])
	skel.append(["graveyard", 57, 34, [11], "", 0.92])
	# 汇合后主路加密：汇合 → 水房 → 篝火(boss前) → 路面 → boss
	# v0.148 修正叠罗汉：y 只差 4~5 时若全挤在 x=50 一列，3D 物件投影会重叠；
	# 改左右微蛇形（x 在 44~56 交替），即使纵向近也不叠，路还更有蜿蜒感。
	skel.append(["event",     50, 30, [12], "", 0.95])         # 汇合点
	skel.append(["campfire",  43, 25, [13], "", 0.9])
	skel.append(["steam_room",57, 20, [14], "", 0.92])
	skel.append(["campfire",  43, 15, [15], "", 0.9])          # boss 直接前驱=休整（原作 boss 前扎营）
	skel.append([boss_type,   50, 10, [], "", 1.5])            # 远端：图腾 boss
	# 镜像：seed 决定左右支对调（物件位置换边），拓扑不变，制造"两页摆设不同"。
	if mirror:
		var swap_pairs := [[3, 7], [4, 8], [5, 9], [6, 10]]
		for p in swap_pairs:
			var a: int = p[0]
			var b: int = p[1]
			var ax: float = float(skel[a][1])
			skel[a][1] = skel[b][1]
			skel[b][1] = ax
	# 类型微调：普通 node 按 seed 在 event/battle 间轮换（保持 event>=1、boss 唯一）。
	var roll_types := ["steam_room", "lightning", "magic_circle", "graveyard", "packrat"]
	var layout: Array = []
	for i in range(skel.size()):
		var s: Array = skel[i]
		var t := String(s[0])
		# 中间路面小物(索引1)按 seed 变成一种设施，给"这页是什么"增加差异
		if i == 1:
			t = String(roll_types[seed % roll_types.size()])
		var id := "%s%d" % [prefix, i]
		var nxt: Array = []
		for j in s[3]:
			nxt.append("%s%d" % [prefix, int(j)])
		layout.append([id, t, float(s[1]), float(s[2]), nxt])
	# lock-key：本页最早的篝火给毛皮、最靠前的商人认毛皮（y 大=近端最早）。
	var grant_id := ""
	var grant_y := -1.0
	var shop_id := ""
	var shop_y := 1e9
	for e in layout:
		if String(e[1]) == "campfire" and float(e[3]) > grant_y:
			grant_y = float(e[3]); grant_id = String(e[0])
		if String(e[1]) in ["merchant", "packrat"] and float(e[3]) < shop_y:
			shop_y = float(e[3]); shop_id = String(e[0])
	var has_both := false
	for e in layout:
		if String(e[0]) == grant_id or String(e[0]) == shop_id:
			has_both = true
	if has_both and grant_id != shop_id:
		for e in layout:
			if String(e[0]) == grant_id:
				e.append("grant_fur")
			elif String(e[0]) == shop_id:
				e.append("shop_fur")
	# 若种子导致某章缺商人（镜像不会缺，这里兜底）：把路牌节点[1]改商人并给 shop。
	var shop_n := 0
	var grant_n := 0
	for e in layout:
		if e.size() > 5 and String(e[5]) == "shop_fur": shop_n += 1
		if e.size() > 5 and String(e[5]) == "grant_fur": grant_n += 1
	if shop_n == 0 or grant_n == 0:
		for e in layout:
			if e.size() > 5:
				e.remove_at(5)
		# 强制索引 4(左支篝火) 给毛皮、索引 7(右支商人) 认毛皮，补 token
		layout[4][1] = "campfire"
		layout[7][1] = "merchant"
		layout[4].append("grant_fur")
		layout[7].append("shop_fur")
	# ---- 长夜加注（难度模式）：extra_nodes 个额外物件串成一条小支线，插在右支尾(a10)→汇合(a11)之间 ----
	# 保持"一页看完"的紧凑沙盘，只是这条支线更长、物件更多（对应长夜"路更长更险"）。
	# 拓扑：a10 → [n16 → n17 → ...] → a11（原来是 a10→a11）。总节点 = 16 + extra_nodes。
	if extra_nodes > 0:
		var tail_id := "%s%d" % [prefix, 10]    # 右支尾：墓碑
		var merge_id := "%s%d" % [prefix, 11]   # 汇合点
		var chain_ids: Array = []
		var types_pool := ["event", "battle", "campfire", "magic_circle", "graveyard", "lightning"]
		for k in range(extra_nodes):
			var nid := "%s%d" % [prefix, 16 + k]
			chain_ids.append(nid)
			var nt := String(types_pool[(k + seed) % types_pool.size()])
			# 沿右支 x≈57 向中心收、y 在 a10(34) 与 a11(28) 之间细分，避免与既有节点重叠
			var ny := 33.0 - float(k) * 0.6
			var nx := 55.0 - float(k % 3) * 3.0
			layout.append([nid, nt, nx, ny, []])
		# 接线：tail(10) → chain[0] → ... → chain[last] → merge(11)
		for e in layout:
			if String(e[0]) == tail_id:
				var nx0: Array = e[4]
				nx0.clear()
				nx0.append(chain_ids[0])
		for k in range(chain_ids.size()):
			for e in layout:
				if String(e[0]) == String(chain_ids[k]):
					e[4] = [chain_ids[k + 1]] if k + 1 < chain_ids.size() else [merge_id]
	return layout

## v0.150 防 SL 刷图：每张地图的 seed 由「局种子 run_seed + 章号」确定性派生。
## 局种子在开局摇一次并写进存档，之后读档/重进都用同一个 → 布局可复现、SL 刷不出新图。
## run_seed<=0（旧档/无种子）时回落到历史常量 3/7，保证老存档与既有测试不变。
static func chapter_seed(run_seed: int, chapter_index: int) -> int:
	if run_seed <= 0:
		if chapter_index == 0: return 3
		if chapter_index == 1: return 7
		return 3 + chapter_index * 7
	return absi(run_seed + chapter_index * 104729 + 7919) % 2147483647

## 第一章（瘟疫骑士·雾沼）章节数据。seed<0 时回落历史默认 3（兼容既有调用）。
static func chapter_one(extra_nodes: int = 0, seed: int = -1) -> Dictionary:
	var s := 3 if seed < 0 else seed
	return {
		"id": "ch_plague", "name": "第一章 · 雾沼",
		"subtitle": "瘟疫骑士在腐水里游荡", "boss": "plague", "theme": "plague",
		"layout": gen_layout("a", "plague", s, extra_nodes),
	}

## v0.137 第二章（死亡骑士·密林）：独立前缀 b → 与第一章不同的节点图。seed<0 回落 7。
static func chapter_two(extra_nodes: int = 0, seed: int = -1) -> Dictionary:
	var s := 7 if seed < 0 else seed
	return {
		"id": "ch_death", "name": "第二章 · 密林",
		"subtitle": "死亡骑士在枯枝间低语", "boss": "death", "theme": "death",
		"layout": gen_layout("b", "death", s, extra_nodes),
	}

## 已接线章节数据（按顺序），供 MapScreen/存档统一注入。
## run_seed=0 时逐章回落到历史常量（3/7），与改动前行为一致。
static func unlocked_chapters(extra_nodes: int = 0, run_seed: int = 0) -> Array:
	var out: Array = []
	if UNLOCKED_CHAPTERS >= 1:
		out.append(chapter_one(extra_nodes, chapter_seed(run_seed, 0)))
	if UNLOCKED_CHAPTERS >= 2:
		out.append(chapter_two(extra_nodes, chapter_seed(run_seed, 1)))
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
