extends Control
## 第 1 章木刻插画风战斗界面 —— 卡面用真实公共领域版画（CardArt）。
## v0.81：3D 透视桌面为准——左右两侧 2D 面板撤退，让桌面 3D 实物（天平/铃铛/书/道具/牌堆）撑起画面；
## 资源读数压到顶部一行 HUD，提示压到底部一行；中间 4×3 棋盘（预告区明牌），底部大扇形贴镜手牌。
## 真拖拽落格 + 献祭预览 + 按铃结算 + 全章节锤子；_use_3d=false 可一键回退纯 2D。

signal battle_over(result: String)
signal return_map()

const TF := preload("res://core/TextureForge.gd")
const VT := preload("res://core/VisualTheme.gd")
const ICON_HAMMER: Texture2D = preload("res://data/art/hammer.webp")
const ICON_BELL: Texture2D = preload("res://data/art/bell.webp")
const SigilArt := preload("res://core/SigilArt.gd")
const CardFacePainter := preload("res://core/CardFacePainter.gd")
const SigilBook := preload("res://core/SigilBook.gd")
const CreatureCodex := preload("res://core/CreatureCodex.gd")
const MirrorPicker := preload("res://core/MirrorPicker.gd")
const SigilCatalog := preload("res://data/SigilCatalog.gd")
const BoardCards3D := preload("res://core/BoardCards3D.gd")
const SacrificeCoachScript := preload("res://core/SacrificeCoach.gd")
const SacrificeVoice := preload("res://data/SacrificeVoice.gd")

const C_WALL := Color("241108")
const C_WALL_D := Color("1a0d07")
const C_PANEL := Color("2e1a10")
const C_SLOT_EDGE := Color("7a5a34")
const C_SLOT_IN := Color("14210f")
const C_PAPER := Color("ded6a4")
const C_PAPER_D := Color("c9bd88")
const C_INK := Color("2a1c12")
const C_BLOOD := Color("a3271e")
const C_BONE := Color("efe0bb")
const C_GOLD := Color("e8c14a")
const C_BRASS := Color("b8943f")
const C_BRASS_D := Color("6b4f1c")
const C_ENERGY := Color("c8912f")
const C_GEM := Color("6d9cb8")
const C_FUEL := Color("7a5a34")
# v0.100 暖琥珀 CRT 终端：读数屏/道具屏统一走这套磷光色，呼应"僵尸进程/D进程"系统主题。
const CRT_BG := Color("160d05")          # 屏幕深棕黑底
const CRT_BG_IN := Color("241607")       # 内层底
const CRT_AMBER := Color("ffae3c")       # 主荧光琥珀
const CRT_AMBER_HI := Color("ffd98a")    # 高亮/标题
const CRT_AMBER_D := Color("8a5a1e")     # 暗琥珀（未点亮/不可用）
const CRT_FRAME := Color("6b4f1c")       # 金属边框（同黄铜暗）

var battle: Battle = null
var _fx: Node = null
var _logger: Node = null
var _audio: Node = null   # v0.104 音效系统（AudioDirector autoload）

## v0.104：统一音效出口——autoload 缺失/失败都静默降级，绝不影响玩法。
func _sfx(id: String, volume: float = 1.0, pitch: float = 1.0) -> void:
	if _audio == null:
		_audio = get_node_or_null("/root/AudioDirector")
	if _audio != null and _audio.has_method("play"):
		_audio.call("play", id, volume, pitch)

var _hand_area: Control = null
var _info_panel: PanelContainer = null
var _resource_label: Label = null
var _bell_button: Button = null
var _hammer_button: Button = null
var _book_button: Button = null
var _codex_button: Button = null   # v0.86 造物图鉴按钮
var _hint_label: Label = null
var _hint_bar: Label = null     # v0.81：底部提示条（3D 模式右侧面板撤退后的提示出口）
var _banner: Label = null
var _sigil_book: Control = null   # 印记书浮层（打开时入树）
var _codex: Control = null        # v0.86 造物图鉴浮层（打开时入树）
var _item_slots: Array = []       # 纯 2D 回退：道具格屏幕矩形（点击用）
var _item_slot_ids: Array = []    # 纯 2D 回退：与 _item_slots 一一对应的道具 id（ItemCatalog）
var _hammer_hotspot: Rect2 = Rect2()   # v0.116：3D 实体锤子的屏幕投影点击热区（兼容镜像）
var _item_hotspots: Dictionary = {}    # v0.118：id → 屏幕投影热区（5 件桌上道具）
var _mirror_picker: Control = null     # v0.118 搜牌镜选牌浮层
var _scissors_mode: bool = false       # v0.118 剪刀待选目标（点敌方上场造物）

var _selected_hand: int = -1
var _selected_sacrifice: Array = []
var _altar_focused: bool = false   # v0.102 本批献祭是否已低头到骨坛（连续献祭只低头一次）
var _drag_index: int = -1
var _drag_ghost: Control = null
var _card_nodes: Array = []
var _hover_slot: int = -1
var _over: bool = false
var _hammer_mode: bool = false

var _bell_flash: float = 0.0
var _scale_flash: float = 0.0
var _blood_flash: float = 0.0    # 献祭时血滴格闪光反馈

# v0.138 献祭重做：活物临死低语气泡 + 拖拽血丝牵引 + 献祭瞬间颤抖预警。
# 每个选中祭品按 eid 生成一条低语（认命式，SacrificeVoice 单一真源），持续到取消/献祭。
var _sac_barks: Dictionary = {}       # eid -> {line, t, seed, col}  活物低语气泡
var _sac_bark_t: float = 0.0          # 低语呼吸相位（全局，持续重绘用）
var _drag_blood: bool = false         # 当前拖拽的手牌是血费牌（画血丝牵引）
var _sac_omen: float = 0.0            # 献祭瞬间全盘颤抖预警 0→1 衰减

# v0.88 能量显示屏动画：6格屏，蓝=未使用/黑=已使用/灰=未开启(超上限)
var _energy_last: int = -1          # 上一帧能量值（检测变化用）
var _energy_last_cap: int = -1      # 上一帧上限
var _energy_display: float = -1.0   # 平滑显示值：逐格点亮动画的进度
var _energy_restore_t: float = 1.0  # 恢复动画进度 0→1
var _energy_unlock_t: float = 1.0   # 上限解锁动画进度 0→1
var _energy_unlock_idx: int = -1    # 刚解锁的格子索引（-1 无）
# v0.98：能量屏一屏三用——点击循环 能量→天气→蜡烛
var _readout_mode: int = 0          # 0=能量 1=天气 2=蜡烛
var _energy_screen_rect: Rect2 = Rect2()  # 能量屏屏幕矩形（点击热区）
var _readout_hint_t: float = 0.0    # 切换读数后的短暂提示计时

# v0.82：桌面区域光标导航（原作 point-and-click / PS5 snap-between-views 的键盘版）
var _cursor_active: bool = false       # 方向键激活后才有可见光标（不打扰纯鼠标/触屏玩家）
var _cursor_region: String = "player"  # 当前聚焦区域 id
var _cursor_detail: bool = false       # Enter 展开当前区域详情浮层
var _detail_panel: PanelContainer = null
# 教学导演钩子（默认 null，不影响普通战斗）。导演可实现下列可选方法做门控/监听：
#   can_grab_hand(index)->bool / can_sacrifice()->bool / can_bell()->bool / can_hammer()->bool
#   on_grab_hand(index) / on_play(index,lane) / on_sacrifice(eid) / on_bell()
var tutorial: Object = null
# v0.134 献祭入门引导（醒目三步提示，不锁操作）。只在普通战斗首战、且未看过时启动；
# 教学战自带门控手把手，不叠加，避免两套提示打架。
var coach = null   # SacrificeCoach（preload，避免 --script 模式全局类缓存未刷新的解析错误）
var _coach_pulse: float = 0.0    # 高亮脉冲相位（持续重绘驱动）
var _scale_display: float = 0.0   # 天平倾斜的平滑显示值（向 battle.scale 缓动）

# 3D 桌面环境层：代码延迟创建（不写进 .tscn，避开 Web 单线程下 PackedScene 嵌套实例化竞态）
# 用运行时 load 而非 preload：Web 单线程下 preload 3D 场景会污染 PackedScene 缓存
var _stage3d: Node3D = null
var _crt: CanvasLayer = null
var _use_3d: bool = true   # 一键回退开关：false 则走纯 2D 木纹桌面
var _slam_slot: int = -1
var _slam_flash: float = 0.0

# v0.97 触屏镜头手势：双指捏合=前后推拉、双指横移=左右平移（单指仍归出牌/点选，零冲突）
var _touch_positions: Dictionary = {}  # 触点 index -> 最新位置（双指手势用）
var _touch_last_dist: float = -1.0     # 上一帧双指间距
var _touch_last_mid_x: float = -1.0    # 上一帧双指中点 x

var _layout: Dictionary = {}

# ---- v0.87 逐帧演出（原作"敲铃→生物逐格前冲撞击"节奏）----
# 逻辑层同步结算产出 fx_timeline，这里用 2D 浮层快照回放：
# 演出期间隐藏 3D 棋盘卡，改由 _draw_replay 画"抬离桌面、正对玩家"的卡，
# 播完 final 帧再恢复真实 3D 棋盘。天平/砝码/死亡/掉血都挂在对应 step 上。
var _replaying: bool = false
var _replay_timeline: Array = []
var _replay_step: int = 0
var _replay_board: Array = []          # 当前显示的 3x4 快照 [{card_id,name,atk,hp,sigils,side,eid}|null]
var _replay_reveal_t: float = 1.0      # 预告揭示淡入进度 0→1（新牌透明度由此推导）
var _replay_reveal_from: Array = []    # 揭示前快照：before 里为 null 的格=新牌，做淡入
var _replay_fly: Dictionary = {}       # 飞行中的攻击卡 {card_id,name,atk,hp,sigils,from,to,side}
var _replay_fly_t: float = 0.0         # 飞行进度 0→1→0（tween 目标是 float 成员，不能是 Dictionary 键）
var _replay_hit: Dictionary = {}       # 命中特效 {row,col,dmg,killed,side}
var _replay_hit_t: float = 0.0         # 命中特效进度 0→1
var _replay_scale_target: float = 0.0  # 天平本步目标值（砝码落下）
var _replay_over_result: String = ""   # 回放期间暂存的战斗结果，播完再 emit
var _replay_over_sfx: bool = false     # v0.104 回放期间胜负音是否已播（去重）
var _last_draw_sfx: int = 0            # v0.104 抽牌音节流（ms）

# ---- v0.90 全局死亡动画：任何造物死亡（攻击/献祭/酸雨/锤子）都画碎裂+下沉+血迹 ----
# 与敲铃回放的碎裂独立；回放期间不重复画（回放已有命中碎裂）。
var _death_anims: Array = []   # [{card_id,name,atk,hp,sigils,row,col,cause,t}]
var _death_anims_active: bool = false

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_fx = get_node_or_null("/root/FXDirector")
	_logger = get_node_or_null("/root/Logger")
	if battle == null:
		battle = Battle.new({"main_deck": [], "enemy_deck": [], "weather": "clear", "hammer_enabled": true})
	_connect_battle()
	_compute_layout()
	_build_ui()
	_reposition_ui()
	resized.connect(_on_resized)
	_refresh_all()
	if _use_3d:
		call_deferred("_ensure_stage3d")
		# CRT + 暗角后处理：把 3D 桌面与 2D 卡牌焊成统一画面（极轻，不吞点击）
		var crt_script := load("res://core/CRTOverlay.gd") as GDScript
		if crt_script != null:
			_crt = crt_script.new(true, 0.30) as CanvasLayer
			add_child(_crt)

## 延迟一帧创建 3D 桌面层，垫在 2D Canvas 之下（2D Canvas 默认盖在 3D 世界之上）。
func _ensure_stage3d() -> void:
	if not is_inside_tree() or _stage3d != null:
		return
	var packed := load("res://scenes/BattleStage3D.tscn") as PackedScene
	if packed == null:
		_use_3d = false
		return
	_stage3d = packed.instantiate() as Node3D
	if _stage3d == null:
		_use_3d = false
		return
	_stage3d.name = "Stage3D"
	add_child(_stage3d)
	# Node3D 必须排在 2D 子节点之前绘制：move 到最前，保证作为背景
	move_child(_stage3d, 0)
	# 同步当前天平倾斜/砝码/命数到 3D 层（setup 可能早于 3D 层创建）
	if _stage3d.has_method("set_scale_value"):
		_stage3d.call("set_scale_value", _scale_display)
	if _stage3d.has_method("set_scale_weights") and battle != null:
		_stage3d.call("set_scale_weights", float(battle.scale))
	if _stage3d.has_method("set_lives") and battle != null:
		_stage3d.call("set_lives", int(battle.player_candles))
	# v0.99：道具已改 2D 大屏，桌面 3D 钳子移除，无需再同步 3D 道具显隐。
	# 3D 层就位后按窄面板重算布局并重定位控件（首次 _compute_layout 时 3D 层尚未创建）
	_compute_layout()
	_reposition_ui()
	_rebuild_info_style()
	_sync_board_cards_3d()
	# v0.104：3D 层就位后重刷资源标签——setup() 早于 3D 创建时曾走 2D 兜底文本，
	# 这里切回"状态物件化"的精简版（第X夜·天气），避免顶部数字重复桌面物件读数。
	_refresh_all()
	# v0.82：告知玩家方向键光标导航（原作 point-and-click 的键盘版）；教学导演的提示会覆盖它
	_set_hint("方向键 ↑↓←→ 移动光标查看桌面 · Enter 看详情")
	queue_redraw()
	_log(0, "3D 桌面环境层已加载")

## v0.134：献祭入门引导——只服务教学战（玩家删档后「继续」进入的必输战）。
## 由 TutorialDirector.begin() 在开始时显式调用；教学战已预置祭品老鼠，第①步点得到。
## 新游戏主链战斗不调用此方法，故彻底没有引导。醒目提示叠加在门控之上、不额外锁操作。
func start_coach_for_tutorial() -> void:
	coach = null
	if tutorial == null or battle == null:
		return
	var has_sacrificable := false
	for c in battle.player_lanes:
		if c != null and not c.unsacrificable:
			has_sacrificable = true
			break
	if not has_sacrificable:
		return
	coach = SacrificeCoachScript.new()
	coach.start("tutorial")
	coach.step_changed.connect(_on_coach_step)
	coach.finished.connect(_on_coach_finished)
	_set_hint(coach.hint())
	queue_redraw()

func _on_coach_step(_new_step: int) -> void:
	if coach != null:
		_set_hint(coach.hint())
	queue_redraw()

func _on_coach_finished() -> void:
	var meta := get_node_or_null("/root/MetaStore")
	if meta != null:
		meta.call("mark_sacrifice_guide_seen")
	_set_hint("学会了。往后献祭不必再提示——点造物选中、拖血费牌、按铃，你自己来。")
	queue_redraw()

## v0.84：献祭血迹/颤抖是 tween 驱动的 0→1 衰减，CanvasItem 不会自动重绘——
## 这里在衰减期间持续 queue_redraw，让演出真正播放（无献祭时零开销）。
func _process(_delta: float) -> void:
	# v0.97：镜头移动时持续重绘——2D 高亮框/献祭红罩靠实时 unproject 跟随 3D 卡面，
	# 不重绘会和镜头错位（v0.83 投影联调的坑）。
	var cam_moving: bool = _stage3d != null and bool(_stage3d.call("camera_moving"))
	# v0.134：引导激活时推进脉冲相位并持续重绘，让高亮框呼吸（不锁操作，纯视觉）
	var coach_active: bool = coach != null and coach.active and not _over
	if coach_active:
		_coach_pulse = fmod(_coach_pulse + _delta * 2.4, TAU)
	# v0.138：献祭重做的低语呼吸/预警颤抖期间持续重绘（无献祭时零开销）
	var sac_active: bool = (not _sac_barks.is_empty()) or _drag_blood or _sac_omen > 0.001
	if sac_active:
		_sac_bark_t = fmod(_sac_bark_t + _delta * 2.0, TAU)
		_sac_omen = maxf(0.0, _sac_omen - _delta * 1.6)
	if _blood_flash > 0.001 or _replaying or _death_anims_active or _energy_restore_t < 0.999 or _energy_unlock_t < 0.999 or _readout_hint_t > 0.001 or cam_moving or coach_active or sac_active:
		queue_redraw()

func setup(b: Battle) -> void:
	battle = b
	# v0.121：战斗是地图用 add_child 打开的 overlay，不走 SceneRouter，
	# 故氛围在此显式切换——首领战用独立管弦曲，普通战用心跳暗环境。
	var amb := get_node_or_null("/root/AmbienceDirector")
	if amb != null and amb.has_method("play_ambience"):
		var is_boss: bool = not battle.boss.is_empty()
		amb.call("play_ambience", "boss" if is_boss else "battle", 0.9)
	_scale_display = float(clampi(battle.scale, -5, 5))
	# v0.88：能量屏基线，避免首帧误触发恢复动画
	_energy_last = clampi(battle.resources.energy, 0, 6)
	_energy_last_cap = clampi(battle.resources.energy_cap, 1, 6)
	_energy_display = float(_energy_last)
	# v0.98：每场战斗从「能量」读数起，清空上一场可能残留的点击热区
	_readout_mode = 0
	_readout_hint_t = 0.0
	_energy_screen_rect = Rect2()
	# v0.134：献祭入门引导只服务教学战，由 TutorialDirector.begin() 显式调用
	# start_coach_for_tutorial() 启动（setup 早于 tutorial 挂钩，不能在此启动）。
	# 新游戏主链战斗一律不启动——走到这里的玩家必然已在教学战献祭过。
	if is_inside_tree():
		_connect_battle()
		_refresh_all()

func _connect_battle() -> void:
	if battle == null:
		return
	battle.on_event = func(name: String, payload: Dictionary): _on_battle_event(name, payload)
	battle.on_log = func(level: int, msg: String, data: Dictionary): _on_battle_log(level, msg, data)

func _log(level: int, msg: String) -> void:
	if _logger != null:
		_logger.call("write", "info" if level < 2 else "warn", "battle-screen", msg)

func _on_battle_log(level: int, msg: String, data: Dictionary) -> void:
	_log(level, msg)

