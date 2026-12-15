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
var _altar3d: Node3D = null       # v0.102 献祭骨坛（低头献祭机位的焦点）
var _hammer3d: Node3D = null      # v0.116 桌右 3D 实体锤子（替代 2D CRT 道具屏）
## v0.118 桌右一排 5 件实体道具（锤子+存钱罐+剪刀+沙漏+搜牌镜），id→Node3D。
var _items3d: Dictionary = {}
var _sacrifice_marks: Array = []  # v0.104 骨坛外环累积的献祭痕迹（每件永久造物一枚）
var _built: bool = false

# ==================== v0.97 镜头状态机（原作「会动的镜头」） ====================
# 分三层叠加，互不干扰：
#   用户层 _u_pan_x / _u_push —— W/S/滚轮/A-D/触屏手动调，持续保持；
#   聚焦层 _fx_focus / _fx_focus_w / _fx_push —— 方向键跳区域、Enter 看详情、右键看卡，持续到 reset；
#   脉冲层 _pulse_push / _cam_shake —— 献祭刀割、落位下沉，短暂衰减。
# 最终位姿 = 基准 + 三层叠加。2D 高亮/命中全走实时 cam.unproject_position()，自动跟随。
const CAM_BASE_POS := Vector3(0.0, 5.5, 8.5)
const CAM_BASE_LOOK := Vector3(0.0, 0.0, -1.0)
const CAM_BASE_FOV := 50.0
const PAN_X_LIMIT := 1.9        # 左右平移上限（约一个桌面物件宽，保守防出屏）
const PUSH_MIN := -0.5          # 后仰看全景
const PUSH_MAX := 1.35          # 推近上限（约 1.12x，配合 FOV 5°）
var _u_pan_x: float = 0.0
var _u_push: float = 0.0
var _fx_focus: Vector3 = Vector3.ZERO       # 当前聚焦焦点（逐帧逼近目标）
var _fx_focus_w: float = 0.0
var _fx_push: float = 0.0
var _target_focus: Vector3 = Vector3.ZERO   # 聚焦目标（接口只设目标，_process 统一逼近）
var _target_focus_w: float = 0.0
var _target_fx_push: float = 0.0
var _pulse_push: float = 0.0
var _cam_shake: float = 0.0
var _cam_enabled: bool = true   # 一键关镜头（默认开）
var _cam_moving: bool = false
# v0.102 变化之神：注视/说话强度（0 常态、1 说话/献祭），缓慢回落；驱动金色流转动画。
var _deity_intensity: float = 0.0
# v0.102 预设机位层（原作 snap-between-views 的"低头看骨坛/凑近看天平"）：
# _ps_w 0..1，>0 时把相机位姿向 _ps_pos/_ps_look 插值；目标值由接口设，_process 统一逼近。
# 与三层叠加共存但优先：预设机位激活时视为"切换到另一机位"，回位时 _ps_w→0 平滑交还给基准。
var _ps_w: float = 0.0
var _target_ps_w: float = 0.0
var _ps_pos: Vector3 = Vector3.ZERO
var _ps_look: Vector3 = Vector3.ZERO
var _target_ps_pos: Vector3 = Vector3.ZERO
var _target_ps_look: Vector3 = Vector3.ZERO
var _altar_focus_count: int = 0   # 连续献祭计数：同一批献祭只低头一次（明显但不频繁）

# ==================== v0.138 献祭运镜状态机（原作「怼脸→对视→刀落→下沉→回位」） ====================
# 这是本次重做的核心：旧版只有"低头看空坛 + 回位"，镜头从不怼到那只活物脸上，
# 也没有停顿/刀落/跟随，玩家自然觉得"镜头压根没动"。新状态机把原作镜头语言按时间轴走完：
#   ① focus  —— 选中活物：镜头怼到该造物格位特写（不是空坛），FOV 收窄，停在"对视"。
#   ② strike —— 放下血费牌的献祭瞬间：强震 + FOV 再收 + 前置脉冲，刀落的"顿点"。
#   ③ sink   —— 镜头从活物位朝骨坛下沉跟随（血/尸体沉入坛的方向感）。
#   ④ return —— 平滑回基准，交还落牌推近。
# 由 delta 驱动（帧率无关、headless 可测），叠加在三层之上，优先级最高；上层可查询
# is_sacrifice_cam_active() 决定落牌 punch 是否让位。用户关镜头时整体跳过。
var _sac_phase: int = 0            # 0=idle 1=focus对视 2=strike刀落 3=sink下沉 4=return回位
var _sac_t: float = 0.0            # 当前 phase 已走时间
var _sac_victim: Vector3 = Vector3.ZERO   # 被献祭活物的世界格位（怼脸目标）
var _sac_altar: Vector3 = Vector3.ZERO    # 骨坛世界位（下沉目标）
var _sac_pos: Vector3 = Vector3.ZERO      # 当前运镜叠加位姿（由各 phase 逐帧写）
var _sac_look: Vector3 = Vector3.ZERO
var _sac_weight: float = 0.0       # 运镜对最终位姿的覆盖权重 0→1→0
var _sac_fov_tight: float = 0.0    # 运镜额外 FOV 收窄量
const SAC_T_FOCUS_IN: float = 0.34    # 怼脸推近时长
const SAC_T_HOLD: float = 0.62        # 对视停顿（活物"说话"的窗口）
const SAC_T_STRIKE: float = 0.26      # 刀落强震
const SAC_T_SINK: float = 0.46        # 下沉跟随
const SAC_T_RETURN: float = 0.38      # 回位

