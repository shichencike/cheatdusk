extends Node
## v0.123 氛围层 —— 真人整曲优先 + 原创多轨拼接回退 + 环境音 + 双缓冲交叉 + 首领动态分层。
##
## 用户定调（v0.123）：音乐 = 很多素材 + 很多音轨拼接。公共真人曲"找的不适合"时，
##   就自己原创——原创不是单薄降级音，而是多声部编曲，每首都有自己的用武之地：
##   - 自动回退：真人曲文件缺失/加载失败 → 该场景落回原创编曲；
##   - 手动覆盖：set_scene_original(scene,true) 把不适合的场景改用原创，可随时撤销。
##
## 取证锚点（docs/考证档案/音频氛围层-原作取证与程序化落地.md）：
##   - 作曲 Jonah Senzel：第一章 = "guitars, folk music, traditional tunings" + "the creepiness
##     of something being outside while you're inside" —— 温暖篝火里透出外面的诡异；
##   - IGF 2022 Excellence in Audio；TV Tropes 逐曲：Deathcard Cabin 孤独班卓琴 / Leshy's Theme
##     低沉轰鸣 / The Moon 类警报底噪 / 每 boss 专属背景噪音；风声树枝是"被困"感的一半。
##
## 铁律（与 AudioDirector 同源）：
##   1) 不用原作任何音频素材；CC0 真人曲为公共领域贡献（见 CC0真人选曲与署名档案）；
##   2) 懒加载缓存（用到才生成/加载），headless / Web / APK 全可用；
##   3) 任何合成/播放失败静默吞掉，绝不影响玩法（无音频设备也安全）；
##   4) 无缝：整曲掐头去尾+交叉淡化，程序化层 wrap-crossfade，切换用双缓冲真交叉（无静音谷）。
##
## 分层：
##   - track（CC0 真人整曲，主旋律）/ air（程序化风·火焰·轰鸣，叠加垫底）
##   - music（原创多声部编曲，真人曲缺失/不适合时上位）/ intensity（首领战随回合递增的心跳鼓点层）
## 每轨一对 player 做 gapless 交叉切换；air/intensity 独立于曲目开关。
## 场景 key：menu / map / battle（普通战）/ boss（首领战）/ node / ritual。

const RATE := 22050
const SCENES: Array[String] = ["menu", "map", "battle", "boss", "node", "ritual"]
const FADE := 1.2

# CC0 真人作曲整曲（OpenGameArt，公共领域贡献，可商用/可改/无需署名）。
# 作者/曲名/来源见 docs/考证档案/音频素材-CC0真人选曲与署名档案.md
const TRACK_PATHS: Dictionary = {
	"menu":   "res://data/audio/menu.ogg",     # Meadow Thoughts · Écrivain · 独竖琴 · 孤独温暖 → 标题
	"map":    "res://data/audio/map.ogg",      # Dark Forest Theme · cynicmusic · 吉他+弦乐 · 悬疑探索 → 地图
	"battle": "res://data/audio/battle.ogg",   # Insistent · yd · dark ambient · 心跳压迫 → 普通战
	"boss":   "res://data/audio/boss.ogg",     # Determined Pursuit · Emma_MA · 管弦号角 · 冲锋 → 首领战
	"node":   "res://data/audio/node.ogg",     # The Old Tower Inn · RandomMind · 中世纪民谣 · 温暖酒馆 → 节点
	"ritual": "res://data/audio/ritual.ogg",   # Vampire's Piano · TAD · 独钢琴 · 孤寂剧情 → 死亡仪式
}

# 原创编曲配方（多轨拼接的"总谱"）：根音 drone、音符 [起秒, 频率, 时值]、衰减、增益。
# 音阶取 D 多利亚 / 小调五声，贴合第一章"民间木吉他 + 外界诡异"取证基调。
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
	"boss": {  # 比 battle 更低更密的号角式持续
		"notes": [[0.4, 110.00, 1.0], [1.8, 146.83, 1.0], [3.4, 110.00, 1.0], [5.0, 164.81, 1.0]],
		"drone": 55.00, "decay": 7.0, "gain": 0.22, "drone_gain": 0.26,
	},
}

