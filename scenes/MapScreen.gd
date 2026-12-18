extends Control
## 章节地图 —— 桌面展开地图纸 + 短划虚线路径 + 木刻节点 + 当前位置棋子。
## 布局用 MapGraph.gen_layout（移植自 JS 分支已验证的 33 节点布局），非新造专名。
## v0.137：解锁两章（第一章雾沼/瘟疫骑士 → 第二章密林/死亡骑士）；章末骑士击败后翻页进下一章，
## 末章（死亡骑士）击败后才走通关结算回主菜单。章节进度随存档往返。
## 存档：地图进度与牌组/背包一起写；读档恢复章节、地图进度与玩家真实牌组。

const MAP_W := 1000.0
const MAP_H := 620.0
## v0.150 横向长卷：地图世界宽 = 视口宽 × 该倍数，镜头 cam_x 跟随棋子平移（不翻页）。
const WORLD_W_SCALE := 1.85
var _cam_x: float = 0.0             # 镜头左边缘在长卷世界中的像素 x
var _world_w: float = 0.0           # 长卷世界像素宽（= 视口宽 × WORLD_W_SCALE）
const MapArt := preload("res://core/MapArt.gd")
const TF := preload("res://core/TextureForge.gd")
const DeathCardWear := preload("res://core/DeathCardWear.gd")

var _chapter: Dictionary = {}
var _chapters: Array = []           # v0.137 已解锁章节数据（按索引翻页）
var _map: MapGraph = null
var _map_area: Control = null
var _status: Label = null
var _weather_label: Label = null   # v0.88：顶栏本图天气名牌
var _piece: Control = null          # 当前位置棋子（落在当前节点上，纯 2D 小兵自绘）
var _paper: Control = null          # 地图纸（展开动画主体，自绘羊皮纸层）
var _sheen: ColorRect = null        # 金光横扫层（展开动画）
var _paths: Array = []              # 路径短划 Line2D（淡入动画）
var _hud_nodes: Array = []          # 顶栏/状态栏（淡入动画）
var _node_buttons: Dictionary = {}  # id -> Button
var _node_layers: Dictionary = {}   # v0.142 T2/T3：id -> 层号（灯串入场顺序 / 暗灯分层）
var _clear_overlay: Control = null  # 通关结算层
var _bag_overlay: Control = null    # v0.154 行囊查看层（只读，非地图节点）
var _unfolding: bool = false        # 展开动画期间禁止点击
var _walking: bool = false          # 棋子行走期间禁止点击（走到才算进入下一节点）

# v0.76 阶段C：地图 3D 舞台（桌面+卷轴+立体棋子），2D 纸内容/节点按钮盖其上
var _stage3d: Node3D = null
var _use_3d_map: bool = false        # v0.150 原创地图走纯 2D 长卷；true 为旧 3D 舞台回退
const Stage3DUtil := preload("res://core/Stage3DUtil.gd")

func _ready() -> void:
	# v0.150 防 SL：进入地图场景的第一件事——从存档取回局种子。
	# 无论从 StartScreen「继续」进入，还是测试直接实例化，布局都只认存档 seed，绝不重摇。
	_restore_run_seed_from_save()
	# v0.129 黄昏赌局「长夜」：加注额外节点摊进章节地图；默认 0 保持原 33 节点。
	var extra_nodes := maxi(0, int(GameState.effect("map_extra_nodes", 0)))
	# v0.150 防 SL：布局必须由「存档里的局种子」派生，绝不每次进场景重摇。
	# run_seed=0（教学战/无种子旧档）时 unlocked_chapters 回落到历史常量 3/7。
	_chapters = MapGraph.unlocked_chapters(extra_nodes, GameState.run_seed)
	var ci := clampi(GameState.chapter_index, 0, maxi(0, _chapters.size() - 1))
	_chapter = _chapters[ci]
	# 权威尺寸取 viewport（Web 下 canvas_items/expand 固定 1280×720，多端一致）
	size = get_viewport_rect().size
	_build_top()
	_build_map_area()
	_build_status()
	_build_map()
	_restore_progress()
	# v0.88：恢复存档后再摇天气——读档沿用存档天气，新局才摇，本图所有战斗共用。
	GameState.roll_map_weather()
	_refresh()
	if _use_3d_map:
		call_deferred("_ensure_stage3d")
	_play_unfold()
	resized.connect(_on_resized)
	get_viewport().size_changed.connect(_on_viewport_changed)

## 延迟一帧挂 3D 地图舞台（Web 单线程下避开 PackedScene 嵌套实例化竞态）
func _ensure_stage3d() -> void:
	if not is_inside_tree() or _stage3d != null:
		return
	var packed := load("res://scenes/MapStage3D.tscn") as PackedScene
	if packed == null:
		_use_3d_map = false
		return
	_stage3d = packed.instantiate() as Node3D
	if _stage3d == null:
		_use_3d_map = false
		return
	_stage3d.name = "MapStage3D"
	add_child(_stage3d)
	move_child(_stage3d, 0)
	# v0.141：3D 实体化后，2D 纸底/路径/松树全部让位（隐藏），只留透明节点热区 + HUD。
	if _paper != null:
		_paper.visible = false
	for pr in _paths:
		if pr != null and is_instance_valid(pr):
			pr.visible = false
	# 立体棋子落到当前节点；隐藏 2D 棋子避免重叠（纯 2D 回退时仍显示）
	if _piece != null:
		_piece.visible = false
	_sync_pawn3d()
	# CRT 后处理与战斗统一
	var crt_script := load("res://core/CRTOverlay.gd") as GDScript
	if crt_script != null:
		var crt := crt_script.new(true, 0.28) as CanvasLayer
		crt.name = "CRTOverlay"
		add_child(crt)
	_log_map("地图 3D 舞台已加载")
	# v0.141：把 2D 布局的节点/松树/路径反投影成 3D 世界坐标，生成实体内容
	_build_3d_content()
	# v0.150：3D 挂载后按钮定位从「2D 长卷映射」切回「一屏映射」，与 3D 实体对齐。
	_refresh()