func _ready() -> void:
	build()

func build() -> void:
	if _built:
		return
	_built = true
	set_process(true)   # 镜头状态机需要逐帧驱动 tween/脉冲衰减（.new() 时不自动启用）
	PerfGuard.apply_fps_cap()
	var fine := PerfGuard.show_fine_props()
	# v0.83：真透视相机——按原作第1章低坐姿视角重校（俯角41°→30°）。
	# 证据：steam_0/f1_battle_bright 卡面近乎正对玩家、棋盘纵深舒展、对坐者眼睛在画面上方不贴顶。
	# 旧值7.2/7.6/f48俯角41°太鸟瞰：棋盘近行压到y556挤手牌、眼睛贴顶y74。
	# 新值5.5/8.5/f50俯角30°：棋盘近行抬到y530让出手牌、远行落到y305纵深更舒展。
	camera = Factory.make_perspective_camera(self, "StageCamera", 5.5, 8.5, 50.0, -1.0)
	Factory.make_tabletop(self)
	# 桌对面：v0.102 变化之神渡鸦双首（黄昏麾下诸神）。双首整体放大 2.4x，
	# 位置较旧眼睛略拉近+抬高，让双首投影占住画面上部且清晰可辨（原 2.6/-6.2 太小糊成一点）。
	_eyes3d = Factory.make_eye_pair(self, Vector3(0.0, 2.3, -5.4))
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
	# 右桌（里→外）：v0.118 桌上 5 件实体道具一排（锤子居中对齐 items 锚点，两侧 4 件）。
	# 避开主牌堆 z=1.0 与蜡烛，主/副牌堆实体卡背靠外 → 蜡烛在右远桌角。
	# v118 图证：透视俯角下 z 差 0.5 会被压扁 → 改明显两排(z 差 1.4)、x 间距 1.0，避免穿插。
	# 后排(z=-2.9)：存钱罐/剪刀/沙漏；前排(z=-1.5)：锤子(对齐 items 锚点)/搜牌镜。
	_hammer3d = Factory.make_hammer(self, Vector3(5.1, 0.0, -1.5), 0.82)   # 对齐 region_anchor("items")
	_items3d[ItemCatalog.ID_HAMMER] = _hammer3d
	_items3d[ItemCatalog.ID_BANK] = Factory.make_bank(self, Vector3(4.6, 0.0, -2.9), 0.80)
	_items3d[ItemCatalog.ID_SCISSORS] = Factory.make_scissors(self, Vector3(5.6, 0.0, -2.9), 0.80)
	_items3d[ItemCatalog.ID_HOURGLASS] = Factory.make_hourglass(self, Vector3(6.6, 0.0, -2.9), 0.80)
	_items3d[ItemCatalog.ID_MIRROR] = Factory.make_mirror(self, Vector3(6.3, 0.0, -1.5), 0.80)
	Factory.make_deck_stack(self, Vector3(5.6, 0.0, 1.0), Color("9c2a20"), 1.0)    # 主牌堆（红）
	Factory.make_deck_stack(self, Vector3(6.8, 0.0, 0.9), Color("3a6a8a"), 0.92)   # 副牌堆（蓝，v0.83 左移避免贴右边缘）
	# 记命蜡烛：桌右远角两支 = 两条命（原作右侧远桌角燃烧）
	_life_candles = Factory.make_life_candles(self, Vector3(7.8, 0.0, -1.8))
	# v0.102 献祭骨坛：桌右前空区（原作 f_0388s 的八角石坛+骨头托盘），献祭机位焦点。
	_altar3d = Factory.make_bone_altar(self, Vector3(5.7, 0.0, 4.2), 0.95)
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
	"items":    Vector3(5.1, 0.4, -1.5),    # 道具区（v0.118 锤子居中前排）
	"maindeck": Vector3(5.6, 0.2, 1.0),     # 主牌堆
	"sidedeck": Vector3(6.8, 0.2, 0.9),     # 副牌堆（v0.83 左移避免贴右边缘）
	"candles":  Vector3(7.8, 0.9, -1.8),    # 命蜡烛
	"altar":    Vector3(5.7, 0.35, 4.2),    # v0.102 献祭骨坛（坛面中央）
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
	"sidedeck": {"up": "candles", "down": "altar", "left": "maindeck", "right": ""},
	"candles":  {"up": "",      "down": "items",   "left": "forecast", "right": ""},
	"altar":    {"up": "sidedeck", "down": "",    "left": "hand",     "right": ""},
}

