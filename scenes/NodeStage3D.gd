extends Node3D
## v0.91：地图节点的 3D 舞台 —— 复用战斗工厂的暗黑木刻桌面，中央摆一件立体装置。
## 引雷针 / 蒸汽水阀是真 3D 装置（程序化低模，原创）；交互面板是 2D 半透明浮层盖其上。
## 只服务非战斗节点：引雷针、蒸汽水房（含篝火）、魔法阵、商人/事件。
## 依据：战斗/地图均已 3D 舞台化，节点弹窗仍是纯 2D —— 用户要求"把它变为 3D"。

const Factory := preload("res://core/Stage3DFactory.gd")
const PerfGuard := preload("res://core/PerfGuard.gd")
const ItemCatalog := preload("res://data/ItemCatalog.gd")

var camera: Camera3D = null
var _device: Node3D = null          # 当前装置容器
var _device_type: String = ""
var _plaque: Node3D = null          # 当前受试立牌
var _plaque_home: Transform3D = Transform3D.IDENTITY
var _built: bool = false
var _active_tweens: Array[Tween] = []   # 统一管理，切装置/退出时先 kill，避免 target 被释放后回调
# v0.114 镜头推近：记录相机基线位姿，选牌时推近装置、结算后回位。
var _cam_home_pos: Vector3 = Vector3.ZERO
var _cam_home_look: Vector3 = Vector3.ZERO
var _cam_home_fov: float = 50.0
var _cam_focus_w: float = 0.0          # 0=基线机位 1=推近装置
var _cam_focus_target: float = 0.0
# v0.125 背包客实体模式：焚炉后从灰烬浮起的真 3D 道具（切装置/退出时随 _device 释放）
var _revealed_item: Node3D = null

func _process(delta: float) -> void:
	if camera == null:
		return
	if absf(_cam_focus_w - _cam_focus_target) > 0.0005:
		_cam_focus_w = lerpf(_cam_focus_w, _cam_focus_target, clampf(delta * 6.0, 0.0, 1.0))
		_apply_camera()

func _apply_camera() -> void:
	if camera == null:
		return
	var w := clampf(_cam_focus_w, 0.0, 1.0)
	# 推近：机位下降/前移，视线收向中央装置（x 2.4→0.35, z -0.3→-0.2），视场略收窄。
	var pos := _cam_home_pos.lerp(Vector3(0.0, 3.5, 5.0), w)
	var look := _cam_home_look.lerp(Vector3(0.35, 0.9, -0.2), w)
	camera.position = pos
	camera.look_at_from_position(pos, look, Vector3.UP)
	camera.fov = lerpf(_cam_home_fov, 44.0, w)

## v0.114：选牌后镜头推近中央蒸汽阀/装置，强化"实体场景"沉浸。
func focus_device() -> void:
	_cam_focus_target = 1.0
	set_process(true)

## v0.114：结算完成/关闭节点回基线机位。
func reset_camera() -> void:
	_cam_focus_target = 0.0
	_cam_focus_w = 0.0
	set_process(true)
	_apply_camera()

## 建一个受管理的 tween：播完自动从列表移除。
func _mk_tween() -> Tween:
	var tw := create_tween()
	_active_tweens.append(tw)
	tw.finished.connect(func():
		var idx := _active_tweens.find(tw)
		if idx >= 0:
			_active_tweens.remove_at(idx)
	)
	return tw

## 立即停掉全部动画（切装置/节点关闭时调用，避免 lambda 捕获已释放节点）。
func _kill_tweens() -> void:
	for tw in _active_tweens:
		if is_instance_valid(tw):
			tw.kill()
	_active_tweens.clear()

func _exit_tree() -> void:
	_kill_tweens()

func _ready() -> void:
	build()