# ---------------- 状态 ----------------
var _cache: Dictionary = {}          # scene -> {"music": AudioStreamWAV, "air": AudioStreamWAV}
var _tracks: Dictionary = {}         # scene -> AudioStreamOggVorbis（懒加载，失败缓存 null）
var _intensity_cache: Dictionary = {}  # level(1..3) -> AudioStreamWAV

# 每轨一对 player + 活跃标记，做 gapless 交叉。当前 active 一律由 _active(key) 查询。
var _pairs: Dictionary = {}
var _tweens: Dictionary = {}

var _cur: String = ""
var _music_on: bool = true
var _air_on: bool = true
var _master: float = 0.8
var _music_db: float = -7.0
var _air_db: float = -14.0
var _track_db: float = -9.0
var _intensity_db: float = -18.0
var _bound: bool = false
var _use_real: bool = true
var _real_ok: bool = false            # 本次播放是否真的用上真人曲（随场景同步，非全局脏标志）
var _original_scenes: Dictionary = {}  # scene -> true：该场景被显式改用原创（真人曲"不适合"时）
var _boss_intensity_level: int = 0
var _last_duck_key: String = ""       # 自检用：最近一次音量/开关操作作用的轨名

func _ready() -> void:
	_ensure_pairs()
	call_deferred("_bind_router")
	call_deferred("_load_prefs")
	var l := get_node_or_null("/root/Logger")
	if l != null:
		l.call("write", "info", "audio", "氛围层就绪：%d 场景（真人整曲+原创多轨回退+环境叠加+双缓冲交叉+首领分层）" % SCENES.size())

# ---------------- 对外 API ----------------
func play_ambience(scene: String, fade: float = FADE) -> void:
	if not SCENES.has(scene):
		return
	# 离开首领场景重置强度计数，避免残留鼓点层（进入 boss 时保留，由外部按回合推进）。
	if scene != "boss":
		_boss_intensity_level = 0
	if _use_real and not is_scene_original(scene):
		var stream: AudioStream = _track_for(scene)
		if stream != null:
			# 真人整曲（主旋律）+ 程序化环境音床（风/火焰/轰鸣）叠加——原作获奖核心。
			_real_ok = true
			var same_track := scene == _cur and _active("track") != null and _active("track").playing
			if not same_track:
				_cross("track", stream, _track_db if _music_on else -60.0, fade)
			var air_stream: AudioStream = _layers(scene).get("air") if _air_on else null
			_cross("air", air_stream, (_air_db - 8.0) if _air_on else -60.0, fade)
			_cross("music", null, -60.0, fade)
			if scene != "boss":
				_cross("intensity", null, -60.0, fade)
			_cur = scene
			return
	# 原创回退：真人曲不适合/加载失败/被覆盖 → 用多轨拼接的原创曲。
	# 关键修复：这里必须显式 _real_ok=false，否则从真人曲场景切来后标志残留 true，
	# 导致开关/音量/首领分层作用在错误的轨上（v0.123 修复）。
	_real_ok = false
	var layers: Dictionary = _layers(scene)
	if layers.is_empty():
		return
	var same_music := scene == _cur and _active("music") != null and _active("music").playing
	if not same_music:
		_cross("music", layers.get("music"), _music_db if _music_on else -60.0, fade)
	_cross("track", null, -60.0, fade)
	_cross("air", layers.get("air"), _air_db if _air_on else -60.0, fade)
	_cross("intensity", null, -60.0, fade)
	_cur = scene

func stop_ambience(fade: float = FADE) -> void:
	_cur = ""
	_boss_intensity_level = 0
	_real_ok = false
	for key in ["track", "music", "air", "intensity"]:
		_cross(key, null, -60.0, fade)

