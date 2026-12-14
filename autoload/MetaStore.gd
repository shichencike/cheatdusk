extends Node
## 轻量元叙事存档 —— 对应 JS 版 localStorage meta（只含开始界面需要的最小元信息）。
## 完整牌组存档（persisted deck / delta）另案落地；这里只持久化解锁状态与玩家名。
## 铁律：新游戏初始灰、玩过一局后解锁，写进 meta 持久保存（刷新/无完整存档也记得）。

const META_PATH := "user://meta.json"

signal meta_changed(key: String, value: Variant)

var data: Dictionary = {}

func _ready() -> void:
	load_meta()

func _log(level: String, message: String) -> void:
	# v0.134：headless 脚本测试里本节点可能手动 new 且未入树，绝对路径会报错——静默降级。
	if not is_inside_tree():
		return
	var l := get_node_or_null("/root/Logger")
	if l != null:
		l.call("write", level, "storage", message)

func load_meta() -> void:
	var defaults := {
		"newGameUnlocked": false,
		"playedOnce": false,
		"playerName": "",
		"wagerLevel": 1,          # 黄昏的赌局当前等级（1 起），跟随新游戏解锁
		"wagerLogsRead": [],      # 已读的黄昏赌局日志 id
		"judgementLineSeen": false,  # v0.130 审判卡首次放置的黄昏台词（跨局只说一次）
		"sacrificeGuideSeen": false, # v0.134 献祭入门引导（走完一次三步后跨局不再弹）
		"audio": {                # v0.119 氛围层偏好（音乐/环境开关 + 总音量）
			"amb_music": true,
			"amb_air": true,
			"amb_master": 0.8,
			"sfx_enabled": true,
		},
	}
	data = defaults.duplicate()
	if FileAccess.file_exists(META_PATH):
		var f := FileAccess.open(META_PATH, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary:
				for k in parsed.keys():
					data[k] = parsed[k]
	_log("info", "meta 载入: newGameUnlocked=%s" % str(data.get("newGameUnlocked", false)))

func save_meta() -> void:
	var f := FileAccess.open(META_PATH, FileAccess.WRITE)
	if f == null:
		_log("error", "meta 写入失败: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()

func is_new_game_unlocked() -> bool:
	return bool(data.get("newGameUnlocked", false))

func has_played_once() -> bool:
	return bool(data.get("playedOnce", false))

func get_player_name() -> String:
	return String(data.get("playerName", ""))

## 黄昏的赌局：当前等级（1 起）。
func get_wager_level() -> int:
	var lv := int(data.get("wagerLevel", 1))
	return maxi(1, lv)

## 达标通关后升一级并持久保存。返回是否真的升级了。
func advance_wager_level() -> bool:
	if get_wager_level() >= 9:
		return false
	var lv := get_wager_level() + 1
	data["wagerLevel"] = lv
	save_meta()
	meta_changed.emit("wagerLevel", lv)
	_log("info", "赌局等级提升到 %d" % lv)
	return true

func set_player_name(value: String) -> void:
	data["playerName"] = value
	save_meta()
	meta_changed.emit("playerName", value)

## v0.130 审判卡黄昏台词：跨存档只说一次。首次返回 true 并落盘，其后恒 false。
func consume_judgement_line() -> bool:
	if bool(data.get("judgementLineSeen", false)):
		return false
	data["judgementLineSeen"] = true
	save_meta()
	meta_changed.emit("judgementLineSeen", true)
	_log("info", "黄昏审判台词已首次播出并落盘")
	return true

func has_seen_judgement_line() -> bool:
	return bool(data.get("judgementLineSeen", false))

## v0.134 献祭入门引导：普通战斗首战走完三步后落盘，跨局不再弹。
func mark_sacrifice_guide_seen() -> void:
	if bool(data.get("sacrificeGuideSeen", false)):
		return
	data["sacrificeGuideSeen"] = true
	save_meta()
	meta_changed.emit("sacrificeGuideSeen", true)
	_log("info", "献祭入门引导已走完并落盘")

func has_seen_sacrifice_guide() -> bool:
	return bool(data.get("sacrificeGuideSeen", false))

## 玩过一局（走完教程/序章）后调用：解锁新游戏并持久保存。
func unlock_new_game() -> void:
	if is_new_game_unlocked():
		return
	data["newGameUnlocked"] = true
	data["playedOnce"] = true
	save_meta()
	meta_changed.emit("newGameUnlocked", true)
	meta_changed.emit("playedOnce", true)
	_log("info", "新游戏已解锁并写入 meta")

## v0.119 音频偏好：氛围层读写 + 一次性音效开关。缺省值兜底防止旧存档缺字段。
func get_audio_prefs() -> Dictionary:
	var p: Dictionary = data.get("audio", {})
	if not p is Dictionary:
		p = {}
	var out := {"amb_music": true, "amb_air": true, "amb_master": 0.8, "sfx_enabled": true}
	for k in out.keys():
		if p.has(k):
			out[k] = p[k]
	return out

func set_audio_prefs(p: Dictionary) -> void:
	var cur: Dictionary = get_audio_prefs()
	for k in p.keys():
		cur[k] = p[k]
	data["audio"] = cur
	save_meta()
	meta_changed.emit("audio", cur)

## 仅测试用：重置解锁状态。
func reset_for_test() -> void:
	data["newGameUnlocked"] = false
	data["playedOnce"] = false
	data["wagerLevel"] = 1
	data["wagerLogsRead"] = []
	data["judgementLineSeen"] = false
	data["sacrificeGuideSeen"] = false
	save_meta()
