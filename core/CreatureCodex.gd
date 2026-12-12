extends Control
## 造物图鉴浮层 —— 记录每个造物的数值 / 现实依据 / 来源 / 印记，防止以后找不到。
## 复用 SigilBook 的「摊开羊皮纸书页」骨架，但每页展示 4 张造物（2×2）。
## 数据来源单一真源：CardCatalog（数值/印记/desc）+ RealWorldStats（现实基准/公式来源）。
## 键位：A/D 翻页、Esc/点击合上（由 BattleScreen 转发）。
## 纯 2D 自绘，不造专名、不依赖原作资产。

const CardArt := preload("res://data/CardArt.gd")
const SigilArt := preload("res://core/SigilArt.gd")
const TF := preload("res://core/TextureForge.gd")
const VT := preload("res://core/VisualTheme.gd")

const PER_PAGE := 4
const CAT_NAME := {
	"attack": "攻击", "defense": "防御", "resource": "资源", "token": "衍生",
	"debuff": "负面", "position": "位移", "trigger": "触发", "finish": "终结",
}
## v0.89：种族按 TribeCatalog 原作 7 大类（用户规则：现实动物按现实种族，虚构归无种族）。
const TRIBE_NAME := {
	"none": "无种族", "squirrel": "松鼠", "dog": "犬科", "hoof": "蹄类",
	"reptile": "爬行", "feather": "羽类", "insect": "昆虫",
}
const KIND_NAME := {
	"creature": "造物", "fuel": "燃料", "machine": "机械", "item": "道具", "terrain": "地形",
}

var entries: Array = []       # 每项 {id, name, attack, health, desc, sigils, tribe, reality}
var page: int = 0
var _font: Font = null
var _close_cb: Callable = Callable()

func _init(font: Font = null) -> void:
	_font = font

## 从 CardCatalog 构建全部条目；真实动物附 RealWorldStats 现实依据。
static func build_entries() -> Array:
	var out: Array = []
	for c in CardCatalog.all():
		var id := String(c.get("id", ""))
		var kind := String(c.get("kind", ""))
		# 道具/衍生物不在图鉴（无实体造物意义）
		if kind == "item" or String(c.get("rarity", "")) == "token":
			continue
		var reality := ""
		if RealWorldStats.has_real(id):
			var s := RealWorldStats.stats_for(id)
			reality = "现实：%s" % String(s.get("source", ""))
		else:
			# 虚构造物/神话：标注无现实对应，数值为设计值（不套公式）
			var boss := String(c.get("boss", ""))
			if not boss.is_empty():
				reality = "神话四骑士：无现实基准，数值为设计值。"
			elif kind == "machine":
				reality = "蒸汽机械：虚构造物，数值为设计值（不入现实公式）。"
			elif kind == "terrain":
				reality = "原作地形卡：横躺占格、挡攻击、不可献祭，非可收集造物。"
			elif id == "leaping_trap":
				reality = "照搬原作 Leaping Trap：捕兽人陷阱，0 攻 1 血，高跳+钢夹，非献祭。"
			else:
				reality = "虚构/衍生的本作设计，无现实对应物，不套现实公式。"
		out.append({
			"id": id,
			"name": String(c.get("name", id)),
			"attack": int(c.get("attack", 0)),
			"health": int(c.get("health", 0)),
			"desc": String(c.get("desc", "")),
			"sigils": c.get("sigils", []),
			"tribe": String(c.get("tribe", "")),
			"kind": kind,
			"reality": reality,
		})
	return out

func configure(font: Font = null, close_cb: Callable = Callable()) -> void:
	entries = build_entries()
	if font != null:
		_font = font
	_close_cb = close_cb
	page = clampi(page, 0, maxi(0, int(ceilf(float(entries.size()) / float(PER_PAGE))) - 1))
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _theme_font() -> Font:
	if _font != null:
		return _font
	return ThemeDB.fallback_font

func page_count() -> int:
	return maxi(1, int(ceilf(float(entries.size()) / float(PER_PAGE))))