## v0.141：把当前章节的 2D 地图布局转成 3D 实体内容。
## 用固定逻辑坐标（viewport 锁 1280×720，map_area 顶栏 62/底栏 70 → 1280×588），
## 不依赖延迟挂载时尚未稳定的 _map_area.size——否则 3D 实体会算到视口外。
func _build_3d_content() -> void:
	if _stage3d == null or _chapter.is_empty():
		return
	var vp := get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	var area := Vector2(vp.x, maxf(100.0, vp.y - 132.0))
	var top_off := (vp.y - area.y) * 0.5   # 顶栏高度（=62 @720）
	var theme := String(_chapter.get("theme", "plague"))
	# 逻辑点 p（MAP_W×MAP_H 坐标）→ 屏幕像素（相对整个视口）
	var to_screen := func(p: Vector2) -> Vector2:
		return Vector2(p.x / MAP_W * area.x, p.y / MAP_H * area.y) + Vector2(0, top_off)
	var nodes: Array = []
	_node_layers.clear()
	# v0.142：按 y 坐标把节点聚成层（y 越小越靠顶部/Boss，层号越大）——灯串入场从起点层逐层亮到 Boss。
	var all_y: Array = []
	for e in _chapter.get("layout", []):
		all_y.append(float(e[3]))
	all_y.sort()
	var layer_keys: Array = []
	for yy in all_y:
		if layer_keys.is_empty() or absf(float(layer_keys[layer_keys.size() - 1]) - yy) > 1.0:
			layer_keys.append(yy)
	for entry in _chapter.get("layout", []):
		var id := String(entry[0])
		var node: Dictionary = _map._node(id) if _map != null else {}
		var yy := float(entry[3])
		var layer := 0
		for lk in layer_keys:
			if absf(float(lk) - yy) <= 1.0:
				layer = layer_keys.find(lk)
				break
		_node_layers[id] = layer
		var world := _screen_to_map_world(to_screen.call(_place(id)))
		var state := "locked"
		if _map != null:
			if id == _map.current_id:
				state = "current"
			elif _map.is_reachable(id):
				state = "reachable"
			elif _map.visited.has(id):
				state = "visited"
		nodes.append({"id": id, "type": String(node.get("type", "event")),
			"theme": theme, "world": world, "state": state})
	# v0.147 真换本：松树**密集成两道墙夹出中央窄通道**（原作 t3168s/t4974s 的"森林夹道"）。
	# 节点集中在逻辑 x∈[30,70]，两侧 x<28 / x>72 全是树墙：左墙 + 右墙，各铺 2~3 列 × 沿 y 密排。
	# 少量树带轻微 x 抖动，避免齐刷刷一排；y 覆盖整页，让通道从近端一直夹到远端 boss。
	var trees: Array = []
	# 紧贴节点带（节点 x∈34~66）：左墙 22~31、右墙 69~78，中间只留约 38 宽的通道。
	var cols_left := [20.0, 25.0, 30.0]
	var cols_right := [70.0, 75.0, 80.0]
	var y_start := 4.0
	var y_end := 98.0
	var y_step := 6.5
	var ci := 0
	for band in [cols_left, cols_right]:
		for yy in range(int((y_end - y_start) / y_step) + 1):
			for cx in band:
				var jx := (MapGraph.hash01(float(ci) * 1.7, float(ci % 7)) - 0.5) * 4.0
				var lx: float = float(cx) + jx
				var ly := y_start + float(yy) * y_step + (MapGraph.hash01(float(ci), 9.3) - 0.5) * 5.0
				# lx/ly 是 0~100 逻辑百分比；_place 返回值是已乘 MAP_W/MAP_H 的坐标，
				# 这里没有经过 _place，所以按百分比除 100 映射到 area（不能除 MAP_W/MAP_H）。
				var p := Vector2(lx / 100.0 * area.x, ly / 100.0 * area.y)
				trees.append(_screen_to_map_world(Vector2(p.x, p.y + top_off)))
				ci += 1
	# 路径：贝塞尔采样成短线段，贴纸面刻痕
	var paths: Array = []
	for entry in _chapter.get("layout", []):
		var fa: Vector2 = to_screen.call(_place(String(entry[0])))
		for nid in entry[4]:
			var ba: Vector2 = to_screen.call(_place(String(nid)))
			var ctrl_map := MapArt.path_control(_place(String(entry[0])), _place(String(nid)))
			var ctrl := Vector2(ctrl_map.x / MAP_W * area.x, ctrl_map.y / MAP_H * area.y) + Vector2(0, top_off)
			var prev := _screen_to_map_world(fa)
			var from_id := String(entry[0])
			for i in range(1, 13):
				var t := float(i) / 12.0
				var scr := MapArt.bezier(fa, ctrl, ba, t)
				var cur := _screen_to_map_world(scr)
				# v0.142 T2：带边两端 id，3D 舞台据此做连线三态着色
				paths.append([prev, cur, from_id, String(nid)])
				prev = cur
	_stage3d.call("build_map_content", nodes, trees, paths)
	# v0.148 原作化：节点是画在纸上的 2D 墨符号，按钮常驻绘制（不再退为透明热区给 3D 模型让位）

func _log_map(msg: String) -> void:
	var logger := get_node_or_null("/root/Logger")
	if logger != null:
		logger.call("write", "info", "map-screen", msg)
	print("[map-screen] ", msg)

## 把 2D 当前节点位置映射到 3D 纸面，移动立体棋子
func _sync_pawn3d() -> void:
	if _stage3d == null or _map == null:
		return
	var local := _map_to_local(_place(_map.current_id))
	# 节点屏幕坐标 → 地图区域像素 → 3D 世界：用相机反投影
	var screen := Vector2(local.x, local.y + 62.0)
	var world := _screen_to_map_world(screen)
	_stage3d.call("move_pawn", world)

func _screen_to_map_world(screen: Vector2) -> Vector3:
	if _stage3d == null:
		return Vector3.ZERO
	var cam: Camera3D = _stage3d.get("camera") as Camera3D
	if cam == null:
		return Vector3.ZERO
	return Stage3DUtil.screen_to_world(screen, cam, 0.02)

func _on_viewport_changed() -> void:
	size = get_viewport_rect().size
	_on_resized()

func _on_resized() -> void:
	if _map_area != null:
		_map_area.position = Vector2(0, 62)
		_map_area.size = Vector2(size.x, maxf(100.0, size.y - 132.0))
		_world_w = size.x * WORLD_W_SCALE
		_cam_x = clampf(_cam_x, 0.0, maxf(0.0, _world_w - _map_area.size.x))
		for id in _node_buttons.keys():
			var btn: NodeIconButton = _node_buttons[id]
			btn.position = _map_to_local(_place(id)) - btn.size * 0.5
		if _piece != null:
			var pl := _map_to_local(_place(_map.current_id))
			_piece.position = pl - Vector2(40, 60)
		_paper.queue_redraw()

