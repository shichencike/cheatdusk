extends Node
## v0.119 氛围层 —— 程序化原创背景音乐 + 环境音（此前本作只有一次性音效，无 BGM 层）。
##
## 取证锚点（docs/考证档案/音频氛围层-原作取证与程序化落地.md）：
##   - 作曲 Jonah Senzel：第一章 = "guitars, folk music, traditional tunings" + "the creepiness
##     of something being outside while you're inside" —— 温暖篝火里透出外面的诡异；
##   - IGF 2022 Excellence in Audio；TV Tropes 逐曲：Deathcard Cabin 孤独班卓琴 / Leshy's Theme
##     低沉轰鸣 / The Moon 类警报底噪 / 每 boss 专属背景噪音；风声树枝是"被困"感的一半。
##
## 铁律（与 AudioDirector 同源）：
##   1) 完全程序化合成原创 PCM16 —— 不用原作任何音频素材；
##   2) 零外部资源、懒加载缓存（用到才生成），headless / Web / APK 全可用；
##   3) 任何合成/播放失败静默吞掉，绝不影响玩法（无音频设备也安全）；
##   4) 无缝 loop：wrap-crossfade 消除循环点爆音（噪声层也能首尾相接）。
##
## 分层：music（拨弦 + 低音 drone）+ air（风 / 火焰 / 低频轰鸣），两层各一 player、独立开关。
## 场景 key：menu（标题/菜单）/ map（地图）/ battle（普通战）/ boss（首领战）/ node（节点篝火）/ ritual（死亡仪式）。

const RATE := 22050
# v0.121：首领战从 battle 独立成第 6 槽，让每首真人曲各司其职。
const SCENES: Array[String] = ["menu", "map", "battle", "boss", "node", "ritual"]
const FADE := 1.2

# v0.121 CC0 真人作曲整曲（OpenGameArt，公共领域贡献，可商用/可改/无需署名）。
# 六首真人曲各有情绪指纹（见 v121 波形/频谱取证），一人一曲一时刻；程序化合成留作加载失败降级。
# 作者/曲名/来源见 docs/考证档案/音频素材-CC0真人选曲与署名档案.md
const TRACK_PATHS: Dictionary = {
	"menu":   "res://data/audio/menu.ogg",     # Meadow Thoughts · Écrivain · 独竖琴 · 孤独温暖 → 标题
	"map":    "res://data/audio/map.ogg",      # Dark Forest Theme · cynicmusic · 吉他+弦乐 · 悬疑探索 → 地图
	"battle": "res://data/audio/battle.ogg",   # Insistent · yd · dark ambient · 心跳压迫 → 普通战
	"boss":   "res://data/audio/boss.ogg",     # Determined Pursuit · Emma_MA · 管弦号角 · 冲锋压迫 → 首领战
	"node":   "res://data/audio/node.ogg",     # The Old Tower Inn · RandomMind · 中世纪民谣 · 温暖酒馆 → 篝火节点
	"ritual": "res://data/audio/ritual.ogg",   # Vampire's Piano · TAD · 独钢琴 · 孤寂剧情 → 死亡仪式
}