func region_anchor(id: String) -> Vector3:
	return REGION_ANCHORS.get(id, Vector3.ZERO)

func region_neighbor(id: String, dir: String) -> String:
	var d: Dictionary = REGION_NEIGHBORS.get(id, {})
	return String(d.get(dir, ""))

# ==================== 镜头状态机实现 ====================

## 每帧统一逼近所有层：指数缓动（帧率无关）。所有状态变化都走这里，
## 不混用 tween——这样 headless 可测、行为可预测，且 2D 跟随标志精确可控。
func _process(delta: float) -> void:
	if camera == null or not _built:
		return
	var k: float = 1.0 - exp(-11.0 * delta)
	var moving: bool = false
	# 聚焦层：逼近目标
	if (_fx_focus - _target_focus).length_squared() > 0.0004:
		_fx_focus = _fx_focus.lerp(_target_focus, k)
		moving = true
	else:
		_fx_focus = _target_focus
	if absf(_fx_focus_w - _target_focus_w) > 0.001:
		_fx_focus_w = lerpf(_fx_focus_w, _target_focus_w, k)
		moving = true
	else:
		_fx_focus_w = _target_focus_w
	if absf(_fx_push - _target_fx_push) > 0.001:
		_fx_push = lerpf(_fx_push, _target_fx_push, k)
		moving = true
	else:
		_fx_push = _target_fx_push
	# v0.102 预设机位层：权重与位姿一起逼近
	if absf(_ps_w - _target_ps_w) > 0.001:
		_ps_w = lerpf(_ps_w, _target_ps_w, k)
		moving = true
	else:
		_ps_w = _target_ps_w
	if (_ps_pos - _target_ps_pos).length_squared() > 0.0004:
		_ps_pos = _ps_pos.lerp(_target_ps_pos, k)
		moving = true
	else:
		_ps_pos = _target_ps_pos
	if (_ps_look - _target_ps_look).length_squared() > 0.0004:
		_ps_look = _ps_look.lerp(_target_ps_look, k)
		moving = true
	else:
		_ps_look = _target_ps_look
	# 脉冲层：自动衰减到 0
	if absf(_pulse_push) > 0.001:
		_pulse_push = lerpf(_pulse_push, 0.0, k)
		moving = true
	else:
		_pulse_push = 0.0
	if _cam_shake > 0.001:
		_cam_shake = maxf(0.0, _cam_shake - delta * 3.2)
		moving = true
	# v0.138：献祭运镜状态机逐帧推进（优先级最高，运行期间持续标记 moving 供 2D 跟随）
	if _tick_sacrifice_cam(delta):
		moving = true
	_apply_camera()
	_cam_moving = moving
	# v0.102：变化之神金色流转动画（强度缓慢回落到常态缓流）
	if _eyes3d != null:
		var t := Time.get_ticks_msec() * 0.001
		Factory.pulse_change_deity(_eyes3d, t, _deity_intensity)
	if _deity_intensity > 0.001:
		_deity_intensity = maxf(0.0, _deity_intensity - delta * 0.7)

## v0.102：变化之神"注视/说话"——台词推进、献祭时调用，流转珠加速发亮后缓缓回落。
## intensity 0.0~1.0，取最大值不叠加，避免连续调用无限累积。
func deity_react(intensity: float = 0.8) -> void:
	_deity_intensity = maxf(_deity_intensity, clampf(intensity, 0.0, 1.0))

