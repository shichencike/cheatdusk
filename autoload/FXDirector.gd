extends Node
## 显示特效系统 FX（2D / 2.5D 统一编排）—— 照搬 JS 分支 fx.js（v0.53/v0.56）规格。
##
## 分工（混合机制，与 JS 版一致）：
##   - 注册表 DEFS 是唯一真相源：时长 / 缓动 / 基础延迟 / 交错步距 / 动画形状；
##   - 本模块负责编排：play / pulse / set / stagger / clear + 组合 unfoldMap/flipIn/flipOut；
##   - Godot 用 Tween 复刻 CSS keyframes 形状（scale / position / modulate），无 3D。
##
## 铁律：无 3D——只用 scale / position / modulate / rotation(2D)，
##       不出现 Node3D / Camera3D / 真透视翻卷。2.5D 俯视用 scale.y 压缩 + 位移模拟。
##
## 特效分两类：一次性（play / pulse）、常驻循环（set）。
## 全局 speed 倍率、tune 改参数、reduced-motion 降级——API 对齐 JS 版 fx.js。

## 单特效参数：dur 时长(ms) / ease 缓动 / delay 基础延迟(ms) / step 交错步距(ms) / shape 动画形状 / loop 常驻
const DEFS: Dictionary = {
	# —— 地图展开序列（v0.52 收编）——
	"unfold":     {"dur":1150.0, "ease":"cubic-bezier(.16,.84,.3,1)", "delay":0.0,    "shape":"unfold"},
	"sheen":      {"dur":1250.0, "ease":"ease-out",                    "delay":300.0,  "shape":"sheen"},
	"treeGrow":   {"dur":500.0,  "ease":"cubic-bezier(.2,1.5,.4,1)",   "delay":350.0,  "step":12.0, "shape":"treeGrow"},
	"routeIn":    {"dur":500.0,  "ease":"ease-out",                    "delay":400.0,  "step":30.0, "shape":"routeIn"},
	"nodePop":    {"dur":500.0,  "ease":"cubic-bezier(.2,1.7,.4,1)",   "delay":500.0,  "step":26.0, "shape":"nodePop"},
	"pieceDrop":  {"dur":600.0,  "ease":"cubic-bezier(.25,1.4,.5,1)",  "delay":1080.0, "shape":"pieceDrop"},
	"hudIn":      {"dur":500.0,  "ease":"ease-out",                    "delay":50.0,   "shape":"hudIn"},
	"hudDots":    {"dur":500.0,  "ease":"ease-out",                    "delay":180.0,  "shape":"hudIn"},
	"hudFooter":  {"dur":500.0,  "ease":"ease-out",                    "delay":950.0,  "shape":"hudIn"},
	# —— 翻页（v0.52 收编）——
	"flipIn":     {"dur":780.0,  "ease":"cubic-bezier(.16,.84,.3,1)",  "delay":0.0,    "shape":"flipIn"},
	"flipOut":    {"dur":500.0,  "ease":"ease-in",                     "delay":0.0,    "shape":"flipOut"},
	"flipSheen":  {"dur":900.0,  "ease":"ease-out",                    "delay":250.0,  "shape":"sheen"},
	# —— 主菜单 · 烛火仪式（v0.53 收编）——
	"flamePulse": {"dur":800.0,  "ease":"ease-in-out",                 "delay":0.0,    "shape":"flamePulse", "loop":true},
	"flameBurst": {"dur":720.0,  "ease":"ease-out",                    "delay":0.0,    "shape":"flameBurst"},
	"iconBurn":   {"dur":560.0,  "ease":"ease-in",                     "delay":0.0,    "shape":"iconBurn"},
	"snapback":   {"dur":220.0,  "ease":"ease",                        "delay":0.0,    "shape":"snapback"},
	# —— 节点事件 / HUD（v0.53 收编）——
	"strike":     {"dur":500.0,  "ease":"ease-out",                    "delay":0.0,    "shape":"strike"},
	"scaleWarn":  {"dur":1000.0, "ease":"ease-in-out",                 "delay":0.0,    "shape":"scaleWarn", "loop":true},
	"toastIn":    {"dur":300.0,  "ease":"cubic-bezier(.2,1.4,.4,1)",   "delay":0.0,    "shape":"toastIn"},
	# —— 地图常驻（v0.53 收编）——
	"haloPulse":  {"dur":1100.0, "ease":"ease-in-out",                 "delay":0.0,    "shape":"haloPulse", "loop":true},
	"pawnBreathe":{"dur":2800.0, "ease":"ease-in-out",                 "delay":0.0,    "shape":"pawnBreathe", "loop":true},
	# —— 战斗反馈（v0.53）——
	"attackHit":  {"dur":420.0,  "ease":"ease-out",                    "delay":0.0,    "shape":"attackHit"},
	"deathFade":  {"dur":520.0,  "ease":"ease-in",                     "delay":0.0,    "shape":"deathFade"},
	# —— v0.56 像素战斗 · 触感反馈 ——
	"dragLift":   {"dur":160.0,  "ease":"ease-out",                    "delay":0.0,    "shape":"dragLift"},
	"cardSlam":   {"dur":380.0,  "ease":"cubic-bezier(.2,1.5,.35,1)",  "delay":0.0,    "shape":"cardSlam"},
	"slotReady":  {"dur":900.0,  "ease":"ease-in-out",                 "delay":0.0,    "shape":"slotReady", "loop":true},
	"bellRing":   {"dur":720.0,  "ease":"ease-in-out",                 "delay":0.0,    "shape":"bellRing"},
	"weightDrop": {"dur":460.0,  "ease":"cubic-bezier(.2,1.6,.4,1)",   "delay":0.0,    "shape":"weightDrop"},
	"scaleTilt":  {"dur":520.0,  "ease":"cubic-bezier(.2,1.2,.3,1)",   "delay":0.0,    "shape":"scaleTilt"},
	"queueReveal":{"dur":380.0,  "ease":"ease-out",                    "delay":0.0,    "step":45.0, "shape":"queueReveal"},
}