# 场景配方：音符 [起秒, 频率, 时值]（D 多利亚 / 小调五声），drone 基频，衰减，音高增益。
# 全部忠于"拨弦民谣 + 温暖里透出诡异"：不用阴森音色，用稀疏、留白、低音持续。
const RECIPES: Dictionary = {
	"menu": {
		"notes": [[0.4, 293.66, 0.7], [1.7, 220.00, 0.7], [3.0, 349.23, 0.7],
			[4.3, 261.63, 0.7], [5.5, 293.66, 0.7], [6.7, 220.00, 0.7]],
		"drone": 73.42, "decay": 5.0, "gain": 0.17, "drone_gain": 0.10,
	},
	"map": {
		"notes": [[0.5, 220.00, 0.7], [1.5, 293.66, 0.7], [2.5, 349.23, 0.7],
			[3.6, 440.00, 0.7], [4.8, 392.00, 0.7], [5.9, 349.23, 0.7], [6.9, 293.66, 0.7]],
		"drone": 73.42, "decay": 5.5, "gain": 0.15, "drone_gain": 0.13,
	},
	"battle": {
		"notes": [[0.6, 146.83, 0.8], [2.2, 146.83, 0.8], [3.8, 110.00, 0.8], [5.6, 146.83, 0.8]],
		"drone": 55.00, "decay": 6.0, "gain": 0.20, "drone_gain": 0.22,
	},
	"node": {
		"notes": [[0.4, 293.66, 0.6], [1.3, 349.23, 0.6], [2.2, 440.00, 0.6], [3.1, 523.25, 0.6],
			[4.2, 440.00, 0.6], [5.2, 349.23, 0.6], [6.2, 293.66, 0.6], [7.0, 349.23, 0.5]],
		"drone": 98.00, "decay": 4.5, "gain": 0.14, "drone_gain": 0.07,
	},
	"ritual": {
		"notes": [[0.5, 293.66, 1.0], [2.2, 349.23, 1.0], [4.0, 440.00, 1.0], [5.8, 523.25, 1.0]],
		"drone": 73.42, "decay": 3.2, "gain": 0.15, "drone_gain": 0.12,
	},
	"boss": {  # v0.121 降级：比 battle 更低更密的号角式持续，模拟管弦压迫
		"notes": [[0.4, 110.00, 1.0], [1.8, 146.83, 1.0], [3.4, 110.00, 1.0], [5.0, 164.81, 1.0]],
		"drone": 55.00, "decay": 7.0, "gain": 0.22, "drone_gain": 0.26,
	},
}

var _cache: Dictionary = {}          # scene -> {"music": AudioStreamWAV, "air": AudioStreamWAV}（程序化降级）
var _tracks: Dictionary = {}         # scene -> AudioStreamOggVorbis（CC0 真实曲目，懒加载）
var _music: AudioStreamPlayer = null
var _air: AudioStreamPlayer = null
var _track: AudioStreamPlayer = null  # v0.120 CC0 整曲轨（与程序化双轨互斥）
var _cur: String = ""
var _music_on: bool = true
var _air_on: bool = true
var _master: float = 0.8
var _music_db: float = -7.0
var _air_db: float = -14.0
var _track_db: float = -9.0
var _bound: bool = false
var _use_real: bool = true           # v0.120 默认优先 CC0 真实曲目；加载失败自动回退程序化
var _real_ok: bool = false           # 本会话至少一首真实曲目加载成功

func _ready() -> void:
	_music = AudioStreamPlayer.new()
	_music.name = "AmbienceMusic"
	_music.bus = "Master"
	add_child(_music)
	_air = AudioStreamPlayer.new()
	_air.name = "AmbienceAir"
	_air.bus = "Master"
	add_child(_air)
	_track = AudioStreamPlayer.new()
	_track.name = "AmbienceTrack"
	_track.bus = "Master"
	add_child(_track)
	_track.finished.connect(_on_track_finished)
	call_deferred("_bind_router")
	call_deferred("_load_prefs")
	var l := get_node_or_null("/root/Logger")
	if l != null:
		l.call("write", "info", "audio", "氛围层就绪：%d 场景（CC0 整曲优先 / 程序化双轨降级）" % SCENES.size())

# ---------------- 对外 API ----------------
## 切换场景氛围。同场景重复调用不打断。fade<=0 立即切换（测试/瞬时）。
func play_ambience(scene: String, fade: float = FADE) -> void:
	if not SCENES.has(scene):
		return
	var playing_key := _cur
	var same := scene == playing_key and (
		(_use_real and _track != null and _track.playing)
		or (not _use_real and _music != null and _music.playing))
	if same:
		return
	_cur = scene
	var stream: AudioStream = _track_for(scene) if _use_real else null
	if stream != null:
		# CC0 真实整曲：停掉程序化双轨，单轨播曲（曲子本身已含完整氛围层）。
		_real_ok = true
		_apply(_music, null, -60.0, fade)
		_apply(_air, null, -60.0, fade)
		_apply(_track, stream, _track_db if _music_on else -60.0, fade)
	else:
		# 降级：无真实素材时回退程序化音乐+环境双轨。
		_apply(_track, null, -60.0, fade)
		var layers: Dictionary = _layers(scene)
		if layers.is_empty():
			return
		_apply(_music, layers.get("music"), _music_db if _music_on else -60.0, fade)
		_apply(_air, layers.get("air"), _air_db if _air_on else -60.0, fade)