func build() -> void:
	if _built:
		return
	_built = true
	PerfGuard.apply_fps_cap()
	var fine := PerfGuard.show_fine_props()
	# 透视相机：视线右偏（look_x=3.4），把中央装置投影到画面左半区，
	# 右半区留给 2D 交互面板——左右分栏，3D 装置与面板都完整可见。
	# v0.106b：拉近压低相机 + 视线左收，让焚炉占据左半屏更大体量（"镜头会移动"诉求）。
	camera = Factory.make_perspective_camera(self, "NodeCamera", 4.4, 6.6, 50.0, -0.3, 2.4)
	# v0.114：记录基线（相机 look_at 目标由工厂参数还原），供 focus_device/reset_camera 用。
	_cam_home_pos = camera.position
	_cam_home_look = Vector3(2.4, 0.0, -0.3)
	_cam_home_fov = camera.fov
	Factory.make_tabletop(self)
	# 相机右偏后，默认后墙右缘露出浅色视口背景；补一面更宽更高的深色背景墙兜底。
	Factory.make_box(self, Vector3(0.0, 7.0, -7.4), Vector3(68.0, 24.0, 0.3), Color("0b0705"))
	Factory.make_brass_corners(self)
	Factory.make_candle(self, Vector3(-4.6, 0.0, 2.4))
	if fine:
		Factory.make_candle(self, Vector3(4.6, 0.0, 2.2))
	Factory.make_lights(self, Vector3(-4.6, 1.4, 2.4))
	Factory.make_foliage(self)

## 切换装置类型。type: lightning / steam_room / campfire / magic_circle / merchant / event。
func set_node_type(type: String) -> void:
	if not _built:
		build()
	_kill_tweens()  # 切装置前停掉旧装置上的动画，避免回调访问已释放节点
	if _device != null:
		_device.queue_free()
		_device = null
	_device_type = type
	_plaque = null
	_revealed_item = null   # v0.125：旧装置连同浮出的道具一起释放，清悬空引用
	var at := Vector3(0.0, 0.0, -0.3)
	match type:
		"lightning":
			_device = Factory.make_lightning_rod(self, at, 1.25)
		"steam_room", "campfire":
			_device = Factory.make_steam_valve(self, at, 1.15)
		"magic_circle":
			_device = Factory.make_magic_circle(self, at, 1.35)
		"merchant":
			# v0.127：商人 = 赌场柜台（筹码买道具/卡）；event 仍走焚炉造卡仪式
			_device = Factory.make_casino_shop(self, at, 1.15)
		"event":
			# v0.107：事件 = 诸神黄昏·焚尽重生（造卡仪式），摆焚炉
			_device = Factory.make_crematorium(self, at, 1.25)
		"graveyard":
			# v0.109：墓园 = 召回先人之卡，同一座焚尽重生之火
			_device = Factory.make_crematorium(self, at, 1.25)
		"packrat":
			# v0.124：背包客 = 全息3D打印机（左打印图纸）+ 焚炉（右焚图纸出道具）
			_device = Factory.make_holo_printer(self, at, 1.2)
		_:
			_device = Factory.make_book(self, at, 1.6)
	if _device != null and _device.has_meta("plaque"):
		_plaque = _device.get_meta("plaque") as Node3D
		if _plaque != null:
			_plaque_home = _plaque.transform
	reset_camera()   # v0.114：切装置回基线机位，避免上一个节点的推近残留

## 引雷演出：闪电逐段炸亮 + 放电球爆闪；destroyed 则立牌焦碎下沉。
func play_strike(destroyed: bool) -> void:
	if _device == null or _device_type != "lightning":
		return
	var bolts: Array = _device.get_meta("bolts") as Array if _device.has_meta("bolts") else []
	var tip: MeshInstance3D = _device.get_meta("tip") as MeshInstance3D if _device.has_meta("tip") else null
	var tw := _mk_tween()
	# 闪电全段亮起再熄灭（两次闪，模拟雷击余光）
	for seg in bolts:
		if seg is MeshInstance3D:
			(seg as MeshInstance3D).visible = true
	tw.tween_interval(0.09)
	if tip != null:
		tw.tween_property(tip, "scale", Vector3(1.8, 1.8, 1.8), 0.06)
		tw.tween_property(tip, "scale", Vector3.ONE, 0.22)
	tw.tween_interval(0.08)
	tw.tween_callback(func():
		for seg in bolts:
			if seg is MeshInstance3D and is_instance_valid(seg):
				(seg as MeshInstance3D).visible = false
	)
	if destroyed:
		_shatter_plaque()