func turn(delta: int) -> void:
	page = wrapi(page + delta, 0, page_count())
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, 0.68), true)
	var bw := minf(960.0, w * 0.88)
	var bh := minf(600.0, h * 0.9)
	var book := Rect2((w - bw) / 2.0, (h - bh) / 2.0, bw, bh)
	draw_texture_rect(TF.parchment(256, 384, 9), book, false)
	draw_rect(book, Color("2a1c12"), false, 4.0)
	var midx := book.get_center().x
	draw_line(Vector2(midx, book.position.y + 6), Vector2(midx, book.end.y - 6), Color("6a4d28"), 6.0)
	var font := _theme_font()
	draw_string(font, Vector2(book.position.x + 24, book.position.y + 36), "造物图鉴 · 黎善明夜",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("3a2413"))
	draw_string(font, Vector2(book.end.x - 24, book.position.y + 36), "第 %d / %d 页" % [page + 1, page_count()],
		HORIZONTAL_ALIGNMENT_RIGHT, -1, 16, Color("5a4020"))
	# 每页 4 张：左右各 2（上下）
	var start := page * PER_PAGE
	var col_w := (bw - 60) / 2.0
	var row_h := (bh - 96) / 2.0
	for k in range(PER_PAGE):
		var idx := start + k
		if idx >= entries.size():
			break
		var e: Dictionary = entries[idx]
		var side := k / 2
		var row := k % 2
		var cell := Rect2(book.position.x + 26 + side * (col_w + 8),
			book.position.y + 54 + row * row_h, col_w - 12, row_h - 10)
		_draw_entry(font, e, cell)
	draw_string(font, Vector2(book.get_center().x, book.end.y - 14), "A / D 翻页　·　Esc 或点击合上",
		HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color("6a4d28"))

func _draw_entry(font: Font, e: Dictionary, r: Rect2) -> void:
	draw_rect(r, Color("d9c795", 0.35), true)
	draw_rect(r, Color("8a6b3a", 0.7), false, 1.5)
	# 卡面插画（左）
	var art := CardArt.texture(String(e.get("id", "")))
	var img_w := minf(88.0, r.size.y - 16)
	var art_r := Rect2(r.position.x + 8, r.position.y + 8, img_w * 0.72, img_w)
	if art != null:
		draw_texture_rect_region(art, art_r, Rect2(0, 0, art.get_width(), art.get_height()))
	else:
		draw_rect(art_r, Color("8a6b3a"), true)
	# 名字 + 攻/血
	var tx := art_r.end.x + 12
	var name := String(e.get("name", ""))
	draw_string(font, Vector2(tx, r.position.y + 24), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("2a1c12"))
	var atk := int(e.get("attack", 0))
	var hp := int(e.get("health", 0))
	draw_string(font, Vector2(tx, r.position.y + 46), "攻 %d   血 %d" % [atk, hp],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("7a1e1e"))
	# 类别/流派 + 印记图标
	var tribe := String(e.get("tribe", ""))
	var kind := String(e.get("kind", ""))
	var tag := "%s · %s" % [String(TRIBE_NAME.get(tribe, tribe)) if tribe != "" else String(KIND_NAME.get(kind, kind)),
		"设计值" if kind == "machine" or kind == "fuel" else "造物"]
	draw_string(font, Vector2(tx, r.position.y + 66), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("5a4020"))
	var sigils: Array = e.get("sigils", [])
	var sx := tx
	for s in sigils:
		SigilArt.draw_icon(self, Vector2(sx + 16, r.position.y + 92), 26, String(s))
		sx += 36
	# 现实依据（自动折行，最多两行）
	var reality := String(e.get("reality", ""))
	var lines := _wrap(font, reality, int(r.size.x - 20), 12)
	for li in range(mini(lines.size(), 2)):
		draw_string(font, Vector2(r.position.x + 8, r.end.y - 30 + li * 15), lines[li],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("4a3620"))

func _wrap(font: Font, text: String, max_w: int, fsz: int) -> Array:
	var out: Array = []
	var line := ""
	for ch in text:
		var trial := line + String(ch)
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x > max_w and not line.is_empty():
			out.append(line)
			line = String(ch)
		else:
			line = trial
	if not line.is_empty():
		out.append(line)
	return out

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var lp: bool = event.position.x < size.x * 0.42
		var rp: bool = event.position.x > size.x * 0.58
		if lp:
			turn(-1)
		elif rp:
			turn(1)
		else:
			close()
		accept_event()

func close() -> void:
	if _close_cb.is_valid():
		_close_cb.call()