## 兜底：正常情况 ogg 设了 loop=true 不会走到这里；若平台 loop 失效，
## finished 时确保当前场景曲目继续播（不重复加载）。
func _on_track_finished() -> void:
	if _cur.is_empty() or not _use_real or _track == null:
		return
	_track.play()

func stop_ambience(fade: float = FADE) -> void:
	_cur = ""
	_apply(_music, null, -60.0, fade)
	_apply(_air, null, -60.0, fade)
	_apply(_track, null, -60.0, fade)

func current_ambience() -> String:
	return _cur

func has_ambience(scene: String) -> bool:
	return SCENES.has(scene)

func set_music_enabled(on: bool) -> void:
	_music_on = on
	_apply(_music, null, _music_db if on else -60.0, 0.5)
	_apply(_track, null, _track_db if on else -60.0, 0.5)   # CC0 整曲轨跟随"背景音乐"开关

func set_air_enabled(on: bool) -> void:
	_air_on = on
	_apply(_air, null, _air_db if on else -60.0, 0.5)

func is_music_enabled() -> bool:
	return _music_on

func is_air_enabled() -> bool:
	return _air_on

## master 音量 0..1，按 music/air/track 各自基准换算回 dB。
func set_master_volume(v: float) -> void:
	_master = clampf(v, 0.0, 1.0)
	_music_db = linear_to_db(clampf(0.45 * _master, 0.0001, 1.0))
	_air_db = linear_to_db(clampf(0.22 * _master, 0.0001, 1.0))
	_track_db = linear_to_db(clampf(0.36 * _master, 0.0001, 1.0))
	if not _cur.is_empty():
		var ts: AudioStream = _track_for(_cur) if _use_real else null
		if ts != null:
			_apply(_track, null, _track_db if _music_on else -60.0, 0.3)
		else:
			_apply(_music, null, _music_db if _music_on else -60.0, 0.3)
			_apply(_air, null, _air_db if _air_on else -60.0, 0.3)

func get_master_volume() -> float:
	return _master

## 给设置界面读写的偏好字典。
func prefs() -> Dictionary:
	return {"amb_music": _music_on, "amb_air": _air_on, "amb_master": _master}

func apply_prefs(p: Dictionary) -> void:
	if p.has("amb_music"):
		_music_on = bool(p["amb_music"])
	if p.has("amb_air"):
		_air_on = bool(p["amb_air"])
	if p.has("amb_master"):
		_master = clampf(float(p["amb_master"]), 0.0, 1.0)
	set_master_volume(_master)
	# 用重切保证真实曲目轨/程序化轨的开关与音量按最新偏好生效。
	if not _cur.is_empty():
		var s := _cur
		_cur = ""
		play_ambience(s, 0.0)

# ---------------- 路由 / 偏好 ----------------
func _bind_router() -> void:
	var r := get_node_or_null("/root/SceneRouter")
	if r == null or _bound or not r.has_signal("navigated"):
		return
	r.connect("navigated", Callable(self, "_on_navigated"))
	_bound = true

func _on_navigated(to: String, _from: String) -> void:
	# overlay（节点/死亡仪式）不走路由，由各自场景显式切换，这里只管主流程场景。
	var s := "menu"
	if to == "map":
		s = "map"
	elif to == "battle" or to == "tutorial":
		s = "battle"
	play_ambience(s)

