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

## v0.150 原创地图算法三件套：value noise → FBM(13层) → 域扭曲(domain warping)。
## 目标（用户定稿）：高熵到"下一节点无法预测"，但同一 seed 完全可复现（配合防 SL 局种子）。
## 全部用 hash01 作哈希源，无外部依赖，Web/headless 一致。

## 1D value noise：格点哈希 + smoothstep 插值，连续平滑。
static func value_noise(x: float, seed: int) -> float:
	var i := floori(x)
	var f := x - float(i)
	var u := f * f * (3.0 - 2.0 * f)   # smoothstep
	var a := hash01(float(i) + float(seed) * 0.017, float(seed) * 0.031)
	var b := hash01(float(i + 1) + float(seed) * 0.017, float(seed) * 0.031)
	return a + (b - a) * u

## 分形布朗运动：13 个八度叠加，频率翻倍、振幅减半，归一化到 [0,1]。
static func fbm(x: float, seed: int, octaves: int = 13) -> float:
	var sum := 0.0
	var amp := 0.5
	var freq := 1.0
	var norm := 0.0
	for o in range(octaves):
		sum += amp * value_noise(x * freq, seed + o * 1013)
		norm += amp
		amp *= 0.5
		freq *= 2.0
	return sum / maxf(norm, 0.0001)

## 域扭曲：fbm(x + fbm(x + fbm(x))) —— 用噪声去扰动噪声的采样坐标，
## 制造"比热带雨林还绕"的错落，而不是平滑可预测的正弦波纹。
static func domain_warp(x: float, seed: int) -> float:
	var q1: float = fbm(x, seed)
	var q2: float = fbm(x + q1 * 4.0 + 1.7, seed + 31)
	return fbm(x + q2 * 4.0 + 9.2, seed + 57)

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

## v0.150 原创地图六色语义（用户拍板）：红=战斗 蓝=商店 绿=休整 紫=精英 灰白=未知 金=首领。
## 与旧 NODE_PALETTE 分离：旧盘给 3D 实体/旧测试，新盘给原创 2D 长卷的"色底+图标"。
const PALETTE_2D := {
	"battle":     Color("c0392b"),  # 红·战斗
	"elite":      Color("8e44ad"),  # 紫·精英
	"campfire":   Color("27ae60"),  # 绿·休整
	"merchant":   Color("2980b9"),  # 蓝·商店
	"event":      Color("bdc3c7"),  # 灰白·未知
	"plague":     Color("d4ac0d"),  # 金·首领
	"death":      Color("d4ac0d"),
	"famine":     Color("d4ac0d"),
	"war":        Color("d4ac0d"),
	"final_boss": Color("f1c40f"),
	"start":      Color("95a5a6"),
}
## 把具体节点类型归到六色语义键。
static func color_key(node_type: String) -> String:
	if PALETTE_2D.has(node_type):
		return node_type
	if node_type in ["steam_room", "lightning", "magic_circle", "graveyard", "packrat"]:
		return "event"
	return "event"

static func palette_color(node_type: String) -> Color:
	return PALETTE_2D.get(color_key(node_type), Color("bdc3c7"))