func _on_battle_event(name: String, payload: Dictionary) -> void:
	match name:
		"battle_over":
			_over = true
			if _replaying:
				# v0.87：回放未播完，暂存结果，等演出结束再 emit（避免提前跳场景）
				_replay_over_result = String(payload.get("result", ""))
				# 音效先响（声音跟着天平落定，不必等画面 banner）；由 _finish_replay 去重。
				if not _replay_over_sfx:
					_replay_over_sfx = true
					_sfx("victory" if _replay_over_result == "win" else "defeat", 0.9)
				return
			var won: bool = String(payload.get("result", "")) == "win"
			_sfx("victory" if won else "defeat", 0.9)   # v0.104 胜负音
			_show_banner("胜利！" if won else "战败…")
			battle_over.emit(String(payload.get("result", "")))
		"scale_changed":
			if _replaying:
				return   # 天平由回放步骤的砝码落下动画驱动
			_scale_flash = 1.0
			var tw := create_tween()
			tw.tween_property(self, "_scale_flash", 0.0, 0.5)
			var sway := create_tween()
			sway.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
			sway.tween_property(self, "_scale_display", float(clampi(battle.scale, -5, 5)), 0.85)
			# 3D 横秤同步倾斜（用 tween_method 跟随同一条缓动曲线）
			if _stage3d != null and _stage3d.has_method("set_scale_value"):
				var target := float(clampi(battle.scale, -5, 5))
				var st := create_tween()
				st.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
				st.tween_method(Callable(_stage3d, "set_scale_value"), _scale_display, target, 0.85)
				if _stage3d.has_method("set_scale_weights"):
					st.finished.connect(func(): _stage3d.call("set_scale_weights", target))
			_sfx("scale_weight", 0.8)   # v0.104 砝码落盘（牙齿砝码的清脆声）
			queue_redraw()
		"creature_death":
			# v0.90 全局死亡动画；敲铃回放期间由回放自己的碎裂演出负责，不重复画。
			if not _replaying:
				_start_death_anim(payload)
		"judgement_placed":
			# v0.130 黄昏台词：审判卡首次放置时黄昏低语一句，跨存档只说一次。
			var meta := get_node_or_null("/root/MetaStore")
			if meta != null and bool(meta.call("consume_judgement_line")):
				_show_judgement_line("黄昏：有人拿着一把不公天平去审判其他。")
		"sacrifice":
			# v0.107「诸神黄昏·从容赴死」：献祭＝造物走向命定的终局（呼应黄昏台词
			# "它们本就是为这一刻被带来的"）。保留 v0.104 三段重量反馈不破坏机制：
			# 血滴闪光 + 骨坛不可擦除的血骨痕迹 + 点名告别文案。
			_blood_flash = 1.0
			var bft := create_tween()
			bft.tween_property(self, "_blood_flash", 0.0, 0.7)
			var lost_name := String(payload.get("name", "造物"))
			var cnt := int(payload.get("count", 1))
			var val := int(payload.get("value", 0))
			# 听觉重量：吱叫→闷响→湿溅，三段献祭声（每次献祭都响，轻微变调避免重复感）
			_sfx("sacrifice", 1.0, 0.94 + float(cnt % 3) * 0.04)
			if _stage3d != null:
				_stage3d.call("add_sacrifice_mark", cnt - 1)   # 0-based 累计痕迹
				_stage3d.call("altar_sacrifice_fx")
			# v0.138 献祭镜头主线：献祭扣血这一刻＝刀落。触发运镜的"强震→下沉→回位"三段，
			# 接续此前选中时的"怼脸对视"。这样镜头才真正走完原作那条时间轴，而不是闪一下坛子就回位。
			if _stage3d != null:
				_stage3d.call("strike_sacrifice")
			# 低语气泡在这一刻"说完"消失；全盘一瞬颤抖预警（剖开的顿点）。
			var dead_eid := String(payload.get("eid", ""))
			if not dead_eid.is_empty():
				_sac_barks.erase(dead_eid)
			_sac_omen = 1.0
			# 文案点名 + 命定赴死 + 永久 + 第几次，把"重量"钉进认知
			_set_hint("永别了 %s · 为这一刻而来（第 %d 次献祭）· 永久 → +%d 血" % [lost_name, cnt, val])
			queue_redraw()
		"toast":
			_set_hint(String(payload.get("text", "")))
		"draw":
			# v0.104 抽牌声：0.12s 内合并多张，避免一回合抽满手牌时响成一片
			var now := Time.get_ticks_msec()
			if now - _last_draw_sfx > 120:
				_last_draw_sfx = now
				_sfx("draw", 0.5)
		"draw_fatigue":
			_set_hint("牌堆耗尽——疲劳！")
		"fatigue_started":   # v0.132 疲劳降临：天平开始被啃噬
			_set_hint("牌堆已空 · 饥饿将至，天平开始倾斜")
		"fatigue_damage":    # 每 2 回合自伤天平 1 点
			_set_hint("饥饿啃噬天平 −1（太饿没力气战斗）")
		"hunger_summoned":   # 饥饿单位爬上场
			_set_hint("饥饿从灰烬里爬出，越拖越强")
		"hunger_grown":      # 饥饿随时间变强
			_set_hint("饥饿变强了 +1/+1")
		"death_chain":       # v0.137 死亡骑士「死亡连锁」：敌方+1/+1、玩家扣血+恐惧
			if not _replaying and int(payload.get("step", 0)) == 1:
				_sfx("death_flame", 0.85)   # 只响首轮，避免多轮叠音
			var hit := int(payload.get("playerHit", 0))
			var buffed := int(payload.get("enemyBuffed", 0))
			_set_hint("死亡连锁！敌方 %d 只 +1/+1 · 你 %d 只各 −1 血并陷入恐惧" % [buffed, hit])
			queue_redraw()
		_:
			pass

## v0.138：按 card_id 从 CardCatalog 取族群，供临死低语按族群兜底选台词。
func _creature_tribe(c: Creature) -> String:
	if c == null:
		return ""
	var card := CardCatalog.by_id(c.card_id)
	return String(card.get("tribe", ""))

func _set_hint(text: String) -> void:
	if _hint_label != null:
		_hint_label.text = text
	if _hint_bar != null:
		_hint_bar.text = text
		_hint_bar.visible = not text.is_empty()

func _show_banner(text: String) -> void:
	if _banner != null:
		_banner.text = text
		_banner.visible = true

## v0.130 黄昏台词：字号收敛成叙事低语（区别于胜利大字），淡入停留后淡出。
func _show_judgement_line(text: String) -> void:
	if _banner == null:
		return
	_banner.text = text
	_banner.visible = true
	_banner.modulate.a = 0.0
	_banner.add_theme_font_size_override("font_size", 30)
	var tw := create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.5)
	tw.tween_interval(3.0)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.8)
	tw.finished.connect(func():
		if is_instance_valid(_banner):
			_banner.visible = false
			_banner.modulate.a = 1.0
			_banner.add_theme_font_size_override("font_size", 52))  # 还原胜利大字字号

# ==================== 布局 ====================
func _compute_layout() -> void:
	var w := size.x
	var h := size.y
	var top_h := 52.0
	var hand_h := 176.0
	var col_top := top_h + 6.0
	var col_bottom := h - hand_h - 8.0
	var col_h := maxf(140.0, col_bottom - col_top)
	var margin := 14.0
	var sep := 12.0
	# v0.79：3D 模式下左栏加宽到 250px，容纳原作式「天平+铃铛+印记书」三件桌面实体；
	# 右栏收窄到 168px 放道具区/双牌堆/蜡烛。2D 回退仍用旧宽度。
	var left_w := 240.0
	var info_w := 220.0
	if _stage3d != null:
		left_w = 250.0
		info_w = 170.0
	var board_x := margin + left_w + sep
	var board_w := maxf(220.0, w - board_x - sep - info_w - margin)
	_layout = {
		"top": Rect2(0, 0, w, top_h),
		"left": Rect2(margin, col_top, left_w, col_h),
		"board": Rect2(board_x, col_top, board_w, col_h),
		"info": Rect2(w - margin - info_w, col_top, info_w, col_h),
		"hand": Rect2(0, h - hand_h, w, hand_h),
	}

func _slot_rect(row: int, col: int) -> Rect2:
	# v0.80：透视模式下格子是屏幕梯形，用世界四角投影的包围盒对齐 3D 卡面（单一真源 BoardCards3D）。
	if _stage3d != null:
		var cam: Camera3D = _stage3d.get("camera") as Camera3D
		if cam != null:
			var corners: Array = BoardCards3D.slot_world_corners(row, col)
			var minp := Vector2(INF, INF)
			var maxp := Vector2(-INF, -INF)
			for w in corners:
				var s := cam.unproject_position(w)
				minp.x = minf(minp.x, s.x); minp.y = minf(minp.y, s.y)
				maxp.x = maxf(maxp.x, s.x); maxp.y = maxf(maxp.y, s.y)
			return Rect2(minp, maxp - minp)
	# 2D 回退布局
	var b: Rect2 = _layout.get("board", Rect2())
	var pad := 12.0
	var gap := 9.0
	var cw := (b.size.x - pad * 2 - gap * 3) / 4.0
	var rh := (b.size.y - pad * 2 - gap * 2) / 3.0
	return Rect2(b.position.x + pad + col * (cw + gap), b.position.y + pad + row * (rh + gap), cw, rh)

func _slot_creature(row: int, col: int) -> Creature:
	if battle == null:
		return null
	match row:
		0: return battle.enemy_queue[col]
		1: return battle.enemy_lanes[col]
		2: return battle.player_lanes[col]
	return null

func _slot_at_local(local: Vector2) -> int:
	for col in range(4):
		if _slot_rect(2, col).has_point(local):
			return col
	return -1

## v0.81：原作第一章手牌是握在手里的大扇形——贴近镜头、互相遮挡、中间高两边低。
## 牌宽加大到 138、中心间距压缩到 96（相邻重叠 42px），底部成弧形排布。
func _hand_card_rect(i: int, n: int) -> Rect2:
	var hand: Rect2 = _layout.get("hand", Rect2())
	var cw := 138.0
	var ch := 172.0
	var step := 96.0   # < cw，相邻牌互相遮挡，形成扇形握牌感
	var total := cw + (n - 1) * step
	var start_x := (hand.size.x - total) / 2.0
	# 弧形：以中点为零点，越靠两端 y 越低（牌面下沿呈倒弧），贴合 b_hand_bright.png
	var centered: float = float(i) - float(n - 1) / 2.0
	var norm: float = centered / float(maxi(n - 1, 1) / 2) if n > 1 else 0.0
	var y_off := 16.0 * norm * norm
	return Rect2(hand.position.x + start_x + i * step, hand.position.y - 20.0 + y_off, cw, ch)

## 手牌扇形角度（弧度）：原作式 ±15° 明显外展（v0.80 仅 ±1.6° 几乎看不出）。
func _hand_card_angle(i: int, n: int) -> float:
	if n <= 1:
		return 0.0
	var centered: float = float(i) - float(n - 1) / 2.0
	var norm: float = centered / float(maxi(n - 1, 1) / 2)
	return deg_to_rad(norm * 15.0)

func _on_resized() -> void:
	_compute_layout()
	_reposition_ui()
	_refresh_hand()
	_sync_board_cards_3d()
	queue_redraw()

# ==================== 控件 ====================
func _build_ui() -> void:
	_build_top_bar()
	_build_info_panel()
	_build_hand_area()
	# v0.81：底部提示条（3D 模式替代被撤的羊皮纸面板，贴棋盘下沿、不遮手牌）
	_hint_bar = Label.new()
	_hint_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_bar.add_theme_font_size_override("font_size", 15)
	_hint_bar.add_theme_color_override("font_color", Color("e8cd7a"))
	_hint_bar.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_hint_bar.add_theme_constant_override("shadow_offset_x", 1)
	_hint_bar.add_theme_constant_override("shadow_offset_y", 1)
	_hint_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_bar.visible = false
	add_child(_hint_bar)
	_banner = Label.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 52)
	_banner.add_theme_color_override("font_color", C_GOLD)
	_banner.visible = false
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_banner)

func _build_top_bar() -> void:
	var title := Label.new()
	title.text = "黎善明夜 · 战斗"
	title.position = Vector2(14, 12)
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", C_GOLD)
	add_child(title)
	_resource_label = Label.new()
	_resource_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_resource_label.offset_left = 210
	_resource_label.offset_right = -160
	_resource_label.offset_top = 12
	_resource_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resource_label.add_theme_font_size_override("font_size", 15)
	_resource_label.add_theme_color_override("font_color", C_PAPER)
	add_child(_resource_label)
	_bell_button = _make_tool_button(ICON_BELL, "按铃结算", C_GOLD)
	_bell_button.pressed.connect(_on_bell)
	add_child(_bell_button)
	# v0.79：印记书按钮（触屏入口；桌面端也可按 A/D 或点桌面书实体）
	var book_icon: Texture2D = null
	var book_path := "res://data/art/book.webp"
	if ResourceLoader.exists(book_path):
		book_icon = load(book_path) as Texture2D
	_book_button = _make_tool_button(book_icon if book_icon != null else ICON_BELL, "印记书", C_BONE)
	_book_button.pressed.connect(_open_sigil_book)
	add_child(_book_button)
	# v0.86：造物图鉴按钮（数值/现实依据/来源/印记，触屏入口）
	_codex_button = _make_tool_button(book_icon if book_icon != null else ICON_BELL, "造物图鉴", C_GOLD)
	_codex_button.pressed.connect(_open_codex)
	add_child(_codex_button)

func _build_info_panel() -> void:
	_info_panel = PanelContainer.new()
	# 羊皮纸纹理底 + 木质金边（替代纯米黄色块）
	var parch: Texture2D = TF.parchment(256, 384, 5)
	var sb := StyleBoxTexture.new()
	sb.texture = parch
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	sb.modulate_color = Color(1, 1, 1, 1)
	# 外描边用一个平铺 StyleBox 包裹：Panel 用 texture，边由 _draw 补
	_info_panel.add_theme_stylebox_override("panel", sb)
	add_child(_info_panel)
	var vbox := VBoxContainer.new()
	_info_panel.add_child(vbox)
	var h := Label.new()
	h.text = "战斗须知"
	h.add_theme_font_size_override("font_size", 20)
	h.add_theme_color_override("font_color", C_INK)
	vbox.add_child(h)
	var body := Label.new()
	body.name = "Body"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 15)
	body.add_theme_color_override("font_color", C_INK)
	vbox.add_child(body)
	_hint_label = Label.new()
	_hint_label.name = "Hint"
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_size_override("font_size", 14)
	_hint_label.add_theme_color_override("font_color", Color("8a2b12"))
	vbox.add_child(_hint_label)

## 3D 模式下把右侧羊皮纸信息面板调半透明，让桌面从面板后透出（回退 2D 时恢复不透明）
func _rebuild_info_style() -> void:
	if _info_panel == null:
		return
	var sb := _info_panel.get_theme_stylebox("panel") as StyleBoxTexture
	if sb == null:
		return
	# StyleBoxTexture 是共享资源可能，duplicate 后再改，避免污染其他面板
	sb = sb.duplicate() as StyleBoxTexture
	sb.modulate_color = Color(1, 1, 1, 0.74) if _stage3d != null else Color(1, 1, 1, 1)
	_info_panel.add_theme_stylebox_override("panel", sb)

func _build_hand_area() -> void:
	_hand_area = Control.new()
	_hand_area.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_hand_area)

func _reposition_ui() -> void:
	var info: Rect2 = _layout["info"]
	# v0.81：3D 模式隐藏羊皮纸「战斗须知」大面板，右侧露出桌面实物；纯 2D 回退仍保留
	_info_panel.visible = _stage3d == null
	var right_top_h := 208.0
	_info_panel.position = Vector2(info.position.x, info.position.y + right_top_h)
	_info_panel.size = Vector2(info.size.x, maxf(60.0, info.size.y - right_top_h))
	var top: Rect2 = _layout["top"]
	# v0.79 顶栏三按钮：锤(172) / 铃(140) / 印记书(120)，从右往左排，避免重叠
	_bell_button.position = Vector2(top.size.x - 156, 5)
	_bell_button.size = Vector2(148, 44)
	if _book_button != null:
		_book_button.position = Vector2(top.size.x - 284, 5)
		_book_button.size = Vector2(124, 44)
	if _hammer_button != null:
		_hammer_button.position = Vector2(top.size.x - 464, 5)
		_hammer_button.size = Vector2(176, 44)
	if _codex_button != null:
		_codex_button.position = Vector2(top.size.x - 654, 5)
		_codex_button.size = Vector2(184, 44)
	var hand: Rect2 = _layout["hand"]
	_hand_area.position = hand.position
	_hand_area.size = hand.size
	if _hint_bar != null:
		# v0.81：手牌上移 20px 后提示条要再抬高，避免压在手牌上；居中加半透明底衬
		_hint_bar.position = Vector2(0, hand.position.y - 54)
		_hint_bar.size = Vector2(size.x, 24)

# ==================== 统一绘制 ====================
## 3D 桌面透出时，主面板底用半透明；纯 2D 回退时用不透明。
func _bg_alpha() -> float:
	return 0.62 if _stage3d != null else 1.0

func _draw() -> void:
	var w := size.x
	var h := size.y
	# 3D 环境层：Node3D 画在世界层，2D Canvas 盖其上。
	# 有 3D 舞台时只叠一层半透明暗化（让低模桌面透出又压暗聚焦 UI），
	# 无 3D 时回退到原来的纯 2D 木纹桌面 —— 保证一键可退、Web 3D 失败也不塌。
	if _stage3d != null:
		# 轻压暗让 3D 桌面成为背景主体，文字/卡牌仍靠自身底板保证可读
		draw_rect(Rect2(0, 0, w, h), Color(0.10, 0.06, 0.03, 0.16))
		var vig3: Texture2D = TF.vignette(256, 256)
		draw_texture_rect(vig3, Rect2(0, 0, w, h), false, Color(1, 1, 1, 0.55))
	else:
		# 暗木桌面纹理（替代纯色墙）
		var wood: Texture2D = TF.wood(512, 512, 7)
		draw_texture_rect(wood, Rect2(0, 0, w, h), true)
		# 暖烛光顶照
		for i in range(6):
			var a := 0.055 * float(6 - i) / 6.0
			draw_rect(Rect2(0, float(i) * h / 6.0, w, h / 6.0), Color(0.72, 0.42, 0.16, a))
		# 暗角聚焦
		var vig: Texture2D = TF.vignette(256, 256)
		draw_texture_rect(vig, Rect2(0, 0, w, h), false)
	# 顶栏：木框 + 金边
	var top_r: Rect2 = _layout.get("top", Rect2())
	if top_r.size.y > 0:
		draw_rect(top_r, Color(VT.WOOD, 0.96))
		draw_line(Vector2(top_r.position.x, top_r.end.y - 1), Vector2(top_r.end.x, top_r.end.y - 1), VT.GOLD_DIM, 1.5)
	# 手牌区底：略深的木
	var hand_r: Rect2 = _layout.get("hand", Rect2())
	if hand_r.size.y > 0:
		draw_rect(hand_r, Color(0.08, 0.06, 0.04, 0.55))
	# 信息面板金边（纹理底由 StyleBoxTexture 提供）——v0.81：3D 模式面板已撤，金边也一起撤，
	# 让右侧桌面牌堆/道具实体完整露出；纯 2D 回退仍画。
	var info_r: Rect2 = _layout.get("info", Rect2())
	if info_r.size.x > 0 and _stage3d == null:
		draw_rect(info_r, Color("3a2a12", 0.9), false, 3.0)
		draw_rect(info_r.grow(2), Color("1a1208", 0.8), false, 1.0)
	_draw_left_panel()
	if _replaying:
		_draw_replay()
	else:
		_draw_board()
	if _death_anims_active and not _replaying:
		_draw_death_anims(_theme_font())
	_draw_right_panel()
	# v0.82：方向键区域光标（取景角标 + 准星），只有激活后显示
	if _cursor_active and _stage3d != null:
		_draw_cursor()
	# v0.81：底部提示条底衬（内容由 _hint_bar Label 承载，只在有提示时画）
	if _hint_bar != null and _hint_bar.visible and _stage3d != null:
		draw_rect(_hint_bar.get_rect().grow(2), Color("0a0705", 0.72), true)
	_draw_hand_cards()
	# v0.138：献祭体验重做的 2D 演出层——活物临死低语气泡 + 拖拽血丝牵引 + 全盘颤抖预警。
	# 盖在手牌之上，纯视觉不碰命中；镜头由 BattleStage3D 运镜层同步驱动。
	_draw_sacrifice_vfx()
	# v0.134：献祭入门引导——醒目三步横幅 + 当前目标金框脉冲（纯视觉，不拦截点击）
	if coach != null and coach.active and not _over:
		_draw_coach_guide()
	if _scale_flash > 0.01:
		var s: Rect2 = _layout.get("left", Rect2())
		draw_rect(s, Color(1, 0.84, 0.29, 0.16 * _scale_flash))

## v0.138 献祭体验重做的 2D 演出层（配合 BattleStage3D 的怼脸运镜）：
## ① 选中祭品的活物在其格位上方吐一句"认命"低语——让那张牌是活的，怼脸时看得见。
## ② 拖血费牌时从手牌向选中祭品牵一条血丝——"拿这条命换那张牌"的交易感可视化。
## ③ 刀落一瞬全盘边缘暗红脉冲——剖开的顿点，与镜头强震同步。
## 全程纯 2D 叠加，不碰 3D 命中，也吞不掉任何点击。
func _draw_sacrifice_vfx() -> void:
	var font: Font = _theme_font()
	# ① 活物临死低语气泡
	if not _sac_barks.is_empty() and battle != null:
		for eid in _sac_barks.keys():
			var c: Creature = battle.find_creature(String(eid))
			if c == null:
				continue
			var col: int = battle.player_lanes.find(c)
			if col < 0:
				continue
			var r: Rect2 = _slot_rect(2, col)
			var info: Dictionary = _sac_barks[eid]
			var line: String = String(info.get("line", ""))
			if line.is_empty():
				continue
			# 呼吸淡入：气泡随 _sac_bark_t 轻微起伏，存活越久越稳（不闪）
			var pulse: float = 0.86 + 0.14 * sin(_sac_bark_t * 1.4 + float(col) * 1.7)
			var bw: float = clampf(r.size.x * 1.28, 150.0, 300.0)
			var bh: float = 40.0
			var bx: float = r.position.x + (r.size.x - bw) * 0.5
			var by: float = r.position.y - bh - 8.0 - 2.0 * sin(_sac_bark_t * 2.1)
			var bubble := Rect2(bx, by, bw, bh)
			draw_rect(bubble, Color("160a08", 0.90 * pulse), true)
			draw_rect(bubble, Color(C_BLOOD.r, C_BLOOD.g, C_BLOOD.b, 0.75 * pulse), false, 1.5)
			draw_rect(bubble.grow(1.5), Color(0, 0, 0, 0.35 * pulse), false, 1.0)
			# 气泡下方小尖角指向这只造物
			var tip := Vector2(bubble.get_center().x, bubble.end.y)
			draw_line(tip, tip + Vector2(-7, 9), Color(C_BLOOD.r, C_BLOOD.g, C_BLOOD.b, 0.75 * pulse), 1.5)
			draw_line(tip, tip + Vector2(7, 9), Color(C_BLOOD.r, C_BLOOD.g, C_BLOOD.b, 0.75 * pulse), 1.5)
			draw_string(font, bubble.position + Vector2(10, bh * 0.62), line,
				HORIZONTAL_ALIGNMENT_CENTER, int(bw - 20), 14, Color("f0d9c0", 0.96 * pulse))
	# ② 血丝牵引：拖血费牌时，从手牌尖连向每个选中祭品
	if _drag_blood and battle != null and not _selected_sacrifice.is_empty():
		var from: Vector2 = Vector2(size.x * 0.5, size.y - 40.0)
		if _drag_ghost != null and is_instance_valid(_drag_ghost):
			from = _drag_ghost.global_position + Vector2(_drag_ghost.size.x * 0.5, 0.0)
		for eid in _selected_sacrifice:
			var c: Creature = battle.find_creature(String(eid))
			if c == null:
				continue
			var col: int = battle.player_lanes.find(c)
			if col < 0:
				continue
			var to: Vector2 = _slot_rect(2, col).get_center()
			_draw_blood_thread(from, to)
	# ③ 刀落全盘颤抖预警：边缘暗红脉冲 + 顶部落刀高光
	if _sac_omen > 0.001:
		var o: float = _sac_omen
		var edge: float = 46.0 + 30.0 * (1.0 - o)
		var blood_edge := Color(C_BLOOD.r, C_BLOOD.g, C_BLOOD.b, 0.30 * o)
		draw_rect(Rect2(0, 0, size.x, edge), blood_edge, true)
		draw_rect(Rect2(0, size.y - edge, size.x, edge), blood_edge, true)
		draw_rect(Rect2(0, 0, edge, size.y), blood_edge, true)
		draw_rect(Rect2(size.x - edge, 0, edge, size.y), blood_edge, true)

