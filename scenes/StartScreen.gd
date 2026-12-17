extends Control
## 开始界面（设计文档 v0.41 定稿）——昏暗木屋牌桌背景 + 顶部游戏名 + 底部 5 纯图标。
## 进入方式（2026-12-06 按用户修正）：点按直接进；拖出图标即冒小火，松手时不在原位附近即燃烧进入。
## 火焰热区已不参与"是否燃烧"的判定，仅保留脉动光圈作视觉反馈。元叙事解锁照旧。
## 关键：CSS `background-position:71% 53%/cover` 在 Godot 里通过 _relayout() 复刻，
##       让图上火焰点(0.71,0.54)始终对齐容器同百分比点，避免宽高比变化时热区漂移。

const BG_PATH := "res://data/art/menu-bg.webp"
const ICON_PATHS := {
	"newgame": "res://data/icons/newgame.png",
	"continue": "res://data/icons/continue.png",
	"settings": "res://data/icons/settings.png",
	"rules": "res://data/icons/rules.png",
	"credits": "res://data/icons/credits.png",   # v0.130 开发者致谢
	"exit": "res://data/icons/exit.png",
}
const FLAME_FOCUS := Vector2(0.71, 0.53)  # 背景图上火焰位置（百分比）
const DRAG_THRESHOLD := 8.0              # 超过此距离算"拖出"（点按则直接进）
const BURN_DISTANCE := 36.0              # 松手时离原位超过此距离即燃烧（不在原位附近）

# 设计文档配色
const C_GREEN := Color("c9d99a")       # 图标淡绿
const C_GREEN_DIM := Color("3e423b")   # 锁定灰
const C_BORDER := Color("6e7a52")
const C_BORDER_HI := Color("b6d189")

# 六个动作（v0.130 加「致谢」）：全部接入场景路由。
const ACTIONS := ["newgame", "continue", "settings", "rules", "credits", "exit"]

@onready var bg: TextureRect = $Background
@onready var flame_hot: Control = $FlameHot
@onready var icon_row: HBoxContainer = $Stage/IconRow
@onready var drag_ghost: TextureRect = $DragGhost
@onready var card_burn: Control = $CardBurn
@onready var flame_fx: ColorRect = $FlameFx
@onready var toast: Label = $Toast

var _buttons: Dictionary = {}          # action -> Button
var _drag: Dictionary = {}             # 当前拖拽状态
var _flame_pulse_tween: Tween = null
var _drag_flame: Control = null         # 程序化小火苗（挂在 drag_ghost 上）
var _busy: bool = false                # 燃烧动画中禁止重复触发
var _style_cache: Dictionary = {}       # state -> StyleBoxFlat（避免每次重建）

func _ready() -> void:
	bg.texture = load(BG_PATH)
	_build_icons()
	_build_drag_flame()
	_relayout()
	get_viewport().size_changed.connect(_relayout)
	# v0.119 氛围层：标题是首个场景，SceneRouter 初始不发 navigated，这里主动起 menu 氛围。
	var amb := get_node_or_null("/root/AmbienceDirector")
	if amb != null and amb.has_method("play_ambience"):
		amb.call("play_ambience", "menu", 2.0)   # 首帧慢入，避免开局突兀
	EventBus.emit_log(0, "StartScreen ready, unlocked=%s" % str(MetaStore.is_new_game_unlocked()))

func _build_drag_flame() -> void:
	# 火苗贴在拖拽残影图标顶部中央；尺寸约图标上半部。默认隐藏，拖出时点亮。
	_drag_flame = Control.new()
	_drag_flame.set_script(load("res://core/DragFlame.gd"))
	_drag_flame.name = "DragFlame"
	_drag_flame.position = Vector2(9, -22)
	_drag_flame.size = Vector2(28, 26)
	drag_ghost.add_child(_drag_flame)