## 蒸汽演出：阀门轮转动 + 蒸汽球依次升腾；boom 则炉门爆亮 + 立牌炸碎。
func play_steam(boom: bool) -> void:
	if _device == null or (_device_type != "steam_room" and _device_type != "campfire"):
		return
	var wheel: Node3D = _device.get_meta("wheel") as Node3D if _device.has_meta("wheel") else null
	var steam: Array = _device.get_meta("steam") as Array if _device.has_meta("steam") else []
	var gauge: MeshInstance3D = _device.get_meta("gauge") as MeshInstance3D if _device.has_meta("gauge") else null
	var glow: MeshInstance3D = _device.get_meta("glow") as MeshInstance3D if _device.has_meta("glow") else null
	if wheel != null:
		var tw := _mk_tween()
		tw.tween_property(wheel, "rotation:z", wheel.rotation.z + TAU * (1.5 if boom else 0.7), 0.5).set_trans(Tween.TRANS_QUAD)
	if gauge != null:
		var tw2 := _mk_tween()
		tw2.tween_property(gauge, "rotation:z", gauge.rotation.z + 0.5, 0.25)
		tw2.tween_property(gauge, "rotation:z", gauge.rotation.z, 0.35)
	if boom and glow != null:
		var tw3 := _mk_tween()
		tw3.tween_property(glow, "scale", Vector3(1.9, 1.0, 1.9), 0.08)
		tw3.tween_property(glow, "scale", Vector3.ONE, 0.4)
	for i in range(steam.size()):
		var puff: MeshInstance3D = steam[i] as MeshInstance3D
		if puff == null:
			continue
		var home: Vector3 = puff.position
		puff.visible = true
		puff.scale = Vector3.ONE * 0.4
		var twp := _mk_tween()
		twp.tween_interval(float(i) * 0.05)
		twp.tween_property(puff, "position", home + Vector3(0, 1.2 + float(i) * 0.12, 0), 0.55)
		twp.parallel().tween_property(puff, "scale", Vector3.ONE * (1.6 if boom else 1.1), 0.55)
		twp.tween_callback(func():
			if is_instance_valid(puff):
				puff.visible = false
		)
	if boom:
		_shatter_plaque()

## 受试立牌焦碎/炸碎：下沉 + 旋转 + 缩没；重选造物后由 reset_plaque 复原。
func _shatter_plaque() -> void:
	if _plaque == null:
		return
	var tw := _mk_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_plaque, "position:y", _plaque.position.y - 0.55, 0.45)
	tw.parallel().tween_property(_plaque, "rotation:x", _plaque.rotation.x - 0.9, 0.45)
	tw.parallel().tween_property(_plaque, "scale", Vector3(0.2, 0.2, 0.2), 0.45)

## v0.94 魔法阵演出：三层符文环依次脉冲放大 + 水晶升腾爆亮；transferred=true 则供体立牌焦碎下沉。
func play_magic(transferred: bool) -> void:
	if _device == null or _device_type != "magic_circle":
		return
	var rings: Array = _device.get_meta("rings") as Array if _device.has_meta("rings") else []
	var runes: Array = _device.get_meta("runes") as Array if _device.has_meta("runes") else []
	var core: MeshInstance3D = _device.get_meta("core") as MeshInstance3D if _device.has_meta("core") else null
	# 符文环由外到内依次脉冲（scale 放大再回落），符文刻度同步亮一下
	for i in range(rings.size()):
		var ring: MeshInstance3D = rings[i] as MeshInstance3D
		if ring == null:
			continue
		var tw := _mk_tween()
		tw.tween_interval(float(i) * 0.10)
		tw.tween_property(ring, "scale", Vector3(1.10, 1.10, 1.10), 0.14)
		tw.tween_property(ring, "scale", Vector3.ONE, 0.30)
	for rune in runes:
		if rune is MeshInstance3D:
			var rt := _mk_tween()
			rt.tween_property(rune, "scale", Vector3(1.4, 1.4, 1.4), 0.12)
			rt.tween_property(rune, "scale", Vector3.ONE, 0.28)
	# 悬浮水晶升腾 + 爆亮 + 回落
	if core != null:
		var home_y := core.position.y
		var home_scale := core.scale
		var twc := _mk_tween()
		twc.tween_property(core, "position:y", home_y + 0.35, 0.28)
		twc.parallel().tween_property(core, "scale", home_scale * 1.35, 0.28)
		twc.tween_property(core, "position:y", home_y, 0.36)
		twc.parallel().tween_property(core, "scale", home_scale, 0.36)
	if transferred:
		_shatter_plaque()