## 手牌→祭品的一条血丝：贝塞尔式下垂曲线 + 沿线血滴，暗示"这条命流过去换那张牌"。
func _draw_blood_thread(from: Vector2, to: Vector2) -> void:
	var col := Color(C_BLOOD.r, C_BLOOD.g, C_BLOOD.b, 0.55)
	var sag: float = clampf(from.distance_to(to) * 0.22, 18.0, 70.0)
	var ctrl := Vector2((from.x + to.x) * 0.5, maxf(from.y, to.y) + sag)
	var prev: Vector2 = from
	for i in range(1, 13):
		var t: float = float(i) / 12.0
		var u: float = 1.0 - t
		var pt: Vector2 = u * u * from + 2.0 * u * t * ctrl + t * t * to
		draw_line(prev, pt, col, 2.2 - t * 1.0)
		if i % 3 == 0:
			CardFacePainter.drop(self, pt, 3.2, Color(col.r, col.g, col.b, 0.85))
		prev = pt
	CardFacePainter.drop(self, to, 5.0, Color(col.r, col.g, col.b, 0.9))

## v0.134 献祭入门引导横幅 + 当前目标高亮。
## 醒目但不锁操作：横幅画在棋盘顶部当"告示"，目标只加呼吸金框，不吸收任何点击。
func _draw_coach_guide() -> void:
	if coach == null or not coach.active:
		return
	var font: Font = _theme_font()
	var board: Rect2 = _layout.get("board", Rect2())
	var banner := Rect2(board.position.x, board.position.y + 4, board.size.x, 64)
	var pulse: float = 0.5 + 0.5 * sin(_coach_pulse)
	# 告示底板：暗羊皮纸 + 金边（金边随脉冲明暗呼吸）
	draw_rect(banner, Color("1a1006", 0.94), true)
	draw_rect(banner, Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.45 + 0.45 * pulse), false, 2.5)
	draw_rect(banner.grow(-5), Color("3a2a10", 0.55), false, 1.0)
	# 标题行：「献祭入门」+ 三步进度点
	var title := "献 祭 入 门"
	var tx := banner.position.x + 14
	draw_string(font, Vector2(tx, banner.position.y + 24), title,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(C_GOLD, 0.85 + 0.15 * pulse))
	var dot_x := banner.position.x + 148
	for i in range(3):
		var col: Color = C_GOLD if (coach.step >= i or (coach.step == i)) else Color(0.35, 0.30, 0.20)
		if coach.step == i:
			col = Color(1.0, 0.86, 0.35, 0.55 + 0.45 * pulse)
		draw_circle(Vector2(dot_x + i * 20, banner.position.y + 18), 5.0, col)
	# 正文：当前步提示（可能较长，按字宽折行）
	var hint_text: String = String(coach.hint())
	var lines: Array = _wrap_text(font, hint_text, int(banner.size.x - 28), 15)
	for li in range(mini(lines.size(), 2)):
		draw_string(font, Vector2(tx, banner.position.y + 45 + li * 15), String(lines[li]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("f0e2b0"))
	# 当前目标高亮（呼吸金框，只画提示不吞点击）
	var target: String = String(coach.highlight_target())
	var glow: Color = Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.55 + 0.40 * pulse)
	match target:
		"creature":
			for col in range(4):
				var c: Creature = battle.player_lanes[col]
				if c == null or c.unsacrificable:
					continue
				if _stage3d != null:
					_draw_slot_quad(2, col, glow, 3.5)
				else:
					var r := _slot_rect(2, col)
					draw_rect(r.grow(-2), glow, false, 3.0)
				# 指尖提示小箭头+字（贴格上沿）
				var rr := _slot_rect(2, col)
				draw_string(font, Vector2(rr.position.x + 6, rr.position.y + 18), "点我献祭",
					HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffe6a0"))
		"hand":
			# 手牌带血费的那张加脉冲金框
			var n := battle.hand.size()
			for i in range(n):
				var entry: Dictionary = battle.hand[i]
				var card := CardCatalog.by_id(String(entry.get("id", "")))
				var cv: Variant = card.get("cost", null)
				var cd: Dictionary = cv if cv is Dictionary else {}
				if String(cd.get("resource", "")) != "blood":
					continue
				var r := _hand_card_rect(i, n)
				draw_rect(r.grow(2), glow, false, 3.0)
				var cc := r.get_center()
				draw_string(font, Vector2(cc.x - 26, r.position.y + 20), "拖我上场",
					HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffe6a0"))
				break
		"bell":
			# 铃铛按钮脉冲描边——用与 _reposition_ui 相同的绝对坐标，避免 get_rect 时机为 0
			var top: Rect2 = _layout.get("top", Rect2())
			var bell_r := Rect2(top.size.x - 156, 5, 148, 44)
			draw_rect(bell_r.grow(4), glow, false, 3.5)
			draw_string(font, Vector2(bell_r.position.x - 8, bell_r.position.y + 56), "▼ 点这里按铃",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("ffe6a0"))

# ---- v0.100 暖琥珀 CRT 终端绘制原语（借鉴 MIT CRT Lite 思路，纯代码，不引入外部素材）----
## CRT 屏幕底：深色玻璃底 + 金属拉丝边框 + 四角铆钉 + 顶部电源灯。
func _draw_crt_bezel(rect: Rect2) -> void:
	draw_rect(rect.grow(2), Color("0a0704", 0.85), true)
	draw_rect(rect.grow(2), Color("3a2e18"), false, 1.0)
	draw_rect(rect, CRT_FRAME, true)
	draw_rect(rect, Color("a8833a", 0.85), false, 1.5)
	draw_rect(rect.grow(-4), CRT_BG, true)
	draw_rect(rect.grow(-4), Color("2a1a0a", 0.55), true)
	draw_rect(rect.grow(-4), Color(CRT_AMBER.r, CRT_AMBER.g, CRT_AMBER.b, 0.18), false, 1.0)
	for c in [rect.position + Vector2(3, 3), Vector2(rect.end.x - 3, rect.position.y + 3),
			Vector2(rect.position.x + 3, rect.end.y - 3), rect.end + Vector2(-3, -3)]:
		draw_circle(c, 2.2, Color("1a1206"))
		draw_circle(c, 1.3, Color("c9a24c"))
	# 电源灯放左下角，避开标题行右侧读数
	var lamp := Vector2(rect.position.x + 9.0, rect.end.y - 8.0)
	draw_circle(lamp, 3.0, Color("3a2a08"))
	draw_circle(lamp, 1.8, Color("ffd24a", 0.9))

## 磷光文字：先画一层低 alpha 辉光，再画本体，模拟荧光粉余晖。
func _draw_crt_text(font: Font, at: Vector2, text: String, align: int, width: int,
		size: int, col: Color, glow: float = 0.28) -> void:
	if glow > 0.0:
		draw_string(font, at, text, align, width, size, Color(col.r, col.g, col.b, glow))
	draw_string(font, at, text, align, width, size, col)

## 扫描线：每 3px 一条横向暗线；每 4 条叠一条更暗的场消隐线。
func _draw_crt_scanlines(rect: Rect2) -> void:
	var y := rect.position.y + 2.0
	var i := 0
	while y < rect.end.y - 1.0:
		var a := 0.16 if i % 4 == 0 else 0.07
		draw_line(Vector2(rect.position.x + 3.0, y), Vector2(rect.end.x - 3.0, y),
			Color(0.0, 0.0, 0.0, a), 1.0)
		y += 3.0
		i += 1

## 曲面暗角：四边向中心压暗（矩形条近似 CRT 球面边缘失光）。
func _draw_crt_vignette(rect: Rect2) -> void:
	var inner := rect.grow(-4)
	var bands := 6
	var bw := 4.0
	for i in range(bands):
		var a := 0.20 * (1.0 - float(i) / float(bands))
		var o := float(i) * bw
		if inner.size.x - o * 2.0 <= 0.0 or inner.size.y - o * 2.0 <= 0.0:
			break
		var band := Color(0.0, 0.0, 0.0, a)
		draw_rect(Rect2(inner.position.x + o, inner.position.y + o, inner.size.x - o * 2.0, bw), band, true)
		draw_rect(Rect2(inner.position.x + o, inner.end.y - o - bw, inner.size.x - o * 2.0, bw), band, true)
		draw_rect(Rect2(inner.position.x + o, inner.position.y + o, bw, inner.size.y - o * 2.0), band, true)
		draw_rect(Rect2(inner.end.x - o - bw, inner.position.y + o, bw, inner.size.y - o * 2.0), band, true)

## 玻璃斜向反光：淡白带，让屏幕像玻璃而非贴纸。
func _draw_crt_glare(rect: Rect2) -> void:
	var inner := rect.grow(-4)
	var x0 := inner.position.x
	var y0 := inner.position.y
	var w := inner.size.x
	var h := inner.size.y
	var p0 := Vector2(x0 + w * 0.05, y0)
	var p1 := Vector2(x0 + w * 0.22, y0)
	var p2 := Vector2(x0 + w * 0.42, y0 + h)
	var p3 := Vector2(x0 + w * 0.25, y0 + h)
	draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3]), Color("fff4d0", 0.055))
	draw_rect(Rect2(x0 + 4.0, y0 + 1.0, w - 8.0, 1.0), Color("ffe9b0", 0.10), true)

## CRT 收尾层：内容画完后统一叠扫描线+暗角+反光。
func _draw_crt_finish(rect: Rect2) -> void:
	_draw_crt_scanlines(rect)
	_draw_crt_vignette(rect)
	_draw_crt_glare(rect)

# ---- 右侧：道具 + 双牌堆（原作第一章布局）----
## v0.116：用户否决 v0.99 的"2D CRT 道具屏妥协"——3D 模式道具改为桌右实体锤子
## （BattleStage3D 的 Hammer3D），这里只画一枚贴桌面的小标签，不再画电子屏。
## 纯 2D 回退（_stage3d==null，无 3D/弱机）仍画简化道具条，保证不锁死流程。
func _draw_right_panel() -> void:
	var s: Rect2 = _layout.get("info", Rect2())
	if s.size.x <= 0 or battle == null:
		return
	var font := _theme_font()
	var px := s.position.x + 8.0
	var py := s.position.y + 10.0
	var inner_w := s.size.x - 16.0
	if _stage3d != null:
		# v0.118：3D 模式道具是桌上一排 5 件实体。更新投影热区 + 按本场持有设亮暗 + 顶栏小标签。
		_item_slots = []
		_item_slot_ids = []
		_update_item_hotspots()
		var avail_ids: Array = []
		for iid in battle.items.held_ids():
			if battle.items.can_use(String(iid)):
				avail_ids.append(String(iid))
		_stage3d.call("set_items_available", avail_ids)
		var usable_n: int = avail_ids.size()
		draw_string(font, Vector2(px, py + 4),
			"桌上道具 %d 件 · 可用 %d" % [battle.items.count(), usable_n],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_GOLD)
		# 可用道具脚下贴地柔光（不用方框，避免网页热区感）。
		for iid in avail_ids:
			var hr: Rect2 = _item_hotspots.get(iid, Rect2())
			if hr.size.x > 0:
				var base := Vector2(hr.position.x + hr.size.x * 0.5, hr.position.y + hr.size.y * 0.88)
				for i in range(3):
					draw_circle(base, 22.0 - i * 6.5, Color(0.98, 0.78, 0.30, 0.11 - i * 0.025))
	else:
		# 纯 2D 回退：简化道具条（不画 CRT 大屏），点击走顶栏锤子按钮 / 这里的热区。
		_draw_item_screen(Rect2(px, py, inner_w, s.size.y * 0.4), font)

	if _stage3d == null:
		# 纯 2D 回退才画 2D 牌堆（3D 模式牌堆是桌面实体）
		var deck_y := py + s.size.y * 0.4 + 18.0
		draw_string(font, Vector2(px, deck_y), "牌 堆", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_GOLD)
		deck_y += 12.0
		var deck_w := minf(inner_w * 0.42, 54.0)
		var deck_h := deck_w * 1.34
		_draw_deck_back(Rect2(px, deck_y, deck_w, deck_h), "主", str(battle.main_deck.size()), C_BRASS, font)
		var sx := px + deck_w + 14.0
		var gs_node := get_node_or_null("/root/GameState")
		var side_name: String = String(gs_node.get("side_deck")) if gs_node != null else "fuel"
		var side_label: String = String({"fuel": "燃料", "skeleton": "骷髅", "bee": "蜜蜂"}.get(side_name, side_name))
		_draw_deck_back(Rect2(sx, deck_y, deck_w, deck_h), "副", String(side_label), C_GEM, font)

## 道具大屏：嵌在右栏的一块暖琥珀 CRT 终端，每格图标 + 名称 + 次数角标 + 可用态。
## 数据源：ItemCatalog（图标/名/色/次数定义）+ ItemRuntime（本场持有/剩余次数）——单一真源。
func _draw_item_screen(rect: Rect2, font: Font) -> void:
	_draw_crt_bezel(rect)
	_draw_crt_text(font, rect.position + Vector2(9, 16), "道 具", HORIZONTAL_ALIGNMENT_LEFT, -1,
		13, CRT_AMBER_HI)
	# 顶部一行小字：终端标识，强化"系统"主题
	draw_string(font, Vector2(rect.position.x + 44, rect.position.y + 16), "INV.SYS",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(CRT_AMBER.r, CRT_AMBER.g, CRT_AMBER.b, 0.6))
	var ids: Array = battle.items.held_ids()
	_item_slots = []
	_item_slot_ids = []
	if ids.is_empty():
		draw_string(font, Vector2(rect.position.x + 12, rect.position.y + 44), "未携带道具",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, CRT_AMBER_D)
		_draw_crt_finish(rect)
		return
	var top := rect.position.y + 28.0
	var avail_h := rect.size.y - 36.0
	var cell_h := minf(avail_h / float(maxi(1, ids.size())), 132.0)
	var pad_x := 6.0
	var cell_w := rect.size.x - pad_x * 2.0
	var icon_side := mini(46, int(cell_h - 16.0))
	for i in range(ids.size()):
		var iid := String(ids[i])
		var def := ItemCatalog.by_id(iid)
		var on := battle.items.can_use(iid)
		var col: Color = ItemCatalog.color(iid)
		var glow_col := CRT_AMBER if on else CRT_AMBER_D
		var cy := top + float(i) * (cell_h + 4.0)
		var cell := Rect2(rect.position.x + pad_x, cy, cell_w, cell_h - 4.0)
		# 可用态：磷光边 + 淡辉光底；不可用：暗边压灰
		draw_rect(cell, Color("1c1206", 0.95), true)
		if on:
			draw_rect(cell.grow(1), Color(glow_col.r, glow_col.g, glow_col.b, 0.16), true)
		draw_rect(cell, glow_col if on else Color("4a4030"), false, 2.0 if on else 1.0)
		# 左侧图标区
		var badge_c := Vector2(cell.position.x + 8.0 + icon_side * 0.5, cell.get_center().y)
		var icon_path := String(def.get("icon", ""))
		if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
			var tex := load(icon_path) as Texture2D
			if tex != null:
				var ts := Vector2(tex.get_width(), tex.get_height())
				var sc := minf(icon_side / ts.x, icon_side / ts.y)
				var ds := ts * sc
				var dp := Vector2(badge_c.x - ds.x * 0.5, badge_c.y - ds.y * 0.5)
				draw_texture_rect(tex, Rect2(dp, ds), false, Color(1, 1, 1, 1.0 if on else 0.4))
		else:
			draw_circle(badge_c, icon_side * 0.5, Color("1a0d07"))
			draw_circle(badge_c, icon_side * 0.5 - 1.5, glow_col if on else Color("5a4a34"))
			draw_string(font, Vector2(badge_c.x, badge_c.y + 7), String(def.get("short", "?")),
				HORIZONTAL_ALIGNMENT_CENTER, -1, int(icon_side * 0.72), CRT_AMBER_HI if on else CRT_AMBER_D)
		# 右侧文字：名称 + 次数角标（磷光）
		var tx := cell.position.x + icon_side + 14.0
		_draw_crt_text(font, Vector2(tx, cell.position.y + cell.size.y * 0.40), String(def.get("name", iid)),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CRT_AMBER_HI if on else CRT_AMBER_D,
			0.30 if on else 0.0)
		var left := battle.items.uses_left(iid)
		var usage := String(def.get("usage", ""))
		var count_txt := "不限次" if usage == "passive" else ("剩 %d 次" % maxi(0, left))
		draw_string(font, Vector2(tx, cell.position.y + cell.size.y * 0.40 + 18), count_txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, glow_col if on else CRT_AMBER_D)
		# 点击热区：整格，按 id 派发（锤子→_on_hammer）
		_item_slots.append(cell)
		_item_slot_ids.append(iid)
	# CRT 收尾：扫描线 + 暗角 + 玻璃反光（画在内容之上）
	_draw_crt_finish(rect)

func _draw_deck_back(r: Rect2, tag: String, count: String, col: Color, font: Font) -> void:
	# 叠三层卡背表现厚度
	for i in range(3):
		var off := float(2 - i) * 2.0
		draw_rect(Rect2(r.position.x + off, r.position.y - off, r.size.x, r.size.y),
			Color("1a0f08", 0.85), true)
	draw_rect(r, Color("5a1616"), true)
	draw_rect(r, Color(col, 0.8), false, 2.0)
	draw_rect(r.grow(-5), Color(col, 0.5), false, 1.0)
	# 爪印装饰
	_draw_paw(r.get_center(), Color(col, 0.55))
	draw_string(font, Vector2(r.position.x + 3, r.position.y + 15), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_PAPER)
	draw_string(font, Vector2(r.end.x - 3, r.end.y - 5), count, HORIZONTAL_ALIGNMENT_RIGHT, -1, 13, C_PAPER)

## 牌组（含主牌堆/弃牌/手牌）里是否含某道具卡 id。
func _deck_has(card_id: String) -> bool:
	if battle == null:
		return false
	for e in battle.main_deck:
		if String(e).contains(card_id):
			return true
	for e in battle.discard:
		if String(e).contains(card_id):
			return true
	for e in battle.hand:
		if String((e as Dictionary).get("id", "")).contains(card_id):
			return true
	return false