## 复刻 CSS background-position:71% 53%/cover。
func _relayout() -> void:
	if bg.texture == null:
		return
	var vp := get_viewport_rect().size
	var img := Vector2(bg.texture.get_width(), bg.texture.get_height())
	if img.x <= 0 or img.y <= 0:
		return
	var scale := maxf(vp.x / img.x, vp.y / img.y)  # cover
	var w := img.x * scale
	var h := img.y * scale
	# background-position 百分比语义：图上 P 点对齐容器 P 点
	# 图左边缘 = vp.x*P.x - w*P.x = (vp.x - w)*P.x
	bg.set_anchors_preset(Control.PRESET_TOP_LEFT)
	bg.offset_left = (vp.x - w) * FLAME_FOCUS.x
	bg.offset_top = (vp.y - h) * FLAME_FOCUS.y
	bg.offset_right = bg.offset_left + w
	bg.offset_bottom = bg.offset_top + h
	# 火焰热区钉在容器同百分比点
	var fp := Vector2(vp.x * FLAME_FOCUS.x, vp.y * FLAME_FOCUS.y)
	var fw := flame_hot.size.x
	var fh := flame_hot.size.y
	flame_hot.position = Vector2(fp.x - fw * 0.5, fp.y - fh * 0.62)
	flame_fx.position = Vector2(fp.x - flame_fx.size.x * 0.5, fp.y - flame_fx.size.y * 0.5)

func _build_icons() -> void:
	for action in ACTIONS:
		var btn := Button.new()
		btn.name = "Icon_" + action
		btn.custom_minimum_size = Vector2(46, 66)
		btn.icon = load(ICON_PATHS[action])
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.expand_icon = true
		var locked: bool = (action == "newgame" and not MetaStore.is_new_game_unlocked())
		btn.disabled = locked
		btn.set_meta("action", action)
		_apply_style(btn, "locked" if locked else "normal")
		btn.gui_input.connect(_on_icon_gui_input.bind(btn))
		icon_row.add_child(btn)
		_buttons[action] = btn
	# 默认选中"继续"（淡绿高亮）
	_apply_style(_buttons["continue"], "selected")

func _make_style(bg: Color, border: Color, state: String) -> StyleBoxFlat:
	if _style_cache.has(state):
		return _style_cache[state]
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 5
	sb.content_margin_right = 5
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	sb.shadow_color = Color(0, 0, 0, 0.7)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 3)
	_style_cache[state] = sb
	return sb

func _apply_style(btn: Button, state: String) -> void:
	var bg := Color("262a20")
	var border := C_BORDER
	var icon_color := C_GREEN
	match state:
		"locked":
			bg = Color("181a18"); border = Color("3a3d38"); icon_color = C_GREEN_DIM
		"selected":
			bg = Color("344024"); border = C_BORDER_HI; icon_color = Color("c3db92")
		"hover":
			bg = Color("38402a"); border = Color("a8bd7a"); icon_color = Color("e0f0a8")
		"pressed":
			bg = Color("3a4030"); border = Color("ffb35c"); icon_color = Color("ffd08a")
	var sb := _make_style(bg, border, state)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("disabled", sb)
	btn.icon.modulate = icon_color

func _on_icon_gui_input(event: InputEvent, btn: Button) -> void:
	if _busy or btn.disabled:
		return
	# 按下：建立拖拽候选（残影跟随）
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_begin_drag(btn, event.global_position)
	elif event is InputEventScreenTouch and event.pressed:
		_begin_drag(btn, event.position)

func _begin_drag(btn: Button, pos: Vector2) -> void:
	var tex: Texture2D = btn.icon
	drag_ghost.texture = tex
	drag_ghost.position = pos - Vector2(23, 33)
	drag_ghost.visible = true
	drag_ghost.scale = Vector2.ONE
	drag_ghost.modulate = btn.modulate
	if _drag_flame != null:
		_drag_flame.call("set_active", false)
	_drag = {
		"btn": btn,
		"action": String(btn.get_meta("action")),
		"origin": pos,
		"moved": false,
		"lit": false,
	}
	_apply_style(btn, "pressed")