func current_ambience() -> String:
	return _cur

func has_ambience(scene: String) -> bool:
	return SCENES.has(scene)

## 把某场景改用原创编曲（真人曲"找的不适合"时）；on=false 撤销，回到真人曲。
## 若当前正在播该场景，立即重切保证状态一致。
func set_scene_original(scene: String, on: bool) -> void:
	if not SCENES.has(scene):
		return
	if on:
		_original_scenes[scene] = true
	else:
		_original_scenes.erase(scene)
	if _cur == scene:
		var s := _cur
		_cur = ""
		play_ambience(s, 0.6)

func is_scene_original(scene: String) -> bool:
	return _original_scenes.has(scene)

func original_scenes() -> Array:
	return _original_scenes.keys()

## 首领战动态分层：level 0=无 / 1=低 / 2=中 / 3=高（心跳鼓点随回合递增）。
## 真人与原创两种模式都生效（首领动态反馈属于"用武之地"的一部分）。重复 level 不重启。
func set_boss_intensity(level: int) -> void:
	if _cur != "boss":
		return
	level = clampi(level, 0, 3)
	if level == _boss_intensity_level:
		return
	_boss_intensity_level = level
	if level == 0:
		_cross("intensity", null, -60.0, 1.0)
		return
	var stream := _intensity_for(level)
	var db := _intensity_db + float(level - 1) * 2.5
	_cross("intensity", stream, db, 1.2)

func boss_intensity_level() -> int:
	return _boss_intensity_level

## 自检用：返回各轨当前 active player 的播放状态（headless 探针走正规 API，避免 get 私有字段）。
func debug_track_state() -> Dictionary:
	_ensure_pairs()
	var out: Dictionary = {}
	for key in ["track", "music", "air", "intensity"]:
		var p := _active(key)
		out[key] = {
			"playing": p != null and is_instance_valid(p) and p.playing,
			"has_stream": p != null and is_instance_valid(p) and p.stream != null,
			"volume_db": p.volume_db if (p != null and is_instance_valid(p)) else -60.0,
		}
	out["using_real"] = _real_ok
	out["is_original"] = is_scene_original(_cur)
	out["last_duck"] = _last_duck_key
	return out

func set_music_enabled(on: bool) -> void:
	_music_on = on
	if _cur.is_empty():
		return
	if _real_ok:
		_duck("track", _track_db if on else -60.0, 0.5)
	else:
		_duck("music", _music_db if on else -60.0, 0.5)

func set_air_enabled(on: bool) -> void:
	_air_on = on
	if _cur.is_empty():
		return
	if on:
		var air_stream: AudioStream = _layers(_cur).get("air")
		var db := (_air_db - 8.0) if _real_ok else _air_db
		_cross("air", air_stream, db, 0.5)
	else:
		_cross("air", null, -60.0, 0.5)

func is_music_enabled() -> bool:
	return _music_on

func is_air_enabled() -> bool:
	return _air_on

## master 音量 0..1，按各轨基准换算回 dB；只调音量不打断播放。
func set_master_volume(v: float) -> void:
	_master = clampf(v, 0.0, 1.0)
	_music_db = linear_to_db(clampf(0.45 * _master, 0.0001, 1.0))
	_air_db = linear_to_db(clampf(0.22 * _master, 0.0001, 1.0))
	_track_db = linear_to_db(clampf(0.36 * _master, 0.0001, 1.0))
	_intensity_db = linear_to_db(clampf(0.18 * _master, 0.0001, 1.0))
	if _cur.is_empty():
		return
	if _real_ok:
		_duck("track", _track_db if _music_on else -60.0, 0.3)
		_duck("air", (_air_db - 8.0) if _air_on else -60.0, 0.3)
		if _boss_intensity_level > 0:
			_duck("intensity", _intensity_db + float(_boss_intensity_level - 1) * 2.5, 0.3)
	else:
		_duck("music", _music_db if _music_on else -60.0, 0.3)
		_duck("air", _air_db if _air_on else -60.0, 0.3)