## v0.81：3D 左侧不留大面板——只有贴桌面的小净差纸签 + 献祭预览，桌面天平/铃铛/书完整露出。
func _draw_left_3d(s: Rect2, font: Font) -> void:
	var sc := clampi(battle.scale, -5, 5)
	# 天平净差纸签（贴左栏顶，小、透、像压在桌上的纸角）
	var tag := Rect2(s.position.x + 4, s.position.y + 2, minf(s.size.x - 8, 150), 60)
	draw_rect(tag, Color("1a0f08", 0.42), true)
	draw_rect(tag, Color(C_BRASS, 0.5), false, 1.0)
	draw_string(font, tag.position + Vector2(8, 18), "天平 · 净差5判胜", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(C_PAPER_D, 0.8))
	var ncol: Color = VT.GOLD_HI if sc > 0 else (Color("e5736a") if sc < 0 else C_PAPER)
	var num := "%+d" % sc
	var tw := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	draw_string(font, Vector2(tag.position.x + (tag.size.x - tw) / 2.0, tag.position.y + 48), num,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 26, ncol)
	# v0.88 能量显示屏：固定 6 格，蓝=未使用/黑=已使用/灰=未开启，带恢复与上限解锁动画
	var energy_rect := Rect2(s.position.x + 4, tag.end.y + 6, minf(s.size.x - 8, 236), 54)
	_energy_screen_rect = energy_rect
	_draw_energy_screen(energy_rect, font)
	# v0.101：3D 模式下资源常驻可读——血 / 骨 / 燃料。此前 3D 只画天平+能量屏，
	# 玩家看不到自己有多少血骨燃料，是"看不懂资源"的直接原因。
	var res_y := energy_rect.end.y + 6
	_draw_resource_strip(Rect2(s.position.x + 4, res_y, minf(s.size.x - 8, 236), 30), font)
	res_y += 34
	# 献祭预览：贴资源条下方，选中场上造物时点亮血滴（唯一需要保留的 2D 反馈）
	if _selected_sacrifice.size() > 0:
		var sv := battle.sacrifice_value(_selected_sacrifice)
		var need := _blood_need()
		var pv := Rect2(tag.position.x, res_y, s.size.x - 8, 30)
		draw_rect(pv, Color("1a0d07", 0.78), true)
		var enough := need <= 0 or sv >= need
		draw_rect(pv, VT.GOLD_HI if enough else C_BLOOD, false, 1.5)
		var shown := clampi(sv, 1, 5)
		for i in range(shown):
			_draw_drop(Vector2(pv.position.x + 11 + i * 14, pv.get_center().y + 1), 5.0, C_BLOOD)
		var txt := "+%d血" % sv
		if need > 0:
			# v0.139：明确还差几滴才能做出这张造物——原作的"还差 N 个祭品"读感。
			txt += (" 还差%d滴" % (need - sv)) if sv < need else " 已足✓"
		draw_string(font, Vector2(pv.position.x + 12 + shown * 14, pv.get_center().y + 5), txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, VT.GOLD_HI if enough else Color("e5736a"))

## v0.101：3D 模式常驻资源条——血(4滴) / 骨 / 燃料，紧凑一行半，桌面左侧永远可读。
func _draw_resource_strip(rect: Rect2, font: Font) -> void:
	if battle == null:
		return
	var r = battle.resources
	draw_rect(rect, Color("160d07", 0.72), true)
	draw_rect(rect, Color(C_BRASS, 0.45), false, 1.0)
	var cy := rect.position.y + rect.size.y * 0.5
	var x := rect.position.x + 12.0
	# 血：4 滴，点亮当前值
	for i in range(4):
		var col := C_BLOOD if i < clampi(r.blood, 0, 4) else Color("4a2a24")
		_draw_drop(Vector2(x + i * 15.0, cy), 5.5, col)
	x += 4 * 15.0 + 4.0
	draw_string(font, Vector2(x, cy + 4), "血", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_PAPER)
	x += 15.0
	# 骨
	_draw_bone(Vector2(x + 6.0, cy), C_BONE)
	draw_string(font, Vector2(x + 16.0, cy + 4), "×%d" % maxi(0, r.bone), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_PAPER)
	x += 54.0
	# 燃料
	draw_rect(Rect2(x, cy - 6.0, 12, 12), C_FUEL, true)
	draw_string(font, Vector2(x + 16.0, cy + 4), "×%d" % maxi(0, r.fuel), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_PAPER)

## v0.88 能量屏 → v0.98 一屏三用：点它循环 能量→天气→蜡烛。
## mode 0：固定 6 格三态（蓝=未用/黑=已用/灰=未开，带恢复与解锁动画）。
## mode 1：天气名 + 效果描述（折行）。mode 2：续关蜡烛（点燃图标 + 剩余支数）。
func _draw_energy_screen(rect: Rect2, font: Font) -> void:
	# 暖琥珀 CRT 终端底框
	_draw_crt_bezel(rect)
	var mode := clampi(_readout_mode, 0, 2)
	var wname := String(battle.weather.get("name", "")) if battle != null else ""
	var title := ""
	var readout := ""
	var tcol := CRT_AMBER
	match mode:
		0:
			title = "能量" if wname.is_empty() else "能量 · %s" % wname
			var cap := clampi(_energy_last_cap, 1, 6)
			var shown: int = clampi(roundi(_energy_display), 0, cap)
			readout = "%d/%d" % [shown, cap]
		1:
			title = "天气 · %s" % (wname if not wname.is_empty() else "无")
			tcol = CRT_AMBER_HI
		2:
			title = "续关蜡烛"
			tcol = Color("ffc266")
			readout = "%d 支" % (battle.player_candles if battle != null else 0)
	# 切换后短暂高亮，提示"这块屏刚被切换"
	var hl := clampf(_readout_hint_t, 0.0, 1.0)
	if hl > 0.001:
		draw_rect(rect.grow(-1), Color(CRT_AMBER_HI.r, CRT_AMBER_HI.g, CRT_AMBER_HI.b, 0.85 * hl), false, 2.0)
	_draw_crt_text(font, rect.position + Vector2(7, 13), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tcol)
	if not readout.is_empty():
		draw_string(font, Vector2(rect.end.x - 8, rect.position.y + 13), readout,
			HORIZONTAL_ALIGNMENT_RIGHT, -1, 11, CRT_AMBER_HI)
	# 分页点：三小格，当前模式高亮——暗示"可点此屏继续切换"
	var dw := 6.0
	var dg := 5.0
	var dx := rect.position.x + (rect.size.x - (3.0 * dw + 2.0 * dg)) * 0.5
	var dy := rect.end.y - 6.0
	for i in range(3):
		var dot_col: Color = tcol if i == mode else Color("4a3a1e", 0.8)
		draw_rect(Rect2(dx + float(i) * (dw + dg), dy, dw, 4.0), dot_col, true)
	# 内容区：三选一
	match mode:
		0:
			_draw_energy_cells(rect)
		1:
			_draw_weather_readout(rect, font)
		2:
			_draw_candle_readout(rect, font)
	# CRT 收尾层
	_draw_crt_finish(rect)

## 能量 6 格屏（v0.88 原逻辑，原样搬移）
func _draw_energy_cells(rect: Rect2) -> void:
	var n := 6
	var pad := 7.0
	var gap := 4.0
	var cw := (rect.size.x - pad * 2.0 - gap * float(n - 1)) / float(n)
	var chh := 20.0
	var cy := rect.position.y + 24.0
	var blue := CRT_AMBER
	var blue_hi := CRT_AMBER_HI
	var used := Color("140d05")
	var locked := Color("2b2317")
	var cap := clampi(_energy_last_cap, 1, 6)
	var shown: int = clampi(roundi(_energy_display), 0, cap)
	for i in range(n):
		var cx := rect.position.x + pad + float(i) * (cw + gap)
		var cell := Rect2(cx, cy, cw, chh)
		var unlocking := (i == _energy_unlock_idx and _energy_unlock_t < 0.999)
		var is_open: bool = i < cap
		var is_lit: bool = is_open and i < shown
		var col: Color
		if not is_open:
			col = locked
		elif is_lit:
			col = blue
		else:
			col = used
		var scale := 1.0
		if unlocking:
			var t := clampf(_energy_unlock_t, 0.0, 1.0)
			scale = 0.7 + 0.3 * t + sin(t * PI) * 0.18
			col = blue.lerp(blue_hi, sin(t * PI) * 0.7)
		elif is_lit and _energy_restore_t < 0.999:
			col = blue.lerp(blue_hi, 0.35 * sin(_energy_restore_t * PI))
		var drawn := cell.grow((cw * (scale - 1.0)) * 0.5)
		draw_rect(drawn, col, true)
		var edge: Color = Color(CRT_AMBER_D, 0.5)
		if is_lit:
			edge = Color(blue_hi, 0.9)
		if unlocking:
			edge = Color(CRT_AMBER_HI.r, CRT_AMBER_HI.g, CRT_AMBER_HI.b, 0.4 + 0.6 * sin(clampf(_energy_unlock_t, 0.0, 1.0) * PI))
		draw_rect(drawn, edge, false, 1.5 if unlocking else 1.0)
		if not is_open:
			draw_line(drawn.position + Vector2(3, 3), drawn.end + Vector2(-3, -3), Color("4a3a22", 0.7), 1.0)
			draw_line(drawn.position + Vector2(drawn.size.x - 3, 3), drawn.position + Vector2(3, drawn.size.y - 3), Color("4a3a22", 0.7), 1.0)