## v0.107 诸神黄昏演出：赴死→焚尽→灰烬重生（微型末日循环）。
## deposited=false：供体牌落到炉前（投入）；deposited=true：火舌窜起→牌焦碎下沉→灰烬升腾→炉膛余辉。
## 音效由 NodeScreen 侧四段驱动，这里只负责 3D 视觉（原作"实物声+实物动作"双通道）。
func play_cremation(deposited: bool) -> void:
	if _device == null or (_device_type != "merchant" and _device_type != "event"):
		return
	var flames: Array = _device.get_meta("flames") as Array if _device.has_meta("flames") else []
	var ash: Array = _device.get_meta("ash") as Array if _device.has_meta("ash") else []
	var glow: MeshInstance3D = _device.get_meta("glow") as MeshInstance3D if _device.has_meta("glow") else null
	if not deposited:
		# 投入：供体牌轻微前倾下沉一点点（等待焚烧）
		if _plaque != null:
			var tw := _mk_tween()
			tw.tween_property(_plaque, "position:y", _plaque.position.y - 0.10, 0.22).set_trans(Tween.TRANS_QUAD)
		return
	# 引燃：炉膛辉光爆亮，火舌由内到外逐条窜起
	if glow != null:
		var tg := _mk_tween()
		tg.tween_property(glow, "scale", Vector3(1.5, 1.0, 1.5), 0.10)
		tg.tween_property(glow, "scale", Vector3.ONE, 0.55)
	for i in range(flames.size()):
		var f := flames[i] as Node3D   # v0.106b：火舌是双层锥容器（外暗红+内橙），非单个 MeshInstance
		if f == null:
			continue
		var home := f.position
		var tw := _mk_tween()
		tw.tween_interval(float(i) * 0.04)
		f.visible = true
		f.scale = Vector3(0.3, 0.4, 0.3)
		tw.tween_property(f, "scale", Vector3(1.0, 1.35, 1.0), 0.16).set_trans(Tween.TRANS_BACK)
		tw.tween_property(f, "position", home + Vector3(0, 0.16, 0), 0.20)
		tw.tween_property(f, "scale", Vector3(0.7, 0.5, 0.7), 0.40)
		tw.tween_callback(func():
			if is_instance_valid(f):
				f.visible = false
		)
	# 供体牌焦碎下沉（永久失去的视觉）
	_shatter_plaque()
	# 灰烬升腾：粒子错峰上浮，模拟"灰里浮出新牌"
	for i in range(ash.size()):
		var p := ash[i] as MeshInstance3D
		if p == null:
			continue
		var home: Vector3 = p.position
		p.visible = true
		p.scale = Vector3(0.4, 0.4, 0.4)
		var twp := _mk_tween()
		twp.tween_interval(0.22 + float(i) * 0.03)
		twp.tween_property(p, "position", home + Vector3(0, 1.0 + float(i) * 0.05, 0), 0.60)
		twp.parallel().tween_property(p, "scale", Vector3(1.3, 1.3, 1.3), 0.60)
		twp.tween_callback(func():
			if is_instance_valid(p):
				p.visible = false
		)