func get_master_volume() -> float:
	return _master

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
	# 重切保证真实曲目/环境层/开关按最新偏好生效。
	if not _cur.is_empty():
		var s := _cur
		_cur = ""
		play_ambience(s, 0.0)

func set_use_real_tracks(on: bool) -> void:
	if _use_real == on:
		return
	_use_real = on
	var s := _cur
	_cur = ""
	if not s.is_empty():
		play_ambience(s, 0.6)

func is_using_real_setting() -> bool:
	return _use_real

func using_real_tracks() -> bool:
	return _use_real and _real_ok

# ---------------- 路由 / 偏好 ----------------
func _bind_router() -> void:
	var r := get_node_or_null("/root/SceneRouter")
	if r == null or _bound or not r.has_signal("navigated"):
		return
	r.connect("navigated", Callable(self, "_on_navigated"))
	_bound = true

func _on_navigated(to: String, _from: String) -> void:
	# overlay（战斗/节点/死亡仪式）不走路由，由各自场景显式切换。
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
	if p.has("sfx_enabled"):
		var sfx := get_node_or_null("/root/AudioDirector")
		if sfx != null and sfx.has_method("set_enabled"):
			sfx.call("set_enabled", bool(p["sfx_enabled"]))

# ---------------- 双缓冲播放编排 ----------------
## 幂等初始化四轨双 player。_ready 调一次；headless SceneTree 探针若在 _ready 前访问，
## 由 _cross/debug 兜底再调，保证任何时序下 player 对都存在。
func _ensure_pairs() -> void:
	for key in ["track", "music", "air", "intensity"]:
		if not _pairs.has(key):
			_make_pair(key)

func _make_pair(key: String) -> void:
	var a := AudioStreamPlayer.new()
	a.name = "Ambience_" + key + "_A"
	a.bus = "Master"
	add_child(a)
	var b := AudioStreamPlayer.new()
	b.name = "Ambience_" + key + "_B"
	b.bus = "Master"
	add_child(b)
	if key == "track":
		a.finished.connect(_on_track_finished)
		b.finished.connect(_on_track_finished)
	_pairs[key] = {"a": a, "b": b, "a_on": true}

func _active(key: String) -> AudioStreamPlayer:
	var pr: Dictionary = _pairs.get(key, {})
	if pr.is_empty():
		return null
	return pr["a"] if bool(pr["a_on"]) else pr["b"]

func _standby(key: String) -> AudioStreamPlayer:
	var pr: Dictionary = _pairs.get(key, {})
	if pr.is_empty():
		return null
	return pr["b"] if bool(pr["a_on"]) else pr["a"]

func _flip(key: String) -> void:
	var pr: Dictionary = _pairs.get(key, {})
	if not pr.is_empty():
		pr["a_on"] = not bool(pr["a_on"])