## fx-lab 分组（照搬 JS fxLab.js 的 GROUPS）。
const GROUPS: Dictionary = {
	"组合":     ["unfoldMap", "flip"],
	"地图展开": ["unfold", "treeGrow", "routeIn", "nodePop", "pieceDrop", "hudIn"],
	"主菜单烛火": ["flamePulse", "flameBurst", "iconBurn", "snapback"],
	"节点事件": ["strike", "scaleWarn", "toastIn"],
	"战斗反馈": ["attackHit", "deathFade", "dragLift", "cardSlam", "bellRing", "weightDrop", "scaleTilt", "queueReveal"],
	"常驻状态": ["haloPulse", "pawnBreathe", "slotReady"],
}

var speed: float = 1.0
var _reduce: bool = false
var _defs: Dictionary = {}
var _loops: Dictionary = {}   # key = "%d:%s" % [node.get_instance_id(), name]

func _ready() -> void:
	_defs = DEFS.duplicate(true)
	_reduce = bool(ProjectSettings.get_setting("game/reduced_motion", false))
	_log("info", "FX 系统就绪：%d 特效，reduce=%s" % [_defs.size(), str(_reduce)])

func _log(level: String, msg: String) -> void:
	var l := get_node_or_null("/root/Logger")
	if l != null:
		l.call("write", level, "fx", msg)

# ---------- 注册表 API（对齐 JS FXEngine）----------
func set_speed(v: float) -> void:
	speed = maxf(0.1, v)

func set_reduced_motion(on: bool) -> void:
	_reduce = on

func is_reduced_motion() -> bool:
	return _reduce

func get_def(name: String) -> Dictionary:
	var d: Dictionary = _defs.get(name, {})
	return d.duplicate(true)

func has(name: String) -> bool:
	return _defs.has(name) or name == "unfoldMap" or name == "flip"

func tune(name: String, patch: Dictionary) -> void:
	if not _defs.has(name):
		return
	var d: Dictionary = _defs[name]
	for k in patch.keys():
		d[k] = patch[k]

func ms(name: String) -> float:
	return _ms(float(get_def(name).get("dur", 0.0)))

func _ms(value: float) -> float:
	return value / speed

