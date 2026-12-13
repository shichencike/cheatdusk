extends Control
## v0.108 冥刻死亡牌 · 三选一 + 光火转化仪式（纯 2D 全屏，自包含）
## 流程：三选一(费用/攻血/印记) → 命名 → 四段仪式(光笼罩→闭眼→一声火焰→成卡) → forged 信号。
## 致敬原作 Inscryption 第一章"玩家被做成死亡卡"；取结构（三选一+命名+转化）不取素材。
## 纯 _draw 绘制卡面/光效，少量 Button/LineEdit 控件；不依赖 3D 舞台。
## 无外部素材：光/黑/火/成卡全用 CanvasItem 绘制 + 程序化音效。

signal forged(card: CardInstance, name: String)
signal cancelled

const Forge := preload("res://core/DeathCardForge.gd")
const Painter := preload("res://core/CardFacePainter.gd")

enum { PICK_COST, PICK_STATS, PICK_SIGILS, NAME, RITUAL_LIGHT, RITUAL_CLOSE, RITUAL_FLAME, RITUAL_REVEAL, DONE }

var _phase: int = PICK_COST
var _deck: Array = []               # 本局牌组（候选来源）
var _choices: Dictionary = {}       # {cost:[..], stats:[..], sigils:[..]}
var _pick_cost = null
var _pick_stats = null
var _pick_sigils = null
var _name_edit: LineEdit = null
var _card: CardInstance = null

# 仪式动画进度 0..1
var _light_t: float = 0.0
var _close_t: float = 0.0
var _flame_t: float = 0.0
var _reveal_t: float = 0.0
var _flame_sfx_done: bool = false

func setup(deck_cards: Array, player_name: String = "") -> void:
	_deck = deck_cards.duplicate()
	# 固定 RNG：以牌组内容为种子，保证可复现（也便于测试）
	var rng := RandomNumberGenerator.new()
	var seed_str := ""
	for c in _deck:
		seed_str += String((c as CardInstance).template_id) + ","
	rng.seed = hash(seed_str)
	_choices = Forge.roll_choices(_deck, rng)
	_phase = PICK_COST
	_build_pick_ui()
	queue_redraw()

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# v0.119 氛围层：死亡仪式是地图/教程战内 overlay，显式切 ritual 空灵氛围；
	# 成卡后父场景 replace("start") 会经 SceneRouter 自动切回 menu，无需手动还原。
	var amb := get_node_or_null("/root/AmbienceDirector")
	if amb != null and amb.has_method("play_ambience"):
		amb.call("play_ambience", "ritual", 1.0)

# ---------- 三选一 UI ----------
func _clear_ui() -> void:
	for ch in get_children():
		ch.queue_free()

func _build_pick_ui() -> void:
	_clear_ui()
	var stages: Array = ["第 1 步 · 选费用", "第 2 步 · 选攻/血", "第 3 步 · 选印记"]
	var stage: String = String(stages[_phase])
	var title := Label.new()
	title.text = stage + "  （选一张造物，把它的这一部分留给你）"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("f2cf7a"))
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.position.y = 40
	add_child(title)

	var keys: Array = ["cost", "stats", "sigils"]
	var key: String = String(keys[_phase])
	var picks: Array = _choices.get(key, [])
	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 28)
	hbox.set_anchors_preset(Control.PRESET_CENTER)
	for c in picks:
		var b := Button.new()
		b.text = _card_label(c as CardInstance, key)
		b.custom_minimum_size = Vector2(180, 64)
		b.add_theme_font_size_override("font_size", 18)
		var picked = c
		b.pressed.connect(func(): _on_pick(key, picked))
		hbox.add_child(b)
	add_child(hbox)

	var skip := Button.new()
	skip.text = "跳过（用默认）" if picks.is_empty() else "用默认替代"
	skip.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	skip.position.y = -70
	skip.pressed.connect(func(): _on_pick(key, null))
	add_child(skip)

