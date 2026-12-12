extends Node3D
## 第 1 章战斗的 3D 环境层 —— v0.80 第一人称真实透视桌面（推翻正交俯视）。
## 玩家坐在黑暗木桌前，4×3 棋盘用世界固定坐标摆放，透视自然产生近大远小的梯形纵深。
## 原作式：对面一双眼睛、桌上真 3D 天平（砝码落盘）、桌边铃/钳/记命蜡烛、暖绿烛光。
## 卡面烘焙成纹理贴在世界固定 quad 上；2D 层只做高亮/读数/手牌前景（原作卡面即 2D art 贴桌面）。

const Factory := preload("res://core/Stage3DFactory.gd")
const PerfGuard := preload("res://core/PerfGuard.gd")
const BoardCards := preload("res://core/BoardCards3D.gd")
const Util := preload("res://core/Stage3DUtil.gd")

var camera: Camera3D = null
var _scale3d: Node3D = null
var _bell3d: Node3D = null
var _eyes3d: Node3D = null
var _life_candles: Node3D = null
var _board_cards: Node3D = null
var _book3d: Node3D = null
var _built: bool = false

func _ready() -> void:
	build()

func build() -> void:
	if _built:
		return
	_built = true
	PerfGuard.apply_fps_cap()
	var fine := PerfGuard.show_fine_props()
	# v0.83：真透视相机——按原作第1章低坐姿视角重校（俯角41°→30°）。
	# 证据：steam_0/f1_battle_bright 卡面近乎正对玩家、棋盘纵深舒展、对坐者眼睛在画面上方不贴顶。
	# 旧值7.2/7.6/f48俯角41°太鸟瞰：棋盘近行压到y556挤手牌、眼睛贴顶y74。
	# 新值5.5/8.5/f50俯角30°：棋盘近行抬到y530让出手牌、远行落到y305纵深更舒展。
	camera = Factory.make_perspective_camera(self, "StageCamera", 5.5, 8.5, 50.0, -1.0)
	Factory.make_tabletop(self)
	# 桌对面：对坐者的一对眼睛。v0.83 补偿新相机：抬到y2.6/后移到z-6.2，
	# 投影回画面上方 y≈96（原作 steam_0 眼睛位置），不贴顶也不沉入棋盘。
	_eyes3d = Factory.make_eye_pair(self, Vector3(0.0, 2.6, -6.2))
	# 战场烛光（核心氛围，任何档位保留）
	Factory.make_candle(self, Vector3(-5.0, 0.0, 2.6))
	if fine:
		Factory.make_candle(self, Vector3(5.0, 0.0, 2.4))
	Factory.make_brass_corners(self)
	# v0.83：左桌按原作「天平→铃铛→书」垂直一线重排。
	# 旧铃铛 x=-3.9 投影(314,395)几乎贴棋盘第一列卡牌（棋盘左边界y395处x≈360），
	# 用户指出「铃铛偏到卡牌那儿」。原作铃铛紧贴天平正下方、离棋盘有明确距离。
	# 新铃铛 x=-4.8/z=0.4 投影(251,382)：天平正下方、离棋盘左边界约120px。
	_scale3d = Factory.make_scale(self, Vector3(-5.6, 0.0, -1.0), 1.05)
	_bell3d = Factory.make_bell(self, Vector3(-4.8, 0.0, 0.4))
	_book3d = Factory.make_book(self, Vector3(-4.3, 0.0, 3.5), 1.05)
	# 右桌（里→外）：v0.99 道具改用 2D 大屏（见 BattleScreen）——不再摆 3D 钳子，省美术素材与纵深遮挡。
	# 主/副牌堆实体卡背靠外 → 蜡烛在右远桌角。
	Factory.make_deck_stack(self, Vector3(5.6, 0.0, 1.0), Color("9c2a20"), 1.0)    # 主牌堆（红）
	Factory.make_deck_stack(self, Vector3(6.8, 0.0, 0.9), Color("3a6a8a"), 0.92)   # 副牌堆（蓝，v0.83 左移避免贴右边缘）
	# 记命蜡烛：桌右远角两支 = 两条命（原作右侧远桌角燃烧）
	_life_candles = Factory.make_life_candles(self, Vector3(7.8, 0.0, -1.8))
	if fine:
		Factory.make_candle_cluster(self, Vector3(9.6, 0.0, 2.6))
	Factory.make_lights(self, Vector3(-5.0, 1.4, 2.6))
	# v0.80 阶段B：背景植被剪影 + 桌面纵深（暗绿低模，远离棋盘）
	Factory.make_foliage(self)
	# 蜡烛火焰摇曳
	_start_flame_flicker()
	# v0.78：3D 桌面卡牌层（卡面烘焙成纹理贴 quad，与道具共享纵深）
	_board_cards = BoardCards.new()
	_board_cards.name = "BoardCardsLayer"
	add_child(_board_cards)
	_board_cards.call("configure", camera)

