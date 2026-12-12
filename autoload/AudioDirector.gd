extends Node
## v0.104 音效系统 —— 从零建立（此前本作零音频系统 / 零音频文件）。
##
## 铁律：
##   1) 完全程序化合成原创音效（AudioStreamWAV + PCM16）——不用原作任何音频素材；
##   2) 零外部资源依赖：不加载任何 .wav/.ogg，离线/headless/Web/APK 全部可用；
##   3) 降级：任何合成/播放失败都静默吞掉，绝不影响玩法（无音频设备也安全）；
##   4) 音效是"献祭的重量"的听觉面：献祭声做成"吱叫(挣扎)→闷响(落坛)→湿溅(血)"三段。
##
## 设计参照（只取原则、不用素材）：原作 IGF 最佳音效奖；第一章"篝火般的温暖里
## 透出外面的诡异"（作曲 Jonah Senzel）；每个献祭/放置动作都有专属实物声。

const RATE := 22050
var _cache: Dictionary = {}              # id -> AudioStreamWAV
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _enabled: bool = true
var _master: float = 0.85

func _ready() -> void:
	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_build_all()
	var l := get_node_or_null("/root/Logger")
	if l != null:
		l.call("write", "info", "audio", "音效系统就绪：%d 段原创合成音效" % _cache.size())

func set_enabled(on: bool) -> void:
	_enabled = on
	if not on:
		stop_all()

func is_enabled() -> bool:
	return _enabled

func set_master_volume(v: float) -> void:
	_master = clampf(v, 0.0, 1.0)

## id 见 _build_all；volume 0..1；pitch 0.5..2（1=原速）。
func play(id: String, volume: float = 1.0, pitch: float = 1.0) -> void:
	if not _enabled or _players.is_empty():
		return
	var stream: AudioStreamWAV = _cache.get(id)
	if stream == null:
		return
	var p: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = stream
	p.pitch_scale = clampf(pitch, 0.5, 2.0)
	p.volume_db = linear_to_db(clampf(volume * _master, 0.0001, 1.0))
	p.play()

func stop_all() -> void:
	for p in _players:
		if is_instance_valid(p):
			p.stop()

func has(id: String) -> bool:
	return _cache.has(id)

func ids() -> Array:
	return _cache.keys()

# ---------------- 音效注册表 ----------------
func _build_all() -> void:
	_cache["sacrifice"] = _sacrifice()                       # 献祭：吱叫→闷响→湿溅（三段，核心）
	_cache["card_place"] = _thud(0.12, 0.6)                  # 出牌落位
	_cache["card_lift"] = _noise(0.07, 22.0, 0.35)           # 拿起卡
	_cache["draw"] = _noise(0.09, 15.0, 0.4)                 # 抽牌
	_cache["scale_weight"] = _pluck(1180.0, 0.16, 0.55)      # 天平砝码落盘
	_cache["bell"] = _bell(880.0, 0.6)                       # 铃铛
	_cache["turn_bell"] = _bell(560.0, 0.85)                 # 敲铃结算（更低沉庄重）
	_cache["defeat"] = _descend(220.0, 0.9, 0.5)             # 失败
	_cache["victory"] = _ascend(0.7)                         # 胜利
	_cache["flame"] = _noise(0.5, 2.5, 0.06)                 # 火焰底噪（可循环）
	# v0.107 诸神黄昏·焚尽重生四段签名：火燃呼啸→纸裂→灰簌→铸牌浮现（毁灭即重生）
	_cache["cremation_ignite"] = _cremation_ignite()         # 0-.45s 呼一声窜火
	_cache["cremation_crackle"] = _cremation_crackle()       # 焦裂噼啪
	_cache["cremation_ash"] = _noise(0.5, 6.0, 0.10)         # 灰烬簌簌
	_cache["cremation_reveal"] = _cremation_reveal()         # 新卡浮现清鸣
	# v0.108 冥刻死亡牌光火仪式：光起轻扬 + 闭眼后"一声火焰"（唯一爆点）
	_cache["ritual_light"] = _ascend(1.2)                    # 光笼罩：缓慢上扬
	_cache["death_flame"] = _death_flame()                   # 一声火焰：短促低沉的爆燃
	# v0.114 蒸汽水房实体场景：放卡嘶鸣 + 强化清鸣 + 炸卡爆裂（呼应原作 Campfire 四段音效结构）
	_cache["steam_hiss"] = _steam_hiss()                     # 放卡上炉：蒸汽嘶鸣渐起
	_cache["steam_boost"] = _steam_boost()                   # 强化成功：蒸汽+清亮"叮"
	_cache["steam_burst"] = _steam_burst()                   # 炸毁：爆裂+泄气