func _build_top() -> void:
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 12
	top.offset_bottom = 56
	top.offset_left = 20
	add_child(top)
	_hud_nodes.append(top)

	var title := Label.new()
	title.text = String(_chapter.get("name", "第一章"))
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", UIFactory.C_GREEN_HI)
	top.add_child(title)

	var sub := Label.new()
	sub.text = "　" + String(_chapter.get("subtitle", ""))
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", UIFactory.C_TEXT_DIM)
	top.add_child(sub)

	# v0.88 本图天气名牌：进地图即显示，提示"本图所有战斗（含首领）共用此天气"
	var wname := String(GameState.map_weather.get("name", ""))
	_weather_label = Label.new()
	_weather_label.name = "WeatherLabel"
	_weather_label.text = "天气 · %s" % (wname if not wname.is_empty() else "待定")
	_weather_label.add_theme_font_size_override("font_size", 15)
	_weather_label.add_theme_color_override("font_color", Color("8fd0e8"))
	_weather_label.tooltip_text = String(GameState.map_weather.get("desc", ""))
	top.add_child(_weather_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	# 章节进度点（当前章高亮、已解锁边框、未解锁灰）——照 JS .pm-chapter-dots
	var dots := HBoxContainer.new()
	dots.add_theme_constant_override("separation", 8)
	dots.alignment = BoxContainer.ALIGNMENT_CENTER
	var unlocked := MapGraph.UNLOCKED_CHAPTERS
	var cur_ci := clampi(GameState.chapter_index, 0, unlocked - 1)
	for i in range(5):
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(10, 10)
		var ds := StyleBoxFlat.new()
		ds.set_corner_radius_all(5)
		ds.bg_color = Color("e8c14a") if i == cur_ci else Color("2b2824")
		ds.border_color = Color("8a6c34") if i < unlocked else Color("5a544c")
		ds.set_border_width_all(1)
		dot.add_theme_stylebox_override("panel", ds)
		dots.add_child(dot)
	top.add_child(dots)
	var dot_gap := Control.new()
	dot_gap.custom_minimum_size = Vector2(20, 0)
	top.add_child(dot_gap)

	# v0.154 行囊按钮：地图 HUD 元素，非地图节点——只读查看牌组/背包/道具，不接入 DAG。
	var bag := Button.new()
	bag.name = "BagButton"
	bag.custom_minimum_size = Vector2(112, 40)
	var bag_tex: Texture2D = MapArt.node_texture("bag")
	if bag_tex != null:
		bag.icon = bag_tex
		bag.expand_icon = true
		bag.text = " 行囊"
	else:
		bag.text = "🎒 行囊"
	bag.add_theme_font_size_override("font_size", 15)
	bag.tooltip_text = "查看当前牌组、卡牌背包与消耗品道具（只读）"
	bag.pressed.connect(_open_bag)
	top.add_child(bag)

	var back := UIFactory.button("返回标题")
	back.name = "BackButton"
	back.custom_minimum_size = Vector2(130, 40)
	back.pressed.connect(_on_back)
	top.add_child(back)

func _build_map_area() -> void:
	_map_area = Control.new()
	_map_area.name = "MapArea"
	# 显式定位：顶栏 62px、底栏 70px。不用 offsets（PRESET_FULL_RECT 下 headless 会算出超大尺寸）
	_map_area.position = Vector2(0, 62)
	_map_area.size = Vector2(size.x, maxf(100.0, size.y - 132.0))
	add_child(_map_area)
	_world_w = size.x * WORLD_W_SCALE
	# 地图纸（自绘：羊皮纸 + 斑驳 + 松树 + 曲线虚线，跟随 _paper 展开动画）
	_paper = MapCanvas.new()
	_paper.name = "Paper"
	_paper.host = self
	_paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_area.add_child(_paper)
	# 金光横扫层：斜向渐变色带，展开动画时从右扫到左。
	_sheen = ColorRect.new()
	_sheen.name = "Sheen"
	_sheen.color = Color(1, 0.93, 0.72, 0.18)
	_sheen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheen.modulate.a = 0.0
	_map_area.add_child(_sheen)
	# v0.147 真换本：四角暗角（vignette）——原作整页暖光照亮、四角沉入黑色的关键氛围。
	# 自绘径向渐暗叠在 3D 舞台之上（_map_area 在 3D 之上，MOUSE_FILTER_IGNORE 不挡点击）。
	var vig := VignetteLayer.new()
	vig.name = "Vignette"
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_area.add_child(vig)

## v0.147：径向暗角——中心透明、四角浓黑，模拟原作暖烛光"中心亮边缘暗"。
## 用多层矩形环逐层加深近似径向渐变，无需 shader，Web/headless 一致。
class VignetteLayer extends Control:
	func _draw() -> void:
		var s := size
		if s.x < 1.0 or s.y < 1.0:
			return
		# 从四边向内叠窄带：越贴边越黑，中心大面积留亮（原作暖烛光中心亮、四角沉黑）。
		# 四角会被横竖两带叠加 → 自然比四边中点更黑，正是 vignette 的形状。
		var band := minf(s.x, s.y) * 0.34
		var layers := 9
		for i in range(layers):
			var t := float(i + 1) / float(layers)     # 0.11 .. 1.0
			var d := band * (1.0 - t) + 6.0           # t 大→贴边窄带；t 小→深入宽带
			var a := 0.055 * t * t + 0.008            # 越贴边越黑
			var col := Color("0b0704", a)
			draw_rect(Rect2(0, 0, s.x, d), col, true)
			draw_rect(Rect2(0, s.y - d, s.x, d), col, true)
			draw_rect(Rect2(0, 0, d, s.y), col, true)
			draw_rect(Rect2(s.x - d, 0, d, s.y), col, true)

## 地图纸自绘层：程序化羊皮纸 + 松树散布 + 贝塞尔虚线路径。
## 通过 host 反查 MapScreen 的布局与章节主题，保持与节点按钮坐标一致。
class MapCanvas extends Control:
	var host: Node = null
	func _draw() -> void:
		if host == null:
			return
		var chapter: Dictionary = host.get("_chapter")
		if chapter.is_empty():
			return
		var theme := String(chapter.get("theme", "plague"))
		var paper := MapArt.paper_color(theme)
		var leaf := MapArt.leaf_color(theme)
		var cam_x: float = float(host.get("_cam_x"))
		var world_w: float = float(host.get("_world_w"))
		# v0.150 横向长卷：一张长羊皮纸铺满 world_w，镜头只露出其中一段（x 从 -cam_x 起）。
		var parch: Texture2D = TF.parchment(512, 512, 23)
		var paper_alpha := 0.42 if host.get("_stage3d") != null else 1.0
		paper.a = paper_alpha
		draw_texture_rect(parch, Rect2(-cam_x, 0, world_w, size.y), false, paper)
		# 纸卷两端木色竖线（长卷左右边界，随镜头移动）
		draw_rect(Rect2(-cam_x + 6, 10, 3, size.y - 20), Color(MapArt.PAPER_EDGE, 0.6), true)
		draw_rect(Rect2(-cam_x + world_w - 9, 10, 3, size.y - 20), Color(MapArt.PAPER_EDGE, 0.6), true)
		# 松树散布（映射整张长卷；t[0]/t[1] 是 0-100）
		var sx := world_w / MAP_W
		var sy := size.y / MAP_H
		# v0.150 原创路线图：松树退为边缘点缀（14 棵），让六色节点路线成为绝对主体。
		for t in MapArt.tree_positions(14):
			var p := Vector2(float(t[0]) / 100.0 * world_w - cam_x, float(t[1]) / 100.0 * MAP_H * sy)
			var sc := float(t[2]) * minf(sx, sy) * 1.05
			MapArt.draw_pine(self, p, sc, leaf)
		# 曲线虚线路径（贝塞尔）——与节点按钮共用 _place→world→减镜头的映射，保证对齐
		var layout: Array = chapter.get("layout", [])
		for entry in layout:
			var from := Vector2(float(entry[2]) / 100.0 * MAP_W, float(entry[3]) / 100.0 * MAP_H)
			var a := Vector2(from.x * sx - cam_x, from.y * sy)
			for nid in entry[4]:
				var to: Vector2 = host.call("_place", String(nid))
				var b := Vector2(to.x * sx - cam_x, to.y * sy)
				var ctrl_map := MapArt.path_control(from, to)
				var ctrl := Vector2(ctrl_map.x * sx - cam_x, ctrl_map.y * sy)
				MapArt.draw_dashed_curve(self, a, ctrl, b, Color("6a5a3a", 0.85))
		# v0.142 T1 图例改由独立 LegendBar（根节点 HUD）绘制——3D 模式隐藏 _paper，
		# 图例若画在纸里会一起消失（v0.142 实测：图例永远不显示）。

## v0.142 T1 修复·独立图例条：挂在 MapScreen 根节点，不随 3D 模式隐藏的 _paper 消失。
## 桌面上的"牌局说明卡"——把颜色词汇直接摆出来，不逼玩家猜图标。
class LegendBar extends Control:
	## v0.150 原创六色对照表：右下角羊皮纸卡，六行「色底圆 + 图标小样 + 中文名」。
	## 一眼认色=认类型；认不出看这张卡。数据来自 MapGraph.legend_2d()。
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var font: Font = ThemeDB.fallback_font
		var fsz := 13.0
		var lh := 25.0
		var icon_r := 10.0
		var pad := 10.0
		var label_gap := icon_r * 2.0 + 8.0
		var rows: Array = MapGraph.legend_2d()
		var max_tw := 0.0
		for row in rows:
			max_tw = maxf(max_tw, font.get_string_size(String(row.get("label", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, int(fsz)).x)
		var w := pad * 2.0 + label_gap + max_tw
		var credit_lh := 15.0
		var h := pad * 2.0 + lh * float(rows.size()) + credit_lh
		var x0 := size.x - w - 12.0
		var y0 := size.y - 52.0 - h - 10.0
		draw_rect(Rect2(x0, y0, w, h), Color("d8c79c", 0.92), true)
		draw_rect(Rect2(x0, y0, w, h), Color("6b4520", 0.85), false, 1.5)
		draw_rect(Rect2(x0 + 3, y0 + 3, w - 6, h - 6), Color("8a6c34", 0.35), false, 1.0)
		var cy := y0 + pad + lh * 0.5
		for row in rows:
			var c := Vector2(x0 + pad + icon_r, cy)
			# v0.151：对照表也用公共领域素材图标（无色底）
			var ico := String(row.get("key", "unknown"))
			if ico == "event": ico = "unknown"
			var tex: Texture2D = MapArt.node_texture(ico)
			if tex != null:
				var ts := 20.0
				draw_texture_rect(tex, Rect2(c - Vector2(ts, ts) * 0.5, Vector2(ts, ts)), false, Color(1, 1, 1, 0.92))
			else:
				MapArt.draw_node_icon(self, c, icon_r * 0.8, ico, false)
			draw_string(font, Vector2(x0 + pad + label_gap, cy + fsz * 0.35), String(row.get("label", "")),
				HORIZONTAL_ALIGNMENT_LEFT, -1, int(fsz), Color("3a2a16"))
			cy += lh
		# CC BY 3.0 署名（素材授权要求）
		var credit_font_sz := 8.0
		draw_string(font, Vector2(x0 + pad, cy + 2.0), "图标: Lorc / game-icons.net (CC BY 3.0)",
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(credit_font_sz), Color("6b5334", 0.8))

func _build_status() -> void:
	_status = Label.new()
	_status.name = "Status"
	_status.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_status.offset_top = -52
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 16)
	_status.add_theme_color_override("font_color", UIFactory.C_TEXT)
	add_child(_status)
	_hud_nodes.append(_status)
	# v0.148：节点改成纯墨符号后，右下角挂一张小"说明卡"（墨符号+名称），
	# 像摊在桌角的牌局说明，帮助辨认符号——不是 StS 式顶部语义色图例条。
	var legend_bar := LegendBar.new()
	legend_bar.name = "LegendBar"
	legend_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(legend_bar)

func _build_map() -> void:
	var logger := get_node_or_null("/root/Logger")
	# v0.137：喂入全部已解锁章节，使 can_advance/advance_chapter 与真实章节数一致；
	# 地图节点仍只画当前 _chapter（_reset_to_chapter(0) 对应第一章，读档后 restore 覆盖）。
	_map = MapGraph.new(_chapters, logger)
	# 路径先画（下层），节点在上层。
	_draw_paths(_chapter.get("layout", []))
	for entry in _chapter.get("layout", []):
		var id := String(entry[0])
		var btn := NodeIconButton.new()
		btn.name = "Node_" + id
		btn.set_meta("node_id", id)
		btn.pivot_offset = Vector2(30, 30)  # nodePop 以中心缩放（v0.148 节点符号放大到 60px）
		btn.pressed.connect(_on_node.bind(id))
		_map_area.add_child(btn)
		_node_buttons[id] = btn
	# 当前位置棋子（纯 2D 立体小兵自绘）
	_piece = PawnControl.new()
	_piece.name = "Piece"
	_piece.pivot_offset = Vector2(0, 20)
	_piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_area.add_child(_piece)

## 用中文单字做木刻节点图标——字体子集不含 ♟/✕/☠ 等符号会显示豆腐块。
func _node_glyph(node_type: String) -> String:
	match node_type:
		"start": return "起"
		"battle": return "战"
		"elite": return "精"
		"campfire": return "火"
		"steam_room": return "汽"
		"lightning": return "雷"
		"magic_circle": return "阵"
		"merchant": return "商"
		"event": return "？"
		"plague": return "疫"
		"death": return "亡"
		"famine": return "饥"
		"war": return "兵"
		"final_boss": return "暮"
		_: return "？"

func _place(id: String) -> Vector2:
	for entry in _chapter.get("layout", []):
		if String(entry[0]) == id:
			return Vector2(float(entry[2]) / 100.0 * MAP_W, float(entry[3]) / 100.0 * MAP_H)
	return Vector2.ZERO

func _map_to_local(p: Vector2) -> Vector2:
	var area := _map_area.size
	# v0.150：纯 2D 长卷用 world_w - 镜头；3D 回退保持旧的一屏映射（与 3D 实体对齐）。
	if _stage3d != null:
		return Vector2(p.x / MAP_W * area.x, p.y / MAP_H * area.y)
	return Vector2(p.x / MAP_W * _world_w - _cam_x, p.y / MAP_H * area.y)

## 把镜头平移到让指定逻辑 x 落在视口的目标比例处（0=左缘 1=右缘），并夹在世界范围内。
func _pan_camera_to(world_x: float, anchor: float = 0.38) -> void:
	var view_w: float = _map_area.size.x
	_cam_x = clampf(world_x - view_w * anchor, 0.0, maxf(0.0, _world_w - view_w))

func _draw_paths(layout: Array) -> void:
	# 所有短划装进一个容器，展开时整体淡入（避免数百条各跑一个 Tween）。
	var paths_root := Control.new()
	paths_root.name = "PathsRoot"
	paths_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	paths_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_area.add_child(paths_root)
	_paths.append(paths_root)
	for entry in layout:
		var from := _map_to_local(_place(String(entry[0])))
		for nid in entry[4]:
			_make_dashed(from, _map_to_local(_place(String(nid))), paths_root)

## Godot 4.x Line2D 无内建虚线；每条短划用一个独立 Line2D。
func _make_dashed(from: Vector2, to: Vector2, host: Control = null) -> void:
	var dir := to - from
	var total := dir.length()
	if total <= 0:
		return
	var unit := dir / total
	var step := 12.0
	var seg := 6.0
	var t := 0.0
	while t < total:
		var line := Line2D.new()
		line.width = 2.0
		line.default_color = Color("8a6c34")
		line.add_point(from + unit * t)
		line.add_point(from + unit * mini(t + seg, total))
		if host != null:
			host.add_child(line)
		else:
			_map_area.add_child(line)
		t += step

func _refresh() -> void:
	var cur := _map.current()
	# v0.150 镜头跟随：纯 2D 长卷下，把当前节点放到视口 38% 处；3D 回退不动镜头。
	if _stage3d == null:
		var cur_world_x: float = _place(_map.current_id).x / MAP_W * _world_w
		_pan_camera_to(cur_world_x, 0.38)
	# v0.142 T5：部分揭示的三态照明——前路两层 dim(半亮轮廓)。
	# 2D 按钮交互态不变（dim 仍属 locked 不可点），只给 3D 实体传视觉态。
	var dim_ids: Dictionary = {}
	if _stage3d != null:
		for d in _map.revealed_sets().get("dim", []):
			dim_ids[String(d)] = true
	for id in _node_buttons.keys():
		var btn: NodeIconButton = _node_buttons[id]
		var node: Dictionary = _map._node(id)
		var local := _map_to_local(_place(id))
		btn.size = Vector2(60, 60)   # v0.148：2D 墨符号放大，便于辨认
		btn.position = local - btn.size * 0.5
		btn.icon_type = String(node.get("type", ""))
		btn.color_key = MapGraph.color_key(String(node.get("type", "")))
		btn.color_hex = MapGraph.palette_color(String(node.get("type", "")))
		btn.is_boss = String(node.get("type", "")) in ["plague", "death", "famine", "war", "final_boss"]
		btn.label_text = String(node.get("label", ""))
		btn.tooltip_text = btn.label_text
		if id == _map.current_id:
			btn.state = "current"
		elif _map.is_reachable(id):
			btn.state = "reachable"
		elif _map.visited.has(id):
			btn.state = "visited"
		else:
			btn.state = "locked"
		btn.disabled = (id != _map.current_id and not _map.is_reachable(id))
		# v0.148 原作化：节点恒为 2D 墨符号画在纸面上（3D 舞台只保留纸/树墙/墨线/棋子）。
		btn.flat3d = false
		btn.queue_redraw()
		# v0.141：3D 实体同步状态（可达金环/当前抬升/锁定压暗）
		# v0.142 T5：locked 且在前路两层 → 传 dim（半亮轮廓），其余照常。
		if _stage3d != null:
			var visual_state := btn.state
			if visual_state == "locked" and dim_ids.has(id):
				visual_state = "dim"
			_stage3d.call("set_node_state", id, visual_state)
	# 棋子落在当前节点上方（小兵自绘锚点在底部中心）
	if _piece != null:
		var pl := _map_to_local(_place(_map.current_id))
		_piece.size = Vector2(80, 90)
		_piece.position = pl - Vector2(40, 60)
		if _stage3d != null:
			_piece.visible = false
	_sync_pawn3d()
	# 状态栏
	var label := String(cur.get("label", "起点"))
	var node_type := String(cur.get("type", "start"))
	var deck_n := GameState.card_count()
	var bag_n := GameState.deck_editor.collection.size() if GameState.deck_editor != null else 0
	_status.text = "当前：%s（%s） · 可达 %d · 牌组 %d · 背包 %d" % [
		label, node_type, _map.reachable().size(), deck_n, bag_n]
	# v0.142 T5：lock-key 支线进度常驻提示（拿到毛皮后提示去找毛皮商人）
	if GameState.fur_tokens() > 0:
		_status.text += " · 【古旧毛皮×%d】寻毛皮商人兑换" % GameState.fur_tokens()
	# v0.88：天气名牌随本图天气同步（_build_top 时尚未摇天气，故在此刷新）
	if _weather_label != null:
		var wname := String(GameState.map_weather.get("name", ""))
		_weather_label.text = "天气 · %s" % (wname if not wname.is_empty() else "待定")
		_weather_label.tooltip_text = String(GameState.map_weather.get("desc", ""))

## 进入地图的 2.5D 展开动画（照 JS UNFOLD_RECIPE 时序，总约1.6s）。
## 展开期间禁用节点点击，播完恢复可达性；reduced-motion 由 FXDirector 内部降级。
func _play_unfold() -> void:
	var fx := get_node_or_null("/root/FXDirector")
	if fx == null:
		return
	_unfolding = true
	for id in _node_buttons.keys():
		(_node_buttons[id] as Button).disabled = true
	var node_list: Array = []
	for id in _node_buttons.keys():
		node_list.append(_node_buttons[id])
	fx.call("unfold_map", {
		"paper": _paper,
		"sheen": _sheen,
		"routes": _paths,
		"nodes": node_list,
		"piece": _piece,
		"hud": _hud_nodes,
	}, {"on_done": _on_unfold_done})

func _on_unfold_done() -> void:
	_unfolding = false
	_sheen.modulate.a = 0.0
	# 兜底：确保棋子/纸/节点动画结束后完全可见（某些平台 tween 帧驱动不稳）
	if _paper != null:
		_paper.modulate.a = 1.0
		_paper.scale = Vector2.ONE
	if _piece != null:
		_piece.modulate.a = 1.0
		_piece.scale = Vector2.ONE
	_refresh()
	# v0.142 T2 灯串入场：3D 模式下按层从起点逐层点亮节点（画卷展开后的仪式感）
	if _stage3d != null and not _node_layers.is_empty():
		var max_layer := 0
		for v in _node_layers.values():
			max_layer = maxi(max_layer, int(v))
		var reveal_layers := {}
		for id in _node_layers.keys():
			reveal_layers[id] = max_layer - int(_node_layers[id])   # 起点层先亮
		_stage3d.call("reveal_by_layers", reveal_layers, max_layer + 1, 0.09, 0.22)

## 点节点：先让棋子沿路走过去，走到才真正进入节点（触发战斗/事件）。
## 行走期间锁输入；途中不可点其它节点，避免重复触发。
func _on_node(id: String) -> void:
	if _unfolding or _walking:
		return
	if id == _map.current_id or not _map.is_reachable(id):
		return
	_walk_to(id)

## 镜头移动后，把所有节点按钮重新定位到「世界坐标 - 当前镜头」处（棋子行走时逐帧调用）。
func _reposition_nodes_for_camera() -> void:
	for nid in _node_buttons.keys():
		var btn: NodeIconButton = _node_buttons[nid]
		var local := _map_to_local(_place(nid))
		btn.position = local - btn.size * 0.5
	if _paper != null:
		_paper.queue_redraw()

## 棋子从当前节点走到目标节点（纯 2D 位移 + 轻微抬升弹跳，无 3D）。
## 沿路径直线插值；到位后恢复呼吸、锚定位置，再回调 _enter_node 进入节点。
func _walk_to(id: String) -> void:
	if _piece == null:
		_enter_node(id)
		return
	_walking = true
	var fx := get_node_or_null("/root/FXDirector")
	if fx != null:
		fx.call("set_loop", _piece, "pawnBreathe", false)
	# 锁定全部节点点击
	for nid in _node_buttons.keys():
		(_node_buttons[nid] as Button).disabled = true
	var sx: float = _world_w / MAP_W
	var sy: float = _map_area.size.y / MAP_H
	# 起点/终点/控制点都用「世界坐标」（不减镜头），镜头在 tween 里独立插值。
	var from_logic := _place(_map.current_id)
	var to_logic := _place(id)
	var from_world := Vector2(from_logic.x * sx, from_logic.y * sy)
	var to_world := Vector2(to_logic.x * sx, to_logic.y * sy)
	var ctrl_logic := MapArt.path_control(from_logic, to_logic)
	var ctrl_world := Vector2(ctrl_logic.x * sx, ctrl_logic.y * sy)
	var dist := from_world.distance_to(to_world)
	var dur := clampf(dist / 560.0, 0.30, 0.95)
	var arc := minf(18.0, dist * 0.06)
	# 镜头起止：起点停在 38%，目标也平移到 38%（若目标已在屏内则不动）。
	var cam_start: float = _cam_x
	var target_cam: float = clampf(to_world.x - _map_area.size.x * 0.38,
		0.0, maxf(0.0, _world_w - _map_area.size.x))
	var is_2d: bool = (_stage3d == null)
	# 3D 棋子起点/终点/控制点（沿 3D 纸面的同一条贝塞尔走）
	var w_start: Vector3 = Vector3.ZERO
	var w_end: Vector3 = Vector3.ZERO
	var w_ctrl: Vector3 = Vector3.ZERO
	if not is_2d:
		w_start = _screen_to_map_world(Vector2(from_world.x - cam_start + 40, from_world.y + 60 + 62))
		w_end = _screen_to_map_world(Vector2(to_world.x - target_cam + 40, to_world.y + 60 + 62))
		w_ctrl = _screen_to_map_world(Vector2(ctrl_world.x - (cam_start + target_cam) * 0.5 + 40, ctrl_world.y + 62))
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# 世界贝塞尔位移（减当前镜头得到屏幕位置）+ 抛物线抬升；镜头与节点同步平移。
	tw.tween_method(func(t: float):
		var anchor := MapArt.bezier(from_world, ctrl_world, to_world, t)
		if is_2d:
			_cam_x = lerpf(cam_start, target_cam, t)
			var p := anchor - Vector2(_cam_x, 0.0) - Vector2(40, 60)
			p.y -= sin(t * PI) * arc
			_piece.position = p
			_reposition_nodes_for_camera()
		else:
			var u := 1.0 - t
			var w: Vector3 = u * u * w_start + 2.0 * u * t * w_ctrl + t * t * w_end
			w.y = 0.02 + sin(t * PI) * arc * 0.012
			_stage3d.call("move_pawn", w)
	, 0.0, 1.0, dur)
	tw.finished.connect(func():
		if is_2d:
			_cam_x = target_cam
			_piece.position = to_world - Vector2(_cam_x, 0.0) - Vector2(40, 60)
			_reposition_nodes_for_camera()
		if _stage3d != null:
			_stage3d.call("move_pawn", w_end)
		if fx != null:
			fx.call("set_loop", _piece, "pawnBreathe", true)
		_walking = false
		_enter_node(id)
	)

## 真正进入节点（棋子到位后才调用）：改地图状态、写档、打开战斗/节点层。
func _enter_node(id: String) -> void:
	if not _map.enter(id):
		_refresh()
		return
	_refresh()
	_save_progress(id)
	var node := _map.current()
	var kind := String(node.get("kind", "event"))
	var node_type := String(node.get("type", ""))
	var label := String(node.get("label", ""))
	# v0.142 T5 lock-and-key：走到凭证节点得毛皮，走到毛皮商人节点消费换强卡。
	var token := String(node.get("token", ""))
	if token == "grant_fur" and GameState.fur_tokens() == 0:
		GameState.add_fur_token(1)
		_toast("拾得【古旧毛皮】——某处商人会认它。")
	elif token == "shop_fur" and GameState.fur_tokens() > 0:
		if GameState.spend_fur_token():
			_grant_fur_reward()
			_toast("用【古旧毛皮】换到一张稀有卡！")
	match kind:
		"boss", "final":
			_open_battle(node_type, label, true)
		"battle":
			_open_battle(node_type, label, false)
		"node", "event":
			_open_node_screen(node_type, label)
		_:
			pass

## 打开战斗覆盖层（地图内，免跨场景传参）。胜利/失败回调后回地图。
## boss=瘟疫骑士即第 1 章结算；普通战斗胜利回地图并刷新写档。
func _open_battle(node_type: String, label: String, is_boss: bool) -> void:
	var packed: PackedScene = load("res://scenes/BattleScreen.tscn")
	if packed == null:
		_toast("战斗场景加载失败")
		return
	var scr := packed.instantiate() as Control
	if scr == null:
		return
	add_child(scr)
	# 构建战斗：玩家牌组作抽牌堆，基础造物池作敌方牌堆
	var player_deck: Array = []
	if GameState.deck_editor != null:
		var cards: Array = GameState.deck_editor.deck.cards
		for i in range(cards.size()):
			var ci: CardInstance = cards[i]
			# v0.110：传归一化条目（携带定制攻/血/印记 + uid），死亡牌定制数值才真正进战斗，
			# 战后凭 uid 把永久损伤写回真源。uid = 牌组索引 "d<i>"。
			player_deck.append(DeathCardWear.battle_entry(ci, "d%d" % i))
	var enemy_deck := _enemy_deck_for(node_type, is_boss)
	# v0.137：Boss 来自当前章节（第一章瘟疫骑士 / 第二章死亡骑士），不再硬编码 plague。
	var boss_id := String(_chapter.get("boss", "plague")) if is_boss else ""
	# v0.129 虚妄蜡烛：首领战开场清空耐久（设计文档 8.11）。
	if is_boss:
		GameState.clear_illusion_for_boss()
	# v0.71 黄昏的赌局：战斗内加注效果（叠加在难度三档之上）。
	var initial_scale := int(GameState.effect("initial_scale", 0))
	# v0.109：战斗内蜡烛显示＝本局当前剩余（原作蜡烛是跨战斗的命，非每场满血）
	var candles := GameState.current_candles()
	var hand_size := int(GameState.effect("hand_size", 5))
	var start_bone := int(GameState.effect("start_bone", 0))
	var energy_cap_delta := int(GameState.effect("energy_cap_delta", 0))
	var second_card_tax := int(GameState.effect("second_card_tax", 0))
	var final_mirror := int(GameState.effect("final_mirror", 0))
	var opts := {
		"main_deck": player_deck, "enemy_deck": enemy_deck,
		# v0.88 地图级天气：普通战与首领战走同一入口，共用本图天气（不再每场随机）。
		"weather": GameState.map_weather.duplicate(true), "difficulty": GameState.difficulty,
		"hammer_enabled": true, "boss": boss_id,  # v0.70 用户拍板：锤子全章节可用
		"scale": initial_scale, "player_candles": candles,
		"hand_target": maxi(1, hand_size), "start_bone": start_bone,
		"energy_cap_delta": energy_cap_delta,
		# v0.129 加注：二缄（第二张能量牌费用+1）+ 终局加注（首领战镜像）。
		"second_card_tax": second_card_tax, "final_mirror": final_mirror,
		# v0.124 消耗品：从本局持久背包装配（锤子仍走 hammer_enabled，常驻）。
		"item_ids": GameState.item_ids(),
	}
	var b := Battle.new(opts)
	b.setup_first_turn()
	# v0.89：地形卡横躺入场——原作第一章自然地形(树)/首领机制(树墩、金块)。
	_place_battle_terrain(b, is_boss)
	# v0.134 注：献祭入门引导只服务教学战（玩家删档后「继续」进入的必输战）。
	# 新游戏是通关教学战才解锁的，走到这里的玩家必然已在教学战献祭过，
	# 故主链战斗绝不预置祭品、绝不叠加引导——保持原有数值与流程不变。
	scr.call("setup", b)
	if scr.has_signal("battle_over"):
		scr.connect("battle_over", func(result: String): _on_battle_done(scr, result, is_boss))

## v0.89 地形卡入场：原作第一章树/树墩/金块是横躺占格的中立障碍。
## 普通战：约 40% 概率在敌方一个空格横躺大树；Boss 战：固定横躺树墩（呼应猎人地形）。
## 都放敌方侧空格，避免挡玩家出牌（保持难度可控）；仅当该格为空才放。
func _place_battle_terrain(b: Battle, is_boss: bool) -> void:
	var terrain_id := ""
	if is_boss:
		terrain_id = "terrain_stump"
	elif randi() % 10 < 4:
		terrain_id = "terrain_fir"
	if terrain_id.is_empty():
		return
	# 找一个空的敌方格（优先 1、2 号中间格）
	for lane in [1, 2, 0, 3]:
		if b.enemy_lanes[lane] == null:
			if b.place_terrain(terrain_id, "enemy", lane):
				return

func _enemy_deck_for(node_type: String, is_boss: bool) -> Array:
	# 敌方基础造物池（照搬 JS buildMainDeck 的普通造物，首领牌不入池）。
	var pool := ["rat", "wolf", "viper", "skunk", "moth", "stag", "boar"]
	if is_boss:
		# 首领战：四骑士护驾，稍强；v0.90 加入捕兽夹（原作捕兽人 Boss 的陷阱）
		pool = ["wolf", "stag", "boar", "raven", "golem", "leaping_trap"]
	# v0.71 黄昏的赌局「全签战」：普通战斗也用首领级敌方卡池（不动敌人数值，只换卡池）。
	if not is_boss and int(GameState.effect("enemy_pool_tier", 0)) > 0:
		pool = ["wolf", "stag", "boar", "raven", "golem"]
	var out: Array = []
	for i in range(12):
		out.append(pool[i % pool.size()])
	return out

func _on_battle_done(scr: Control, result: String, is_boss: bool) -> void:
	# v0.110 死亡牌永久损伤棘轮：先取战斗账本，写回牌组真源（存活/化虚无），再写档。
	# 必须在 scr 释放前读取——battle 随 BattleScreen 一起销毁。
	if is_instance_valid(scr):
		var b: Battle = scr.get("battle") as Battle
		if b != null:
			# v0.124 消耗品：本场用掉的物件道具从持久背包永久移除（用一次就没了）。
			var spent: Array = b.call("consumed_items")
			if not spent.is_empty():
				var removed: Array = GameState.consume_items(spent)
				for iid in removed:
					_log_map("消耗品用尽：%s 从背包永久移除" % ItemCatalog.display_name(String(iid)))
			# v0.127 胜利把本场溢出伤害结晶为筹码入账（失败 earned_chips() 返回 0）。
			var chips: int = int(b.call("earned_chips"))
			if chips > 0:
				var total := GameState.add_chips(chips)
				_log_map("溢出伤害 %d 结晶为筹码，本局共 %d 枚" % [chips, total])
			var report: Dictionary = b.call("deathcard_wear_report")
			if not report.is_empty() and GameState.deck_editor != null:
				var wr: Dictionary = DeathCardWear.apply_report(GameState.deck_editor.deck.cards, report)
				for d in wr.get("damaged", []):
					_log_map("死亡牌永久损伤：%s → 血%d 攻%d" % [
						String((d as Dictionary).get("name", "")),
						int((d as Dictionary).get("hp", 0)), int((d as Dictionary).get("atk", 0))])
				for v in wr.get("voided", []):
					_log_map("死亡牌血尽化虚无，永久移出牌组：%s" % String((v as Dictionary).get("name", "")))
	await get_tree().create_timer(1.4).timeout
	if is_instance_valid(scr):
		scr.queue_free()
	# v0.121：战斗 overlay 关闭，氛围回地图（死亡仪式随后会自行切到 ritual 覆盖）。
	var amb := get_node_or_null("/root/AmbienceDirector")
	if amb != null and amb.has_method("play_ambience"):
		amb.call("play_ambience", "map", 0.9)
	if result == "win":
		if is_boss:
			_on_boss_cleared()
		else:
			_refresh()
			_save_progress(_map.current_id)
			_toast("战斗胜利！")
		return
	# ---- v0.109 战败：原作规则＝熄一烛，全烛熄灭才是本局 game over ----
	# v0.129 虚妄蜡烛：有耐久时先由它挡下一次熄烛（本次判负但真烛不灭）。
	var illusion_before := GameState.illusion_candles
	var left := GameState.lose_candle()
	_save_progress(_map.current_id)
	if left > 0:
		# 单场战败只熄烛，回地图可重挑战——绝不播铭刻仪式（铁律，见设计档案 §3）
		_refresh()
		if illusion_before > 0 and GameState.illusion_candles < illusion_before:
			_toast("虚妄蜡烛替你挡下一灭——真烛未熄（虚妄余 %d）" % GameState.illusion_candles)
		else:
			_toast("战败——熄灭一烛，剩余 %d 支，可重新挑战" % left)
		return
	# 全烛熄灭 → 本局终结 → 死亡铭刻仪式（每局最多一次）
	_start_death_ritual()

## v0.109 本局 game over：挂死亡牌四段仪式（光/闭眼/一声火/成卡）。
## 候选取自本局牌组；forged 后死亡卡存入永久墓园（不塞当前局牌组），回主菜单。
## 教学战失败已有独立路径（TutorialBattleScreen），这里只处理新游戏。
func _start_death_ritual() -> void:
	var ritual_script: GDScript = load("res://scenes/DeathCardRitual.gd") as GDScript
	if ritual_script == null:
		_to_menu_after_gameover()
		return
	var ritual: Control = ritual_script.new() as Control
	ritual.name = "DeathRitualOverlay"
	add_child(ritual)
	ritual.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 候选池：本局牌组（死亡卡锻造规则，排除死亡卡/会说话的卡由 Forge 处理）
	var pool: Array = []
	if GameState.deck_editor != null:
		for c in GameState.deck_editor.deck.cards:
			pool.append(c)
	var pname := GameState.player_name if not String(GameState.player_name).is_empty() else "无名氏"
	ritual.call("setup", pool, pname)
	if ritual.has_signal("forged"):
		ritual.connect("forged", func(card, _name):
			_on_gameover_forged(card))

func _on_gameover_forged(card: CardInstance) -> void:
	if card != null:
		var garden := get_node_or_null("/root/GardenOfDead")
		if garden != null:
			garden.call("add", card, "newgame")
	_to_menu_after_gameover()

func _to_menu_after_gameover() -> void:
	# 本局已终结：清空局面回主菜单；墓园独立持久，不受 reset_run 影响。
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.finished.connect(func():
		GameState.return_to_menu()
		SceneRouter.replace("start")
	)

## 打开非战斗节点交互层（地图内覆盖，结算完刷新牌组/背包并写档）。
func _open_node_screen(node_type: String, label: String) -> void:
	var packed: PackedScene = load("res://scenes/NodeScreen.tscn")
	if packed == null:
		return
	var layer := packed.instantiate() as Control
	if layer == null:
		return
	layer.call("setup", node_type, label)
	if layer.has_signal("node_finished"):
		layer.connect("node_finished", _on_node_screen_done)
	add_child(layer)

func _on_node_screen_done() -> void:
	_refresh()
	_save_progress(_map.current_id)

func _on_boss_cleared() -> void:
	# v0.137：章末骑士击败——公共结算（蜡烛/解锁/赌局/日志），再按是否还有下一章分流。
	GameState.restore_illusion()   # v0.129 打赢首领后虚妄蜡烛回满
	MetaStore.unlock_new_game()
	# v0.71 黄昏的赌局：本局筹码达标则升级并解锁新条款/日志（跟随通关）。
	var wager_level_up := false
	if GameState.wager.meets_target():
		wager_level_up = MetaStore.advance_wager_level()
	var ci := _map.chapter_index
	var boss_name := String(BossCatalog.by_id(String(_chapter.get("boss", ""))).get("name", "章末骑士"))
	var l := get_node_or_null("/root/Logger")
	if l != null:
		l.call("write", "info", "map", "第%d章通关：击败%s，赌局筹码 %d/%d，升级=%s" % [
			ci + 1, boss_name, GameState.wager.total_cost(), GameState.wager.target(), str(wager_level_up)])
	EventBus.chapter_completed.emit(ci)
	# 还有已解锁的下一章 → 章节过场；末章 → 最终通关结算。
	if GameState.can_advance():
		_show_chapter_transition(ci + 1, wager_level_up)
	else:
		_show_clear(wager_level_up)

## v0.137 章节过场：展示本章战果 + 「进入下一章」按钮，点击后重建地图翻页。
func _show_chapter_transition(next_ci: int, wager_level_up: bool) -> void:
	_clear_overlay = Control.new()
	_clear_overlay.name = "ClearOverlay"
	_clear_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_clear_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_clear_overlay)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.04, 0.03, 0.9)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_clear_overlay.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_clear_overlay.add_child(center)
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 16)
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)
	var boss_name := String(BossCatalog.by_id(String(_chapter.get("boss", ""))).get("name", "章末骑士"))
	panel.add_child(UIFactory.title("第 %d 章 · %s" % [_map.chapter_index + 1,
		String(_chapter.get("name", "")).split("·")[-1].strip_edges()], 30))
	panel.add_child(UIFactory.body_text("%s倒下了。雾还没散，路却已经指向更深处。" % boss_name, true))
	var next_ch: Dictionary = _chapters[next_ci]
	panel.add_child(UIFactory.body_text("下一章：%s —— %s" % [
		String(next_ch.get("name", "")), String(next_ch.get("subtitle", ""))], true))
	if wager_level_up:
		panel.add_child(UIFactory.body_text("赌局筹码达标 · 等级提升至 Lv%d。" % MetaStore.get_wager_level(), true))
	var go := UIFactory.button("进入下一章 →")
	go.name = "NextChapterButton"
	go.pressed.connect(_flip_to_next_chapter.bind(next_ci))
	panel.add_child(go)
	var stay := UIFactory.button("返回主界面")
	stay.pressed.connect(_on_clear_back)
	panel.add_child(stay)