## 原创长卷的六色图例数据（右下角说明卡用）。
static func legend_2d() -> Array:
	return [
		{"key": "battle",   "color": PALETTE_2D["battle"],   "label": "战斗"},
		{"key": "merchant", "color": PALETTE_2D["merchant"], "label": "商店"},
		{"key": "campfire", "color": PALETTE_2D["campfire"], "label": "休整"},
		{"key": "elite",    "color": PALETTE_2D["elite"],    "label": "精英"},
		{"key": "event",    "color": PALETTE_2D["event"],    "label": "未知"},
		{"key": "boss",     "color": PALETTE_2D["plague"],   "label": "首领"},
	]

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
	# v0.150 原创地图：左到右「漏斗 DAG」——起点1 → K层分叉(每层2~3) → 汇合唯一 boss。
	# 完全程序化，高熵来自三层：①层数/每层节点数 ②domain_warp 纵向错落 ③seed 加权类型与连线。
	# 铁律：每个节点都有出边、下一层每个节点都有入边 → 全图连通、任一路径终达 boss。
	# 串联成一条从左到右的长卷；同 seed 完全可复现（配合 v0.150 防 SL 局种子）。
	var K: int = 4 + int(hash01(float(seed) * 1.3, 11.0) * 2.0)   # 4 或 5 层分叉（用户最多4~5次）
	var widths: Array = []                                        # 每层节点数 2 或 3
	for li in range(K):
		var w: int = 2 + int(hash01(float(seed) * 2.7, float(li) + 3.0) * 2.0)
		widths.append(w)
	# 长夜加注：把 extra_nodes 摊到中间层（长夜放宽每层到 4，仍逐层漏斗收口）
	if extra_nodes > 0:
		var left: int = extra_nodes
		var li: int = 1
		while left > 0 and li < K:
			var add: int = mini(2, left)
			widths[li] = int(widths[li]) + add
			left -= add
			li += 2

	# ---- 坐标：x 由层号推进(左→右)，y 用域扭曲错落(纵向绕) ----
	var x_start: float = 7.0
	var x_end: float = 93.0
	var x_step: float = (x_end - x_start - 8.0) / float(K + 1)
	var layers: Array = []    # layers[li] = [ [type,x,y,token], ... ]
	var type_pool: Array = ["battle", "battle", "battle", "event", "campfire",
		"merchant", "elite", "battle", "event", "steam_room", "magic_circle",
		"lightning", "graveyard", "packrat", "battle", "event"]
	for li in range(K):
		var w: int = int(widths[li])
		var band: Array = []
		for j in range(w):
			var wx: float = domain_warp(float(li) * 7.0 + float(j) * 2.3, seed)
			var x: float = x_start + float(li + 1) * x_step + (wx - 0.5) * 4.0
			var y: float = 14.0 + domain_warp(float(li) * 3.1 + float(j) * 5.7 + 0.5, seed + 401) * 72.0
			var r: float = hash01(float(seed) * 0.7 + float(li) * 13.0 + float(j) * 29.0, 5.0)
			var t: String = String(type_pool[int(r * float(type_pool.size())) % type_pool.size()])
			band.append([t, x, y, ""])
		layers.append(band)

	# ---- boss 前一层强制 campfire；全局保底至少 1 battle + 1 merchant ----
	var last: Array = layers[K - 1]
	last[0][0] = "campfire"
	var has_battle := false
	var has_merchant := false
	for band in layers:
		for nd in band:
			if String(nd[0]) == "battle": has_battle = true
			if String(nd[0]) == "merchant": has_merchant = true
	if not has_merchant:
		layers[0][int(layers[0].size()) - 1][0] = "merchant"
	if not has_battle:
		layers[maxi(0, K - 2)][0][0] = "battle"

	# ---- lock-key：最左 campfire 给毛皮、最左 merchant 认毛皮 ----
	var grant_band: int = -1; var grant_idx: int = -1
	var shop_band: int = -1; var shop_idx: int = -1
	for li in range(K):
		for j in range(int(layers[li].size())):
			var t: String = String(layers[li][j][0])
			if t == "campfire" and grant_band < 0:
				grant_band = li; grant_idx = j
			if t == "merchant" and shop_band < 0:
				shop_band = li; shop_idx = j
	if grant_band >= 0:
		layers[grant_band][grant_idx][3] = "grant_fur"
	if shop_band >= 0 and not (shop_band == grant_band and shop_idx == grant_idx):
		layers[shop_band][shop_idx][3] = "shop_fur"

	# ---- 铺平成 layout：起点必须在 layout[0]（_reset_to_chapter 取首项为起点），boss 在末项 ----
	var layout: Array = []
	var start_gid: int = 0
	layout.append(["%s%d" % [prefix, start_gid], "start", x_start - 3.0, 50.0, [], ""])
	var id_of: Array = []     # id_of[li][j] = 全局序号
	for li in range(K):
		var row: Array = []
		for j in range(int(layers[li].size())):
			var nd: Array = layers[li][j]
			var gid: int = layout.size()
			layout.append(["%s%d" % [prefix, gid], String(nd[0]), float(nd[1]), float(nd[2]), [], String(nd[3])])
			row.append(gid)
		id_of.append(row)
	var boss_gid: int = layout.size()
	layout.append(["%s%d" % [prefix, boss_gid], boss_type, x_end, 50.0, [], ""])

	# ---- 连线：起点→首层全开；层间比例映射保覆盖 + 每节点保底出边 + seed 额外分叉；末层→boss 汇合 ----
	for g in id_of[0]:
		(layout[start_gid][4] as Array).append("%s%d" % [prefix, g])
	for li in range(K - 1):
		var cur: Array = id_of[li]
		var nxt: Array = id_of[li + 1]
		var n: int = cur.size()
		var m: int = nxt.size()
		# 下一层每个节点都有入边
		for k in range(m):
			var j: int = 0 if m == 1 else int(round(float(k) * float(n - 1) / float(m - 1)))
			_add_next(layout, prefix, cur[j], nxt[k])
		# 当前层每个节点都有出边
		for j in range(n):
			if (layout[cur[j]][4] as Array).is_empty():
				var k: int = 0 if n == 1 else int(round(float(j) * float(m - 1) / float(n - 1)))
				_add_next(layout, prefix, cur[j], nxt[k])
		# seed 驱动的额外分叉（制造 2~3 路岔，避免全连接）
		for j in range(n):
			var h: float = hash01(float(seed) * 3.3 + float(li) * 7.0 + float(j) * 17.0, 9.0)
			if h > 0.52:
				var base: int = 0 if n == 1 else int(round(float(j) * float(m - 1) / float(n - 1)))
				var dir: int = 1 if hash01(float(seed) + float(j), 2.0) > 0.5 else -1
				var k: int = clampi(base + dir, 0, m - 1)
				_add_next(layout, prefix, cur[j], nxt[k])
	for g in id_of[K - 1]:
		(layout[g][4] as Array).append("%s%d" % [prefix, boss_gid])

	# ---- 7. 间距松弛：域扭曲可能把节点挤到一起（叠罗汉），做确定性排斥迭代推开 ----
	# 用屏幕像素距离判断（x%→约 11px/百分点，y%→约 6px/百分点），保证同层/跨层都不贴脸。
	var min_px: float = 66.0
	for _iter in range(6):
		for a in range(layout.size()):
			for b in range(a + 1, layout.size()):
				var ax: float = float(layout[a][2]) * 11.0
				var ay: float = float(layout[a][3]) * 6.2
				var bx: float = float(layout[b][2]) * 11.0
				var by: float = float(layout[b][3]) * 6.2
				var dx: float = bx - ax
				var dy: float = by - ay
				var d: float = sqrt(dx * dx + dy * dy)
				if d >= min_px or d < 0.001:
					continue
				var push: float = (min_px - d) * 0.5 / d
				var ox: float = clampf(dx * push / 11.0, -3.0, 3.0)
				var oy: float = clampf(dy * push / 6.2, -5.0, 5.0)
				layout[a][2] = clampf(float(layout[a][2]) - ox, 5.0, 95.0)
				layout[a][3] = clampf(float(layout[a][3]) - oy, 10.0, 90.0)
				layout[b][2] = clampf(float(layout[b][2]) + ox, 5.0, 95.0)
				layout[b][3] = clampf(float(layout[b][3]) + oy, 10.0, 90.0)
	return layout

## 给全局序号 from 的节点追加指向 to 的出边（存字符串 id，与既有 _node/reachable 契约一致）。
static func _add_next(layout: Array, prefix: String, from: int, to: int) -> void:
	var tid: String = "%s%d" % [prefix, to]
	var arr: Array = layout[from][4]
	if not arr.has(tid):
		arr.append(tid)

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