# ---------------- 合成原语 ----------------
## 对 [0,dur) 每个采样求值 fn(t)，生成单声道 PCM16 流。
func _render(dur: float, fn: Callable) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(maxi(n, 1) * 2)
	for i in range(n):
		var t: float = float(i) / float(RATE)
		var v: float = clampf(float(fn.call(t)), -1.0, 1.0)
		var s: int = int(v * 32767.0)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w

func _pluck(freq: float, dur: float, vol: float) -> AudioStreamWAV:
	return _render(dur, func(t: float) -> float:
		var e := exp(-t * 26.0)
		return (sin(TAU * freq * t) + 0.4 * sin(TAU * freq * 2.01 * t)) * e * vol)

func _bell(freq: float, dur: float) -> AudioStreamWAV:
	return _render(dur, func(t: float) -> float:
		var e := exp(-t * 5.0)
		return (sin(TAU * freq * t) * 0.6 + sin(TAU * freq * 2.76 * t) * 0.25
			+ sin(TAU * freq * 5.4 * t) * 0.12) * e * 0.5)

func _noise(dur: float, decay: float, vol: float) -> AudioStreamWAV:
	return _render(dur, func(t: float) -> float:
		return (randf() * 2.0 - 1.0) * exp(-t * decay) * vol)

func _thud(dur: float, vol: float) -> AudioStreamWAV:
	return _render(dur, func(t: float) -> float:
		var e := exp(-t * 30.0)
		return (sin(TAU * 110.0 * t) * 0.5 + (randf() * 2.0 - 1.0) * 0.5) * e * vol)

func _descend(f0: float, dur: float, vol: float) -> AudioStreamWAV:
	return _render(dur, func(t: float) -> float:
		var f := f0 * (1.0 - 0.55 * t / dur)
		var e: float = exp(-t * 1.6) * clampf(t / 0.02, 0.0, 1.0)
		return (sin(TAU * f * t) + 0.3 * sin(TAU * f * 0.5 * t)) * e * vol)

func _ascend(dur: float) -> AudioStreamWAV:
	return _render(dur, func(t: float) -> float:
		var notes := [261.63, 329.63, 392.0]
		var seg: int = mini(int(t / dur * 3.0), 2)
		var f: float = float(notes[seg])
		var lt: float = t - float(seg) * dur / 3.0
		return sin(TAU * f * t) * exp(-lt * 6.0) * 0.35)

## 献祭三段：吱叫(0-.18s，挣扎) → 闷响(.10-.30s，落坛) → 湿溅(.24-.55s，血)。
func _sacrifice() -> AudioStreamWAV:
	return _render(0.55, func(t: float) -> float:
		var out: float = 0.0
		if t < 0.18:
			var f: float = 900.0 - 3200.0 * t   # 高频下滑=吱叫
			out += sin(TAU * f * t) * 0.35 * exp(-t * 6.0)
			out += sin(TAU * f * 1.5 * t) * 0.12 * exp(-t * 8.0)
		if t >= 0.10 and t < 0.30:
			var lt: float = t - 0.10
			out += sin(TAU * 90.0 * lt) * 0.55 * exp(-lt * 16.0)   # 落坛闷响
			out += (randf() * 2.0 - 1.0) * 0.22 * exp(-lt * 22.0)
		if t >= 0.24:
			var st: float = t - 0.24
			out += (randf() * 2.0 - 1.0) * 0.35 * exp(-st * 9.0)   # 湿溅
		return clampf(out, -1.0, 1.0) * 0.9)

## v0.107 焚尽重生 · 第一段：引燃呼啸（低频风声抬升 + 噪声爆燃）。
func _cremation_ignite() -> AudioStreamWAV:
	return _render(0.45, func(t: float) -> float:
		var rise: float = clampf(t / 0.16, 0.0, 1.0)
		var out: float = (randf() * 2.0 - 1.0) * 0.32 * rise * exp(-maxf(t - 0.12, 0.0) * 5.0)
		out += sin(TAU * (90.0 + 60.0 * rise) * t) * 0.22 * exp(-t * 5.5)
		return out)