## v0.137 翻页：同步全局章节索引 + 重摇新图天气 + 重建地图场景。
func _flip_to_next_chapter(next_ci: int) -> void:
	if not GameState.enter_chapter(next_ci):
		return
	GameState.map_weather = {}   # 新章新图 → 重摇天气（_ready 会 roll）
	# v0.137：先写一份「下一章起点」存档——否则重建后的 _restore_progress 会读回旧章
	# boss 节点并把 chapter_index 覆盖回上一章，玩家翻页又被拉回去。
	var logger := get_node_or_null("/root/Logger")
	var fresh := MapGraph.new(_chapters, logger)
	if fresh.advance_chapter() and fresh.chapter_index == next_ci:
		_save_progress(String(fresh.current_id), fresh, true)  # v0.150 翻章封存新图
	SceneRouter.replace("map")

func _show_clear(wager_level_up: bool = false) -> void:
	_clear_overlay = Control.new()
	_clear_overlay.name = "ClearOverlay"
	_clear_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_clear_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_clear_overlay)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.04, 0.03, 0.92)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_clear_overlay.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_clear_overlay.add_child(center)
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 20)
	panel.custom_minimum_size = Vector2(520, 0)
	center.add_child(panel)
	var clear_name := String(_chapter.get("name", "第一章")).replace("第", "").strip_edges()
	panel.add_child(UIFactory.title("%s　通关" % clear_name, 30))
	var boss_name := String(BossCatalog.by_id(String(_chapter.get("boss", ""))).get("name", "章末骑士"))
	var flavor := "瘟疫骑士倒在腐水里。这一夜暂时安全了。" if _map.chapter_index == 0 \
		else "死亡骑士沉入枯枝。天，好像快亮了。"
	panel.add_child(UIFactory.body_text(flavor, true))
	var steps := _map.visited.size()
	panel.add_child(UIFactory.body_text("走过节点 %d · 击败首领 %s" % [steps, boss_name], true))
	if wager_level_up:
		panel.add_child(UIFactory.body_text(
			"赌局筹码达标（%d/%d）· 等级提升至 Lv%d，新条款已解锁。" % [
				GameState.wager.total_cost(), GameState.wager.target(), MetaStore.get_wager_level()], true))
	var back := UIFactory.button("返回主界面")
	back.name = "ClearBackButton"
	back.pressed.connect(_on_clear_back)
	panel.add_child(back)

