class_name TextureForge
extends RefCounted
## 程序化材质锻造：木纹 / 羊皮纸 / 暗角 / 噪点。
## 对照 data/art/menu-bg.webp 的烛光小屋基调：暗木 + 烛金 + 羊皮纸。
## 纹理生成一次后缓存，供所有界面 _draw() 复用，替代纯色块。

static var _cache: Dictionary = {}

## 确定性 value noise（无外部依赖，同 seed 稳定复现）。
static func _hash(x: int, y: int, seed: int) -> float:
	var n: int = x * 374761393 + y * 668265263 + seed * 1442695041
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0x7fffffff) / 1073741824.0  # 0..2

static func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)

static func _value_noise(x: float, y: float, seed: int) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var xf := x - float(xi)
	var yf := y - float(yi)
	var a := _hash(xi, yi, seed)
	var b := _hash(xi + 1, yi, seed)
	var c := _hash(xi, yi + 1, seed)
	var d := _hash(xi + 1, yi + 1, seed)
	var u := _smooth(xf)
	var v := _smooth(yf)
	return lerp(lerp(a, b, u), lerp(c, d, u), v)

static func _fbm(x: float, y: float, seed: int, octaves: int = 4) -> float:
	var total := 0.0
	var amp := 0.5
	var freq := 1.0
	var norm := 0.0
	for i in range(octaves):
		total += _value_noise(x * freq, y * freq, seed + i * 17) * amp
		norm += amp
		amp *= 0.5
		freq *= 2.0
	return total / norm

## 木纹：横向木板 + 纵向年轮扰动 + 板缝 + 噪点。适配暗色桌面/面板。
static func wood(w: int = 512, h: int = 512, seed: int = 7) -> ImageTexture:
	var key := "wood_%d_%d_%d" % [w, h, seed]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var plank_h := maxi(48, h / 8)
	for y in range(h):
		var plank := int(y / plank_h)
		var local := float(y % plank_h) / float(plank_h)
		var seam := local < 0.035 or local > 0.965
		for x in range(w):
			# 年轮：沿 x 拉伸的低频噪声，随 y 波动
			var warp := _fbm(float(x) / 180.0, float(y) / 26.0, seed, 3)
			var grain := sin((float(y) + warp * 22.0 + plank * 13.0) * 0.55)
			grain = grain * 0.5 + 0.5
			var fine := _fbm(float(x) / 7.0, float(y) / 3.0, seed + 91, 2)
			var plank_tone := _hash(plank, 0, seed + 3) * 0.16
			var lum := 0.16 + grain * 0.10 + fine * 0.06 + plank_tone * 0.5
			if seam:
				lum *= 0.42
			# 暗木偏暖：R>G>B
			var r := clampf(lum * 1.18, 0.0, 1.0)
			var g := clampf(lum * 0.92, 0.0, 1.0)
			var b := clampf(lum * 0.66, 0.0, 1.0)
			img.set_pixel(x, y, Color(r, g, b, 1.0))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

## 羊皮纸：米黄底 + 低频斑驳 + 纤维 + 边缘焦痕。用于卡面/说明板。
static func parchment(w: int = 256, h: int = 384, seed: int = 11) -> ImageTexture:
	var key := "parchment_%d_%d_%d" % [w, h, seed]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var blotch := _fbm(float(x) / 90.0, float(y) / 90.0, seed, 4)
			var fiber := _fbm(float(x) / 3.0, float(y) / 40.0, seed + 51, 2)
			var lum := 0.64 + blotch * 0.15 - fiber * 0.05
			# 边缘焦痕（越靠边越暗）
			var ex := minf(float(x), float(w - 1 - x)) / float(w)
			var ey := minf(float(y), float(h - 1 - y)) / float(h)
			var edge := minf(ex, ey)
			if edge < 0.10:
				lum *= 0.62 + edge * 3.8
			var r := clampf(lum * 1.02, 0.0, 1.0)
			var g := clampf(lum * 0.95, 0.0, 1.0)
			var b := clampf(lum * 0.78, 0.0, 1.0)
			img.set_pixel(x, y, Color(r, g, b, 1.0))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

## 暗角渐变：中心透明、四周压黑。铺在面板上聚焦烛光区。
static func vignette(w: int = 256, h: int = 256) -> ImageTexture:
	var key := "vignette_%d_%d" % [w, h]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cx := float(w) * 0.5
	var cy := float(h) * 0.5
	var maxd := sqrt(cx * cx + cy * cy)
	for y in range(h):
		for x in range(w):
			var dx := (float(x) - cx) / maxd
			var dy := (float(y) - cy) / maxd
			var d := sqrt(dx * dx + dy * dy)
			var a := clampf((d - 0.45) / 0.55, 0.0, 1.0)
			a = a * a * 0.72
			img.set_pixel(x, y, Color(0.02, 0.02, 0.015, a))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

## 烛光径向光晕：中心暖金、向外透明。用于烛火/选中高亮。
static func glow(w: int = 128, h: int = 128, warm: bool = true) -> ImageTexture:
	var key := "glow_%d_%d_%s" % [w, h, "w" if warm else "c"]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var cx := float(w) * 0.5
	var cy := float(h) * 0.5
	var maxd := float(w) * 0.5
	for y in range(h):
		for x in range(w):
			var dx := (float(x) - cx) / maxd
			var dy := (float(y) - cy) / maxd
			var d := sqrt(dx * dx + dy * dy)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a
			var col := Color(1.0, 0.78, 0.42, a) if warm else Color(0.79, 0.85, 0.60, a)
			img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

static func clear_cache() -> void:
	_cache.clear()