## 天气读数：效果描述折行（最多两行），字号小以免溢出屏幕。
func _draw_weather_readout(rect: Rect2, font: Font) -> void:
	if battle == null:
		return
	var desc := String(battle.weather.get("desc", "无天气效果。"))
	var lines := _wrap_text(font, desc, rect.size.x - 16.0, 9)
	var y := rect.position.y + 26.0
	for i in range(mini(lines.size(), 2)):
		draw_string(font, Vector2(rect.position.x + 8.0, y + float(i) * 12.0), String(lines[i]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("ffcf82"))

## 蜡烛读数：最多画 5 支（点燃/熄灭），超出用小字标注剩余。
func _draw_candle_readout(rect: Rect2, font: Font) -> void:
	var n := battle.player_candles if battle != null else 0
	var shown := clampi(n, 0, 5)
	var x := rect.position.x + 11.0
	var y := rect.position.y + 31.0
	for i in range(5):
		_draw_candle_icon(Vector2(x + float(i) * 21.0, y), i < shown)
	if n > 5:
		draw_string(font, Vector2(rect.end.x - 10.0, rect.position.y + 41.0), "+%d" % (n - 5),
			HORIZONTAL_ALIGNMENT_RIGHT, -1, 11, Color("ffc266"))

func _draw_candle_icon(at: Vector2, lit: bool) -> void:
	var body := Color("ffd98a") if lit else Color("413726")
	draw_rect(Rect2(at.x, at.y, 6.0, 11.0), body, true)
	draw_rect(Rect2(at.x, at.y, 6.0, 11.0), Color("a8863e"), false, 1.0)
	if lit:
		draw_circle(Vector2(at.x + 3.0, at.y - 3.0), 4.0, Color("ffae3c", 0.30))
		draw_circle(Vector2(at.x + 3.0, at.y - 3.0), 3.0, Color("ffb838", 0.9))
		draw_circle(Vector2(at.x + 3.0, at.y - 3.0), 1.6, Color("fff2c0"))

## 按像素宽度折行（中文逐字），供天气描述用。
func _wrap_text(font: Font, text: String, maxw: float, size: int) -> Array:
	var out: Array = []
	var line := ""
	for ch in text:
		var candidate := line + String(ch)
		if not line.is_empty() and font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > maxw:
			out.append(line)
			line = String(ch)
		else:
			line = candidate
	if not line.is_empty():
		out.append(line)
	return out

# ---- 左侧：3D 模式只留贴桌面的小净差纸签；纯 2D 回退才画完整资源栏+横秤 ----
func _draw_left_panel() -> void:
	var s: Rect2 = _layout.get("left", Rect2())
	var font := _theme_font()
	if battle == null:
		return
	if _stage3d != null:
		_draw_left_3d(s, font)
		return
	var r := battle.resources
	var narrow := false
	# 木框资源面板（上半）——3D 模式压缩高度，给下方三件实体让位；底色更透
	var res_h := 118.0 if narrow else 168.0
	var res_rect := Rect2(s.position.x, s.position.y, s.size.x, res_h)
	draw_rect(res_rect, Color(C_PANEL, 0.34 if narrow else _bg_alpha()), true)
	draw_rect(res_rect, C_SLOT_EDGE, false, 2.0)
	var px := res_rect.position.x + 12.0
	var py := res_rect.position.y + 18.0
	# 齿数徽记
	draw_string(font, Vector2(px, py), "×%d" % maxi(0, battle.scale), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, C_GEM)
	draw_string(font, Vector2(px + 44, py), "天平齿数", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_PAPER_D)
	py += 22.0 if narrow else 26.0
	# 血滴 4 格（当前鲜血）——献祭时整排闪光放大
	var blood := clampi(r.blood, 0, 4)
	var blood_gap := 26.0 if narrow else 30.0
	for i in range(4):
		var cx := px + 14.0 + i * blood_gap
		var col := C_BLOOD if i < blood else Color("4a2a24")
		var dr := 8.0 + _blood_flash * 2.0
		_draw_drop(Vector2(cx, py + 8), dr, col)
		if i < blood and _blood_flash > 0.01:
			_draw_drop(Vector2(cx - 1, py + 7), dr * 0.45, Color(1, 0.85, 0.8, 0.7 * _blood_flash))
	draw_string(font, Vector2(px + 4.0 * blood_gap + 12, py + 14), "血%d" % r.blood, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_PAPER)
	py += 24.0 if narrow else 30.0
	# 骨头
	_draw_bone(Vector2(px + 12, py + 8), C_BONE)
	draw_string(font, Vector2(px + 32, py + 14), "骨%d" % r.bone, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_PAPER)
	# 燃料桶
	var fuel_x := px + (78.0 if narrow else 100.0)
	draw_rect(Rect2(fuel_x, py - 2, 16, 16), C_FUEL, true)
	draw_string(font, Vector2(fuel_x + 20, py + 14), "燃%d" % r.fuel, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_PAPER)
	py += 24.0 if narrow else 28.0
	# 能量水滴（上限最多 6）
	var cap := clampi(r.energy_cap, 1, 6)
	var energy_gap := 19.0 if narrow else 24.0
	for i in range(cap):
		var cx := px + 12.0 + i * energy_gap
		var col := C_ENERGY if i < r.energy else Color("3a2f18")
		_draw_drop(Vector2(cx, py + 6), 7.0, col)
	draw_string(font, Vector2(px + cap * energy_gap + 10, py + 12), "%d/%d" % [r.energy, cap], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_PAPER)
	py += 22.0 if narrow else 26.0
	# v0.97 移除宝石 HUD（宝石系统已删）。
	# 献祭预览：原作式血滴对比条——已选几滴点亮几滴，若选中手牌需血则显示 需N/已选M。
	if _selected_sacrifice.size() > 0:
		var sv := battle.sacrifice_value(_selected_sacrifice)
		var need := _blood_need()
		var pv := Rect2(res_rect.position.x + 8, res_rect.end.y - 30, res_rect.size.x - 16, 24)
		draw_rect(pv, Color("1a0d07", 0.92), true)
		var enough := need <= 0 or sv >= need
		draw_rect(pv, VT.GOLD_HI if enough else C_BLOOD, false, 1.5)
		# 已选血滴（点亮）
		var shown := clampi(sv, 1, 5)
		for i in range(shown):
			_draw_drop(Vector2(pv.position.x + 12 + i * 15, pv.get_center().y + 1), 5.5, C_BLOOD)
		var txt := "献祭 +%d 血" % sv
		if need > 0:
			# v0.139：还差 N 滴才能造出这张牌——把原作"还需要一个祭品"的读感做进 HUD。
			txt += (" · 还差 %d 滴" % (need - sv)) if sv < need else " · 已足 ✓"
		draw_string(font, Vector2(pv.position.x + 14 + shown * 15, pv.get_center().y + 5), txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, VT.GOLD_HI if enough else Color("e5736a"))
	# 黄铜横秤（下半）
	_draw_scale(Rect2(s.position.x, s.position.y + res_h + 12, s.size.x, s.size.y - res_h - 12), font)

func _draw_drop(at: Vector2, r: float, color: Color) -> void:
	draw_circle(at + Vector2(0, r * 0.3), r, color)
	var pts := PackedVector2Array([at + Vector2(-r, r * 0.3), at + Vector2(0, -r * 1.3), at + Vector2(r, r * 0.3)])
	draw_colored_polygon(pts, color)

func _draw_bone(at: Vector2, color: Color) -> void:
	draw_line(at + Vector2(-8, -5), at + Vector2(8, 5), color, 4.0)
	draw_circle(at + Vector2(-9, -6), 3.5, color)
	draw_circle(at + Vector2(-5, -2), 3.5, color)
	draw_circle(at + Vector2(9, 6), 3.5, color)
	draw_circle(at + Vector2(5, 2), 3.5, color)

## 原作式费用角标：右上角画所需资源的图形计数（血滴/骨/水滴/木柴），
## 而非文字。最多 4 枚，超出用 ×N；底衬羊皮纸圆牌保证在插画上清晰。
func _draw_cost_pips(r: Rect2, nb: Rect2, font: Font, res: String, amt: int) -> void:
	if amt <= 0:
		return
	var col: Color = CardArt.cost_color(res)
	var n := clampi(amt, 1, 4)
	var pip_r := 5.0
	var gap := 2.0
	var group_w := n * pip_r * 2.0 + (n - 1) * gap
	# 角标锚在名字条右下方，贴右上角
	var cx := r.end.x - group_w * 0.5 - 5.0
	var cy := nb.end.y + pip_r + 5.0
	# 底衬圆角羊皮纸牌
	var pad := 4.0
	var plate := Rect2(cx - group_w * 0.5 - pad, cy - pip_r - pad,
		group_w + pad * 2.0, pip_r * 2.0 + pad * 2.0)
	draw_rect(plate, Color("1a0d07", 0.85), true)
	draw_rect(plate, Color(C_GOLD, 0.75), false, 1.0)
	for i in range(n):
		var px := cx - group_w * 0.5 + pip_r + i * (pip_r * 2.0 + gap)
		_draw_resource_pip(Vector2(px, cy), pip_r, res, col)
	if amt > 4:
		draw_string(font, Vector2(plate.position.x - 2, plate.end.y - 2), "×%d" % amt,
			HORIZONTAL_ALIGNMENT_RIGHT, -1, 10, VT.GOLD_HI)

## 单个资源图标（纯 2D，无 3D）。
func _draw_resource_pip(at: Vector2, s: float, res: String, col: Color) -> void:
	match res:
		"blood":
			_draw_drop(at, s, col)
			draw_circle(at + Vector2(0, s * 0.3), s * 0.35, Color(1, 1, 1, 0.35))
		"bone":
			draw_line(at + Vector2(-s * 0.8, -s * 0.5), at + Vector2(s * 0.8, s * 0.5), col, 3.0)
			draw_circle(at + Vector2(-s * 0.9, -s * 0.6), s * 0.35, col)
			draw_circle(at + Vector2(s * 0.9, s * 0.6), s * 0.35, col)
		"energy":
			_draw_drop(at, s, col)  # 水滴形（金黄=能量）
		"fuel":
			draw_rect(Rect2(at.x - s * 0.7, at.y - s * 0.5, s * 1.4, s), col, true)
			draw_line(at + Vector2(-s * 0.7, -s * 0.5), at + Vector2(s * 0.7, s * 0.5), Color("ded6a4", 0.7), 1.0)
		_:
			draw_circle(at, s, col)

func _draw_scale(s: Rect2, font: Font) -> void:
	# v0.79：3D 模式下这块底几乎全透，让桌上「天平+铃铛+印记书」三件实体透出（只留刻度与读数）
	var scale_bg := 0.06 if _stage3d != null else _bg_alpha()
	draw_rect(s, Color("20160d", scale_bg), true)
	draw_rect(s, C_SLOT_EDGE, false, 2.0)
	if _stage3d == null:
		draw_rect(s.grow(-4), Color("3a2a16", 0.6), false, 1.0)
	var sc := clampi(battle.scale, -5, 5)
	var disp := clampf(_scale_display, -5.0, 5.0)
	var cx := s.position.x + s.size.x / 2.0

	# ---- 顶部刻度尺：从敌 5（左红）到 我 5（右金），指针随天平滑动 ----
	var ry := s.position.y + 34.0
	var rx := s.position.x + 14.0
	var rw := s.size.x - 28.0
	draw_string(font, Vector2(rx, ry - 12), "天 平 · 净差 5 判胜", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, C_PAPER_D)
	draw_line(Vector2(rx, ry), Vector2(rx + rw, ry), Color("6a4d28"), 3.0)
	draw_line(Vector2(rx, ry - 1), Vector2(rx + rw, ry - 1), Color("e8cd7a", 0.45), 1.0)
	for i in range(11):
		var v := i - 5
		var tx := rx + rw * float(i) / 10.0
		var major := (absf(v) == 5 or v == 0)
		var tick: Color = C_GOLD if v > 0 else (C_BLOOD if v < 0 else C_PAPER)
		draw_line(Vector2(tx, ry), Vector2(tx, ry + (9.0 if major else 5.0)), tick, 2.0 if major else 1.2)
	# 指针（菱形 + 影）
	var t := (disp + 5.0) / 10.0
	var px := rx + rw * t
	var ptr := PackedVector2Array([Vector2(px - 7, ry - 9), Vector2(px + 7, ry - 9), Vector2(px, ry + 4)])
	var ptr_shadow := PackedVector2Array([Vector2(px - 7, ry - 8), Vector2(px + 7, ry - 8), Vector2(px, ry + 5)])
	draw_colored_polygon(ptr_shadow, Color(0, 0, 0, 0.5))
	draw_colored_polygon(ptr, VT.GOLD_HI if sc >= 0 else Color("d9554a"))

	# ---- 天平本体：3D 模式下由桌上立体秤承担，此处只留刻度 + 小净差徽章 + 敌我读数 ----
	# 中央不再画大数字（会盖住 3D 秤），净差改放刻度尺正下方的小徽章。
	if _stage3d != null:
		var nf := _theme_font()
		var num3 := "%+d" % sc
		var ncol3: Color = VT.GOLD_HI if sc > 0 else (Color("e5736a") if sc < 0 else C_PAPER)
		var tw3 := nf.get_string_size(num3, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		var np3 := Vector2(cx - tw3 / 2.0, s.position.y + 62.0)
		draw_string(nf, np3, num3, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, ncol3)
		# 三件实体的名字标注（贴原作位置：秤/铃/书）
		draw_string(font, Vector2(s.position.x + 10, s.position.y + 92), "天平", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(C_PAPER, 0.7))
		var by3 := s.end.y - 16.0
		_draw_scale_readout(font, Vector2(s.position.x + 8, by3 - 12), "敌", maxi(0, -sc), C_BLOOD, false)
		_draw_scale_readout(font, Vector2(s.end.x - 8, by3 - 12), "我", maxi(0, sc), C_GOLD, true)
		return

	# ---- 纯 2D 回退：中央大读数：带描边的净差数字 + 倾向色 ----
	var num := "%+d" % sc
	var ncol: Color = VT.GOLD_HI if sc > 0 else (Color("e5736a") if sc < 0 else C_PAPER)
	var nf2 := _theme_font()
	var fsz := clampi(int(s.size.x * 0.20), 22, 34)
	var tw := nf2.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	var np := Vector2(cx - tw / 2.0, s.position.y + s.size.y * 0.40)
	for off in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
		draw_string(nf2, np + off, num, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0, 0, 0, 0.8))
	draw_string(nf2, np, num, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, ncol)
	draw_string(font, Vector2(cx - 20, s.position.y + s.size.y * 0.40 + fsz + 2),
		"我领先" if sc > 0 else ("敌领先" if sc < 0 else "势均力敌"),
		HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color(C_PAPER_D, 0.85))
	var cy := s.position.y + s.size.y * 0.74
	var beam_half := minf(s.size.x * 0.33, 76.0)
	var angle := deg_to_rad(disp * 4.5)
	var lp := Vector2(cx - cos(angle) * beam_half, cy - sin(angle) * beam_half)
	var rp := Vector2(cx + cos(angle) * beam_half, cy + sin(angle) * beam_half)
	var base_y := s.position.y + s.size.y * 0.88
	# 立柱（三层黄铜渐变）
	draw_line(Vector2(cx, cy), Vector2(cx, base_y), Color("3a2a0e"), 11.0)
	draw_line(Vector2(cx, cy), Vector2(cx, base_y), C_BRASS_D, 8.0)
	draw_line(Vector2(cx, cy), Vector2(cx, base_y), C_BRASS, 5.0)
	draw_line(Vector2(cx - 1.5, cy), Vector2(cx - 1.5, base_y), Color("f5dc8a", 0.7), 1.5)
	# 底座（梯形 + 高光）
	draw_rect(Rect2(cx - 36, base_y, 72, 11), Color("2a1e0a"), true)
	draw_rect(Rect2(cx - 30, base_y + 2, 60, 7), C_BRASS_D, true)
	draw_rect(Rect2(cx - 30, base_y + 2, 60, 2), Color("e8cd7a", 0.85), true)
	# 横梁（三层 + 高光边）
	draw_line(lp, rp, Color("3a2a0e"), 11.0)
	draw_line(lp, rp, C_BRASS_D, 8.0)
	draw_line(lp, rp, C_BRASS, 5.0)
	draw_line(lp + Vector2(0, -1.5), rp + Vector2(0, -1.5), Color("f5dc8a", 0.75), 1.5)
	# 秤盘：左敌红 / 右我金，谁重谁下沉（已由 angle 体现）
	_draw_scale_pan(lp, C_BLOOD)
	_draw_scale_pan(rp, C_GOLD)
	# 支点圆球（同心多层 + 高光）
	draw_circle(Vector2(cx, cy), 14.0, Color("2a1e0a"))
	draw_circle(Vector2(cx, cy), 11.5, C_BRASS_D)
	draw_circle(Vector2(cx, cy), 8.5, C_BRASS)
	draw_circle(Vector2(cx - 2, cy - 2), 3.5, Color("f8e6a6"))
	# ---- 底部敌我读数徽章 ----
	var by := s.end.y - 14.0
	_draw_scale_readout(font, Vector2(s.position.x + 8, by - 11), "敌", maxi(0, -sc), C_BLOOD, false)
	_draw_scale_readout(font, Vector2(s.end.x - 8, by - 11), "我", maxi(0, sc), C_GOLD, true)

func _draw_scale_readout(font: Font, at: Vector2, label: String, value: int, col: Color, right: bool) -> void:
	var w := 66.0
	var h := 20.0
	var x := at.x - w if right else at.x
	var r := Rect2(x, at.y, w, h)
	draw_rect(r, Color("171008"), true)
	draw_rect(r.grow(-1), Color(col, 0.28), true)
	draw_rect(r.grow(-1), Color(col, 0.7), false, 1.0)
	draw_string(font, Vector2(x + 5, at.y + 15), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	draw_string(font, Vector2(x + w - 6, at.y + 15), str(value), HORIZONTAL_ALIGNMENT_RIGHT, -1, 13, C_PAPER)

func _draw_scale_pan(at: Vector2, color: Color) -> void:
	# 吊索（双线 + 高光）
	var lp := at + Vector2(-19, 26)
	var rp := at + Vector2(19, 26)
	draw_line(at, lp, Color("3a2a0e"), 3.0)
	draw_line(at, rp, Color("3a2a0e"), 3.0)
	draw_line(at, lp, C_BRASS_D, 2.0)
	draw_line(at, rp, C_BRASS_D, 2.0)
	draw_line(at, lp, Color("e8cd7a", 0.55), 1.0)
	# 实心黄铜秤盘（梯形，带高光和重色边）
	var pan := PackedVector2Array([
		at + Vector2(-26, 26), at + Vector2(26, 26),
		at + Vector2(20, 38), at + Vector2(-20, 38),
	])
	draw_colored_polygon(pan, Color("3a2a0e"))
	var pan2 := PackedVector2Array([
		at + Vector2(-24, 28), at + Vector2(24, 28),
		at + Vector2(19, 36), at + Vector2(-19, 36),
	])
	draw_colored_polygon(pan2, C_BRASS_D)
	draw_line(at + Vector2(-24, 28), at + Vector2(24, 28), C_BRASS, 2.0)
	draw_line(at + Vector2(-24, 28), at + Vector2(24, 28), Color("f5dc8a", 0.85), 1.0)
	# 盘内倾向色带
	draw_rect(Rect2(at + Vector2(-17, 29), Vector2(34, 5)), Color(color, 0.9))
	draw_rect(Rect2(at + Vector2(-17, 29), Vector2(34, 1)), Color("f5dc8a", 0.6))

# ---- 棋盘：3 行 × 4 列 ----
# ==================== v0.87 逐帧演出绘制 ====================
## 回放期间棋盘卡用 2D 浮层快照绘制（"抬离桌面、正对玩家"的实体卡），
## 静止的 3D 桌面/天平/铃铛仍在背后；播完 final 帧恢复真实 3D 卡。
func _draw_replay() -> void:
	var font := _theme_font()
	if _replay_board.is_empty():
		return
	# 1) 画快照棋盘（含淡入/死亡淡出）
	for row in range(3):
		for col in range(4):
			if row >= _replay_board.size() or col >= _replay_board[row].size():
				continue
			var cell: Variant = _replay_board[row][col]
			var alpha: float = 1.0
			# 新牌（揭示前为空）在 reveal_t 期间淡入
			if not _replay_reveal_from.is_empty() and _replay_reveal_t < 1.0:
				var was_empty: bool = row >= _replay_reveal_from.size() or col >= _replay_reveal_from[row].size() \
					or _replay_reveal_from[row][col] == null
				if was_empty:
					alpha = _replay_reveal_t
			if cell == null or alpha <= 0.01:
				continue
			var card: Dictionary = cell
			var r := _slot_rect(row, col)
			_draw_replay_card(r, card, alpha)
	# 2) 飞行中的攻击卡（前冲撞击）
	if not _replay_fly.is_empty():
		_draw_flying_card(font)
	# 3) 命中特效：目标格红闪 + 伤害数字 + 血迹 + 死亡碎裂
	if not _replay_hit.is_empty():
		_draw_hit_fx(font)
	# 4) 本步提示文字（谁的攻击）
	var step: Dictionary = _replay_timeline[_replay_step] if _replay_step < _replay_timeline.size() else {}
	var kind := String(step.get("kind", ""))
	var label := ""
	if kind == "attack":
		label = "%s 攻击！" % String(step.get("name", ""))
	elif kind == "deploy":
		label = "对坐者 出牌"
	elif kind == "queue":
		label = "预备区揭示"
	if not label.is_empty():
		var hr: Rect2 = _layout.get("hand", Rect2())
		draw_string(font, Vector2(hr.position.x + 14, hr.position.y + 8), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(C_GOLD, 0.92))

## 快照卡面：复用 CardFacePainter 单一真源，外加抬离桌面的投影阴影。
func _draw_replay_card(r: Rect2, card: Dictionary, alpha: float) -> void:
	var cname := String(card.get("name", ""))
	var cid := String(card.get("card_id", ""))
	var atk := int(card.get("atk", 0))
	var hp := int(card.get("hp", 0))
	var sigils: Array = card.get("sigils", [])
	# 落地阴影（抬离桌面的实体感）
	draw_rect(Rect2(r.position + Vector2(0, 2) - Vector2(4, 4), r.size + Vector2(8, 8)),
		Color(0, 0, 0, 0.32 * alpha), true)
	CardFacePainter.paint_face(self, r, _theme_font(), cid, cname, atk, hp,
		sigils, {}, false, false, false, false)

## 前冲卡：沿 from→to 插值，命中点略放大 + 前倾，命中后弹回。
func _draw_flying_card(font: Font) -> void:
	var t := clampf(_replay_fly_t, 0.0, 1.0)
	var from: Rect2 = _replay_fly.get("from", Rect2())
	var to: Rect2 = _replay_fly.get("to", Rect2())
	# 去程用 ease-in 前冲、回程用 ease-out（t 从 1→0 时自然反向）
	var e := t * t * (3.0 - 2.0 * t)
	var center := from.position + from.size / 2.0
	var target := to.position + to.size / 2.0
	var pos := center.lerp(target, e)
	var size := from.size.lerp(to.size, e)
	# 命中附近抬升放大，制造"扑击"感
	var punch := 1.0 + 0.16 * sin(PI * t)
	var r := Rect2(pos - size * punch / 2.0 - Vector2(0, 10 * sin(PI * t)), size * punch)
	var cid := String(_replay_fly.get("card_id", ""))
	var cname := String(_replay_fly.get("name", ""))
	var atk := int(_replay_fly.get("atk", 0))
	var hp := int(_replay_fly.get("hp", 0))
	var sigils: Array = _replay_fly.get("sigils", [])
	draw_rect(Rect2(r.position + Vector2(0, 3) - Vector2(5, 5), r.size + Vector2(10, 10)),
		Color(0, 0, 0, 0.42), true)
	CardFacePainter.paint_face(self, r, font, cid, cname, atk, hp, sigils, {}, false, false, false, false)

## v0.90 全局死亡动画入队：卡面下沉+碎裂+血迹+死因字样，闭包 tween 驱动单条动画的 t。
func _start_death_anim(payload: Dictionary) -> void:
	var side := String(payload.get("side", "enemy"))
	var lane := int(payload.get("lane", -1))
	if lane < 0 or lane >= 4:
		return
	var row := 2 if side == "player" else 1
	var anim := {
		"card_id": String(payload.get("card_id", "")), "name": String(payload.get("name", "")),
		"atk": int(payload.get("attack", 0)), "hp": int(payload.get("health", 0)),
		"sigils": payload.get("sigils", []), "row": row, "col": lane,
		"cause": String(payload.get("cause", "attack")), "t": 0.0,
	}
	_death_anims.append(anim)
	_death_anims_active = true
	var tw := create_tween()
	tw.tween_method(func(v: float): anim["t"] = v, 0.0, 1.0, 0.62)
	tw.finished.connect(func():
		_death_anims.erase(anim)
		if _death_anims.is_empty():
			_death_anims_active = false
		queue_redraw())
	queue_redraw()

## v0.90 画所有独立死亡动画（非回放期）：碎裂四方飞散 + 下沉淡出 + 死因字样。
func _draw_death_anims(font: Font) -> void:
	for anim in _death_anims:
		var t := clampf(float(anim.get("t", 0.0)), 0.0, 1.0)
		var row := int(anim.get("row", 1))
		var col := int(anim.get("col", 0))
		var r := _slot_rect(row, col)
		var center := r.position + r.size / 2.0
		var fade := 1.0 - t
		# 下沉 + 缩小
		var sink := 26.0 * t
		var dr: Rect2 = r.grow(-int(8.0 * t))
		dr.position = dr.position + Vector2(0, sink)
		# 卡面淡出（复用卡面绘制到离屏色块近似：直接画暗化矩形+名字，避免重复烘焙纹理）
		draw_rect(dr, Color(0.06, 0.04, 0.02, 0.9 * fade), true)
		draw_rect(dr, Color(0.5, 0.12, 0.08, 0.85 * fade), false, 3.0)
		var nm := String(anim.get("name", ""))
		if not nm.is_empty():
			var fsz := clampi(int(r.size.y * 0.18), 16, 28)
			var tw2 := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
			draw_string(font, Vector2(center.x - tw2 / 2.0, dr.position.y + dr.size.y * 0.42),
				nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.85, 0.78, 0.62, fade))
		# 碎屑四散
		var seed := float(hash("%s_%d_%d" % [String(anim.get("card_id", "")), row, col]) % 100) / 100.0
		var n := 9
		for i in range(n):
			var ang := float(i) / float(n) * TAU + seed
			var p := center + Vector2(cos(ang), sin(ang)) * (34.0 * t)
			var sz := maxf(1.5, 11.0 * fade)
			draw_rect(Rect2(p - Vector2(sz, sz) / 2.0, Vector2(sz, sz)),
				Color(0.42, 0.10, 0.06, 0.85 * fade))
		# 血迹
		for i in range(4):
			var ang := (seed + float(i) / 4.0) * TAU
			var p := center + Vector2(cos(ang), sin(ang)) * (20.0 + 24.0 * t)
			draw_circle(p, maxf(1.0, 5.0 * fade), Color(0.55, 0.04, 0.03, 0.6 * fade))
		# 死因字样
		var cause := String(anim.get("cause", "attack"))
		var cause_map: Dictionary = {"sacrifice": "献祭", "acid_rain": "酸雨", "corrosion": "腐蚀",
			"hammer": "锤击", "steel_trap": "钢夹", "attack": "击杀"}
		var cs: String = String(cause_map.get(cause, "死亡"))
		var cfz := 18
		var cw := font.get_string_size(cs, HORIZONTAL_ALIGNMENT_LEFT, -1, cfz).x
		draw_string(font, Vector2(center.x - cw / 2.0, dr.position.y - 12.0 - 22.0 * t),
			cs, HORIZONTAL_ALIGNMENT_LEFT, -1, cfz, Color(0.9, 0.3, 0.2, fade))

## 命中：红闪目标格 + 飘伤害数字 + 血迹飞溅；死亡则卡面碎裂淡出。
func _draw_hit_fx(font: Font) -> void:
	var t := clampf(_replay_hit_t, 0.0, 1.0)
	var row := int(_replay_hit.get("row", 1))
	var col := int(_replay_hit.get("col", 0))
	var r := _slot_rect(row, col)
	var center := r.position + r.size / 2.0
	# 红闪：前 40% 最强
	var flash := maxf(0.0, 1.0 - t / 0.4)
	draw_rect(r.grow(3), Color(0.95, 0.16, 0.10, 0.55 * flash), true)
	draw_rect(r.grow(3), Color(1, 0.4, 0.2, 0.9 * flash), false, 3.0)
	# 伤害数字：从目标格向上飘并淡出
	var dmg := int(_replay_hit.get("dmg", 0))
	if dmg > 0:
		var txt := "-%d" % dmg
		var up := 46.0 * t
		var tp := center + Vector2(0, -up)
		var fsz := clampi(int(r.size.y * 0.30), 26, 48)
		var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		tp.x -= tw / 2.0
		var a := clampf(1.0 - t * 0.8, 0.0, 1.0)
		for off in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
			draw_string(font, tp + off, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0, 0, 0, 0.85 * a))
		draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.98, 0.30, 0.18, a))
	# 血迹飞溅（原作"卡牌留下血迹"）
	var seed := float(hash("%d_%d" % [row, col]) % 100) / 100.0
	for i in range(5):
		var ang := (seed + float(i) / 5.0) * TAU
		var dist := (18.0 + 30.0 * float((i * 7) % 5) / 5.0) * t
		var p := center + Vector2(cos(ang), sin(ang)) * dist
		var sz := maxf(1.0, 6.0 * (1.0 - t))
		draw_circle(p, sz, Color(0.55, 0.05, 0.03, 0.65 * (1.0 - t)))
	# 死亡碎裂：卡面整体下沉 + 碎屑四散
	if bool(_replay_hit.get("killed", false)):
		var shatter := t
		var n := 8
		for i in range(n):
			var ang := float(i) / float(n) * TAU + seed
			var p := center + Vector2(cos(ang), sin(ang)) * (28.0 * shatter)
			var sz := maxf(1.0, 9.0 * (1.0 - shatter))
			draw_rect(Rect2(p - Vector2(sz, sz) / 2.0, Vector2(sz, sz)),
				Color(0.12, 0.08, 0.05, 0.8 * (1.0 - shatter)))

func _draw_board() -> void:
	if battle == null:
		return
	var font := _theme_font()
	var row_names := ["预", "敌", "我"]
	for row in range(3):
		for col in range(4):
			var r := _slot_rect(row, col)
			var is_hover := row == 2 and col == _hover_slot and _drag_index >= 0
			var is_slam := row == 2 and col == _slam_slot and _slam_flash > 0.01
			var edge: Color = C_GOLD if (is_hover or is_slam) else C_SLOT_EDGE
			var c := _slot_creature(row, col)
			var use_3d_card := _stage3d != null and c != null
			if _stage3d != null:
				# v0.80 透视模式：卡面是 3D 世界梯形，2D 矩形框会错位。
				# 有卡时完全不画槽框（卡像原作一样直接躺桌上）；hover/slam 用梯形金框；空槽用淡梯形刻痕。
				if use_3d_card:
					if is_hover or is_slam:
						_draw_slot_quad(row, col, VT.GOLD_HI, 4.0)
					# 献祭红罩/状态角标仍叠加（2D 恒盖 3D）
					_draw_sacrifice_overlay(r, c, font)
				else:
					_draw_slot_quad(row, col, Color(C_SLOT_EDGE, 0.35), 1.5)
					_draw_empty_slot(r, row, font)
			else:
				# 2D 回退：原矩形槽框
				draw_rect(r, Color(C_PANEL, 0.95), true)
				var inset := r.grow(-5)
				draw_rect(inset, Color(C_SLOT_IN, 0.92), true)
				draw_rect(inset, Color(edge, 0.55), false, 1.0)
				draw_rect(r, edge, false, 4.0 if (is_hover or is_slam) else 2.0)
				if not is_hover and not is_slam:
					var cs := 3.0
					for corner in [inset.position, Vector2(inset.end.x, inset.position.y),
							Vector2(inset.position.x, inset.end.y), inset.end]:
						draw_rect(Rect2(corner - Vector2(cs, cs) / 2, Vector2(cs, cs)), C_SLOT_EDGE)
				if c == null:
					_draw_empty_slot(r, row, font)
				else:
					_draw_creature_card(r, c, row, font)
		var lr := _slot_rect(row, 0)
		draw_string(font, Vector2(lr.position.x - 12, lr.position.y + lr.size.y / 2.0),
			row_names[row], HORIZONTAL_ALIGNMENT_CENTER, -1, 14, C_PAPER)

## v0.80 透视模式：把世界格子的四角投影成屏幕梯形，画贴合卡面的轮廓/高亮。
func _draw_slot_quad(row: int, col: int, color: Color, width: float) -> void:
	if _stage3d == null:
		return
	var cam: Camera3D = _stage3d.get("camera") as Camera3D
	if cam == null:
		return
	var corners: Array = BoardCards3D.slot_world_corners(row, col)
	var pts := PackedVector2Array()
	for w in corners:
		pts.append(cam.unproject_position(w))
	pts.append(pts[0])  # 闭合
	draw_polyline(pts, color, width, true)