func _load_prefs() -> void:
	var m := get_node_or_null("/root/MetaStore")
	if m == null or not m.has_method("get_audio_prefs"):
		return
	var p: Dictionary = m.call("get_audio_prefs")
	apply_prefs(p)
	# 一次性音效偏好也在这里统一恢复（AudioDirector 自身不读 meta）。
	if p.has("sfx_enabled"):
		var sfx := get_node_or_null("/root/AudioDirector")
		if sfx != null and sfx.has_method("set_enabled"):
			sfx.call("set_enabled", bool(p["sfx_enabled"]))

# ---------------- 播放编排 ----------------
func _apply(p: AudioStreamPlayer, stream: Variant, target_db: float, fade: float) -> void:
	# 无音频设备 / 节点未入树（headless 探针手动 new）时静默降级，绝不崩玩法。
	if p == null or not is_instance_valid(p) or not p.is_inside_tree():
		return
	if fade <= 0.0:
		if stream != null:
			p.stream = stream
			p.play()
		p.volume_db = target_db
		if stream == null:
			p.stop()
		return
	var tw := create_tween()
	if p.playing:
		tw.tween_property(p, "volume_db", -60.0, fade * 0.35)
	tw.tween_callback(func():
		if not is_instance_valid(p):
			return
		if stream != null:
			p.stream = stream
			p.play()
		p.volume_db = -60.0
		if stream == null:
			p.stop()
	)
	tw.tween_property(p, "volume_db", target_db, fade * 0.65)

## v0.120 懒加载 CC0 整曲；加载失败返回 null（触发程序化降级）。
func _track_for(scene: String) -> AudioStream:
	if not _tracks.has(scene):
		var path: String = TRACK_PATHS.get(scene, "")
		if path.is_empty() or not ResourceLoader.exists(path):
			_tracks[scene] = null
		else:
			var s: AudioStream = load(path) as AudioStream
			# CC0 曲已做掐头去尾+wrap-crossfade，是可无缝循环的片段；开 loop 避免重播空隙。
			if s is AudioStreamOggVorbis:
				(s as AudioStreamOggVorbis).loop = true
			_tracks[scene] = s   # 失败也缓存 null，避免每帧重试
	return _tracks.get(scene) as AudioStream

## 供设置界面/测试查询：本会话是否成功启用了 CC0 真实曲目。
func using_real_tracks() -> bool:
	return _use_real and _real_ok

func set_use_real_tracks(on: bool) -> void:
	if _use_real == on:
		return
	_use_real = on
	var s := _cur
	_cur = ""               # 强制重切
	if not s.is_empty():
		play_ambience(s, 0.6)

func is_using_real_setting() -> bool:
	return _use_real

func _layers(scene: String) -> Dictionary:
	if _cache.has(scene):
		return _cache[scene]
	var mus := _build_music(scene)
	var air := _build_air(scene)
	var d := {"music": mus, "air": air}
	_cache[scene] = d
	return d

# ---------------- 合成原语 ----------------
## 整数周期 drone + 拨弦加法合成 → wrap-crossfade → 可循环 PCM16。
func _build_music(scene: String) -> AudioStreamWAV:
	var dur := 8.0
	var n := int(RATE * dur)
	var pcm := PackedFloat32Array()
	pcm.resize(n)
	pcm.fill(0.0)
	var rec: Dictionary = RECIPES.get(scene, RECIPES["menu"])
	# 低音持续：取整数周期，保证 t=dur 处闭合；慢速 AM 也是整数周期（0.25Hz×8=2 周期）。
	var f0: float = float(rec["drone"])
	var cycles := maxi(int(round(f0 * dur)), 1)
	var df: float = float(cycles) / dur
	var dg: float = float(rec["drone_gain"])
	for i in range(n):
		var t: float = float(i) / float(RATE)
		var am: float = 1.0 + 0.12 * sin(TAU * 0.25 * t)
		pcm[i] += (sin(TAU * df * t) + 0.3 * sin(TAU * df * 2.0 * t)) * am * dg
	# 拨弦音符：加法合成（基频 + 微失谐泛音），快起音指数衰减 = 班卓/吉他的"叮"。
	var decay: float = float(rec["decay"])
	var gain: float = float(rec["gain"])
	for nd in rec["notes"]:
		var t0: float = float(nd[0])
		var f: float = float(nd[1])
		var ndur: float = float(nd[2])
		var s0 := int(t0 * float(RATE))
		var ln := int(ndur * float(RATE))
		for j in range(ln):
			var idx := s0 + j
			if idx >= n:
				break
			var lt: float = float(j) / float(RATE)
			var e: float = exp(-lt * decay)
			var a: float = clampf(lt / 0.004, 0.0, 1.0)
			pcm[idx] += (sin(TAU * f * lt) + 0.45 * sin(TAU * 2.01 * f * lt)
				+ 0.18 * sin(TAU * 3.02 * f * lt)) * e * a * gain
	return _to_stream(_loopify(pcm))