## 把三层叠加算成相机世界位姿。基准 pos/look 来自 v0.83 低坐姿视角，绝不改基准常量。
func _apply_camera() -> void:
	# 焦点：基准 look 朝聚焦锚点偏移，权重控制幅度（防棋盘推出屏）
	var look: Vector3 = CAM_BASE_LOOK.lerp(_fx_focus, clampf(_fx_focus_w, 0.0, 1.0) * 0.34)
	# 视线方向（基准相机指向基准焦点），前后推拉沿这条轴
	var fwd: Vector3 = (CAM_BASE_LOOK - CAM_BASE_POS).normalized()
	var push: float = clampf(_u_push + _fx_push + _pulse_push, PUSH_MIN, PUSH_MAX)
	var pos: Vector3 = CAM_BASE_POS + fwd * push
	pos.x += clampf(_u_pan_x, -PAN_X_LIMIT, PAN_X_LIMIT)
	# 抖动：小幅随机偏移，只影响渲染位置，不改命中用的世界锚点
	if _cam_shake > 0.001:
		var s := _cam_shake
		pos.x += sin(Time.get_ticks_msec() * 0.09) * s * 0.14
		pos.y += cos(Time.get_ticks_msec() * 0.13) * s * 0.09
	# v0.102：预设机位层——按权重把位姿插值到指定机位（低头骨坛/凑近看物件）。
	# 命中用的世界锚点不变，2D 高亮仍走实时 unproject，故不会错位。
	if _ps_w > 0.001:
		pos = pos.lerp(_ps_pos, _ps_w)
		look = look.lerp(_ps_look, _ps_w)
	# v0.138：献祭运镜层——优先级最高，直接把位姿覆盖到"怼脸/刀落/下沉"轨迹。
	# 权重由状态机逐帧写，回位阶段自然衰减交还给上层，不破坏基准常量。
	if _sac_weight > 0.001:
		pos = pos.lerp(_sac_pos, _sac_weight)
		look = look.lerp(_sac_look, _sac_weight)
	camera.position = pos
	camera.look_at_from_position(pos, look, Vector3.UP)
	# 推近时轻微收窄 FOV（≈1.12x），强化「凑近看」的临场感；预设机位额外收窄增强特写。
	var fov_target: float = CAM_BASE_FOV - clampf(push, 0.0, PUSH_MAX) * 3.7
	fov_target -= _ps_w * 6.0
	fov_target -= _sac_fov_tight   # v0.138 献祭怼脸再收窄，特写压迫感
	camera.fov = fov_target

# ==================== v0.138 献祭运镜状态机实现 ====================

## 启动"怼脸对视"：镜头推到被献祭活物的格位特写并停住，等玩家放下血费牌。
## victim_world = 造物格位世界坐标；上层在"首次选中祭品"时调用（取代旧 sacrifice_altar 的空坛机位）。
func focus_sacrifice(victim_world: Vector3) -> void:
	if not _cam_enabled:
		return
	_sac_victim = victim_world
	_sac_altar = region_anchor("altar")
	_sac_phase = 1
	_sac_t = 0.0
	_cam_moving = true
	deity_react(1.0)   # 变化之神注视这场献祭

## 触发"刀落 → 下沉 → 回位"三段：上层在 sacrifice 事件（献祭真正扣血那刻）调用。
## 若此前没走过 focus（例如直接献祭/无动画入口），从当前位置就地起刀，不报错。
func strike_sacrifice() -> void:
	if not _cam_enabled:
		return
	# 一次献祭多只造物时 sacrifice 事件会连发：刀落/下沉进行中只补震动与注视，
	# 绝不重置 phase——否则镜头被拽回刀落反复抽搐，又成了"卡住的假动画"。
	if _sac_phase == 2 or _sac_phase == 3:
		_cam_shake = maxf(_cam_shake, 0.7)
		deity_react(1.0)
		return
	if _sac_phase == 4:
		# 已在回位（罕见：上一批刚回位又献祭）：允许重新起刀，走完整三段。
		pass
	elif _sac_phase == 0:
		# 没走过对视：以当前焦点当活物位补一个怼脸，再立刻起刀（保证镜头一定动）。
		_sac_victim = _fx_focus if _fx_focus != Vector3.ZERO else BoardCards.slot_world_center(2, 1)
		_sac_altar = region_anchor("altar")
	_sac_phase = 2
	_sac_t = 0.0
	_cam_shake = maxf(_cam_shake, 1.0)   # 强震：刀落的顿点
	deity_react(1.0)
	_cam_moving = true

## 取消献祭（造物全部取消选中）：若还在对视阶段，平滑回位；已起刀则让它走完。
func cancel_sacrifice_focus() -> void:
	if _sac_phase == 1:
		_sac_phase = 4
		_sac_t = 0.0
		_cam_moving = true