## v0.124 全息打印·第一段：打印头下移 + 扫描光幕自上而下扫过 + 蓝图从无到有显形。
## 视觉上"打印出一张图纸"，供 NodeScreen 在选好道具后调用。
func play_print_blueprint() -> void:
	if _device == null or _device_type != "packrat":
		return
	var pillars: Array = _device.get_meta("pillars") as Array if _device.has_meta("pillars") else []
	var head: Node3D = _device.get_meta("print_head") as Node3D if _device.has_meta("print_head") else null
	var blueprint: Node3D = _device.get_meta("blueprint") as Node3D if _device.has_meta("blueprint") else null
	var scan: MeshInstance3D = _device.get_meta("scan_plane") as MeshInstance3D if _device.has_meta("scan_plane") else null
	# 扫描柱依次点亮（打印启动）
	for i in range(pillars.size()):
		var p := pillars[i] as MeshInstance3D
		if p == null:
			continue
		var twp := _mk_tween()
		twp.tween_interval(float(i) * 0.06)
		twp.tween_property(p, "scale", Vector3(1.0, 1.15, 1.0), 0.12)
		twp.tween_property(p, "scale", Vector3.ONE, 0.30)
	# 打印头下移再抬起
	if head != null:
		var home_y := head.position.y
		var tw := _mk_tween()
		tw.tween_property(head, "position:y", home_y - 0.55 * 1.2, 0.42).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(head, "position:y", home_y, 0.34).set_trans(Tween.TRANS_BACK)
	# 扫描光幕从上到下扫过（一次性下扫）
	if scan != null:
		var scan_home := scan.position.y
		scan.visible = true
		var tws := _mk_tween()
		scan.position.y = scan_home + 0.85
		tws.tween_property(scan, "position:y", scan_home - 0.70, 0.55).set_trans(Tween.TRANS_QUAD)
		tws.tween_callback(func():
			if is_instance_valid(scan):
				scan.visible = false
				scan.position.y = scan_home
		)
	# 蓝图在扫描到中点时显形放大（"图纸打印完成"）
	if blueprint != null:
		blueprint.visible = true
		blueprint.scale = Vector3(0.2, 0.2, 0.2)
		var twb := _mk_tween()
		twb.tween_interval(0.28)
		twb.tween_property(blueprint, "scale", Vector3(1.06, 1.06, 1.06), 0.30).set_trans(Tween.TRANS_BACK)
		twb.tween_property(blueprint, "scale", Vector3.ONE, 0.16)

## v0.124 全息打印·第二段：黄昏把图纸投入焚炉 → 火舌窜起、图纸焚毁 → 灰烬里道具实体浮现。
func play_blueprint_burn() -> void:
	if _device == null or _device_type != "packrat":
		return
	var fly_bp: MeshInstance3D = _device.get_meta("flying_blueprint") as MeshInstance3D if _device.has_meta("flying_blueprint") else null
	var blueprint: Node3D = _device.get_meta("blueprint") as Node3D if _device.has_meta("blueprint") else null
	var furnace: Node3D = _device.get_meta("furnace") as Node3D if _device.has_meta("furnace") else null
	var flames: Array = _device.get_meta("furnace_flames") as Array if _device.has_meta("furnace_flames") else []
	var ash: Array = _device.get_meta("furnace_ash") as Array if _device.has_meta("furnace_ash") else []
	var glow: MeshInstance3D = _device.get_meta("furnace_glow") as MeshInstance3D if _device.has_meta("furnace_glow") else null
	# 打印台蓝图消失，"飞行蓝图"从打印台飞向焚炉上方
	if blueprint != null:
		blueprint.visible = false
	if fly_bp != null:
		fly_bp.visible = true
		var from := fly_bp.position
		var to := Vector3(1.05 * 1.2, 1.05 * 1.2, -0.15 * 1.2)
		var twf := _mk_tween()
		twf.tween_property(fly_bp, "position", to, 0.55).set_trans(Tween.TRANS_QUAD)
		twf.tween_property(fly_bp, "position:y", to.y - 0.55, 0.30)   # 投入炉中
		twf.tween_property(fly_bp, "scale", Vector3(0.1, 0.1, 0.1), 0.28)
		twf.tween_callback(func():
			if is_instance_valid(fly_bp):
				fly_bp.visible = false
				fly_bp.position = from
				fly_bp.scale = Vector3.ONE
		)
	# 炉膛爆亮 + 火舌窜起
	if glow != null:
		var tg := _mk_tween()
		tg.tween_interval(0.5)
		tg.tween_property(glow, "scale", Vector3(1.4, 1.0, 1.4), 0.10)
		tg.tween_property(glow, "scale", Vector3.ONE, 0.5)
	for i in range(flames.size()):
		var f := flames[i] as Node3D
		if f == null:
			continue
		var home := f.position
		var tw := _mk_tween()
		tw.tween_interval(0.5 + float(i) * 0.04)
		f.visible = true
		f.scale = Vector3(0.3, 0.4, 0.3)
		tw.tween_property(f, "scale", Vector3(1.0, 1.3, 1.0), 0.18).set_trans(Tween.TRANS_BACK)
		tw.tween_property(f, "scale", Vector3(0.6, 0.4, 0.6), 0.4)
		tw.tween_callback(func():
			if is_instance_valid(f):
				f.visible = false
		)
	# 灰烬升腾（道具将从中浮现）
	for i in range(ash.size()):
		var p := ash[i] as MeshInstance3D
		if p == null:
			continue
		var ph: Vector3 = p.position
		p.visible = true
		var twp := _mk_tween()
		twp.tween_interval(0.55 + float(i) * 0.03)
		twp.tween_property(p, "position", ph + Vector3(0, 0.9, 0), 0.55)
		twp.tween_callback(func():
			if is_instance_valid(p):
				p.visible = false
				p.position = ph
		)