func _card_label(c: CardInstance, key: String) -> String:
	if c == null:
		return "（默认）"
	var nm := c.display_name if not c.display_name.is_empty() else c.template_id
	match key:
		"cost":
			var r := String(c.cost.get("resource", "无"))
			var a := int(c.cost.get("amount", 0))
			return "%s\n%s %d" % [nm, _res_cn(r), a]
		"stats":
			return "%s\n攻%d / 血%d" % [nm, c.attack, c.health]
		"sigils":
			var s: Array = c.sigils.all()
			return "%s\n%s" % [nm, _sigils_cn(s) if not s.is_empty() else "无印记"]
	return nm

func _res_cn(r: String) -> String:
	match r:
		"blood": return "血"
		"bone": return "骨"
		"energy": return "能"
		"fuel": return "燃料"
		"pelt", "": return "0费"
		_: return r

## 印记 id → 中文名（用 SigilCatalog）；无注册表时退回 id。
func _sigils_cn(ids: Array) -> String:
	var catalog: GDScript = load("res://data/SigilCatalog.gd") as GDScript
	var Registry: GDScript = load("res://core/SigilRegistry.gd") as GDScript
	var reg = Registry.new()
	catalog.call("register_to", reg)
	var out: Array = []
	for id in ids:
		out.append(String(catalog.call("display_name", reg, String(id))))
	return "、".join(out)

func _on_pick(key: String, picked) -> void:
	match key:
		"cost": _pick_cost = picked; _phase = PICK_STATS
		"stats": _pick_stats = picked; _phase = PICK_SIGILS
		"sigils": _pick_sigils = picked; _phase = NAME
	_build_name_ui()
	queue_redraw()

# ---------- 命名 UI ----------
func _build_name_ui() -> void:
	_clear_ui()
	var title := Label.new()
	title.text = "最后一步 · 写下名字"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("f2cf7a"))
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.position.y = 120
	add_child(title)

	var hint := Label.new()
	hint.text = "它会被写进这张牌，替你记住这一夜。"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 17)
	hint.add_theme_color_override("font_color", Color("a99b7d"))
	hint.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hint.position.y = 166
	add_child(hint)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "输入名字（最多16字）"
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(360, 48)
	_name_edit.set_anchors_preset(Control.PRESET_CENTER)
	_name_edit.position.y = -30
	add_child(_name_edit)
	_name_edit.grab_focus()

	var ok := Button.new()
	ok.text = "合上眼"
	ok.custom_minimum_size = Vector2(180, 52)
	ok.set_anchors_preset(Control.PRESET_CENTER)
	ok.position.y = 40
	ok.pressed.connect(_on_name_confirm)
	add_child(ok)

func _on_name_confirm() -> void:
	var nm := _name_edit.text if _name_edit != null else ""
	_card = Forge.forge(_pick_cost, _pick_stats, _pick_sigils, nm)
	_start_ritual()

# ---------- 四段仪式 ----------
func _start_ritual() -> void:
	_clear_ui()
	_phase = RITUAL_LIGHT
	_flame_sfx_done = false
	# ①光笼罩 1.3s → ②闭眼 0.9s → ③火焰 0.5s → ④成卡 1.4s
	var tw := create_tween()
	tw.tween_property(self, "_light_t", 1.0, 1.3).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func(): _phase = RITUAL_CLOSE)
	tw.tween_property(self, "_close_t", 1.0, 0.9).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): _phase = RITUAL_FLAME)
	tw.tween_property(self, "_flame_t", 1.0, 0.5).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): _phase = RITUAL_REVEAL)
	tw.tween_property(self, "_reveal_t", 1.0, 1.4).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func():
		_phase = DONE
		_build_done_ui())