## gapless 交叉：standby 轨播新流并淡入，active 轨同步淡出后停；交换活跃轨。
## stream=null 表示停止该轨（备用轨从 -60 淡入无意义，直接停 active）。
func _cross(key: String, stream: Variant, target_db: float, fade: float) -> void:
	_ensure_pairs()
	var old := _active(key)
	var new := _standby(key)
	if old == null or new == null or not is_instance_valid(new):
		return
	# 同流同轨不重复触发交叉（避免 ea probe 里重复 play 造成玩家听感跳变）。
	if stream != null and is_instance_valid(old) and old.stream == stream and old.playing:
		return
	if _tweens.has(key):
		var tw0: Tween = _tweens[key]
		if tw0 != null and tw0.is_valid():
			tw0.kill()
	# 树内判定只影响 play()/tween（headless 探针可能未入树），stream 赋值与轨交换照常执行，
	# 保证逻辑可测；真机 autoload player 始终在树内，播放与交叉完整生效。
	var new_in_tree: bool = new.is_inside_tree()
	# 立即模式（测试/瞬时切换）
	if fade <= 0.0 or not new_in_tree:
		if is_instance_valid(old) and old.playing:
			old.stop()
		if stream != null:
			new.stream = stream
			new.volume_db = target_db
			if new_in_tree:
				new.play()
		else:
			new.stream = null
			new.volume_db = target_db
		_flip(key)
		return
	# 真交叉：new 淡入的同时 old 淡出，全程两轨都有声，无静音谷。
	new.volume_db = -60.0
	if stream != null:
		new.stream = stream
		new.play()
	var tw := create_tween()
	_tweens[key] = tw
	tw.set_parallel(true)
	tw.tween_property(new, "volume_db", target_db, fade)
	if is_instance_valid(old) and old.playing:
		tw.tween_property(old, "volume_db", -60.0, fade)
	tw.set_parallel(false)
	tw.tween_callback(func():
		if stream == null and is_instance_valid(new):
			new.stop()
		if is_instance_valid(old):
			old.stop()
	)
	_flip(key)

## 只调当前活跃轨音量，不换流、不打断（开关/音量用）。
func _duck(key: String, target_db: float, fade: float) -> void:
	_ensure_pairs()
	_last_duck_key = key   # 记录作用轨，供 headless 自检（无音频设备时其余逻辑照常跳过）
	var p := _active(key)
	if p == null or not is_instance_valid(p) or not p.is_inside_tree() or not p.playing:
		return
	if _tweens.has(key):
		var tw0: Tween = _tweens[key]
		if tw0 != null and tw0.is_valid():
			tw0.kill()
	var tw := create_tween()
	_tweens[key] = tw
	tw.tween_property(p, "volume_db", target_db, fade)

func _on_track_finished() -> void:
	# ogg loop=true 一般不触发；兜底确保当前曲目仍在播，避免重播空隙。
	if _cur.is_empty() or not _use_real:
		return
	var p := _active("track")
	if p != null and is_instance_valid(p) and p.is_inside_tree() and not p.playing:
		p.play()

# ---------------- 懒加载 / 合成 ----------------
func _track_for(scene: String) -> AudioStream:
	if not _tracks.has(scene):
		var path: String = TRACK_PATHS.get(scene, "")
		if path.is_empty() or not ResourceLoader.exists(path):
			_tracks[scene] = null
		else:
			var s: AudioStream = load(path) as AudioStream
			if s is AudioStreamOggVorbis:
				(s as AudioStreamOggVorbis).loop = true
			_tracks[scene] = s
	return _tracks.get(scene) as AudioStream

func _layers(scene: String) -> Dictionary:
	if _cache.has(scene):
		return _cache[scene]
	var d := {"music": _build_music(scene), "air": _build_air(scene)}
	_cache[scene] = d
	return d

## 首领战紧张层：低频心跳鼓点，level 越高越密越急；8 秒无缝循环。
func _intensity_for(level: int) -> AudioStreamWAV:
	if not _intensity_cache.has(level):
		_intensity_cache[level] = _build_intensity(level)
	return _intensity_cache[level]

func _build_intensity(level: int) -> AudioStreamWAV:
	var dur := 8.0
	var n := int(RATE * dur)
	var pcm := PackedFloat32Array()
	pcm.resize(n)
	pcm.fill(0.0)
	var kicks: int = 6 + level * 4   # L1=10 / L2=14 / L3=18 拍每 8 秒
	var step := float(n) / float(kicks)
	var base_f := 48.0 + float(level) * 7.0
	for k in range(kicks):
		var s0 := int(k * step)
		var ln := int(0.22 * float(RATE))
		for j in range(ln):
			var idx := s0 + j
			if idx >= n:
				break
			var lt := float(j) / float(RATE)
			var env: float = exp(-lt * 18.0)
			pcm[idx] += (sin(TAU * base_f * lt) * 0.85 + sin(TAU * base_f * 2.0 * lt) * 0.15) * env * 0.5
	return _to_stream(_loopify(pcm))