## 上层查询：献祭运镜是否正在占用镜头（占用时落牌 punch 让位，避免把镜头按回落牌格）。
func is_sacrifice_cam_active() -> bool:
	return _sac_phase != 0

## 上层查询：当前 phase（0 idle / 1 对视 / 2 刀落 / 3 下沉 / 4 回位），测试与取证用。
func sacrifice_cam_phase() -> int:
	return _sac_phase

## 逐帧推进运镜；返回本帧是否在动。每个 phase 用 ease 曲线算 _sac_weight/_sac_pos/_sac_look/_sac_fov_tight。
func _tick_sacrifice_cam(delta: float) -> bool:
	if _sac_phase == 0:
		return false
	_sac_t += delta
	var focus_pos := Vector3(_sac_victim.x, 2.55, _sac_victim.z + 3.05)
	var focus_look := Vector3(_sac_victim.x, 0.35, _sac_victim.z)
	var sink_pos := Vector3(_sac_altar.x - 0.55, 2.35, _sac_altar.z + 2.7)
	var sink_look := Vector3(_sac_altar.x, 0.30, _sac_altar.z)
	match _sac_phase:
		1:   # focus-in → hold：怼脸推近，然后停在"对视"窗口
			var p: float = clampf(_sac_t / (SAC_T_FOCUS_IN + SAC_T_HOLD), 0.0, 1.0)
			_sac_weight = ease_out_cubic(clampf(_sac_t / SAC_T_FOCUS_IN, 0.0, 1.0))
			_sac_pos = focus_pos
			_sac_look = focus_look
			# 对视阶段极轻微的呼吸浮动，让特写"活"着而不是死帧
			var held: float = 1.0 if _sac_t >= SAC_T_FOCUS_IN else 0.0
			var breathe: float = sin(_sac_t * 3.4) * 0.03 * held
			_sac_pos.y += breathe
			_sac_fov_tight = 10.0 * _sac_weight + breathe * 8.0
			# 对视走完仍停在"等待放牌"（hold 不自动结束）：权重保持满，phase 停在 1  till strike。
			if _sac_t > SAC_T_FOCUS_IN + SAC_T_HOLD + 4.0:
				# 兜底：玩家迟迟不放牌，9 秒后自动回位，避免镜头永久锁死。
				_sac_phase = 4
				_sac_t = 0.0
			return true
		2:   # strike：短促前置推近 + FOV 再收（震动由 strike_sacrifice 已设 _cam_shake 驱动）
			var p: float = clampf(_sac_t / SAC_T_STRIKE, 0.0, 1.0)
			_sac_weight = 1.0
			var jab: float = sin(p * PI) * 0.5   # 前半段猛推、后半段回弹
			_sac_pos = focus_pos + (focus_look - focus_pos).normalized() * jab
			_sac_look = focus_look
			_sac_fov_tight = 10.0 + sin(p * PI) * 7.0
			if p >= 1.0:
				_sac_phase = 3
				_sac_t = 0.0
			return true
		3:   # sink：从活物位朝骨坛下沉跟随
			var p: float = clampf(_sac_t / SAC_T_SINK, 0.0, 1.0)
			var e: float = ease_in_out_cubic(p)
			_sac_weight = 1.0
			_sac_pos = focus_pos.lerp(sink_pos, e)
			_sac_look = focus_look.lerp(sink_look, e)
			_sac_fov_tight = lerpf(10.0, 4.0, e)
			if p >= 1.0:
				_sac_phase = 4
				_sac_t = 0.0
			return true
		4:   # return：权重平滑归零，交还基准/落牌推近层
			var p: float = clampf(_sac_t / SAC_T_RETURN, 0.0, 1.0)
			var e: float = ease_in_out_cubic(p)
			_sac_weight = 1.0 - e
			_sac_pos = sink_pos
			_sac_look = sink_look
			_sac_fov_tight = 4.0 * (1.0 - e)
			if p >= 1.0:
				_sac_phase = 0
				_sac_t = 0.0
				_sac_weight = 0.0
				_sac_fov_tight = 0.0
				return false
			return true
	return false

func ease_out_cubic(t: float) -> float:
	var u: float = 1.0 - t
	return 1.0 - u * u * u

func ease_in_out_cubic(t: float) -> float:
	if t < 0.5:
		return 4.0 * t * t * t
	var u: float = -2.0 * t + 2.0
	return 1.0 - u * u * u / 2.0