## CSS ease 字符串 → Godot Tween transition/ease（无 3D，仅缓动映射）。
func _apply_ease(t: Variant, ease_str: String) -> void:
	var trans := Tween.TRANS_CUBIC
	var et := Tween.EASE_OUT
	match ease_str:
		"ease-in":
			trans = Tween.TRANS_CUBIC; et = Tween.EASE_IN
		"ease-in-out":
			trans = Tween.TRANS_SINE; et = Tween.EASE_IN_OUT
		"ease", "linear":
			trans = Tween.TRANS_LINEAR; et = Tween.EASE_IN_OUT
		"cubic-bezier(.16,.84,.3,1)", "cubic-bezier(.2,1.2,.3,1)":
			trans = Tween.TRANS_QUART; et = Tween.EASE_OUT
		"cubic-bezier(.2,1.5,.4,1)", "cubic-bezier(.2,1.7,.4,1)", \
		"cubic-bezier(.25,1.4,.5,1)", "cubic-bezier(.2,1.4,.4,1)", \
		"cubic-bezier(.2,1.6,.4,1)", "cubic-bezier(.2,1.5,.35,1)":
			trans = Tween.TRANS_BACK; et = Tween.EASE_OUT
		_:
			trans = Tween.TRANS_CUBIC; et = Tween.EASE_OUT
	t.set_trans(trans)
	t.set_ease(et)

func _tp(tw: Tween, node: Node, prop: String, to: Variant, dur: float, ease_str: String) -> Variant:
	var t: Variant = tw.tween_property(node, prop, to, dur)
	_apply_ease(t, ease_str)
	return t