# ---------------- 合成原语：多轨拼接 ----------------
## 原创曲 = 若干独立"音轨"在同一时间轴上拼接混合，每首按其配方长成自己的样子：
##   ① 持续低音 drone（含五度泛音 + 缓慢起伏）  ② 分解琶音 arp（三音一组循环）
##   ③ 主旋律 voice（带失谐/三次泛音的拨弦包络）  ④ 场景环境音 air（风/火焰/轰鸣，见 _build_air）
## 这正是"音乐 = 很多素材 + 很多音轨拼接"的落地；不同配方 = 不同"用武之地"。
func _build_music(scene: String) -> AudioStreamWAV:
	var dur := 8.0
	var n := int(RATE * dur)
	var pcm := PackedFloat32Array()
	pcm.resize(n)
	pcm.fill(0.0)
	var rec: Dictionary = RECIPES.get(scene, RECIPES["menu"])
	var f0: float = float(rec["drone"])
	# ① drone 层：整数周期对齐保证循环闭合，五度泛音 + 0.25Hz 起伏做出"外面在呼吸"的不安。
	var cycles := maxi(int(round(f0 * dur)), 1)
	var df: float = float(cycles) / dur
	var dg: float = float(rec["drone_gain"])
	for i in range(n):
		var t: float = float(i) / float(RATE)
		var am: float = 1.0 + 0.12 * sin(TAU * 0.25 * t)
		pcm[i] += (sin(TAU * df * t) + 0.3 * sin(TAU * df * 2.0 * t)) * am * dg
	# ② 分解琶音层：把根音上方大三度/五度/八度拆成循环音型，铺出"木质弹拨"织体。
	_add_arpeggio(pcm, f0, rec, dur)
	# ③ 主旋律层：带轻微失谐(+0.7%)与三次泛音的拨弦包络，逐音落在不同时值上。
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

## 分解琶音：根音上方 [大三度 5/4, 五度 3/2, 八度 2] 以 0.5s 音型循环，
## 每音用独立包络叠加，构成与主旋律错开的第二织体层。
func _add_arpeggio(pcm: PackedFloat32Array, f0: float, rec: Dictionary, dur: float) -> void:
	var ratios: Array[float] = [1.25, 1.5, 2.0, 1.5]
	var step := 0.5
	var ag: float = float(rec.get("drone_gain", 0.10)) * 0.55
	var count := int(dur / step)
	for k in range(count):
		var f: float = f0 * 4.0 * ratios[k % ratios.size()]
		var s0 := int(float(k) * step * float(RATE))
		var ln := int(0.55 * float(RATE))
		for j in range(ln):
			var idx := s0 + j
			if idx >= pcm.size():
				break
			var lt: float = float(j) / float(RATE)
			var e: float = exp(-lt * 6.5)
			pcm[idx] += (sin(TAU * f * lt) + 0.22 * sin(TAU * 2.0 * f * lt)) * e * ag

func _build_air(scene: String) -> AudioStreamWAV:
	var dur := 8.0
	var n := int(RATE * dur)
	var pcm := PackedFloat32Array()
	pcm.resize(n)
	pcm.fill(0.0)
	# [风幅, 火焰噼啪, 低频轰鸣]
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
	var rf: float = float(maxi(int(round(48.0 * dur)), 1)) / dur
	for i in range(n):
		var t: float = float(i) / float(RATE)
		lp += ((randf() * 2.0 - 1.0) - lp) * 0.02
		var gust: float = 0.55 + 0.45 * sin(TAU * 0.25 * t)
		pcm[i] += lp * wind_amp * gust
		if rumble > 0.0:
			pcm[i] += sin(TAU * rf * t) * rumble * (0.7 + 0.3 * sin(TAU * 0.125 * t))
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

## Wrap-crossfade：尾部 fade 段等功率混进头部，消除循环点爆音。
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