func camera_moving() -> bool:
	return _cam_moving

## 一键开关：关闭时把镜头瞬间归位到基准。
func set_camera_enabled(on: bool) -> void:
	_cam_enabled = on
	if not on:
		reset_camera(true)
		_cam_moving = false

func is_camera_enabled() -> bool:
	return _cam_enabled

## 立即/平滑归位所有镜头偏移。（接口只设目标；immediate 则直接归零当前+目标）
func reset_camera(immediate: bool = false) -> void:
	if not _cam_enabled and not immediate:
		return
	if immediate:
		_u_pan_x = 0.0; _u_push = 0.0
		_fx_focus = Vector3.ZERO; _fx_focus_w = 0.0; _fx_push = 0.0
		_target_focus = Vector3.ZERO; _target_focus_w = 0.0; _target_fx_push = 0.0
		_pulse_push = 0.0; _cam_shake = 0.0
		_ps_w = 0.0; _target_ps_w = 0.0
		_altar_focus_count = 0
		_sac_phase = 0; _sac_t = 0.0; _sac_weight = 0.0; _sac_fov_tight = 0.0
		_apply_camera()
		return
	_u_pan_x = 0.0; _u_push = 0.0
	_target_focus = Vector3.ZERO; _target_focus_w = 0.0; _target_fx_push = 0.0
	_target_ps_w = 0.0
	_altar_focus_count = 0
	cancel_sacrifice_focus()   # v0.138：归位时把对视阶段的献祭运镜一起平滑收回
	_cam_moving = true

## 用户手动平移（A/D 或触屏横移）。相对增量，限幅累积。
func pan_by(delta_x: float) -> void:
	if not _cam_enabled:
		return
	_u_pan_x = clampf(_u_pan_x + delta_x, -PAN_X_LIMIT, PAN_X_LIMIT)
	_cam_moving = true

## 用户手动前后推拉（W/S 或滚轮）。相对增量，限幅累积。
func push_by(delta_z: float) -> void:
	if not _cam_enabled:
		return
	_u_push = clampf(_u_push + delta_z, PUSH_MIN, PUSH_MAX)
	_cam_moving = true

## 方向键跳区域：镜头聚焦到该锚点 + 轻微推近（snap-between-views）。
func focus_region(id: String) -> void:
	if not _cam_enabled:
		return
	var anchor: Vector3 = region_anchor(id)
	if anchor == Vector3.ZERO:
		return
	_target_focus = anchor
	_target_focus_w = 0.75
	_target_fx_push = 0.22
	_cam_moving = true

## Enter/右键看详情：在聚焦基础上再推近一点，看完由上层调 clear_focus 回位。
func inspect_focus(world: Vector3) -> void:
	if not _cam_enabled:
		return
	_target_focus = world
	_target_focus_w = 0.95
	_target_fx_push = 0.55
	_cam_moving = true

func clear_focus() -> void:
	if not _cam_enabled:
		return
	_target_focus_w = 0.0
	_target_fx_push = 0.0
	_cam_moving = true

## 献祭刀割：镜头微推 + 抖动（配合 2D 血溅），脉冲自动衰减回位。
func sacrifice_punch(world: Vector3) -> void:
	if not _cam_enabled:
		return
	_pulse_push = 0.5
	_cam_shake = 1.0
	_target_focus = world
	_target_focus_w = 0.85
	_cam_moving = true

## 出牌落位：镜头随落点轻微推近，回弹由 _pulse_push 自动衰减完成。
func slam_punch(world: Vector3) -> void:
	if not _cam_enabled:
		return
	_pulse_push = 0.34
	_cam_shake = 0.28
	_target_focus = world
	_target_focus_w = 0.5
	_cam_moving = true

# ============ v0.102：预设机位 snap（原作低头看坛/凑近看物件） ============

## 低头看献祭骨坛：相机移到坛前上方俯看特写。首次选中祭品调用；连续献祭由上层节流。
## 返回本批是否已触发（供上层维护计数）。
func sacrifice_altar() -> void:
	if not _cam_enabled or _altar3d == null:
		return
	var a: Vector3 = region_anchor("altar")
	# 坛前上方机位：x 稍靠左让坛居画面中、z 前移到桌沿、y 降低形成俯视特写
	_target_ps_pos = Vector3(a.x - 0.7, 3.3, a.z + 3.2)
	_target_ps_look = Vector3(a.x, 0.30, a.z)
	_target_ps_w = 1.0
	_cam_shake = 0.32
	deity_react(1.0)   # 变化之神注视献祭，流转加速
	_cam_moving = true