## v0.125 背包客实体模式终幕：黄昏焚图后，真 3D 道具实体从焚炉灰烬里升起。
## 复用战斗桌上的四件道具低模（make_bank/scissors/hourglass/mirror），
## 从炉膛（y 低、缩小、压暗）升起到炉口上方悬浮，自发光脉冲 + 缓慢自转，
## 让"图纸=死、火=赋灵、道具=活过来"从文案落到可见的立体实物。
## 无装置/无 3D 时静默返回（headless 安全），逻辑授予不依赖本演出。
func play_item_reveal(item_id: String) -> void:
	if _device == null or _device_type != "packrat":
		return
	var furnace: Node3D = _device.get_meta("furnace") as Node3D if _device.has_meta("furnace") else null
	if furnace == null:
		return
	if _revealed_item != null and is_instance_valid(_revealed_item):
		_revealed_item.queue_free()
	_revealed_item = null
	# 按 id 生成对应真 3D 道具，落在焚炉内（焚炉自身 scale 0.72，这里用局部坐标）。
	# 生成点：炉膛中心稍上（furnace 局部 y≈0.34 是炭盆面）；道具从盆内升起。
	var item: Node3D = null
	if item_id == ItemCatalog.ID_BANK: item = Factory.make_bank(furnace, Vector3(0.0, 0.30, 0.0), 0.78)
	elif item_id == ItemCatalog.ID_SCISSORS: item = Factory.make_scissors(furnace, Vector3(0.0, 0.30, 0.0), 0.78)
	elif item_id == ItemCatalog.ID_HOURGLASS: item = Factory.make_hourglass(furnace, Vector3(0.0, 0.30, 0.0), 0.78)
	elif item_id == ItemCatalog.ID_MIRROR: item = Factory.make_mirror(furnace, Vector3(0.0, 0.30, 0.0), 0.78)
	elif item_id == ItemCatalog.ID_HAMMER: item = Factory.make_hammer(furnace, Vector3(0.0, 0.30, 0.0), 0.78)
	if item == null:
		return
	_revealed_item = item
	item.set_meta("revealed_item_id", item_id)
	# 初始：压在炉膛里、缩小、透明感靠压暗自发光实现（低模不透明，用缩放+位移表现"从火里长出来"）。
	var rise_from := 0.30
	var rise_to := 1.28
	item.position.y = rise_from
	item.scale = Vector3(0.30, 0.30, 0.30)
	item.rotation.y = -0.5
	# 升起 + 放大 + 转正（弹一下，像实物凝成形）
	var tw := _mk_tween()
	tw.tween_interval(0.10)
	tw.tween_property(item, "position:y", rise_to, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(item, "scale", Vector3(1.35, 1.35, 1.35), 0.5).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(item, "rotation:y", 0.0, 0.5).set_trans(Tween.TRANS_BACK)
	# 悬浮微自转（长驻，直到切装置/退出由 _kill_tweens 停掉）
	var spin := _mk_tween()
	spin.tween_interval(0.7)
	spin.tween_property(item, "rotation:y", TAU, 6.0).set_trans(Tween.TRANS_LINEAR)
	spin.set_loops()
	# 炉膛再爆一次光（道具浮现瞬间的余焰）
	var glow: MeshInstance3D = _device.get_meta("furnace_glow") as MeshInstance3D if _device.has_meta("furnace_glow") else null
	if glow != null:
		var tg := _mk_tween()
		tg.tween_interval(0.10)
		tg.tween_property(glow, "scale", Vector3(1.35, 1.0, 1.35), 0.12).set_trans(Tween.TRANS_BACK)
		tg.tween_property(glow, "scale", Vector3.ONE, 0.6)

## v0.125 自检：当前是否有从灰烬浮出的真 3D 道具（供 scene_report / 测试）。
func revealed_item_report() -> Dictionary:
	var out := {
		"has": _revealed_item != null and is_instance_valid(_revealed_item),
		"item_id": "",
		"kind": "",
	}
	if out["has"] and _revealed_item.has_meta("revealed_item_id"):
		out["item_id"] = String(_revealed_item.get_meta("revealed_item_id"))
	if out["has"] and _revealed_item.has_meta("reveal_kind"):
		out["kind"] = String(_revealed_item.get_meta("reveal_kind"))
	return out

## v0.127 商人购买演出：筹码塔顶层弹飞一枚（付出代价），
## 商品实体（道具低模 / 卡牌堆）从货架浮起到柜台中央并自转。kind=item|card，item_id=道具id或卡id。
func play_shop_buy(kind: String, item_id: String) -> void:
	if _device == null or _device_type != "merchant":
		return
	var towers: Array = _device.get_meta("chip_towers") as Array if _device.has_meta("chip_towers") else []
	# 筹码塔顶层弹飞（取中间蓝塔，向右上飞出并淡出缩放）
	if not towers.is_empty():
		var mid: Array = towers[min(1, towers.size() - 1)] as Array
		if not mid.is_empty():
			var top: MeshInstance3D = mid[mid.size() - 1] as MeshInstance3D
			if top != null and is_instance_valid(top):
				var twc := _mk_tween()
				twc.tween_property(top, "position", Vector3(top.position.x + 0.8, top.position.y + 1.6, top.position.z + 0.3), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				twc.parallel().tween_property(top, "scale", Vector3(0.01, 0.01, 0.01), 0.45)
	# 商品浮现锚点
	var anchor: Node3D = _device.get_meta("reveal_anchor") as Node3D if _device.has_meta("reveal_anchor") else null
	if anchor == null:
		return
	if _revealed_item != null and is_instance_valid(_revealed_item):
		_revealed_item.queue_free()
	_revealed_item = null
	var item: Node3D = null
	if kind == "item":
		if item_id == ItemCatalog.ID_BANK: item = Factory.make_bank(anchor, Vector3(0, 0, 0), 0.95)
		elif item_id == ItemCatalog.ID_SCISSORS: item = Factory.make_scissors(anchor, Vector3(0, 0, 0), 0.95)
		elif item_id == ItemCatalog.ID_HOURGLASS: item = Factory.make_hourglass(anchor, Vector3(0, 0, 0), 0.95)
		elif item_id == ItemCatalog.ID_MIRROR: item = Factory.make_mirror(anchor, Vector3(0, 0, 0), 0.95)
	else:
		# 卡牌：一张立起的卡背（赌场买牌的实体感）
		item = Factory.make_deck_stack(anchor, Vector3(0, 0, 0), Color("8e2b22"), 0.7)
	if item == null:
		return
	_revealed_item = item
	item.set_meta("revealed_item_id", item_id)
	item.set_meta("reveal_kind", kind)
	item.position.y = 0.4
	item.scale = Vector3(0.25, 0.25, 0.25)
	var tw := _mk_tween()
	tw.tween_property(item, "position:y", 0.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(item, "scale", Vector3(1.0, 1.0, 1.0), 0.5).set_trans(Tween.TRANS_BACK)
	var spin := _mk_tween()
	spin.tween_interval(0.6)
	spin.tween_property(item, "rotation:y", TAU, 7.0).set_trans(Tween.TRANS_LINEAR)
	spin.set_loops()

## v0.128 贪婪商人赶客演出：轮盘灯转红急旋、柜台左右猛晃、筹码塔倾倒散落。
## 触发：余额连 2 筹码进门费都不够。只做舞台演出，关闭节点由 NodeScreen 编排。
func play_merchant_expel() -> void:
	if _device == null or _device_type != "merchant":
		return
	# 轮盘灯：转红 + 急旋
	var wheel: Node3D = _device.get_meta("wheel") as Node3D if _device.has_meta("wheel") else null
	if wheel != null and is_instance_valid(wheel):
		for c in wheel.get_children():
			if c is OmniLight3D:
				var lt := _mk_tween()
				lt.tween_property(c as OmniLight3D, "light_color", Color("d81c10"), 0.15)
				lt.parallel().tween_property(c as OmniLight3D, "light_energy", 1.8, 0.15)
		var wt := _mk_tween()
		wt.tween_property(wheel, "rotation:y", TAU * 5.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# 柜台整体左右猛晃后定住（愤怒拍柜）
	var shake := _mk_tween()
	shake.tween_property(_device, "rotation:z", 0.06, 0.06)
	shake.tween_property(_device, "rotation:z", -0.05, 0.09)
	shake.tween_property(_device, "rotation:z", 0.03, 0.08)
	shake.tween_property(_device, "rotation:z", 0.0, 0.12)
	# 筹码塔倾倒：每座塔绕 x 轴翻倒、位置散开
	var towers: Array = _device.get_meta("chip_towers") as Array if _device.has_meta("chip_towers") else []
	for t in towers:
		# chip_towers 每项是筹码 MeshInstance 数组，塔节点 = 首枚筹码的 parent。
		var tower: Node3D = null
		if t is Array and not (t as Array).is_empty():
			var first: Object = (t as Array)[0]
			if first is Node3D:
				tower = (first as Node3D).get_parent() as Node3D
		if tower != null and is_instance_valid(tower):
			var dir := 1.0 if tower.position.x >= 0.0 else -1.0
			var tt := _mk_tween()
			tt.tween_property(tower, "rotation:z", dir * 1.1, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tt.parallel().tween_property(tower, "position:x", tower.position.x + dir * 0.5, 0.5)

func reset_plaque() -> void:
	if _plaque == null:
		return
	_plaque.transform = _plaque_home
	_plaque.visible = true

func scene_report() -> Dictionary:
	return {
		"built": _built,
		"has_camera": camera != null and camera.current,
		"perspective": camera != null and camera.projection == Camera3D.PROJECTION_PERSPECTIVE,
		"device_type": _device_type,
		"has_device": _device != null,
		"has_3d_bolts": _device_type == "lightning" and _device != null and _device.has_meta("bolts"),
		"has_3d_wheel": (_device_type == "steam_room" or _device_type == "campfire") and _device != null and _device.has_meta("wheel"),
		"has_3d_circle": _device_type == "magic_circle" and _device != null and _device.has_meta("rings"),
		"has_3d_crematorium": (_device_type == "event" or _device_type == "graveyard") and _device != null and _device.has_meta("flames"),
		"has_3d_holo_printer": _device_type == "packrat" and _device != null and _device.has_meta("blueprint") and _device.has_meta("furnace_flames"),
		"has_3d_casino_shop": _device_type == "merchant" and _device != null and _device.has_meta("chip_towers") and _device.has_meta("slots"),
		"has_3d_revealed_item": (_device_type == "packrat" or _device_type == "merchant") and _revealed_item != null and is_instance_valid(_revealed_item),
		"has_plaque": _plaque != null,
	}

func _check_lights_static() -> bool:
	for c in get_children():
		if c is Light3D:
			var l := c as Light3D
			if l.shadow_enabled or l.light_bake_mode != Light3D.BAKE_STATIC:
				return false
	return true