func _process(_dt: float) -> void:
	# 火焰爆点在 _flame_t 刚开始时响一次
	if _phase == RITUAL_FLAME and not _flame_sfx_done:
		_flame_sfx_done = true
		_sfx("death_flame")
	# 光起时轻扬音；闭眼时静；成卡清鸣
	if _phase == RITUAL_LIGHT and _light_t < 0.05 and not _has_flag("light_sfx"):
		_set_flag("light_sfx", true)
		_sfx("ritual_light")
	if _phase == RITUAL_REVEAL and not _has_flag("reveal_sfx"):
		_set_flag("reveal_sfx", true)
		_sfx("cremation_reveal")
	queue_redraw()

var _flags: Dictionary = {}
func _has_flag(k: String) -> bool: return bool(_flags.get(k, false))
func _set_flag(k: String, v: bool) -> void: _flags[k] = v

func _build_done_ui() -> void:
	var skip := Button.new()
	skip.text = "继续"
	skip.custom_minimum_size = Vector2(160, 48)
	skip.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	skip.position.y = -60
	skip.pressed.connect(func(): forged.emit(_card, _card.display_name))
	add_child(skip)

func _gui_input(event: InputEvent) -> void:
	if _phase == DONE and event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		forged.emit(_card, _card.display_name)

# ---------- 绘制 ----------
func _draw() -> void:
	var vp := get_viewport_rect()
	var font := _font()
	match _phase:
		PICK_COST, PICK_STATS, PICK_SIGILS, NAME:
			draw_rect(Rect2(Vector2.ZERO, vp.size), Color("140f0a"))
			_draw_pick_bg(vp)
		RITUAL_LIGHT:
			_draw_light(vp, font)
		RITUAL_CLOSE:
			_draw_close(vp, font)
		RITUAL_FLAME:
			_draw_flame(vp, font)
		RITUAL_REVEAL, DONE:
			_draw_reveal(vp, font)

func _draw_pick_bg(vp: Rect2) -> void:
	# 微弱烛光晕（木桌质感），不做复杂 3D
	var c := vp.size / 2.0
	for i in range(6):
		var r := 60.0 + float(i) * 55.0
		draw_circle(c, r, Color(0.35, 0.24, 0.12, 0.05))

func _draw_light(vp: Rect2, font: Font) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp.size), Color("0d0a06"))
	var c := vp.size / 2.0
	# 暖光从中心扩散，逐渐包裹全屏（t: 0→1）
	var t := _light_t
	var maxr := vp.size.length() * 0.62
	for i in range(14):
		var frac := float(i) / 14.0
		var r := maxr * t * (0.25 + frac * 0.9)
		draw_circle(c, r, Color(1.0, 0.86, 0.55, 0.035 * (1.0 - frac)))
	_draw_eyes_closed_hint(font, c, "……光，从四面收拢。", 1.0 - t * 0.3)

func _draw_close(vp: Rect2, font: Font) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp.size), Color("0d0a06"))
	var c := vp.size / 2.0
	# 黑幕从边缘压向中心（闭眼）
	var t := _close_t
	var bar := vp.size.y * 0.5 * t
	draw_rect(Rect2(0, 0, vp.size.x, bar), Color(0, 0, 0, 1.0))
	draw_rect(Rect2(0, vp.size.y - bar, vp.size.x, bar), Color(0, 0, 0, 1.0))
	if t < 0.85:
		_draw_centered(font, "闭上眼。", c, 26, Color(0.9, 0.85, 0.7, 1.0 - t))

func _draw_flame(vp: Rect2, font: Font) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp.size), Color(0, 0, 0))
	var c := vp.size / 2.0
	var t := _flame_t
	# 一声火焰：一道短促白热的横贯火光，快速衰减
	var flash := 1.0 - t
	draw_rect(Rect2(0, c.y - 60, vp.size.x, 120), Color(1.0, 0.72, 0.28, 0.85 * flash))
	draw_rect(Rect2(0, c.y - 18, vp.size.x, 36), Color(1.0, 0.96, 0.8, flash))
	for i in range(12):
		var ang := float(i) / 12.0 * TAU
		var d := 40.0 + 180.0 * t
		var p := c + Vector2(cos(ang), sin(ang) * 0.4) * d
		draw_circle(p, 5.0 * flash, Color(0.9, 0.4, 0.1, 0.7 * flash))