## v0.82：画区域光标——原作式取景角标（四角 L 形，不封死矩形）+ 中心准星 + 区域名。
func _draw_cursor() -> void:
	var r := _region_screen_rect(_cursor_region)
	if r.size.x <= 0:
		return
	# 适度放大到能套住实物
	r = r.grow(10.0)
	var col := VT.GOLD_HI
	var arm := minf(20.0, minf(r.size.x, r.size.y) * 0.34)
	var t := 2.5
	# 四角 L 形
	for cx in [r.position.x, r.end.x]:
		for cy in [r.position.y, r.end.y]:
			var dx: float = arm if cx == r.position.x else -arm
			var dy: float = arm if cy == r.position.y else -arm
			draw_line(Vector2(cx, cy), Vector2(cx + dx, cy), col, t)
			draw_line(Vector2(cx, cy), Vector2(cx, cy + dy), col, t)
	# 中心十字准星
	var c := r.get_center()
	draw_line(c + Vector2(-7, 0), c + Vector2(7, 0), Color(col, 0.8), 1.5)
	draw_line(c + Vector2(0, -7), c + Vector2(0, 7), Color(col, 0.8), 1.5)
	# 区域名标签（贴框上方）
	var font := _theme_font()
	var nm := _region_name(_cursor_region)
	draw_rect(Rect2(c.x - 52, r.position.y - 20, 104, 18), Color("0a0705", 0.85), true)
	draw_string(font, Vector2(c.x, r.position.y - 6), nm, HORIZONTAL_ALIGNMENT_CENTER, -1, 12, col)

func _draw_paw(center: Vector2, color: Color) -> void:
	CardFacePainter.paw(self, center, color)

## v0.139：当前正拖/选中的手牌若为血费牌，返回它需要的献祭点数；否则 0。
## 献祭价值（已选几滴）由 battle.sacrifice_value 给，剩余 = need - 已选，统一在这里取需。
func _blood_need() -> int:
	if battle == null:
		return 0
	var idx := _drag_index
	if idx < 0:
		idx = _selected_hand
	if idx < 0 or idx >= battle.hand.size():
		return 0
	var entry: Dictionary = battle.hand[idx]
	var cd := CardCatalog.by_id(String(entry.get("id", "")))
	var cst: Dictionary = cd.get("cost", {}) if cd.get("cost", null) != null else {}
	if String(cst.get("resource", "")) == "blood":
		return int(cst.get("amount", 0))
	return 0