# ---------- 动画形状：Tween 复刻 CSS keyframes（无 3D）----------
## instant=true：reduced-motion / 预览收尾，直接置终态不播动画。
## 偏移型动画（pieceDrop/hudIn/flipIn 等）instant 时保持节点原位即可，无需处理。
func _apply_shape(tw: Tween, node: Node, shape: String, dur: float, ease_str: String, instant: bool) -> void:
	var orig_pos: Vector2 = node.position
	match shape:
		"unfold":
			if instant:
				node.scale = Vector2.ONE; node.modulate.a = 1.0; return
			node.scale = Vector2(0.05, 0.82)
			node.modulate.a = 0.0
			_tp(tw, node, "scale", Vector2.ONE, dur, ease_str)
			_tp(tw, node, "modulate:a", 1.0, dur * 0.55, ease_str)
		"treeGrow":
			if instant:
				node.scale = Vector2.ONE; node.modulate.a = 1.0; return
			node.scale = Vector2(0.6, 0.05)
			node.modulate.a = 0.0
			_tp(tw, node, "scale", Vector2.ONE, dur, ease_str)
			_tp(tw, node, "modulate:a", 1.0, dur * 0.6, ease_str)
		"nodePop", "queueReveal":
			if instant:
				node.scale = Vector2.ONE; node.modulate.a = 1.0; return
			node.scale = Vector2(0.35, 0.35) if shape == "nodePop" else Vector2(0.9, 0.9)
			node.modulate.a = 0.0
			_tp(tw, node, "scale", Vector2.ONE, dur, ease_str)
			_tp(tw, node, "modulate:a", 1.0, dur * 0.7, ease_str)
		"routeIn":
			if instant:
				node.modulate.a = 0.72; return
			node.modulate.a = 0.0
			_tp(tw, node, "modulate:a", 0.72, dur, ease_str)
		"pieceDrop":
			if instant:
				node.scale = Vector2.ONE; node.modulate.a = 1.0; return
			node.position = orig_pos + Vector2(0, -70)
			node.scale = Vector2(1.15, 1.15)
			node.modulate.a = 0.0
			_tp(tw, node, "position", orig_pos, dur, ease_str)
			_tp(tw, node, "scale", Vector2.ONE, dur, ease_str)
			_tp(tw, node, "modulate:a", 1.0, dur * 0.6, ease_str)
		"hudIn", "toastIn":
			if instant:
				node.modulate.a = 1.0; return
			var off := -12.0 if shape == "hudIn" else -14.0
			node.position = orig_pos + Vector2(0, off)
			node.modulate.a = 0.0
			if shape == "toastIn":
				node.scale = Vector2(0.94, 0.94)
				_tp(tw, node, "scale", Vector2.ONE, dur, ease_str)
			_tp(tw, node, "position", orig_pos, dur, ease_str)
			_tp(tw, node, "modulate:a", 1.0, dur, ease_str)
		"flipIn":
			if instant:
				node.scale = Vector2.ONE; node.modulate.a = 1.0; return
			node.position = orig_pos + Vector2(0, 46)
			node.scale = Vector2(0.9, 0.97)  # scale.y 压缩模拟 rotateX 俯视（2.5D，无 3D）
			node.modulate.a = 0.0
			_tp(tw, node, "position", orig_pos, dur, ease_str)
			_tp(tw, node, "scale", Vector2.ONE, dur, ease_str)
			_tp(tw, node, "modulate:a", 1.0, dur * 0.6, ease_str)
		"flipOut":
			if instant:
				node.modulate.a = 0.0; return
			_tp(tw, node, "position", orig_pos + Vector2(0, -46), dur, ease_str)
			_tp(tw, node, "scale", Vector2(1.06, 1.03), dur, ease_str)
			_tp(tw, node, "modulate:a", 0.0, dur, ease_str)
		"sheen":
			if instant:
				node.modulate.a = 0.0; return
			var w: float = node.size.x if node is Control else 200.0
			node.position = orig_pos + Vector2(w, 0)
			node.modulate.a = 0.0
			_tp(tw, node, "modulate:a", 1.0, dur * 0.18, ease_str)
			_tp(tw, node, "position", orig_pos - Vector2(w, 0), dur, ease_str)
			_tp(tw, node, "modulate:a", 0.0, dur * 0.4, ease_str).set_delay(dur * 0.6)
		"flamePulse", "haloPulse", "scaleWarn", "slotReady":
			if instant:
				node.modulate.a = 1.0; return
			# 常驻循环由 set_loop 走 _apply_loop，这里只处理一次性预览的单程
			node.modulate.a = 0.5
			_tp(tw, node, "modulate:a", 1.0, dur, ease_str)
			if shape == "flamePulse":
				node.scale = Vector2(0.9, 0.9)
				_tp(tw, node, "scale", Vector2(1.08, 1.08), dur, ease_str)
		"flameBurst":
			if instant:
				node.modulate.a = 0.0; return
			node.scale = Vector2(0.3, 0.3)
			node.modulate.a = 0.0
			_tp(tw, node, "modulate:a", 1.0, dur * 0.35, ease_str)
			_tp(tw, node, "scale", Vector2(1.5, 1.5), dur, ease_str)
			_tp(tw, node, "modulate:a", 0.0, dur * 0.65, ease_str).set_delay(dur * 0.35)
		"iconBurn":
			if instant:
				return
			_tp(tw, node, "scale", Vector2(1.12, 1.12), dur * 0.3, ease_str)
			_tp(tw, node, "modulate", Color(2.4, 2.0, 1.0, 1.0), dur * 0.3, ease_str)
			_tp(tw, node, "scale", Vector2(0.35, 0.35), dur * 0.7, ease_str)
			_tp(tw, node, "position", orig_pos + Vector2(0, -18), dur * 0.7, ease_str)
			_tp(tw, node, "modulate", Color(2.4, 2.0, 1.0, 0.0), dur * 0.7, ease_str).set_delay(dur * 0.3)
		"snapback":
			if instant:
				return
			_tp(tw, node, "modulate:a", 0.0, dur, ease_str)
		"strike", "attackHit":
			if instant:
				return
			var dx := 4.0 if shape == "attackHit" else 0.0
			_tp(tw, node, "position", orig_pos + Vector2(-dx, -3), dur * 0.25, ease_str)
			_tp(tw, node, "position", orig_pos + Vector2(dx, 2), dur * 0.25, ease_str).set_delay(dur * 0.25)
			_tp(tw, node, "position", orig_pos, dur * 0.5, ease_str).set_delay(dur * 0.5)
		"deathFade":
			if instant:
				node.modulate.a = 0.0; return
			node.scale = Vector2(1.0, 1.0)
			_tp(tw, node, "scale", Vector2(1.08, 1.08), dur * 0.35, ease_str)
			_tp(tw, node, "scale", Vector2(0.6, 0.6), dur * 0.65, ease_str).set_delay(dur * 0.35)
			_tp(tw, node, "modulate:a", 0.0, dur, ease_str)
			_tp(tw, node, "position", orig_pos + Vector2(0, -14), dur, ease_str)
		"dragLift", "cardSlam", "weightDrop":
			if instant:
				node.scale = Vector2.ONE; return
			var lift := -4.0 if shape == "dragLift" else (-20.0 if shape == "weightDrop" else -8.0)
			node.position = orig_pos + Vector2(0, lift)
			node.scale = Vector2(1.2, 1.2) if shape == "weightDrop" else Vector2(1.1, 1.1)
			_tp(tw, node, "position", orig_pos, dur, ease_str)
			_tp(tw, node, "scale", Vector2.ONE, dur, ease_str)
		"bellRing":
			if instant:
				node.rotation = 0.0; return
			_tp(tw, node, "rotation", deg_to_rad(-8.0), dur * 0.25, ease_str)
			_tp(tw, node, "rotation", deg_to_rad(8.0), dur * 0.5, ease_str).set_delay(dur * 0.25)
			_tp(tw, node, "rotation", 0.0, dur * 0.25, ease_str).set_delay(dur * 0.75)
		"scaleTilt":
			if instant:
				node.rotation = 0.0; return
			_tp(tw, node, "rotation", deg_to_rad(4.0), dur * 0.5, ease_str)
			_tp(tw, node, "rotation", 0.0, dur * 0.5, ease_str).set_delay(dur * 0.5)
		_:
			pass