func _draw_reveal(vp: Rect2, font: Font) -> void:
	draw_rect(Rect2(Vector2.ZERO, vp.size), Color(0, 0, 0, 0.97))
	var c := vp.size / 2.0
	var t := _reveal_t
	# 死亡卡从黑暗里浮现：缩放 + 淡入
	var scale := lerpf(0.82, 1.0, ease_out_back(t))
	var alpha := clampf(t * 1.4, 0.0, 1.0)
	_draw_death_card(font, c, scale, alpha)

func _draw_death_card(font: Font, center: Vector2, scale: float, alpha: float) -> void:
	var w := 220.0 * scale
	var h := 310.0 * scale
	var r := Rect2(center - Vector2(w, h) / 2.0, Vector2(w, h))
	# 卡面：暗羊皮 + 金边
	draw_rect(r, Color(0.12, 0.09, 0.05, alpha), true)
	draw_rect(r, Color(0.72, 0.55, 0.24, alpha), false, 3.0)
	draw_rect(r.grow(-10), Color(0.3, 0.22, 0.1, alpha * 0.6), true)
	# 肖像区（程序化：暗色剪影 + 一双浅色眼——呼应"黑暗中的眼睛"）
	var head := Rect2(r.position.x + w * 0.28, r.position.y + h * 0.12, w * 0.44, h * 0.36)
	draw_rect(head, Color(0.05, 0.04, 0.03, alpha), true)
	draw_circle(head.position + Vector2(head.size.x * 0.35, head.size.y * 0.45), 4.0 * scale, Color(1.0, 0.9, 0.6, alpha))
	draw_circle(head.position + Vector2(head.size.x * 0.65, head.size.y * 0.45), 4.0 * scale, Color(1.0, 0.9, 0.6, alpha))
	# 名字
	if _card != null:
		var nm := _card.display_name.replace("归墟 · ", "").replace("死亡卡 · ", "")
		_draw_centered(font, nm, center + Vector2(0, h * 0.30), 22, Color("f2cf7a"), alpha)
		# 费用 / 攻 / 血
		var cost_s := _res_cn(String(_card.cost.get("resource", ""))) + str(int(_card.cost.get("amount", 0)))
		if _card.cost.is_empty(): cost_s = "0费"
		_draw_centered(font, "%s    攻 %d  /  血 %d" % [cost_s, _card.attack, _card.health],
			center + Vector2(0, h * 0.40), 18, Color("e8dfc8"), alpha)
		var sg: Array = _card.sigils.all()
		if not sg.is_empty():
			_draw_centered(font, _sigils_cn(sg), center + Vector2(0, h * 0.46), 15, Color("a99b7d"), alpha)
		# v0.110 破碎风格：从死亡里捡回来的卡——裂纹 + 缺角 + 炭边
		Painter.draw_broken(self, r, _card.display_name)

func _draw_eyes_closed_hint(font: Font, center: Vector2, txt: String, a: float) -> void:
	_draw_centered(font, txt, center, 22, Color(0.9, 0.85, 0.7, a))

func _draw_centered(font: Font, txt: String, at: Vector2, size: int, color: Color, a: float = 1.0) -> void:
	if font == null:
		return
	var c := color
	c.a *= a
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, at - Vector2(w / 2.0, -size / 3.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)

func ease_out_back(t: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(t - 1.0, 3.0) + c1 * pow(t - 1.0, 2.0)

func _font() -> Font:
	var VT := preload("res://core/VisualTheme.gd")
	return VT.font(20)

func _sfx(id: String) -> void:
	var audio := get_node_or_null("/root/AudioDirector")
	if audio != null and audio.has_method("play"):
		audio.call("play", id)