func _on_clear_back() -> void:
	GameState.return_to_menu()
	SceneRouter.replace("start")

func _toast(msg: String) -> void:
	_status.text = msg

## v0.142 T5：lock-key 支线兑现——毛皮换一张稀有卡（渡鸦，原作语感"毛皮换飞鸟"）。
func _grant_fur_reward() -> void:
	if GameState.deck_editor == null or GameState.deck_editor.collection == null:
		return
	if not GameState.deck_editor.collection.can_add():
		return
	var CardInst := preload("res://core/CardInstance.gd")
	var card = CardInst.new("raven")
	GameState.deck_editor.collection.add(card)

# ---------- 存档 ----------
## v0.150 防 SL：布局生成前先取回存档里的局种子，杜绝「退出重进/杀进程重开」重摇地图。
## 只认 auto 档；new 档开局时 WagerScreen 已写好 seed，legacy 档无此字段则保持 0（回落历史布局）。
func _restore_run_seed_from_save() -> void:
	var save := get_node_or_null("/root/SaveStore")
	if save == null or not bool(save.call("has", "auto")):
		return
	var data: Dictionary = save.call("read", "auto")
	var st: Dictionary = data.get("state", {})
	if st.has("run_seed"):
		GameState.run_seed = maxi(0, int(st.get("run_seed", 0)))