## 环境层：低通噪声风声（慢速阵风 AM）+ 按场景的火焰噼啪 / 低频轰鸣。
func _build_air(scene: String) -> AudioStreamWAV:
	var dur := 8.0
	var n := int(RATE * dur)
	var pcm := PackedFloat32Array()
	pcm.resize(n)
	pcm.fill(0.0)
	# 场景配方：[风幅, 火焰噼啪, 低频轰鸣]
	var a: Array = {
		"menu":   [0.10, 0.35, 0.00],
		"map":    [0.22, 0.00, 0.00],
		"battle": [0.10, 0.00, 0.16],
		"boss":   [0.10, 0.00, 0.24],
		"node":   [0.06, 0.55, 0.00],
		"ritual": [0.20, 0.00, 0.09],
	}.get(scene, [0.12, 0.0, 0.0])
	var wind_amp: float = float(a[0])
	var crackle: float = float(a[1])
	var rumble: float = float(a[2])
	var lp: float = 0.0
	# 阵风 LFO 0.25Hz×8=2 周期闭合；轰鸣取整数周期。
	var rf: float = float(maxi(int(round(48.0 * dur)), 1)) / dur
	for i in range(n):
		var t: float = float(i) / float(RATE)
		lp += ((randf() * 2.0 - 1.0) - lp) * 0.02
		var gust: float = 0.55 + 0.45 * sin(TAU * 0.25 * t)
		pcm[i] += lp * wind_amp * gust
		if rumble > 0.0:
			pcm[i] += sin(TAU * rf * t) * rumble * (0.7 + 0.3 * sin(TAU * 0.125 * t))
	# 火焰噼啪：12 次短噪声爆，时间非线性（先疏后密），被 loopify 包进循环。
	if crackle > 0.0:
		for k in range(12):
			var onset: float = 0.2 + float(k) * 0.58 + float(k * k) * 0.006
			var s0 := int(onset * float(RATE))
			var ln := int(0.02 * float(RATE))
			for j in range(ln):
				var idx := s0 + j
				if idx >= n:
					break
				var lt: float = float(j) / float(RATE)
				pcm[idx] += (randf() * 2.0 - 1.0) * crackle * exp(-lt * 160.0)
	return _to_stream(_loopify(pcm))

## Wrap-crossfade：把尾部 fade 段等功率混进头部，返回长度 L-fade 的新缓冲。
## 循环点 out[L-F-1]→out[0] 即 body[L-F-1]→body[L-F]（原相邻采样），无爆音。
func _loopify(buf: PackedFloat32Array) -> PackedFloat32Array:
	var L := buf.size()
	var F: int = int(0.25 * float(RATE))
	if L <= F * 2 + 2:
		return buf
	var out := PackedFloat32Array()
	out.resize(L - F)
	for j in range(L - F):
		if j < F:
			var w: float = float(j) / float(F)
			out[j] = buf[j] * w + buf[L - F + j] * (1.0 - w)
		else:
			out[j] = buf[j]
	return out

func _to_stream(buf: PackedFloat32Array) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in range(buf.size()):
		var s := int(clampf(buf[i], -1.0, 1.0) * 32767.0)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = buf.size()
	return w