## v0.107 焚尽重生 · 第二段：纸张焦裂（一串短促噼啪，间隔递减）。
func _cremation_crackle() -> AudioStreamWAV:
	return _render(0.55, func(t: float) -> float:
		var out: float = 0.0
		# 8 次焦裂，时间非线性（先疏后密），每次 15ms 噪声爆
		for k in range(8):
			var onset: float = 0.03 + float(k) * 0.055 + float(k * k) * 0.0015
			if t >= onset and t < onset + 0.015:
				out += (randf() * 2.0 - 1.0) * 0.55 * exp(-(t - onset) * 180.0)
		out += (randf() * 2.0 - 1.0) * 0.05 * exp(-t * 4.0)   # 底火
		return out)

## v0.107 焚尽重生 · 第四段：新卡从灰烬浮现（清脆上扬三音 + 一点余烬底噪）。
func _cremation_reveal() -> AudioStreamWAV:
	return _render(0.7, func(t: float) -> float:
		var notes := [392.0, 523.25, 659.25]   # G4 C5 E5，上行澄澈
		var seg: int = mini(int(t / 0.16), 2)
		var lt: float = t - float(seg) * 0.16
		var out: float = sin(TAU * notes[seg] * t) * 0.34 * exp(-lt * 11.0)
		out += sin(TAU * notes[seg] * 2.0 * t) * 0.10 * exp(-lt * 14.0)
		out += (randf() * 2.0 - 1.0) * 0.04 * exp(-t * 3.0)
		return out)

## v0.108 冥刻死亡牌 · "一声火焰"：闭眼后在黑暗里炸响的一次爆燃。
## 不是循环火烧——是一次性的、低沉而短促的轰燃（噪声爆 + 低频下坠 + 尾焰嘶声）。
func _death_flame() -> AudioStreamWAV:
	return _render(0.85, func(t: float) -> float:
		var out: float = 0.0
		# 0-.02s 引信嘶声 → 爆点
		if t < 0.02:
			out += (randf() * 2.0 - 1.0) * 0.18 * (t / 0.02)
		# 爆燃主体：低频轰 + 宽带噪声，0.02s 起爆指数衰减
		var tt: float = maxf(t - 0.02, 0.0)
		out += sin(TAU * 62.0 * tt) * 0.55 * exp(-tt * 7.0)
		out += sin(TAU * 41.0 * tt) * 0.35 * exp(-tt * 5.0)
		out += (randf() * 2.0 - 1.0) * 0.5 * exp(-tt * 9.0)
		# 尾焰：0.15s 后一点低嘶
		if t > 0.15:
			out += (randf() * 2.0 - 1.0) * 0.08 * exp(-(t - 0.15) * 3.5)
		return out)

## v0.114 蒸汽水房 · 放卡上炉的高压蒸汽嘶鸣：白噪声带通感（用两路噪声差模拟）+ 渐起渐落。
func _steam_hiss() -> AudioStreamWAV:
	return _render(0.55, func(t: float) -> float:
		var env: float = clampf(t / 0.12, 0.0, 1.0) * clampf((0.55 - t) / 0.2, 0.0, 1.0)
		var hiss: float = (randf() * 2.0 - 1.0) * 0.28
		var air: float = sin(TAU * 2400.0 * t) * 0.06 + sin(TAU * 3300.0 * t) * 0.04
		return (hiss + air) * env)

## v0.114 蒸汽水房 · 强化成功：一股短蒸汽 + 上方清亮"叮"（数值落定）。
func _steam_boost() -> AudioStreamWAV:
	return _render(0.6, func(t: float) -> float:
		var out: float = 0.0
		# 0-.22s 短蒸汽
		if t < 0.22:
			out += (randf() * 2.0 - 1.0) * 0.18 * clampf((0.22 - t) / 0.22, 0.0, 1.0)
		# .12s 起清鸣（+1/+2 落定）
		var tt: float = maxf(t - 0.12, 0.0)
		out += sin(TAU * 1046.5 * tt) * 0.3 * exp(-tt * 8.0)   # C6
		out += sin(TAU * 1568.0 * tt) * 0.16 * exp(-tt * 10.0)  # G6
		return out)

## v0.114 蒸汽水房 · 炸毁：低压爆裂 + 长泄气 + 低频轰。
func _steam_burst() -> AudioStreamWAV:
	return _render(0.9, func(t: float) -> float:
		var out: float = 0.0
		# 爆点
		out += sin(TAU * 78.0 * t) * 0.5 * exp(-t * 6.0)
		out += (randf() * 2.0 - 1.0) * 0.55 * exp(-t * 8.0)
		# 泄气：0.1s 起的长嘶
		if t > 0.1:
			out += (randf() * 2.0 - 1.0) * 0.16 * exp(-(t - 0.1) * 2.2)
		return out)