func _input(event: InputEvent) -> void:
	if _drag.is_empty() or _busy:
		return
	# 松手：无论是否在按钮内（拖到火焰时松手不在按钮上），都要结束拖拽
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_finish_drag(event.global_position)
		return
	elif event is InputEventScreenTouch and not event.pressed:
		_finish_drag(event.position)
		return
	var pos := Vector2.ZERO
	if event is InputEventMouseMotion:
		pos = event.global_position
	elif event is InputEventScreenDrag:
		pos = event.position
	else:
		return
	var origin: Vector2 = _drag["origin"]
	if pos.distance_to(origin) > DRAG_THRESHOLD:
		_drag["moved"] = true
	if not _drag["moved"]:
		return
	drag_ghost.position = pos - Vector2(23, 33)
	# 拖出即点燃：图标变暖 + 顶部小火苗 + 火焰脉动光圈（纯视觉反馈，不参与燃烧判定）
	if not bool(_drag["lit"]):
		_drag["lit"] = true
		drag_ghost.modulate = Color("ffd08a")
		if _drag_flame != null:
			_drag_flame.call("set_active", true)
		_set_flame_pulse(true)

func _finish_drag(pos: Vector2) -> void:
	if _drag.is_empty():
		return
	var d := _drag.duplicate()
	_drag.clear()
	_set_flame_pulse(false)
	var btn: Button = d["btn"]
	_apply_style(btn, "selected" if d["action"] == "continue" else "normal")
	var origin: Vector2 = d["origin"]
	var release_dist := pos.distance_to(origin)
	if bool(d["moved"]) and release_dist > BURN_DISTANCE:
		# 拖出且松手时不在原位附近 → 燃烧进入（与是否落在火焰热区无关）
		_do_burn(d["action"])
	elif bool(d["moved"]):
		_snapback()
	else:
		drag_ghost.visible = false
		_do_action(d["action"])

func _set_flame_pulse(on: bool) -> void:
	if _flame_pulse_tween != null and _flame_pulse_tween.is_valid():
		_flame_pulse_tween.kill()
	flame_fx.visible = true
	if on:
		_flame_pulse_tween = create_tween()
		_flame_pulse_tween.set_loops()
		_flame_pulse_tween.tween_property(flame_fx, "color", Color(1, 0.62, 0.22, 0.28), 0.45)
		_flame_pulse_tween.tween_property(flame_fx, "color", Color(1, 0.62, 0.22, 0.0), 0.45)
		drag_ghost.modulate = Color("ffd08a")
	else:
		flame_fx.color = Color(1, 0.6, 0.2, 0)

func _snapback() -> void:
	if _drag_flame != null:
		_drag_flame.call("set_active", false)
	var tw := create_tween()
	tw.tween_property(drag_ghost, "modulate:a", 0.0, 0.22)
	tw.finished.connect(func(): drag_ghost.visible = false)

func _do_burn(action: String) -> void:
	_busy = true
	# 把真实多阶段燃烧特效放到残影当前位置，播完再进场景。
	# 残影/小火苗让位给 CardBurn（它自己画图标贴图 + 火焰/烟/碎片）。
	drag_ghost.visible = false
	if _drag_flame != null:
		_drag_flame.call("set_active", false)
	card_burn.position = drag_ghost.position
	card_burn.start(drag_ghost.texture, func():
		_busy = false
		_do_action(action))

## 五个动作的分发。全部接入场景路由：规则/设置/新游戏为压栈跳转，
## 继续为读档/教学战后 replace 进地图，退出分平台（桌面退出/Web 回标题）。
func _do_action(action: String) -> void:
	var _log := get_node_or_null("/root/Logger")
	if _log != null: _log.call("write", "info", "menu", "菜单动作: %s" % action)
	EventBus.emit_log(1, "菜单动作: %s" % action)
	match action:
		"continue":
			_do_continue()
		"newgame":
			if MetaStore.is_new_game_unlocked():
				SceneRouter.navigate("newgame")
			else:
				_show_toast("走完这一夜之后才会亮起")
		"settings":
			SceneRouter.navigate("settings")
		"rules":
			SceneRouter.navigate("rules")
		"credits":
			SceneRouter.navigate("credits")
		"exit":
			SceneRouter.exit_app()