## 烛火摇曳：轻微缩放脉动，营造原作烛光摇曳感（不重建、低开销）。
func _start_flame_flicker() -> void:
	var flames: Array[MeshInstance3D] = []
	_collect_flames(self, flames)
	if flames.is_empty():
		return
	for i in range(flames.size()):
		var f := flames[i]
		var tw := create_tween().set_loops()
		var base: float = 0.9 + fmod(float(i) * 0.17, 0.2)
		tw.tween_property(f, "scale", Vector3(base * 1.15, 1.25, base * 1.15), 0.28 + fmod(float(i) * 0.11, 0.2))
		tw.tween_property(f, "scale", Vector3(base * 0.9, 0.85, base * 0.9), 0.32 + fmod(float(i) * 0.13, 0.2))

func _collect_flames(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and node.name == "Flame":
		out.append(node)
	for c in node.get_children():
		_collect_flames(c, out)

# ==================== v0.82：桌面区域锚点（方向键光标导航的单一真源） ====================
## 每个可查看区域的世界坐标锚点（桌面物件中心 / 棋盘行中心）。2D 层用相机投影成屏幕矩形高亮。
## 与 BoardCards3D.slot_world_center 同源，保证光标框刚好套在实物上。
const REGION_ANCHORS: Dictionary = {
	"scale":    Vector3(-5.6, 1.3, -1.0),   # 天平（立柱中段）
	"bell":     Vector3(-4.8, 0.5, 0.4),    # 铃铛（v0.83 归位：天平正下方、离棋盘一线）
	"book":     Vector3(-4.3, 0.2, 3.5),    # 规则书
	"items":    Vector3(5.6, 0.4, -1.6),    # 道具区（v0.99 起为 BattleScreen 2D 大屏；锚点保留供光标详情定位）
	"maindeck": Vector3(5.6, 0.2, 1.0),     # 主牌堆
	"sidedeck": Vector3(6.8, 0.2, 0.9),     # 副牌堆（v0.83 左移避免贴右边缘）
	"candles":  Vector3(7.8, 0.9, -1.8),    # 命蜡烛
	"enemy":    Vector3(0.0, 0.1, -2.6),    # 敌方场上（row1 中心）
	"forecast": Vector3(0.0, 0.1, -5.0),    # 敌方预告区（row0 更远）
	"player":   Vector3(0.0, 0.1, 2.6),     # 我方场上（row2 中心）
	"hand":     Vector3(0.0, 0.1, 3.8),     # 手牌区（v0.83：z5.6在新相机下投影出屏，改3.8落回2D手牌区中央y624）
}
## 区域在桌面上的「方向邻接」表——方向键 ↑↓←→ 在区域间吸附切换（PS5 snap-between-views）。
## 每个区域给出四个方向的目标；空串表示该方向无相邻区域（保持不动）。
const REGION_NEIGHBORS: Dictionary = {
	"forecast": {"up": "",     "down": "enemy",    "left": "bell",    "right": "candles"},
	"enemy":    {"up": "forecast", "down": "player", "left": "scale",  "right": "items"},
	"player":   {"up": "enemy",  "down": "hand",    "left": "book",    "right": "maindeck"},
	"hand":     {"up": "player", "down": "",       "left": "book",    "right": "sidedeck"},
	"scale":    {"up": "",      "down": "book",    "left": "",        "right": "bell"},
	"bell":     {"up": "forecast", "down": "book", "left": "scale",   "right": "enemy"},
	"book":     {"up": "scale", "down": "",       "left": "",        "right": "hand"},
	"items":    {"up": "candles", "down": "maindeck", "left": "enemy", "right": ""},
	"maindeck": {"up": "items", "down": "",       "left": "player",  "right": "sidedeck"},
	"sidedeck": {"up": "candles", "down": "",     "left": "maindeck", "right": ""},
	"candles":  {"up": "",      "down": "items",   "left": "forecast", "right": ""},
}

func region_anchor(id: String) -> Vector3:
	return REGION_ANCHORS.get(id, Vector3.ZERO)

func region_neighbor(id: String, dir: String) -> String:
	var d: Dictionary = REGION_NEIGHBORS.get(id, {})
	return String(d.get(dir, ""))

# ==================== 供 2D 层调用的道具接口 ====================

## 天平净差变化 → 3D 横秤倾斜（高频调用，不重建砝码）
func set_scale_value(value: float) -> void:
	Factory.set_scale_tilt(_scale3d, value)

## 天平净差稳定值 → 砝码落盘（低频调用，避免每帧重建）
func set_scale_weights(value: float) -> void:
	Factory.set_scale_weights(_scale3d, value)

## 按铃 → 铃铛弹跳
func ring_bell() -> void:
	if _bell3d == null:
		return
	var tw := create_tween()
	tw.tween_property(_bell3d, "position:y", 0.3, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bell3d, "position:y", 0.0, 0.24).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

## v0.99：道具改用 BattleScreen 的 2D 大屏，桌面不再有 3D 道具实体；
## sync_items()/hammer_tap() 已移除，ItemRuntime 由 Battle 权威管理、点击派发走 2D 大屏。

## 剩余命数 → 吹熄记命蜡烛
func set_lives(lives: int) -> void:
	Factory.set_life_candle_count(_life_candles, lives)

## v0.78：同步场上卡牌到 3D 桌面。
## slots: Array[3][4]，每项为 {rect: Vector4(x,y,w,h), params: Dictionary}；params 空表示空槽。
func set_board_cards(slots: Array) -> void:
	if _board_cards == null:
		return
	for row in range(3):
		for col in range(4):
			if row >= slots.size() or col >= slots[row].size():
				continue
			var item: Dictionary = slots[row][col]
			var rv: Vector4 = item.get("rect", Vector4.ZERO)
			var rect := Rect2(rv.x, rv.y, rv.z, rv.w)
			var params: Dictionary = item.get("params", {})
			_board_cards.call("set_slot", row, col, rect, params)

func clear_board_cards() -> void:
	if _board_cards != null:
		_board_cards.call("clear_all")

## 供自检读取的场景摘要
func scene_report() -> Dictionary:
	var meshes := 0
	var lights := 0
	for c in get_children():
		if c is MeshInstance3D:
			meshes += 1
		elif c is Light3D:
			lights += 1
	return {
		"built": _built,
		"has_camera": camera != null and camera.current,
		"orthogonal": camera != null and camera.projection == Camera3D.PROJECTION_ORTHOGONAL,
		"perspective": camera != null and camera.projection == Camera3D.PROJECTION_PERSPECTIVE,
		"mesh_count": meshes,
		"light_count": lights,
		"all_static_no_shadow": _check_lights_static(),
		"has_scale": _scale3d != null,
		"has_bell": _bell3d != null,
		"has_eyes": _eyes3d != null,
		"has_life_candles": _life_candles != null,
		"has_board_cards": _board_cards != null,
		"has_book": _book3d != null,
	}

func _check_lights_static() -> bool:
	for c in get_children():
		if c is Light3D:
			var l := c as Light3D
			if l.shadow_enabled:
				return false
			if l.light_bake_mode != Light3D.BAKE_STATIC:
				return false
	return true