# ---------- 播放 API ----------
## 单节点播放特效；返回 Tween（可调）。opts: i/dur/delay/ease/step/on_end。
func play(node: Node, name: String, opts: Dictionary = {}) -> Tween:
	if node == null or not is_instance_valid(node):
		return null
	var d := get_def(name)
	if d.is_empty():
		return null
	var i := int(opts.get("i", 0))
	var dur := _ms(float(opts.get("dur", d.get("dur", 0.0)))) / 1000.0
	var step := float(opts.get("step", d.get("step", 0.0)))
	var delay := _ms(float(opts.get("delay", d.get("delay", 0.0))) + step * float(i)) / 1000.0
	var ease_str := String(opts.get("ease", d.get("ease", "ease")))
	var shape := String(d.get("shape", name))
	var inst := _reduce
	var tw := node.create_tween()
	if inst:
		# reduced-motion：_apply_shape 直接置终态；插一个极短 interval 避免空 Tween 报错。
		tw.tween_interval(0.001)
		_apply_shape(tw, node, shape, dur, ease_str, true)
	else:
		if delay > 0.0:
			tw.tween_interval(delay)
			tw.chain()
		_apply_shape(tw, node, shape, dur, ease_str, false)
	var cb: Callable = opts.get("on_end", Callable())
	if cb.is_valid():
		tw.finished.connect(cb)
	return tw

## 一次性播放并在结束后恢复节点原状态（燃烧/打击/死亡/预览）。
func pulse(node: Node, name: String, opts: Dictionary = {}) -> Tween:
	if node == null or not is_instance_valid(node):
		return null
	var snap_scale: Vector2 = node.scale
	var snap_pos: Vector2 = node.position
	var snap_col: Color = node.modulate
	var snap_rot: float = node.rotation
	var user_cb: Callable = opts.get("on_end", Callable())
	var o := opts.duplicate()
	o["on_end"] = func():
		if is_instance_valid(node):
			node.scale = snap_scale
			node.position = snap_pos
			node.modulate = snap_col
			node.rotation = snap_rot
		if user_cb.is_valid():
			user_cb.call()
	return play(node, name, o)