func _save_progress(node_id: String, map_ref: MapGraph = null, seal: bool = false) -> void:
	# v0.137：翻页时用新建的下一章 MapGraph 写档（默认当前 _map）。
	var map_to_save: MapGraph = map_ref if map_ref != null else _map
	var save := get_node_or_null("/root/SaveStore")
	if save == null:
		return
	var loadout := GameState.deck_save_data()
	var state := {
		"run_mode": GameState.run_mode,
		"player_name": GameState.player_name,
		"difficulty": GameState.difficulty,
		"side_deck": GameState.side_deck,
		"chapter_index": map_to_save.chapter_index,
		"node_id": node_id,
		"run_seed": GameState.run_seed,  # v0.150 防 SL：局种子随档往返，布局按此复现
		"map": map_to_save.serialize(),
		"run_candles": GameState.current_candles(),  # v0.109 本局剩余蜡烛随档往返
		"illusion_candles": GameState.illusion_candles,  # v0.129 虚妄蜡烛耐久随档往返
		"map_weather": GameState.map_weather.duplicate(true),  # v0.88 读档沿用本图天气
		"run_items": GameState.items_save_data(),  # v0.124 消耗品背包随档往返
		"run_chips": GameState.chips(),  # v0.127 筹码随档往返
		"run_fur_tokens": GameState.fur_tokens(),  # v0.142 lock-key 毛皮凭证随档往返
		"deck": loadout.get("deck", []),
		"collection": loadout.get("collection", []),
	}
	var summary := {
		"player_name": GameState.player_name, "difficulty": GameState.difficulty,
		"chapter_index": map_to_save.chapter_index, "node_id": node_id,
		"card_count": GameState.card_count(),
	}
	# v0.150：翻章=新地图诞生，用 seal_new_map 连带刷新备份，旧图档不残留。
	if seal:
		save.call("seal_new_map", state, summary)
	else:
		save.call("write", "auto", state, summary)