## 3D 模式下叠在 3D 卡面之上的 2D 高亮层：献祭选中红罩 + 贡献血滴 + 冻结/腐蚀角标。
func _draw_sacrifice_overlay(r: Rect2, c: Creature, font: Font) -> void:
	var highlight := c.side == "player" and _selected_sacrifice.has(c.eid)
	if highlight:
		# v0.84 献祭演出（缸脑评测「献祭时卡牌因恐惧颤抖、留下血迹」）：
		# 选中格红罩随 _blood_flash 轻微颤抖，血滴放大跳动 + 溅出小点。纯 2D 叠加，不碰 3D 命中。
		var tremor := _blood_flash * 2.5
		var phase := float(hash(c.eid) % 1000) / 100.0
		var ox := sin(Time.get_ticks_msec() * 0.05 + phase) * tremor
		var oy := cos(Time.get_ticks_msec() * 0.043 + phase) * tremor
		var rr := r.grow(ox)
		draw_set_transform(Vector2(ox, oy), 0.0, Vector2.ONE)
		draw_rect(rr, Color(C_BLOOD, 0.28 + 0.15 * _blood_flash), true)
		draw_rect(rr, VT.GOLD_HI, false, 3.0)
		var name_h := clampf(rr.size.y * 0.20, 16.0, 24.0)
		var hy := rr.position.y + 3.0 + name_h + 6.0
		var drop_size := 5.5 + _blood_flash * 4.0
		CardFacePainter.drop(self, Vector2(rr.position.x + 10, hy + 2), drop_size, C_BLOOD)
		# 血迹喷溅：献祭瞬间在卡面角落溅几滴小血点
		if _blood_flash > 0.05:
			for i in range(4):
				var a: float = float(i) * 1.7 + phase
				var sp := Vector2(sin(a), cos(a)) * (10.0 + 14.0 * _blood_flash)
				CardFacePainter.drop(self, rr.get_center() + sp, 2.0 + 2.5 * _blood_flash,
					Color(C_BLOOD.r, C_BLOOD.g, C_BLOOD.b, 0.8 * _blood_flash))
		draw_string(font, Vector2(rr.position.x + 18, hy + 6), "+%d血" % maxi(0, c.health),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, VT.GOLD_HI)
		# v0.139「被献祭的符号标记」：卡面右上角一枚血色蜡封「祭」字印章——
		# 一眼看出这只已被选作祭品。暗红蜡底 + 金环 + 血字，带呼吸脉动；比纯红罩更"仪式化"。
		var seal_r: float = clampf(rr.size.x * 0.17, 15.0, 24.0)
		var seal_c := Vector2(rr.end.x - seal_r - 7.0, rr.position.y + seal_r + 7.0)
		var seal_pulse: float = 0.88 + 0.12 * sin(Time.get_ticks_msec() * 0.004)
		draw_circle(seal_c, seal_r, Color("2a0705", 0.92))
		draw_arc(seal_c, seal_r, 0.0, TAU, 20, Color(C_BLOOD.r, C_BLOOD.g, C_BLOOD.b, 0.95), 2.5)
		draw_arc(seal_c, seal_r * 0.78, 0.0, TAU, 20, Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.85 * seal_pulse), 1.0)
		draw_string(font, seal_c + Vector2(-seal_r * 0.52, seal_r * 0.38), "祭",
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(seal_r * 1.05), Color("f2d8c8", 0.98))
		# 印章下挂贡献滴数：普通 1 / 三血印记 3，直接告诉玩家这只值几滴。
		var sv_one := 3 if c.has_sigil("worthy_sacrifice") else 1
		draw_string(font, Vector2(seal_c.x - 9.0, seal_c.y + seal_r + 13.0), "值%d" % sv_one,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, VT.GOLD_HI)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var py := r.position.y + 16.0
	if c.frozen > 0:
		draw_rect(Rect2(r.position.x + 6, py, 34, 16), Color(C_GEM, 0.8), true)
		draw_string(font, Vector2(r.position.x + 10, py + 13), "冻%d" % c.frozen, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_INK)
		py += 18.0
	if int(c.status.get("corrosion", 0)) > 0:
		draw_rect(Rect2(r.position.x + 6, py, 40, 16), Color("7a8a2a", 0.8), true)
		draw_string(font, Vector2(r.position.x + 10, py + 13), "蚀%d" % int(c.status.get("corrosion", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_INK)

func _draw_empty_slot(r: Rect2, row: int, font: Font) -> void:
	var mark := "·" if row == 0 else "＋"
	draw_string(font, r.get_center() + Vector2(-6, 8), mark, HORIZONTAL_ALIGNMENT_CENTER, -1, 26, Color(C_PAPER_D, 0.5))

func _draw_creature_card(r: Rect2, c: Creature, row: int, font: Font) -> void:
	var card := CardCatalog.by_id(c.card_id)
	var highlight := (c.side == "player" and _selected_sacrifice.has(c.eid))
	# 预告区明牌：显示真实插画/攻血/印记（v0.70 用户拍板：还原原作明牌预告）
	_draw_card_face(r, c.card_id, c.name, c.total_attack(), c.health, c.sigils,
		{}, card.get("kind", "creature") == "item", highlight, false, true)
	# 冻结/腐蚀状态角标
	var py := r.position.y + 16.0
	if c.frozen > 0:
		draw_rect(Rect2(r.position.x + 6, py, 34, 16), Color(C_GEM, 0.8), true)
		draw_string(font, Vector2(r.position.x + 10, py + 13), "冻%d" % c.frozen, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_INK)
		py += 18.0
	if int(c.status.get("corrosion", 0)) > 0:
		draw_rect(Rect2(r.position.x + 6, py, 40, 16), Color("7a8a2a", 0.8), true)
		draw_string(font, Vector2(r.position.x + 10, py + 13), "蚀%d" % int(c.status.get("corrosion", 0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_INK)

## 统一卡面绘制：委托给 CardFacePainter 单一真源（2D 手牌与 3D 桌面卡面共用）。
func _draw_card_face(r: Rect2, card_id: String, cname: String, atk: int, hp: int,
		sigils: Array, cost: Dictionary, is_item: bool, highlight: bool, show_back: bool,
		sacrifice_mark: bool = false) -> void:
	CardFacePainter.paint_face(self, r, _theme_font(), card_id, cname, atk, hp,
		sigils, cost, is_item, highlight, show_back, sacrifice_mark)

## 攻/血徽章：墨底 + 分类色块 + 金描边 + 粗体数字，替代原细字。
func _draw_stat_badge(font: Font, x: float, y: float, sz: float, text: String, bg: Color, fg: Color) -> void:
	var r := Rect2(x, y, sz, sz)
	draw_rect(r, C_INK, true)
	draw_rect(r.grow(-2), bg, true)
	draw_rect(r.grow(-2), Color(C_GOLD, 0.75), false, 1.0)
	# 数字：单字居中、双字缩小，加墨色描边保证任何底色上都清晰
	var fsz := clampi(int(sz * 0.78), 13, 22)
	if text.length() > 1:
		fsz = clampi(int(sz * 0.62), 11, 18)
	var center := Vector2(x + sz / 2.0, y + sz / 2.0)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	# draw_string 的 y 是基线：基线 = 中心 + 字高约 0.35，数字才落在色块正中
	var tp := Vector2(center.x - tw / 2.0, center.y + fsz * 0.35)
	for off in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		draw_string(font, tp + off, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0, 0, 0, 0.85))
	draw_string(font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, fg)

# ---- 手牌 ----
func _draw_hand_cards() -> void:
	if battle == null:
		return
	var n := battle.hand.size()
	for i in range(n):
		if i == _drag_index and _drag_ghost != null:
			continue
		var entry: Dictionary = battle.hand[i]
		var card := CardCatalog.by_id(String(entry.get("id", "")))
		var r := _hand_card_rect(i, n)
		var av: Variant = entry.get("attack", null)
		var hv: Variant = entry.get("health", null)
		var atk: int = int(av) if av != null else int(card.get("attack", 0))
		var hp: int = int(hv) if hv != null else int(card.get("health", 0))
		var sv: Variant = entry.get("sigils", null)
		var sigils: Array = sv if sv is Array else (card.get("sigils", []) if card.get("sigils", []) is Array else [])
		var cv: Variant = card.get("cost", null)
		var cost_d: Dictionary = cv if cv is Dictionary else {}
		var nmv: Variant = card.get("name", null)
		var nm: String = String(nmv) if nmv != null else String(entry.get("id", ""))
		var kv: Variant = card.get("kind", null)
		var is_item: bool = (String(kv) == "item") if kv != null else false
		var selected := i == _selected_hand
		if _stage3d != null:
			# v0.80：扇形展开 + 选中抬高 + 落地阴影，模拟贴近镜头的实体手牌。
			var center: Vector2 = r.get_center() + Vector2(0, -12.0 if selected else 0.0)
			var angle: float = _hand_card_angle(i, n)
			# 阴影（不旋转，落在桌面上）
			draw_set_transform(center + Vector2(4, 8), angle, Vector2(1.02, 1.02))
			draw_rect(Rect2(-r.size.x/2, -r.size.y/2, r.size.x, r.size.y), Color(0, 0, 0, 0.32))
			# 卡面
			draw_set_transform(center, angle, Vector2.ONE)
			_draw_card_face(Rect2(-r.size.x/2, -r.size.y/2, r.size.x, r.size.y),
				String(entry.get("id", "")), nm, atk, hp, sigils, cost_d, is_item, selected, false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			_draw_card_face(r, String(entry.get("id", "")), nm, atk, hp, sigils, cost_d, is_item,
				selected, false)

var _cached_font: Font = null
func _theme_font() -> Font:
	if _cached_font != null:
		return _cached_font
	var t: Theme = get_theme()
	if t != null and t.default_font != null:
		_cached_font = t.default_font
		return _cached_font
	var f: Font = load("res://data/fonts/NotoSansCJKsc-Regular.otf") as Font
	if f != null:
		_cached_font = f
		return _cached_font
	return ThemeDB.fallback_font

# ==================== 手牌交互 ====================
func _card_color(card: Dictionary) -> Color:
	match String(card.get("kind", "")):
		"fuel": return Color("8a6a3a")
		"machine": return Color("4a6a7a")
		"item": return Color("7a4a8a")
		_: return C_PAPER

func _cost_label(card: Dictionary) -> String:
	var cost: Dictionary = card.get("cost", {}) if card.get("cost", null) != null else {}
	if cost.is_empty():
		return "免费"
	var res := String(cost.get("resource", ""))
	var amt := int(cost.get("amount", 0))
	return "%s%d" % [CardArt.cost_mark(res), amt]

func _refresh_hand() -> void:
	for c in _card_nodes:
		if is_instance_valid(c):
			c.queue_free()
	_card_nodes.clear()
	if battle == null or _hand_area == null:
		return
	var n := battle.hand.size()
	if n == 0:
		return
	# 透明命中按钮（卡面由 _draw 绘制，按钮仅承载拖拽事件）
	for i in range(n):
		var entry: Dictionary = battle.hand[i]
		var card := CardCatalog.by_id(String(entry.get("id", "")))
		var r := _hand_card_rect(i, n)
		var btn := Button.new()
		btn.flat = true
		btn.position = Vector2(r.position.x - _hand_area.position.x, r.position.y - _hand_area.position.y)
		btn.size = r.size
		btn.modulate = Color(1, 1, 1, 0)
		btn.add_theme_font_size_override("font_size", 15)
		btn.gui_input.connect(_on_card_input.bind(i))
		_hand_area.add_child(btn)
		_card_nodes.append(btn)

## v0.97 双指镜头手势：捏合=前后推拉、双指横移=左右平移。
## 只在恰好两指时接管并吞掉事件；单指/鼠标一律放行给出牌与点选。
func _handle_camera_touch(event: InputEvent) -> bool:
	if _stage3d == null or not bool(_stage3d.call("is_camera_enabled")):
		return false
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touch_positions[t.index] = t.position
		else:
			_touch_positions.erase(t.index)
		if _touch_positions.size() < 2:
			_touch_last_dist = -1.0   # 不足两指，重置基线
		return false   # touch 起落本身不吞，交给拖拽/点击系统
	if event is InputEventScreenDrag and _touch_positions.size() >= 2:
		var d := event as InputEventScreenDrag
		_touch_positions[d.index] = d.position
		var keys := _touch_positions.keys()
		var p0: Vector2 = _touch_positions[keys[0]]
		var p1: Vector2 = _touch_positions[keys[1]]
		var dist: float = p0.distance_to(p1)
		var mid_x: float = (p0.x + p1.x) * 0.5
		if _touch_last_dist < 0.0:
			_touch_last_dist = dist
			_touch_last_mid_x = mid_x
			return true
		# 捏合张开=推近，收拢=拉远；双指整体横移=左右平移
		var ddist: float = dist - _touch_last_dist
		var dmid: float = mid_x - _touch_last_mid_x
		_touch_last_dist = dist
		_touch_last_mid_x = mid_x
		if absf(ddist) > 1.0:
			_stage3d.call("push_by", clampf(ddist * 0.004, -0.14, 0.14))
		if absf(dmid) > 1.0:
			_stage3d.call("pan_by", clampf(dmid * 0.005, -0.14, 0.14))
		return true   # 双指期间吞掉，避免另一个触点被当成单指出牌
	return false

## 拖拽统一由根节点 _input 托管（v0.70 修复）：
## 此前在按钮 gui_input 里 pressed 时重建按钮，导致 released 事件丢失、出牌从未生效。
## v0.79：键位优先处理（空格结算 / A D 翻印记书 / Esc 关闭 / 右键详情），再处理拖拽。
func _input(event: InputEvent) -> void:
	if _replaying:   # v0.87 演出期间锁定所有交互
		return
	# v0.97：双指镜头手势（先于一切——双指时吞掉事件，不让它变成出牌拖拽）
	if _handle_camera_touch(event):
		return
	# ---- 原作键位（不受拖拽状态限制）----
	if _handle_key(event):
		return
	if _over or battle == null or _drag_index < 0:
		return
	if event is InputEventMouseMotion and _drag_ghost != null:
		_drag_ghost.global_position = get_global_mouse_position() - Vector2(52, 66)
		var slot := _slot_at_local(get_global_mouse_position() - global_position)
		_hover_slot = slot
		queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_finish_drag(get_global_mouse_position())

# ==================== v0.82：桌面区域光标导航 ====================
## 方向键在桌面区域间吸附切换（原作 point-and-click 的键盘版 / PS5 snap-between-views）。
## 只在 3D 透视模式启用；纯 2D 回退与触屏不受影响。
func _cursor_move(dir: String) -> bool:
	if _stage3d == null or battle == null or _over or _sigil_book != null:
		return false
	_cursor_active = true
	_cursor_detail = false
	var nxt: String = String(_stage3d.call("region_neighbor", _cursor_region, dir))
	if nxt.is_empty():
		_set_hint("光标：已到桌面边缘（%s）" % _region_name(_cursor_region))
	else:
		_cursor_region = nxt
		_set_hint("光标 → %s · Enter 查看" % _region_name(nxt))
		# v0.97：镜头跟着光标 snap 到新区域（原作 snap-between-views / 镜头会动）
		_stage3d.call("focus_region", nxt)
	queue_redraw()
	return true

func _cursor_confirm() -> bool:
	if not _cursor_active:
		return false
	_cursor_detail = not _cursor_detail
	if _cursor_detail:
		_show_region_detail()
		_set_hint("%s · 再按 Enter 收起" % _region_name(_cursor_region))
		# v0.102：查看详情——桌面物件切到预设机位特写（原作凑近看天平/骨坛）；棋盘区用普通聚焦推近。
		if _stage3d != null:
			var rid: String = _cursor_region
			if rid in ["scale", "bell", "book", "items", "maindeck", "sidedeck", "candles", "altar"]:
				_stage3d.call("snap_preset", rid)
			else:
				_stage3d.call("inspect_focus", _stage3d.call("region_anchor", rid))
	else:
		_hide_region_detail()
		_set_hint("")
		# 收起详情 → 释放预设机位，回到聚焦但未推近的状态
		if _stage3d != null:
			_stage3d.call("release_preset")
			_stage3d.call("clear_focus")
			_stage3d.call("focus_region", _cursor_region)
	queue_redraw()
	return true

func _region_name(id: String) -> String:
	return {
		"scale": "生命天平", "bell": "结束回合铃铛", "book": "规则书",
		"items": "道具区", "maindeck": "主牌堆", "sidedeck": "副牌堆",
		"candles": "续关蜡烛", "enemy": "敌方造物", "forecast": "敌人欲出牌区",
		"player": "我方造物", "hand": "手牌区",
	}.get(id, id)

## 当前聚焦区域的真实语义详情（不造假数据）。
func _region_detail_text(id: String) -> String:
	if battle == null:
		return ""
	var r := battle.resources
	match id:
		"scale":
			var sc := clampi(battle.scale, -5, 5)
			var side := "我方领先" if sc > 0 else ("敌方领先" if sc < 0 else "势均力敌")
			return "生命天平 · 净差 %+d（%s）\n空位直伤落牙齿砝码；任一方净差达 5 即判负。" % [sc, side]
		"bell":
			return "结束回合铃铛\n按空格或点此结算：己方造物从左到右攻击，随后敌人行动。"
		"book":
			return "规则书 · %d 印记\n右键卡牌查看对应印记，A / D 翻页。" % SigilCatalog.all_defs().size()
		"items":
			# v0.97：道具文案由 ItemCatalog + ItemRuntime 驱动。
			var names: Array = []
			for iid in battle.items.held_ids():
				names.append(ItemCatalog.display_name(String(iid)))
			return "道具区 · %d/3\n%s\n点道具或对应按钮使用。" % [names.size(), "、".join(names) if names.size() > 0 else "未携带道具"]
		"maindeck":
			return "主牌堆 · 剩余 %d 张\n每回合从主/副牌堆二选一抽 1 张。牌堆耗尽进入疲劳。" % battle.main_deck.size()
		"sidedeck":
			var gs := get_node_or_null("/root/GameState")
			var sn: String = String(gs.get("side_deck")) if gs != null else "fuel"
			var label: String = String({"fuel": "燃料", "skeleton": "骷髅", "bee": "蜜蜂"}.get(sn, sn))
			return "副牌堆（%s）· 无需献祭\n通常由同一张牌组成，用于辅助主牌登场。" % label
		"candles":
			return "续关蜡烛 · 剩余 %d 支\n每败一次熄一支；全熄则本局结束。BOSS 战起手 1 支。" % battle.player_candles
		"forecast":
			var qs: Array = []
			for c in battle.enemy_queue:
				if c != null:
					qs.append("%s %d/%d" % [c.name, c.attack, c.health])
			return "敌人欲出牌区\n下回合依次登场：%s" % ("、".join(qs) if qs.size() > 0 else "空")
		"enemy":
			var es: Array = []
			for c in battle.enemy_lanes:
				if c != null:
					es.append("%s %d/%d" % [c.name, c.attack, c.health])
			return "敌方造物（4 格）\n%s" % ("、".join(es) if es.size() > 0 else "空")
		"player":
			var ps: Array = []
			for c in battle.player_lanes:
				if c != null:
					ps.append("%s %d/%d" % [c.name, c.attack, c.health])
			return "我方造物（4 格）\n%s" % ("、".join(ps) if ps.size() > 0 else "空")
		"hand":
			return "手牌区 · %d 张\n拖动到我方格子出牌；血费需先献祭同屏造物。" % battle.hand.size()
	return ""

func _show_region_detail() -> void:
	_hide_region_detail()
	var font := _theme_font()
	var txt := _region_detail_text(_cursor_region)
	_detail_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("1a0f08", 0.94)
	sb.border_color = C_GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	_detail_panel.add_theme_stylebox_override("panel", sb)
	var lb := Label.new()
	lb.text = "【%s】\n%s" % [_region_name(_cursor_region), txt]
	lb.add_theme_font_override("font", font)
	lb.add_theme_font_size_override("font_size", 16)
	lb.add_theme_color_override("font_color", C_PAPER)
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.custom_minimum_size = Vector2(360, 0)
	_detail_panel.add_child(lb)
	add_child(_detail_panel)
	# 放在聚焦区域屏幕锚点附近，避免遮住该物件本身
	var r := _region_screen_rect(_cursor_region)
	var px := clampf(r.get_center().x - 180, 8, maxf(8.0, size.x - 376.0))
	var py := clampf(r.get_center().y + 20, 56, maxf(56.0, size.y - 190.0))
	_detail_panel.position = Vector2(px, py)
	_detail_panel.z_index = 120

func _hide_region_detail() -> void:
	if _detail_panel != null and is_instance_valid(_detail_panel):
		_detail_panel.queue_free()
	_detail_panel = null

## v0.118：把桌上 5 件 3D 实体道具投影成屏幕点击热区（id → Rect2）。
func _update_item_hotspots() -> void:
	_item_hotspots = {}
	if _stage3d == null:
		_hammer_hotspot = Rect2()
		return
	var cam: Camera3D = _stage3d.get("camera") as Camera3D
	if cam == null:
		_hammer_hotspot = Rect2()
		return
	for iid in ItemCatalog.ids():
		var w: Vector3 = _stage3d.call("item_world", iid)
		var center := cam.unproject_position(w + Vector3(0, 0.45, 0))
		var sx := cam.unproject_position(w + Vector3(0.4, 0.45, 0)).x - center.x
		var sy := cam.unproject_position(w + Vector3(0, 1.1, 0)).y - center.y
		var hw := maxf(absf(sx), 24.0)
		var hh := maxf(absf(sy), 34.0)
		_item_hotspots[iid] = Rect2(center.x - hw, center.y - hh, hw * 2.0, hh * 2.0)
	# 兼容镜像：锤子热区给旧代码/测试用
	_hammer_hotspot = _item_hotspots.get(ItemCatalog.ID_HAMMER, Rect2())

## v0.116 兼容：旧调用点仍可触发锤子热区更新。
func _update_hammer_hotspot() -> void:
	_update_item_hotspots()

## 区域世界锚点 → 屏幕矩形（用相机投影，单一真源 BattleStage3D）。
func _region_screen_rect(id: String) -> Rect2:
	if _stage3d == null:
		return Rect2()
	var cam: Camera3D = _stage3d.get("camera") as Camera3D
	if cam == null:
		return Rect2()
	var anchor: Vector3 = _stage3d.call("region_anchor", id)
	var center := cam.unproject_position(anchor)
	# 也投影锚点上下左右一点点，估算屏幕框大小（透视下近大远小自然体现）
	var sx := cam.unproject_position(anchor + Vector3(0.7, 0, 0)).x - center.x
	var sy := cam.unproject_position(anchor + Vector3(0, 0, 0.7)).y - center.y
	var hw := maxf(absf(sx), 26.0)
	var hh := maxf(absf(sy), 26.0)
	return Rect2(center.x - hw, center.y - hh, hw * 2.0, hh * 2.0)

## 原作第一章键位：空格=结束回合、A/D=翻印记书、Esc=关闭浮层、右键=看卡详情/取消拖拽。
## v0.82：方向键=桌面区域光标、Enter=查看当前区域详情。
## 返回 true 表示事件已消费。触屏按钮仍可用，键位是桌面增强。
func _handle_key(event: InputEvent) -> bool:
	if not (event is InputEventKey) and not (event is InputEventMouseButton):
		return false
	var any_book_open: bool = (_sigil_book != null and is_instance_valid(_sigil_book)) or (_codex != null and is_instance_valid(_codex))
	# v0.86：C 键开关造物图鉴
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_C:
		if _codex != null and is_instance_valid(_codex):
			_close_codex()
		else:
			_open_codex()
		return true
	# v0.97 镜头控制（原作 W/S 前后、滚轮前后推拉）——书打开时不拦截
	if _stage3d != null and not any_book_open:
		if event is InputEventMouseButton and event.pressed:
			var mb: int = (event as InputEventMouseButton).button_index
			if mb == MOUSE_BUTTON_WHEEL_UP:
				_stage3d.call("push_by", 0.22)
				return true
			if mb == MOUSE_BUTTON_WHEEL_DOWN:
				_stage3d.call("push_by", -0.22)
				return true
		if event is InputEventKey and event.pressed:
			var mk: Key = (event as InputEventKey).keycode
			if mk == KEY_W:
				_stage3d.call("push_by", 0.22)
				return true
			if mk == KEY_S:
				_stage3d.call("push_by", -0.22)
				return true
			if mk == KEY_R:
				_stage3d.call("reset_camera", false)
				_set_hint("镜头已归位")
				return true
			if mk == KEY_V:
				var on: bool = not bool(_stage3d.call("is_camera_enabled"))
				_stage3d.call("set_camera_enabled", on)
				_set_hint("镜头移动：%s" % ("开" if on else "关"))
				return true
	# v0.82：方向键区域导航（书/图鉴打开时不拦截，让 A/D 翻页优先）
	if event is InputEventKey and event.pressed and not any_book_open:
		var kc: Key = (event as InputEventKey).keycode
		if kc == KEY_UP:
			return _cursor_move("up")
		if kc == KEY_DOWN:
			return _cursor_move("down")
		if kc == KEY_LEFT:
			return _cursor_move("left")
		if kc == KEY_RIGHT:
			return _cursor_move("right")
		if kc == KEY_ENTER or kc == KEY_KP_ENTER:
			return _cursor_confirm()
	# A / D 翻页（印记书或造物图鉴打开时）
	if any_book_open and event is InputEventKey and event.pressed:
		var kc: Key = (event as InputEventKey).keycode
		var book_node: Control = _codex if (_codex != null and is_instance_valid(_codex)) else _sigil_book
		if kc == KEY_A:
			book_node.call("turn", -1)
			return true
		if kc == KEY_D:
			book_node.call("turn", 1)
			return true
	# v0.97：A/D 左右平移镜头（书未打开时；原作 Move Left/Right）
	elif _stage3d != null and event is InputEventKey and event.pressed:
		var mk2: Key = (event as InputEventKey).keycode
		if mk2 == KEY_A:
			_stage3d.call("pan_by", -0.34)
			return true
		if mk2 == KEY_D:
			_stage3d.call("pan_by", 0.34)
			return true
	# Esc：先关书 → 再收光标详情 → 否则暂停/返回
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		if _codex != null and is_instance_valid(_codex):
			_close_codex()
			return true
		if _sigil_book != null and is_instance_valid(_sigil_book):
			_close_sigil_book()
			return true
		if _cursor_detail:
			_cursor_detail = false
			_hide_region_detail()
			if _stage3d != null:
				_stage3d.call("release_preset")
				_stage3d.call("clear_focus")
			queue_redraw()
			return true
		_on_pause()
		return true
	# 空格：结束回合（书打开时先关书，不误结算）
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_SPACE:
		if _codex != null and is_instance_valid(_codex):
			_close_codex()
			return true
		if _sigil_book != null and is_instance_valid(_sigil_book):
			_close_sigil_book()
			return true
		if not _over and battle != null and _bell_button != null and not _bell_button.disabled:
			_on_bell()
			return true
	# 右键：拖拽中取消；否则打开印记书看详情
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if _drag_index >= 0:
			_clear_ghost()
			_drag_index = -1
			_selected_hand = -1
			_hover_slot = -1
			queue_redraw()
			_refresh_hand()
			return true
		# 右键事件的 position 是局部坐标，直接用于命中判定（拖拽用 global 是另一路径）
		var local: Vector2 = (event as InputEventMouseButton).position
		var sid := _sigil_at(local)
		if not sid.is_empty():
			_open_sigil_book(sid)
			return true
	return false

## 屏幕局部坐标处的造物 id（手牌或棋盘），用于右键查印记；查不到返回空串。
func _sigil_at(local: Vector2) -> String:
	if battle == null:
		return ""
	# 手牌
	var n := battle.hand.size()
	for i in range(n):
		if _hand_card_rect(i, n).has_point(local):
			var e: Dictionary = battle.hand[i]
			var cd := CardCatalog.by_id(String(e.get("id", "")))
			var sigs: Array = cd.get("sigils", []) if cd.get("sigils", null) != null else []
			return String(sigs[0]) if sigs.size() > 0 else ""
	# 场上（含敌方预告）
	for row in range(3):
		for col in range(4):
			if _slot_rect(row, col).has_point(local):
				var c: Creature = _slot_creature(row, col)
				if c != null and c.sigils.size() > 0:
					return String(c.sigils[0])
	return ""

func _on_card_input(event: InputEvent, index: int) -> void:
	if _over or _replaying or battle == null:
		return
	# 仅负责「抓起」：不在此重建按钮，released 交给 _input 统一处理
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if tutorial != null and tutorial.has_method("can_grab_hand") and not bool(tutorial.call("can_grab_hand", index)):
			return
		_selected_hand = index
		_drag_index = index
		# v0.138：抓起的若是血费牌，标记拖拽血丝牵引（从手牌连向选中祭品，献祭"交易感"可视化）
		var grab_card := CardCatalog.by_id(String(battle.hand[index].get("id", "")))
		var grab_cost: Dictionary = grab_card.get("cost", {}) if grab_card.get("cost", null) != null else {}
		_drag_blood = String(grab_cost.get("resource", "")) == "blood"
		_make_ghost(index)
		if tutorial != null and tutorial.has_method("on_grab_hand"):
			tutorial.call("on_grab_hand", index)
		queue_redraw()

func _make_ghost(index: int) -> void:
	_clear_ghost()
	if battle == null or index >= battle.hand.size():
		return
	var entry: Dictionary = battle.hand[index]
	var card := CardCatalog.by_id(String(entry.get("id", "")))
	var g := Control.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.set_script(_GhostCard)
	add_child(g)
	g.call("configure", entry, card, self)
	g.z_index = 100
	_drag_ghost = g
	g.global_position = get_global_mouse_position() - Vector2(52, 66)
	if _fx != null:
		_fx.call("play", g, "dragLift")

func _clear_ghost() -> void:
	if _drag_ghost != null and is_instance_valid(_drag_ghost):
		_drag_ghost.queue_free()
	_drag_ghost = null
	_drag_blood = false   # v0.138：手牌落下/取消，血丝牵引随之消失

func _finish_drag(global_pos: Vector2) -> void:
	var slot := _slot_at_local(global_pos - global_position)
	_clear_ghost()
	_hover_slot = -1
	queue_redraw()
	if slot >= 0 and _drag_index >= 0:
		_try_play(_drag_index, slot)
	_drag_index = -1
	_selected_hand = -1
	_refresh_hand()

func _try_play(hand_index: int, lane_index: int) -> void:
	if battle == null or battle.over:
		return
	var ok := battle.play_card(hand_index, lane_index, "player", _selected_sacrifice)
	if ok:
		_selected_sacrifice.clear()
		_altar_focused = false
		_slam_slot = lane_index
		_slam_flash = 1.0
		_sfx("card_place", 0.9)   # v0.104 出牌落位的实体声
		# v0.97：出牌落格 → 镜头随落点轻微推近回弹（原作落牌的实体手感）。
		# v0.138：但有献祭运镜正在走（刀落→下沉→回位）时，落牌 punch 必须让位——
		# 否则会把镜头从"怼脸/下沉"瞬间按回落牌格，又变成"镜头没动"。运镜自己会平滑回基准。
		if _stage3d != null:
			if not bool(_stage3d.call("is_sacrifice_cam_active")):
				_stage3d.call("release_preset")
				_stage3d.call("slam_punch", BoardCards3D.slot_world_center(2, lane_index))
		if tutorial != null and tutorial.has_method("on_play"):
			tutorial.call("on_play", hand_index, lane_index)
		# v0.134：成功出牌即推进引导第②步
		if coach != null:
			coach.on_play()
		var tw := create_tween()
		tw.tween_property(self, "_slam_flash", 0.0, 0.4)
		if _fx != null:
			_fx.call("pulse", self, "cardSlam")
		_set_hint("")
	else:
		# v0.101：play_card 失败时已通过 toast 事件发出明确原因（献祭不足：需要X仅值Y /
		# 燃料不足 / 资源不足），不要再覆盖成模糊的"检查资源/献祭/格位"。
		# 仅当没有 toast（如格子全满）时给一个具体兜底提示。
		var lanes := battle.lane("player")
		var no_space: bool = true
		for c in lanes:
			if c == null:
				no_space = false
				break
		if no_space:
			_set_hint("我方四格全满——先献祭腾位置，再出牌")
	_refresh_all()

# 棋盘点击：选/取消献祭 或 锤子砸毁
func _gui_input(event: InputEvent) -> void:
	if _over or _replaying or battle == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# v0.118：3D 模式点桌上任一实体道具（投影热区）→ 统一派发
		if _stage3d != null:
			for iid in _item_hotspots.keys():
				var hr: Rect2 = _item_hotspots[iid]
				if hr.size.x > 0 and hr.has_point(event.position):
					_dispatch_item(String(iid))
					return
		# v0.118：剪刀待选目标时，点敌方上场造物(row1) → 剪断
		if _scissors_mode and _stage3d != null:
			for col in range(4):
				var er := _slot_rect(1, col)
				var ec: Creature = battle.enemy_lanes[col]
				if er.has_point(event.position) and ec != null and not ec.dead:
					var ok := battle.use_world_item(ItemCatalog.ID_SCISSORS, ec.eid)
					_set_hint("剪断了 %s" % ec.name if ok else "剪刀无法使用")
					if ok:
						_stage3d.call("play_item_fx", ItemCatalog.ID_SCISSORS)
					_scissors_mode = false
					queue_redraw()
					return
		# 纯 2D 回退：右侧道具格点击，按 ItemCatalog id 派发（3D 模式走热区）
		if _stage3d == null:
			for i in range(_item_slots.size()):
				var ir: Rect2 = _item_slots[i]
				if ir.has_point(event.position):
					var iid := ""
					if i < _item_slot_ids.size():
						iid = String(_item_slot_ids[i])
					_dispatch_item(iid)
					return
		# v0.98：能量屏一屏三用——点它循环 能量→天气→蜡烛
		if _energy_screen_rect.size.x > 0.0 and _energy_screen_rect.has_point(event.position):
			_cycle_readout()
			return
		for col in range(4):
			var r := _slot_rect(2, col)
			var c: Creature = battle.player_lanes[col]
			if r.has_point(event.position) and c != null:
				if _hammer_mode:
					if tutorial != null and tutorial.has_method("can_hammer") and not bool(tutorial.call("can_hammer")):
						return
					var ok := battle.hammer(c.eid)
					_set_hint("已砸毁 %s" % c.name if ok else "本回合锤子已用")
					if ok and _stage3d != null:
						_stage3d.call("hammer_tap")   # v0.116：砸毁瞬间挥锤实体演出
					_hammer_mode = false
					queue_redraw()
					return
				if tutorial != null and tutorial.has_method("can_sacrifice") and not bool(tutorial.call("can_sacrifice")):
					return
				var was_selected: bool = _selected_sacrifice.has(c.eid)
				if was_selected:
					_selected_sacrifice.erase(c.eid)
					_sac_barks.erase(c.eid)   # v0.138：取消该造物，它的临死低语一并收回
				elif not c.unsacrificable:
					_selected_sacrifice.append(c.eid)
				# v0.138 献祭体验重做——原作镜头语言的第①步：选中活物＝镜头怼到"这一只"脸上特写，
				# 而不是低头看空坛。生成本造物的临死低语气泡（认命式，SacrificeVoice 单一真源），
				# 让"对视"窗口里这张牌是活的。连续献祭同一批只对第一只怼脸，后续补微震即可。
				if not was_selected and _stage3d != null:
					if not _altar_focused:
						_altar_focused = true
						_stage3d.call("focus_sacrifice", BoardCards3D.slot_world_center(2, col))
					else:
						_stage3d.call("altar_sacrifice_fx")
						_stage3d.call("sacrifice_punch", BoardCards3D.slot_world_center(2, col))
					# 活物临死低语：先按 card_id 精确、再按族群兜底。气泡留到刀落那刻才消失。
					var tribe_str: String = _creature_tribe(c)
					_sac_barks[c.eid] = {
						"line": SacrificeVoice.line_for(c.card_id, tribe_str),
						"voiced": SacrificeVoice.is_voiced(c.card_id, tribe_str),
					}
				# v0.101：献祭反馈说清三件事——选中了谁、会永久消失、换来几滴血。
				var sv := battle.sacrifice_value(_selected_sacrifice)
				if _selected_sacrifice.is_empty():
					# 全部取消 → 低语气泡散去 + 怼脸机位平滑回基准（对视阶段才可取消）
					_sac_barks.clear()
					if _altar_focused and _stage3d != null:
						_stage3d.call("cancel_sacrifice_focus")
						_altar_focused = false
					_set_hint("取消献祭")
				else:
					var names: Array[String] = []
					for eid in _selected_sacrifice:
						var cc := battle.find_creature(String(eid))
						if cc != null:
							names.append(cc.name)
					var hint_txt := "选中献祭：%s · 永久移除 → +%d 血" % [", ".join(names), sv]
					# v0.139：若正拿血费牌，说清还差几滴才能做出它（原作"还差一个祭品"的读感）。
					var need := _blood_need()
					if need > 0:
						hint_txt += (" · 还差 %d 滴献祭" % (need - sv)) if sv < need else " · 献祭已足，可落牌"
					hint_txt += "（再点取消）"
					_set_hint(hint_txt)
				if tutorial != null and tutorial.has_method("on_sacrifice"):
					tutorial.call("on_sacrifice", c.eid)
				# v0.134：引导只观察、不锁操作——玩家选中献祭即推进第①步
				if not was_selected and coach != null:
					coach.on_sacrifice()
				queue_redraw()
				return

## v0.98：点击能量屏——循环切换读数（能量→天气→蜡烛→能量），短暂高亮 + 提示。
func _cycle_readout() -> void:
	_readout_mode = (_readout_mode + 1) % 3
	_readout_hint_t = 1.0
	var tw := create_tween()
	tw.tween_property(self, "_readout_hint_t", 0.0, 0.5)
	var msgs: Array = ["能量读数 · 再点看天气", "天气读数 · 再点看蜡烛", "续关蜡烛 · 再点回能量"]
	_set_hint(String(msgs[_readout_mode]))
	queue_redraw()

func _on_bell() -> void:
	if _over or _replaying or battle == null:
		return
	if tutorial != null and tutorial.has_method("can_bell") and not bool(tutorial.call("can_bell")):
		return
	if tutorial != null and tutorial.has_method("on_bell"):
		tutorial.call("on_bell")
	# v0.134：走到第③步才按铃 → 引导完成并落盘
	if coach != null:
		coach.on_bell()
	_bell_button.disabled = true
	_bell_flash = 1.0
	_sfx("turn_bell", 0.85)   # v0.104 敲铃结算
	if _stage3d != null and _stage3d.has_method("ring_bell"):
		_stage3d.call("ring_bell")
	var tw := create_tween()
	tw.tween_property(self, "_bell_flash", 0.0, 0.4)
	if _fx != null:
		_fx.call("play", _bell_button, "bellRing")
	_set_hint("结算中…")
	_hammer_mode = false
	# v0.87：先挂回放标志再同步结算——结算期间 battle_over/scale_changed 事件
	# 会被暂存，避免天平提前倾斜、战斗提前跳转。结算完用时间线逐帧演出。
	_replaying = true
	_replay_over_result = ""
	_replay_over_sfx = false
	battle.resolve_turn()
	var timeline: Array = battle.fx_timeline.duplicate(true)
	if timeline.is_empty() or (_fx != null and bool(_fx.call("is_reduced_motion"))):
		_finish_replay()   # 无时间线/减动效：直接落到终态
		return
	_start_replay(timeline)

## 同步结算后逐帧播放时间线：预告揭示 → 敌方部署 → 生物逐格前冲撞击 → 掉血/死亡/砝码落下。
## 整个回放用 2D 浮层快照（"抬离桌面正对玩家"的卡），结束才恢复真实 3D 棋盘。
func _start_replay(timeline: Array) -> void:
	_replay_timeline = timeline
	_replay_step = 0
	var kinds: Array = []
	for st in timeline:
		kinds.append(String(st.get("kind", "")))
	_log(0, "演出开始：%d 帧 [%s]" % [timeline.size(), ", ".join(PackedStringArray(kinds))])
	# 隐藏 3D 棋盘卡，回放期间由 2D 浮层接管；静止物件（天平/铃铛/书）保留。
	if _stage3d != null and _stage3d.has_method("clear_board_cards"):
		_stage3d.call("clear_board_cards")
	_replay_reveal_t = 1.0
	_replay_reveal_from = []
	await _play_next_replay_step()

func _play_next_replay_step() -> void:
	if _replay_step >= _replay_timeline.size():
		_finish_replay()
		return
	var step: Dictionary = _replay_timeline[_replay_step]
	var kind := String(step.get("kind", ""))
	var before: Array = step.get("before", [])
	# 默认先落到该步"结算前"快照（让攻击者在原位、目标还活着）
	_replay_board = before
	match kind:
		"queue":
			await _replay_queue_step(step)
		"deploy":
			await _replay_deploy_step(step)
		"attack":
			await _replay_attack_step(step)
		"final":
			_replay_board = step.get("after", before)
			await _wait(0.12)
		_:
			await _wait(0.08)
	# 步骤内部可能已把棋盘推进到 after（如 reveal/命中），这里仅在仍是 before 时兜底对齐
	_replay_step += 1
	await _play_next_replay_step()

## 预告揭示：新出现的牌从透明淡入（原作莱西把牌放上预备区的小停顿）。
func _replay_queue_step(step: Dictionary) -> void:
	# 预备区新牌在 before 里是 null，必须用 after 快照才画得出淡入
	_replay_reveal_from = step.get("before", [])
	_replay_board = step.get("after", [])
	_replay_reveal_t = 0.0
	var tw := create_tween()
	tw.tween_property(self, "_replay_reveal_t", 1.0, 0.24)
	await tw.finished
	_replay_reveal_from = []

## 敌方部署：卡从预备区(row0)滑到上阵区(row1)。
func _replay_deploy_step(step: Dictionary) -> void:
	var after: Array = step.get("after", [])
	# 找出从预告落到上场的卡（同名同卡，row0→row1）
	var moved_col := -1
	for col in range(4):
		if after[1][col] != null and _replay_board[1][col] == null:
			moved_col = col
			break
	if moved_col < 0:
		await _wait(0.16)
		return
	var card: Dictionary = after[1][moved_col]
	var from := _slot_rect(0, moved_col)
	var to := _slot_rect(1, moved_col)
	_replay_fly = {"card_id": card.get("card_id", ""), "name": card.get("name", ""),
		"atk": int(card.get("atk", 0)), "hp": int(card.get("hp", 0)),
		"sigils": card.get("sigils", []), "from": from, "to": to, "side": "enemy"}
	_replay_fly_t = 0.0
	var tw := create_tween()
	tw.tween_property(self, "_replay_fly_t", 1.0, 0.34)
	await tw.finished
	_replay_fly = {}

## 攻击：攻击者从自己格前冲撞向目标格→命中(掉血数字/红闪/死亡碎裂)→弹回→天平砝码落下。
func _replay_attack_step(step: Dictionary) -> void:
	var side := String(step.get("side", "player"))
	var lane := int(step.get("lane", 0))
	var atk_row := 2 if side == "player" else 1
	var tgt_row := 1 if side == "player" else 2
	var attacker: Dictionary = {}
	if atk_row < _replay_board.size() and lane < _replay_board[atk_row].size():
		var a = _replay_board[atk_row][lane]
		if a != null:
			attacker = a
	# 飞行卡：前进 t 0→1 命中，再 1→0 弹回
	var from := _slot_rect(atk_row, lane)
	var to := _slot_rect(tgt_row, lane)
	_replay_fly = {"card_id": attacker.get("card_id", step.get("card_id", "")),
		"name": attacker.get("name", step.get("name", "")),
		"atk": int(attacker.get("atk", step.get("attack", 0))),
		"hp": int(attacker.get("hp", 0)), "sigils": attacker.get("sigils", []),
		"from": from, "to": to, "side": side}
	_replay_fly_t = 0.0
	var tw := create_tween()
	tw.tween_property(self, "_replay_fly_t", 1.0, 0.24)
	await tw.finished
	# 命中瞬间：切到结算后快照、闪红、掉血数字、死亡碎裂
	var dmg := int(step.get("attack", 0))
	_replay_hit = {"row": tgt_row, "col": lane, "dmg": dmg,
		"killed": bool(step.get("target_died", false)), "side": side}
	_replay_hit_t = 0.0
	var hit_tw := create_tween()
	hit_tw.tween_property(self, "_replay_hit_t", 1.0, 0.30)
	_replay_board = step.get("after", _replay_board)
	# 天平砝码落下：目标格空→伤害推天平，tween 显示值并同步 3D 横秤
	var sb := float(step.get("scale_before", _scale_display))
	var sa := float(step.get("scale_after", sb))
	if not is_equal_approx(sb, sa):
		_tween_replay_scale(sb, sa)
	await hit_tw.finished
	_replay_hit = {}
	var back := create_tween()
	back.tween_property(self, "_replay_fly_t", 0.0, 0.20)
	await back.finished
	_replay_fly = {}
	if bool(step.get("target_died", false)):
		await _wait(0.10)

func _tween_replay_scale(from: float, to: float) -> void:
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "_scale_display", to, 0.7)
	if _stage3d != null and _stage3d.has_method("set_scale_value"):
		var st := create_tween()
		st.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		st.tween_method(Callable(_stage3d, "set_scale_value"), from, to, 0.7)
		if _stage3d.has_method("set_scale_weights"):
			st.finished.connect(func(): _stage3d.call("set_scale_weights", to))

func _wait(sec: float) -> void:
	var tw := create_tween()
	tw.tween_interval(sec)
	await tw.finished

## 回放结束：恢复真实棋盘/天平，落终态，补发暂存的战斗结果。
func _finish_replay() -> void:
	_replaying = false
	_replay_fly = {}
	_replay_hit = {}
	_replay_board = []
	_replay_reveal_from = []
	_bell_button.disabled = false
	# 天平一步到位到真实值（回放已演过，这里防偏差）
	_scale_display = float(clampi(battle.scale, -5, 5))
	if _stage3d != null and _stage3d.has_method("set_scale_value"):
		_stage3d.call("set_scale_value", _scale_display)
	if _stage3d != null and _stage3d.has_method("set_scale_weights"):
		_stage3d.call("set_scale_weights", float(battle.scale))
	_refresh_all()
	# 战斗若在结算中结束，回放播完才真正 emit（避免提前跳场景）
	if not _replay_over_result.is_empty():
		var res := _replay_over_result
		_replay_over_result = ""
		# 胜负音若回放期间已响则不重复（非回放路径在事件分支已播）
		if not _replay_over_sfx:
			_sfx("victory" if res == "win" else "defeat", 0.9)
		_replay_over_sfx = false
		_show_banner("胜利！" if res == "win" else "战败…")
		battle_over.emit(res)
	queue_redraw()

## v0.118：点桌上道具的统一派发。锤子=进砸毁模式；存钱罐/沙漏=即时；剪刀=待选敌目标；搜牌镜=弹窗。
func _dispatch_item(iid: String) -> void:
	if _over or _replaying or battle == null:
		return
	if not battle.items.has(iid):
		_set_hint("本场未携带该道具")
		return
	if not battle.items.can_use(iid):
		_set_hint("%s 已用尽" % ItemCatalog.display_name(iid))
		return
	match iid:
		ItemCatalog.ID_HAMMER:
			if not battle.hammer_used_this_turn:
				_on_hammer()
				if _hammer_mode and _stage3d != null:
					_stage3d.call("hammer_tap")
			else:
				_set_hint("本回合锤子已用过")
		ItemCatalog.ID_BANK:
			if battle.use_world_item(iid):
				_set_hint("摔碎存钱罐，+4 骨头")
				if _stage3d != null:
					_stage3d.call("play_item_fx", iid)
				_sfx("turn_bell", 0.6)
		ItemCatalog.ID_HOURGLASS:
			if battle.use_world_item(iid):
				_set_hint("翻转沙漏 —— 对手下一回合跳过")
				if _stage3d != null:
					_stage3d.call("play_item_fx", iid)
		ItemCatalog.ID_SCISSORS:
			_scissors_mode = not _scissors_mode
			_hammer_mode = false
			_set_hint("点对手一只上场造物剪断（再点道具取消）" if _scissors_mode else "已取消剪刀")
		ItemCatalog.ID_MIRROR:
			_open_mirror_picker()
		_:
			_set_hint("该道具暂不可用")
	queue_redraw()

## 搜牌镜：弹出选牌浮层，选一张加入手牌。
func _open_mirror_picker() -> void:
	_close_mirror_picker()
	var entries := battle.mirror_deck_entries()
	if entries.is_empty():
		_set_hint("牌组已空，无从搜起")
		return
	_mirror_picker = MirrorPicker.new(_theme_font())
	add_child(_mirror_picker)
	_mirror_picker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mirror_picker.size = size
	_mirror_picker.call("configure", entries, _theme_font(),
		Callable(self, "_on_mirror_pick"), Callable(self, "_close_mirror_picker"))

func _on_mirror_pick(index: int) -> void:
	var ok := battle.use_world_item(ItemCatalog.ID_MIRROR, index)
	_close_mirror_picker()
	if ok:
		_set_hint("搜牌镜：从牌组取回一张")
		if _stage3d != null:
			_stage3d.call("play_item_fx", ItemCatalog.ID_MIRROR)
	_refresh_all()
	queue_redraw()

func _close_mirror_picker() -> void:
	if _mirror_picker != null and is_instance_valid(_mirror_picker):
		_mirror_picker.queue_free()
	_mirror_picker = null

func _on_hammer() -> void:
	if _over or _replaying or battle == null:
		return
	if not battle.hammer_enabled:
		_set_hint("本场战斗不可用锤子")
		return
	if battle.hammer_used_this_turn:
		_set_hint("本回合锤子已用过")
		return
	_hammer_mode = not _hammer_mode
	_set_hint("点击我方一张造物砸毁（每回合 1 次）" if _hammer_mode else "已取消锤子")
	queue_redraw()

# ==================== v0.79 印记书 / 暂停 ====================
## 打开印记书浮层；jump_id 非空时跳到对应印记页（右键查卡）。
func _open_sigil_book(jump_id: String = "") -> void:
	_close_sigil_book()
	var defs: Array = SigilCatalog.all_defs()
	_sigil_book = SigilBook.new(_theme_font())
	add_child(_sigil_book)
	_sigil_book.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sigil_book.size = size
	_sigil_book.call("configure", defs, _theme_font(), Callable(self, "_close_sigil_book"))
	if not jump_id.is_empty():
		_sigil_book.call("goto_sigil", jump_id)
	_log(0, "印记书打开，%d 条印记" % defs.size())

func _close_sigil_book() -> void:
	if _sigil_book != null and is_instance_valid(_sigil_book):
		_sigil_book.queue_free()
	_sigil_book = null

# ---- v0.86 造物图鉴 ----
func _open_codex() -> void:
	_close_codex()
	_close_sigil_book()
	_codex = CreatureCodex.new(_theme_font())
	add_child(_codex)
	_codex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_codex.size = size
	_codex.call("configure", _theme_font(), Callable(self, "_close_codex"))
	_log(0, "造物图鉴打开")

func _close_codex() -> void:
	if _codex != null and is_instance_valid(_codex):
		_codex.queue_free()
	_codex = null

## Esc 暂停：轻量浮层——显示提示，再按一次或点击返回地图。
func _on_pause() -> void:
	_set_hint("暂停：Esc 继续 · 空格结算 · A/D 翻书 · 右键看印记")
	# 触屏/无键盘用户：顶栏书按钮始终可开印记书；返回用 Set 场景路由不再嵌套，
	# 这里只做提示，避免战斗中误触退出。返回地图由战斗结束流程接管。

# ==================== 刷新 ====================
## v0.88：能量屏动画检测。回合补能(energy↑)→逐格点亮+弹跳；上限+1(cap↑)→新格解锁闪光回弹。
## 用 tween 平滑 self 的 float 成员（不 tween 数组/Dictionary——Godot 不支持）。
func _detect_energy_change(r: BattleResources) -> void:
	var cap := clampi(r.energy_cap, 1, 6)
	var energy := clampi(r.energy, 0, 6)
	if _energy_last < 0:
		_energy_last = energy
		_energy_last_cap = cap
		_energy_display = float(energy)
		return
	# 上限解锁：新格从灰变亮，边框闪光 + 回弹
	if cap > _energy_last_cap:
		_energy_unlock_idx = cap - 1
		_energy_unlock_t = 0.0
		var ut := create_tween()
		ut.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		ut.tween_property(self, "_energy_unlock_t", 1.0, 0.55)
	# 能量恢复：从旧值逐格点亮到新值
	if energy > _energy_last:
		_energy_restore_t = 0.0
		var rt := create_tween()
		rt.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		rt.tween_property(self, "_energy_restore_t", 1.0, 0.2 + 0.12 * float(energy - _energy_last))
		var dt := create_tween()
		dt.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		dt.tween_property(self, "_energy_display", float(energy), 0.2 + 0.12 * float(energy - _energy_last))
	elif energy < _energy_last:
		# 消耗即时反映（不逐格熄灭，避免与出牌反馈打架）
		_energy_display = float(energy)
	_energy_last = energy
	_energy_last_cap = cap

func _refresh_all() -> void:
	if battle == null:
		return
	# v0.122 首领动态分层：随回合推进叠加心跳鼓点层（只读 battle.turn，不改任何玩法）。
	# 普通战不触发；分层强度由 AmbienceDirector 独占，重复 level 不重启。
	if not battle.boss.is_empty():
		var amb := get_node_or_null("/root/AmbienceDirector")
		if amb != null and amb.has_method("set_boss_intensity"):
			var lvl: int = 1 if battle.turn <= 2 else (2 if battle.turn <= 4 else 3)
			amb.call("set_boss_intensity", lvl)
	var r := battle.resources
	# v0.88：检测能量变化，驱动显示屏恢复/上限解锁动画
	_detect_energy_change(r)
	# v0.104 状态物件化：作者第一原则"仅用游戏内物件表示状态，无UI"。
	# 血/骨/燃/能/天平已在桌面物件化（_draw_left_3d 天平纸签+能量屏+资源条、桌边记命蜡烛）。
	# 顶部只留无法物件化的最小信息——回合数 + 天气；不再用数字重复桌面物件已有的状态。
	if _stage3d != null:
		_resource_label.text = "第 %d 夜 · %s" % [battle.turn, String(battle.weather.get("name", "无"))]
	else:
		# 纯 2D 回退无 3D 物件，保留完整读数兜底（不丢信息）
		_resource_label.text = "回合%d · 天平%+d · 血%d 骨%d 燃%d 能%d/%d · %s · 烛%d" % [
			battle.turn, battle.scale, r.blood, r.bone, r.fuel, r.energy, r.energy_cap,
			String(battle.weather.get("name", "无")), battle.player_candles]
	# 锤子按钮（全章节可用）
	if _hammer_button == null:
		_hammer_button = _make_tool_button(ICON_HAMMER, "锤子（1次）", C_BLOOD)
		_hammer_button.pressed.connect(_on_hammer)
		add_child(_hammer_button)
		_reposition_ui()
	_hammer_button.disabled = battle.hammer_used_this_turn or not battle.hammer_enabled
	(_hammer_button as ToolButton).armed = _hammer_mode
	(_bell_button as ToolButton).armed = false
	queue_redraw()
	_refresh_hand()
	_update_info()
	_sync_board_cards_3d()

## v0.78：把 12 个场上槽位（屏幕矩形 + 卡面参数）同步到 3D 桌面层。
## 2D 层在 3D 模式下不再画场上卡面（改由 3D quad 呈现），本方法是唯一数据源。
func _sync_board_cards_3d() -> void:
	if _stage3d == null or not _stage3d.has_method("set_board_cards") or battle == null:
		return
	var slots: Array = []
	for row in range(3):
		var line: Array = []
		for col in range(4):
			var r: Rect2 = _slot_rect(row, col)
			var entry: Dictionary = {"rect": Vector4(r.position.x, r.position.y, r.size.x, r.size.y), "params": {}}
			var c: Creature = _slot_creature(row, col)
			if c != null:
				var card := CardCatalog.by_id(c.card_id)
				var cv: Variant = card.get("cost", null)
				var cost_d: Dictionary = cv if cv is Dictionary else {}
				entry.params = {
					"card_id": c.card_id,
					"cname": c.name,
					"atk": c.total_attack(),
					"hp": c.health,
					"sigils": c.sigils,
					"cost": cost_d,
					"is_item": card.get("kind", "") == "item",
					"is_terrain": c.is_terrain,  # v0.89 地形卡横躺
				}
			line.append(entry)
		slots.append(line)
	_stage3d.call("set_board_cards", slots)

func _update_info() -> void:
	if _info_panel == null:
		return
	var vbox := _info_panel.get_child(0)
	var body := vbox.get_node_or_null("Body") as Label
	if body != null:
		var bname := String(battle.boss.get("name", "")) if not battle.boss.is_empty() else "普通战斗"
		var wname := String(battle.weather.get("name", ""))
		var wdesc := String(battle.weather.get("desc", ""))
		body.text = "对手：%s\n天气：%s（%s）\n\n天平净差达 5 判胜。\n选牌拖到我方格召唤；鲜血先点场上造物献祭。\n点铃铛结束回合结算。" % [bname, wname, wdesc]

# 拖拽幽灵卡（独立 Control，自绘卡面）
const _GhostCard = preload("res://scenes/GhostCard.gd")

## 造一把木刻工具按钮：羊皮纸圆牌 + 木刻图（锤/铃）+ 文字标签。
## 继承 Button 保留 text / pressed / disabled 语义，测试与交互不变；绘制全在 _draw。
func _make_tool_button(icon_tex: Texture2D, caption: String, accent: Color) -> Button:
	var b := ToolButton.new()
	b.icon_tex = icon_tex
	b.caption = caption
	b.accent = accent
	# 用战斗界面已加载的中文字体（Web 下 fallback_font 不含中文会豆腐块+重叠）
	b.add_theme_font_override("font", _theme_font())
	return b

class ToolButton extends Button:
	var icon_tex: Texture2D = null
	var caption: String = ""
	var accent: Color = Color("e8c14a")
	var armed: bool = false

	func _ready() -> void:
		flat = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		text = caption  # 保留 text 供测试/无障碍定位

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var dis := disabled
		# 木牌底（禁用压暗）
		var bg := Color("3a2c1a") if not dis else Color("241a10")
		draw_rect(r, bg, true)
		draw_rect(r, C_EDGE if not armed else accent, false, 2.0)
		if armed:
			draw_rect(r.grow(-3), Color(accent, 0.35), false, 1.0)
		# 羊皮纸圆牌 + 木刻图标（左侧方形区）
		var sz := mini(size.y - 6, 40.0)
		var badge := Rect2(4, (size.y - sz) * 0.5, sz, sz)
		var bc := r.get_center()
		draw_circle(badge.get_center(), sz * 0.5, Color("1a0d07"))
		draw_circle(badge.get_center(), sz * 0.5 - 1.5, Color("ded6a4"))
		if icon_tex != null:
			var tsz := Vector2(icon_tex.get_width(), icon_tex.get_height())
			var fit := sz - 10.0
			var sc := minf(fit / tsz.x, fit / tsz.y)
			var ds := tsz * sc
			var dp := badge.get_center() - ds * 0.5
			var tint := Color(1, 1, 1, 0.45) if dis else Color(1, 1, 1, 1)
			draw_texture_rect(icon_tex, Rect2(dp, ds), false, tint)
		# 文字标签（右侧）——用 theme 字体（中文），不用 fallback（Web 下会豆腐块）
		var font: Font = get_theme_font("font")
		if font == null:
			font = ThemeDB.fallback_font
		var fsz := 15
		var tw := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var ty := r.get_center().y + fsz * 0.35
		var col := Color("ded6a4") if not dis else Color("6a6458")
		draw_string(font, Vector2(badge.end.x + 8, ty), caption,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, col)
		if armed:
			draw_rect(r, Color(accent, 0.25), true)

	var C_EDGE: Color = Color("8a6c34")