## 通用预设机位：按区域 id 切到对应特写机位（天平/牌堆/骨坛等），回位由 release_preset。
func snap_preset(id: String) -> void:
	if not _cam_enabled:
		return
	var anchor: Vector3 = region_anchor(id)
	if anchor == Vector3.ZERO:
		return
	if id == "altar":
		sacrifice_altar()
		return
	# 物件类：从斜上方凑近看（保留俯角，比纯 look 偏移更有实体感）
	var cam_pos: Vector3 = Vector3(
		clampf(anchor.x * 0.55, -6.0, 6.0),
		3.8,
		clampf(anchor.z + 4.0, 2.0, 7.5)
	)
	_target_ps_pos = cam_pos
	_target_ps_look = anchor
	_target_ps_w = 0.85
	_cam_moving = true

## 回位：交还给基准视角（连续 pan/zoom/focus 层）。
func release_preset() -> void:
	if not _cam_enabled:
		return
	_target_ps_w = 0.0
	_cam_moving = true

func altar_world() -> Vector3:
	# 用锚点常量而非 _altar3d.global_position——headless 下 add_child 后 global_transform 未刷新会返回 0。
	# 锚点与 make_bone_altar 的 at 参数同源，是真值。
	return region_anchor("altar")

## v0.104「献祭的重量」：永久失去一个造物 → 骨坛外环加一枚不可擦除的血骨痕迹。
## 一局内累积，镜头低头时肉眼可见"我献祭了多少"，是物件化的牺牲账本。
func add_sacrifice_mark(index: int) -> void:
	if _altar3d == null:
		return
	# 同一 index 不重复堆（重连/回放去重）
	for m in _sacrifice_marks:
		if is_instance_valid(m) and int(m.get_meta("mark_index", -1)) == index:
			return
	var fx := Factory.add_sacrifice_mark(_altar3d, index)
	if fx == null:
		return
	fx.set_meta("mark_index", index)
	_sacrifice_marks.append(fx)
	# 新痕迹从暗到亮"钉入"坛沿，给不可逆一个落定的顿点
	fx.scale = Vector3(0.4, 0.4, 0.4)
	var tw := create_tween()
	tw.tween_property(fx, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func clear_sacrifice_marks() -> void:
	for m in _sacrifice_marks:
		if is_instance_valid(m):
			m.queue_free()
	_sacrifice_marks.clear()

func sacrifice_mark_count() -> int:
	return _sacrifice_marks.size()

## 骨坛献祭血溅演出：在坛面闪现卡影+血迹，短生命周期后自动清理。
func altar_sacrifice_fx() -> void:
	if _altar3d == null:
		return
	var fx: Node3D = Factory.altar_sacrifice_flash(_altar3d)
	# 0.55s 后整组淡出并释放（用节点自身 tween 缩放模拟消散）
	if fx == null:
		return
	var tw := create_tween()
	tw.tween_property(fx, "scale", Vector3(1.15, 1.0, 1.15), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(fx, "scale", Vector3(0.6, 0.6, 0.6), 0.35)
	tw.finished.connect(func(): if is_instance_valid(fx): fx.queue_free())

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

## v0.116：桌上 3D 实体锤子接口（替代 v0.99 的 2D CRT 大屏妥协）。
## ItemRuntime 仍由 Battle 权威管理；这里只管实体视觉（挥击动画/可用态明暗）。
## 点击派发：BattleScreen 把锤子的屏幕投影热区映射到 _on_hammer，再调 hammer_tap() 演出。

## 挥锤演出：锤子后仰蓄力 → 猛砸 → 回位（配合 BattleScreen 的砸毁结算）。
## v0.117：真 3D 锤子后，绕 rest_rotation_x 摆动；锤头组额外缩放脉冲。
func hammer_tap() -> void:
	if _hammer3d == null:
		return
	var head: Node3D = _hammer3d.get_meta("head") as Node3D if _hammer3d.has_meta("head") else null
	var rest_x := float(_hammer3d.get_meta("rest_rotation_x")) if _hammer3d.has_meta("rest_rotation_x") else 0.10
	var tw := create_tween()
	tw.tween_property(_hammer3d, "rotation:x", rest_x - 0.42, 0.12).set_trans(Tween.TRANS_QUAD)   # 抬起蓄力
	tw.tween_property(_hammer3d, "rotation:x", rest_x + 0.30, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)  # 前砸
	tw.tween_property(_hammer3d, "rotation:x", rest_x, 0.22).set_trans(Tween.TRANS_BOUNCE)          # 回位
	if head != null:
		var htw := create_tween()
		htw.tween_property(head, "scale", Vector3(1.18, 1.18, 1.18), 0.10)
		htw.tween_property(head, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BOUNCE)

## 锤子本回合是否可用：用尽则整体压暗（视觉反馈，与顶栏按钮 disabled 一致）。
## v0.117：真 3D 锤子由多部件组成，遍历所有网格材质统一明暗（缓存原色避免叠加失真）。
func set_hammer_available(available: bool) -> void:
	if _hammer3d == null:
		return
	_hammer3d.set_meta("usable", available)
	_dim_hammer_tree(_hammer3d, available)

func _dim_hammer_tree(node: Node, available: bool) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mat := (child as MeshInstance3D).material_override as StandardMaterial3D
			if mat != null:
				if not mat.has_meta("base_albedo"):
					mat.set_meta("base_albedo", mat.albedo_color)
					mat.set_meta("base_emission", mat.emission)
				var base: Color = mat.get_meta("base_albedo")
				mat.albedo_color = base if available else base * 0.38
				var be: Color = mat.get_meta("base_emission")
				mat.emission = be if available else be * 0.30
		_dim_hammer_tree(child, available)

## 锤子在世界坐标的位置（供 BattleScreen 投影成屏幕点击热区）。
func hammer_world() -> Vector3:
	return _hammer3d.global_position if _hammer3d != null else Vector3(5.1, 0.5, -1.5)

## ============ v0.118 物件道具统一视觉接口 ============
## 按本场持有/可用状态设亮暗：available_ids 里有的亮、其余压暗。
## 未持有也是压暗（桌上仍摆着，像摆设），用尽同样压暗。
func set_items_available(available_ids: Array) -> void:
	for id in _items3d.keys():
		var on: bool = available_ids.has(id)
		var node: Node3D = _items3d[id] as Node3D
		if node != null:
			node.set_meta("usable", on)
			_dim_hammer_tree(node, on)   # 复用压暗遍历（通用）

## 某道具世界坐标（供 BattleScreen 投影屏幕热区）。
func item_world(id: String) -> Vector3:
	var node: Node3D = _items3d.get(id) as Node3D
	# 道具是 stage 直接子节点，position 即桌面坐标；用 position 避免首帧矩阵未更新时 global=0。
	return node.position if node != null else Vector3(5.1, 0.5, -1.5)

## 使用演出：道具轻微跳起+缩放脉冲（按 id 区分方向）。
func play_item_fx(id: String) -> void:
	var node: Node3D = _items3d.get(id) as Node3D
	if node == null:
		return
	var base_y := node.position.y
	var tw := create_tween()
	tw.tween_property(node, "position:y", base_y + 0.18, 0.10).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(node, "position:y", base_y, 0.22).set_trans(Tween.TRANS_BOUNCE)
	var body: Node3D = node.get_meta("body") as Node3D if node.has_meta("body") else null
	if body != null:
		var bt := create_tween()
		bt.tween_property(body, "scale", Vector3(1.15, 1.15, 1.15), 0.08)
		bt.tween_property(body, "scale", Vector3.ONE, 0.20).set_trans(Tween.TRANS_BOUNCE)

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
		"has_hammer": _hammer3d != null,
		"hammer_world": hammer_world(),
		"item_ids": _items3d.keys(),       # v0.118 桌上 5 件道具
		"has_items": _items3d.size() == 5,
		"has_eyes": _eyes3d != null,
		"has_life_candles": _life_candles != null,
		"has_board_cards": _board_cards != null,
		"has_book": _book3d != null,
		"has_altar": _altar3d != null,
		"altar_world": altar_world(),
		"sacrifice_marks": _sacrifice_marks.size(),   # v0.104 献祭重量：坛沿累积痕迹数
		# v0.102 预设机位层
		"preset_w": _ps_w,
		"preset_pos": _ps_pos,
		# v0.97 镜头状态机
		"cam_enabled": _cam_enabled,
		"cam_pos": camera.position if camera != null else Vector3.ZERO,
		"cam_fov": camera.fov if camera != null else 0.0,
		"cam_pan_x": _u_pan_x,
		"cam_push": _u_push + _fx_push + _pulse_push,
		"cam_focus_w": _fx_focus_w,
		"cam_focus": _fx_focus,
		"cam_shake": _cam_shake,
		# v0.138 献祭运镜状态机
		"sac_phase": _sac_phase,
		"sac_weight": _sac_weight,
		"sac_fov_tight": _sac_fov_tight,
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