func _restore_progress() -> void:
	var save := get_node_or_null("/root/SaveStore")
	if save == null or not bool(save.call("has", "auto")):
		return
	var data: Dictionary = save.call("read", "auto")
	var st: Dictionary = data.get("state", {})
	var map_data: Dictionary = st.get("map", {})
	if not map_data.is_empty():
		# v0.137：传全部已解锁章节，否则第二章存档（ci=1）会被 clamp 回第一章。
		_map.restore(map_data, _chapters)
		# 同步当前章节字典 + GameState，供 MapCanvas 主题/开战 boss/进度点正确取用。
		var ci := clampi(_map.chapter_index, 0, maxi(0, _chapters.size() - 1))
		_chapter = _chapters[ci]
		GameState.chapter_index = ci
	# v0.109 恢复本局剩余蜡烛（旧档无此字段时保持默认，不覆盖）
	if st.has("run_candles"):
		GameState.run_candles = maxi(0, int(st.get("run_candles", 2)))
	# v0.129 恢复虚妄蜡烛耐久（旧档无此字段保持默认 0）
	if st.has("illusion_candles"):
		GameState.illusion_candles = maxi(0, int(st.get("illusion_candles", 0)))
	# v0.88：恢复本图天气，读档不换天
	var weather_data: Variant = st.get("map_weather", null)
	if typeof(weather_data) == TYPE_DICTIONARY and not (weather_data as Dictionary).is_empty():
		GameState.map_weather = weather_data as Dictionary
	# v0.124 恢复消耗品背包（旧档无此字段则保持空）
	if st.has("run_items"):
		GameState.restore_items(st.get("run_items", []))
	# v0.127 恢复筹码（旧档无此字段则保持 begin_run 的 0）
	if st.has("run_chips"):
		GameState.run_chips = maxi(0, int(st.get("run_chips", 0)))
	# v0.142 恢复 lock-key 毛皮凭证（旧档无此字段保持 0）
	if st.has("run_fur_tokens"):
		GameState.run_fur_tokens = maxi(0, int(st.get("run_fur_tokens", 0)))
	# 用存档里可能的牌组覆盖（读档入口已恢复过一次，这里兜底一致）
	if st.has("deck") or st.has("collection"):
		GameState.deck_editor = DeckEditor.from_save({
			"deck": st.get("deck", []), "collection": st.get("collection", []),
		})