## 常驻循环特效开关（天平警告/光晕/呼吸/烛火脉动）。
func set_loop(node: Node, name: String, on: bool) -> void:
	if node == null or not is_instance_valid(node):
		return
	var key := "%d:%s" % [node.get_instance_id(), name]
	if not on:
		if _loops.has(key):
			var old: Tween = _loops[key]
			if old != null and old.is_valid():
				old.kill()
			_loops.erase(key)
		return
	if _loops.has(key):
		return
	var d := get_def(name)
	if d.is_empty():
		return
	var dur := _ms(float(d.get("dur", 800.0))) / 1000.0
	var ease_str := String(d.get("ease", "ease-in-out"))
	var shape := String(d.get("shape", name))
	var tw := node.create_tween()
	tw.set_loops()
	# 往返循环（CSS infinite alternate 等价），无 3D。
	match shape:
		"flamePulse":
			node.scale = Vector2(0.9, 0.9); node.modulate.a = 0.5
			tw.tween_property(node, "scale", Vector2(1.08, 1.08), dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_tp(tw, node, "modulate:a", 1.0, dur, ease_str)
			tw.tween_property(node, "scale", Vector2(0.9, 0.9), dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_tp(tw, node, "modulate:a", 0.5, dur, ease_str)
		"pawnBreathe":
			var oy: float = node.position.y
			tw.tween_property(node, "position:y", oy - 3.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(node, "position:y", oy, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		"haloPulse", "scaleWarn", "slotReady":
			var a0 := 0.35 if shape == "haloPulse" else 0.7
			node.modulate.a = a0
			var a1 := 0.9 if shape == "haloPulse" else 1.0
			_tp(tw, node, "modulate:a", a1, dur, ease_str)
			_tp(tw, node, "modulate:a", a0, dur, ease_str)
		_:
			node.modulate.a = 0.5
			_tp(tw, node, "modulate:a", 1.0, dur, ease_str)
			_tp(tw, node, "modulate:a", 0.5, dur, ease_str)
	_loops[key] = tw

## 批量交错播放（照 JS stagger）。
func stagger(nodes: Array, name: String, opts: Dictionary = {}) -> void:
	for i in range(nodes.size()):
		var o := opts.duplicate()
		o["i"] = i
		play(nodes[i] as Node, name, o)

## 清除节点上的特效：kill 循环、复位变换。
func clear(node: Node, name: String = "") -> void:
	if node == null or not is_instance_valid(node):
		return
	if name.is_empty():
		for k in _loops.keys():
			if String(k).begins_with("%d:" % node.get_instance_id()):
				var t: Tween = _loops[k]
				if t != null and t.is_valid(): t.kill()
				_loops.erase(k)
	else:
		var key := "%d:%s" % [node.get_instance_id(), name]
		if _loops.has(key):
			var t2: Tween = _loops[key]
			if t2 != null and t2.is_valid(): t2.kill()
			_loops.erase(key)

# ---------- 组合特效 ----------
## 编排整张地图展开（照 JS UNFOLD_RECIPE 时序，总约1.6s）。
## parts: {paper, sheen?, routes[], nodes[], piece?, hud[]}
func unfold_map(parts: Dictionary, opts: Dictionary = {}) -> void:
	var paper: Node = parts.get("paper") as Node
	play(paper, "unfold")
	var sheen: Node = parts.get("sheen") as Node
	if sheen != null:
		play(sheen, "sheen")
	var routes: Array = parts.get("routes", [])
	stagger(routes, "routeIn")
	var nodes: Array = parts.get("nodes", [])
	stagger(nodes, "nodePop")
	var piece: Node = parts.get("piece") as Node
	if piece != null:
		# v0.153 修棋子悬空：pieceDrop 会把棋子临时上移 70px 再落回 orig_pos，
		# 若此刻就启动 pawnBreathe（基于 position:y 的循环），它会捕获掉落起点 y 当基准，
		# 与 pieceDrop 争抢 position:y 且永久循环胜出 → 棋子永远卡在节点上方 70px。
		# 修复：先停旧呼吸，等 pieceDrop 真正落位后再启动呼吸，确保 oy 是归位后的正确值。
		set_loop(piece, "pawnBreathe", false)
		var popts: Dictionary = {}
		if opts.has("on_done"):
			popts["on_end"] = opts["on_done"]
		var drop_tw: Tween = play(piece, "pieceDrop", popts)
		if drop_tw != null:
			drop_tw.finished.connect(func():
				if is_instance_valid(piece):
					set_loop(piece, "pawnBreathe", true))
		else:
			set_loop(piece, "pawnBreathe", true)
	else:
		# 无棋子时用一个极短 tween 兜底回调
		if opts.has("on_done"):
			var cb: Callable = opts["on_done"]
			var host: Node = paper if paper != null else (nodes[0] if nodes.size() > 0 else null)
			if host != null:
				var tw := host.create_tween()
				tw.tween_interval(_ms(float(opts.get("fallback_ms", 1700.0))) / 1000.0)
				tw.finished.connect(cb)
	var hud: Array = parts.get("hud", [])
	for i in range(hud.size()):
		play(hud[i] as Node, "hudIn", {"i": i})
	# 棋子呼吸已改到 pieceDrop 落位后启动（见上方），此处不再立即启动，避免捕获掉落起点 y。
	_log("debug", "unfold_map 编排：纸1+光1+路径%d+节点%d+棋子1+HUD%d" % [
		routes.size(), nodes.size(), hud.size()])

## 翻页滑入（2.5D，无 3D 翻卷）：位移+压缩+金光。
func flip_in(sheet: Node, sheen: Node = null) -> void:
	play(sheet, "flipIn")
	if sheen != null:
		play(sheen, "flipSheen")

func flip_out(sheet: Node) -> void:
	play(sheet, "flipOut")