## 元叙事「继续」始终可点：有自动存档则读档进地图；无存档则进教学战（legacy）。
func _do_continue() -> void:
	var save := get_node_or_null("/root/SaveStore")
	var has_save: bool = (save != null and bool(save.call("has", "auto")))
	if has_save:
		var data: Dictionary = save.call("read", "auto")
		var st: Dictionary = data.get("state", {})
		var summ: Dictionary = data.get("summary", {})
		var mode := String(st.get("run_mode", "new"))
		GameState.begin_run(
			mode,
			String(st.get("player_name", summ.get("player_name", ""))),
			String(st.get("difficulty", summ.get("difficulty", "normal"))),
			String(st.get("side_deck", "fuel"))
		)
		# v0.137：恢复章节进度（begin_run 重置到第一章，读档要用存档里的真实章节）。
		var map_data: Dictionary = st.get("map", {})
		var saved_ci := int(st.get("chapter_index", summ.get("chapter_index", 0)))
		if map_data.has("chapter_index"):
			saved_ci = int(map_data.get("chapter_index", saved_ci))
		GameState.enter_chapter(clampi(saved_ci, 0, GameState.UNLOCKED_CHAPTERS - 1))
		# v0.150 防 SL：读档恢复局种子，覆盖 begin_run 刚摇出的临时种子——布局只认存档值。
		if st.has("run_seed"):
			GameState.run_seed = maxi(0, int(st.get("run_seed", 0)))
		# 用存档里的实际牌组/背包覆盖 begin_run 生成的起手牌组（保留中途增删）
		if st.has("deck") or st.has("collection"):
			GameState.deck_editor = DeckEditor.from_save({
				"deck": st.get("deck", []),
				"collection": st.get("collection", []),
			})
		# v0.124 恢复消耗品背包（旧档无字段则保持 begin_run 的空背包）
		if st.has("run_items"):
			GameState.restore_items(st.get("run_items", []))
		# v0.127 恢复筹码（旧档无字段则保持 begin_run 的 0）
		if st.has("run_chips"):
			GameState.run_chips = maxi(0, int(st.get("run_chips", 0)))
		_show_toast("已读取存档")
	else:
		# 教学战：锁普通难度、燃料流派，写 legacy 存档（含按流派发放的起手牌组）
		GameState.begin_run("legacy", "无名氏", "normal", "fuel")
		var loadout := GameState.deck_save_data()
		var summary := {
			"player_name": "无名氏", "difficulty": "normal",
			"chapter_index": 0, "node_id": "", "card_count": GameState.card_count(),
		}
		var state := {
			"run_mode": "legacy", "player_name": "无名氏",
			"difficulty": "normal", "side_deck": "fuel",
			"chapter_index": 0, "node_id": "", "run_seed": GameState.run_seed,
			"deck": loadout.get("deck", []),
			"collection": loadout.get("collection", []),
		}
		if save != null:
			save.call("write", "auto", state, summary)
		# 元叙事教学战（v0.74 落地）：编排必输 + 手把手 + 固定牌序 + 7 段对话。
		# 落座/献祭/骨头/天平/对位/快赢强制/失败引死亡卡，全部由 TutorialDirector 驱动；
		# 输掉生成死亡卡写档，回主菜单。DialogueBox 由教学战场景内挂载。
		_show_toast("进入被安排好的这一夜…")
		SceneRouter.replace("tutorial")
		return
	_enter_map_now()

var _enter_map_after_dialogue: bool = false

func _on_intro_dialogue_finished(_sid: String, act: String) -> void:
	if not _enter_map_after_dialogue:
		return
	_enter_map_after_dialogue = false
	if DialogueDirector.dialogue_finished.is_connected(_on_intro_dialogue_finished):
		DialogueDirector.dialogue_finished.disconnect(_on_intro_dialogue_finished)
	_enter_map_now()

func _enter_map_now() -> void:
	EventBus.chapter_entered.emit(GameState.chapter_index)
	SceneRouter.replace("map")

func _show_toast(msg: String) -> void:
	toast.text = msg
	var tw := create_tween()
	tw.tween_property(toast, "modulate:a", 1.0, 0.2)
	tw.tween_interval(1.8)
	tw.tween_property(toast, "modulate:a", 0.0, 0.4)