## v0.154 打开行囊：只读覆盖层，查看牌组/卡牌背包/消耗品，关闭后回到地图原状。
func _open_bag() -> void:
	if _bag_overlay != null and is_instance_valid(_bag_overlay):
		return
	var layer := BagOverlay.new()
	layer.name = "BagOverlay"
	_bag_overlay = layer
	layer.closed.connect(_on_bag_closed)
	add_child(layer)
	# 显式给覆盖层尺寸：纯代码 new 的 Control 在无 .tscn 锚点预设时可能拿到 0 尺寸，
	# 导致遮罩/面板塌缩只剩文字。这里以地图自身视口尺寸兜底，确保覆盖层铺满。
	layer.position = Vector2.ZERO
	layer.size = size
	layer.setup()

func _on_bag_closed() -> void:
	_bag_overlay = null

func _on_back() -> void:
	GameState.return_to_menu()
	SceneRouter.replace("start")

## 地图节点按钮：米色圆牌 + 木刻图标（替代中文单字），可达节点带脉冲光环。
## 保留 Button 的 pressed 语义与节点动画缩放，绘制全在 _draw 内。
class NodeIconButton extends Button:
	var icon_type: String = "event"
	var label_text: String = ""
	var color_key: String = "event"   # v0.150 六色语义键
	var color_hex: Color = Color("bdc3c7")
	var is_boss: bool = false
	var state: String = "locked"   # current / reachable / visited / locked
	var flat3d: bool = false
	var _pulse: float = 0.0

	func _ready() -> void:
		flat = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		set_process(true)

	func _process(delta: float) -> void:
		if state == "reachable" and not flat3d:
			_pulse += delta * 2.2
			queue_redraw()

	func _draw() -> void:
		var c := Rect2(Vector2.ZERO, size).get_center()
		var dim := (state == "locked" or state == "visited")
		# v0.151 公共领域素材：只留图标、去掉色底。状态靠墨色深浅 + 晕圈表达。
		if state == "reachable":
			draw_arc(c, 27.0, 0.0, TAU, 24, Color("fff3c4", 0.32 + sin(_pulse) * 0.20), 2.5)
		if state == "current":
			draw_arc(c, 27.0, 0.0, TAU, 24, Color("6b4520", 0.55), 2.5)
		if color_key_is_boss():
			draw_arc(c, 29.0, 0.0, TAU, 24, Color("b8860b", 0.85 if not dim else 0.4), 2.0)
		var ico := MapArt.node_icon_key(icon_type)
		var tex: Texture2D = MapArt.node_texture(ico)
		if tex != null:
			# 远处节点也要看得清：dim 只轻微淡化，不全灰掉
			var mod := Color(1, 1, 1, 0.68 if dim else 1.0)
			var ts := Vector2(50, 50)
			draw_texture_rect(tex, Rect2(c - ts * 0.5, ts), false, mod)
		else:
			# 兜底：贴图缺失时回落旧代码剪影
			var ico_col := Color("241708", 0.9 if not dim else 0.45)
			MapArt.draw_node_icon(self, c, 20.0, _icon_key(icon_type), dim)


	func color_key_is_boss() -> bool:
		return icon_type in ["plague", "death", "famine", "war", "final_boss", "boss"]

	func _icon_key(t: String) -> String:
		match t:
			"battle": return "battle"
			"elite": return "battle"
			"campfire", "steam_room", "graveyard": return "campfire"
			"lightning": return "lightning"
			"magic_circle": return "magic_circle"
			"merchant": return "merchant"
			"event": return "event"
			"start": return "start"
			"boss", "plague", "death", "famine", "war", "final_boss": return "boss"
			_: return "event"

## 当前位置棋子：纯 2D 立体小兵自绘（FX 的掉落/呼吸动画作用于本节点）。
class PawnControl extends Control:
	func _draw() -> void:
		# 底部中心锚点放在 size 内，避免绘制超出控件被裁剪
		MapArt.draw_pawn(self, Vector2(size.x * 0.5, size.y - 30.0), 1.0)
