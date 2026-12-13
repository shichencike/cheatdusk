extends Control
## 设置界面 —— 忠实迁移 JS 版 showSettings()：存档导出/导入 + 返回。
## 设计文档 3.5 的音频/画面/游戏性选项属后续阶段；本阶段先接存档迁移（静态站点的核心诉求）。

var _panel: VBoxContainer = null
var _toast: Label = null
var _file_dialog: FileDialog = null

func _ready() -> void:
	_panel = UIFactory.make_panel_layer(self)
	_panel.add_child(UIFactory.title("设置", 30))
	_panel.add_child(UIFactory.body_text("游戏为纯静态站点，存档保存在本地。"))
	_panel.add_child(UIFactory.body_text("可用下方按钮导出/导入存档文件，用于备份与换设备迁移。"))

	var export_btn := UIFactory.button("导出存档")
	export_btn.name = "ExportButton"
	export_btn.pressed.connect(_on_export)
	_panel.add_child(export_btn)

	var import_btn := UIFactory.button("导入存档")
	import_btn.name = "ImportButton"
	import_btn.pressed.connect(_on_import)
	_panel.add_child(import_btn)

	_build_audio_section()

	var fxlab := UIFactory.button("特效实验室（FX Lab）")
	fxlab.name = "FXLabButton"
	fxlab.pressed.connect(func(): SceneRouter.navigate("fxlab"))
	_panel.add_child(fxlab)

	var back := UIFactory.button("返回")
	back.name = "BackButton"
	back.pressed.connect(func(): SceneRouter.back())
	_panel.add_child(back)

	_toast = Label.new()
	_toast.name = "Toast"
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 15)
	_toast.add_theme_color_override("font_color", UIFactory.C_GREEN_HI)
	_toast.modulate.a = 0.0
	_panel.add_child(_toast)

	_file_dialog = FileDialog.new()
	_file_dialog.name = "FileDialog"
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_USERDATA
	_file_dialog.filters = PackedStringArray(["*.json ; JSON 存档"])
	add_child(_file_dialog)
	_file_dialog.file_selected.connect(_on_file_selected)

# ---------- v0.119 音频设置 ----------
var _audio_groups: Dictionary = {}   # key -> {"buttons":{}, "row":Control}
var _volume_slider: HSlider = null

func _build_audio_section() -> void:
	_panel.add_child(UIFactory.body_text("音频（真人作曲 CC0 + 原创程序化环境音，署名见规则）"))
	var prefs: Dictionary = {}
	var meta := get_node_or_null("/root/MetaStore")
	if meta != null and meta.has_method("get_audio_prefs"):
		prefs = meta.call("get_audio_prefs")

	# 三个开关：背景音乐 / 环境音 / 操作音效
	var rows: Array = [
		["amb_music", "背景音乐", bool(prefs.get("amb_music", true))],
		["amb_air", "环境音", bool(prefs.get("amb_air", true))],
		["sfx_enabled", "操作音效", bool(prefs.get("sfx_enabled", true))],
	]
	for spec in rows:
		var key: String = String(spec[0])
		var val: bool = bool(spec[2])
		var grp: Array = UIFactory.choice_group(["on", "off"], {"on": "开", "off": "关"}, "on" if val else "off")
		var row: Control = grp[0]
		var buttons: Dictionary = grp[1]
		row.name = "Audio_%s" % key
		# 标签放左侧
		var row_hb := HBoxContainer.new()
		row_hb.alignment = BoxContainer.ALIGNMENT_CENTER
		var lbl := UIFactory.body_text(String(spec[1]))
		lbl.custom_minimum_size = Vector2(120, 0)
		row_hb.add_child(lbl)
		row_hb.add_child(row)
		_panel.add_child(row_hb)
		UIFactory.mark_selected(buttons, "on" if val else "off")
		_audio_groups[key] = {"buttons": buttons, "row": row_hb, "selected": "on" if val else "off"}
		for bv in buttons.keys():
			buttons[bv].pressed.connect(func(): _on_audio_toggle(key, bv == "on"))

	# 音量滑块
	var vol_hb := HBoxContainer.new()
	vol_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	var vol_lbl := UIFactory.body_text("总音量")
	vol_lbl.custom_minimum_size = Vector2(120, 0)
	vol_hb.add_child(vol_lbl)
	_volume_slider = HSlider.new()
	_volume_slider.name = "VolumeSlider"
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 1.0
	_volume_slider.step = 0.05
	_volume_slider.value = float(prefs.get("amb_master", 0.8))
	_volume_slider.custom_minimum_size = Vector2(280, 40)
	vol_hb.add_child(_volume_slider)
	_panel.add_child(vol_hb)
	_volume_slider.value_changed.connect(_on_volume_changed)

func _on_audio_toggle(key: String, on: bool) -> void:
	var grp: Dictionary = _audio_groups.get(key, {})
	if not grp.is_empty():
		grp["selected"] = "on" if on else "off"
		UIFactory.mark_selected(grp.get("buttons", {}), grp["selected"])
	# 应用到运行时
	if key == "amb_music":
		var amb := get_node_or_null("/root/AmbienceDirector")
		if amb != null and amb.has_method("set_music_enabled"):
			amb.call("set_music_enabled", on)
	elif key == "amb_air":
		var amb := get_node_or_null("/root/AmbienceDirector")
		if amb != null and amb.has_method("set_air_enabled"):
			amb.call("set_air_enabled", on)
	elif key == "sfx_enabled":
		var sfx := get_node_or_null("/root/AudioDirector")
		if sfx != null and sfx.has_method("set_enabled"):
			sfx.call("set_enabled", on)
	_save_audio_prefs()

func _on_volume_changed(v: float) -> void:
	var amb := get_node_or_null("/root/AmbienceDirector")
	if amb != null and amb.has_method("set_master_volume"):
		amb.call("set_master_volume", v)
	var sfx := get_node_or_null("/root/AudioDirector")
	if sfx != null and sfx.has_method("set_master_volume"):
		sfx.call("set_master_volume", v)
	_save_audio_prefs()

func _save_audio_prefs() -> void:
	var meta := get_node_or_null("/root/MetaStore")
	if meta == null or not meta.has_method("set_audio_prefs"):
		return
	var p := {"sfx_enabled": true, "amb_master": 0.8}
	for key in _audio_groups.keys():
		var grp: Dictionary = _audio_groups[key]
		p[key] = String(grp.get("selected", "on")) == "on"
	if _volume_slider != null:
		p["amb_master"] = _volume_slider.value
	meta.call("set_audio_prefs", p)

func _on_export() -> void:
	var save := get_node_or_null("/root/SaveStore")
	if save == null:
		_show_toast("存档系统不可用")
		return
	var data: String = save.call("export_to_string", "auto")
	if data.is_empty():
		_show_toast("没有可导出的存档")
		return
	if OS.has_feature("web"):
		_export_web(data)
	else:
		var path := "user://lishanmingye-save.json"
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			_show_toast("导出失败")
			return
		f.store_string(data)
		f.close()
		_show_toast("已导出到 %s" % ProjectSettings.globalize_path(path))
	_log("info", "导出存档，%d 字节" % data.length())

func _export_web(data: String) -> void:
	# base64 编码后经浏览器 Blob 下载，避开 JS 字符串转义问题。
	var b64 := Marshalls.raw_to_base64(data.to_utf8_buffer())
	var js := """
	(function(){{
	  var b64 = '{b64}';
	  var bin = atob(b64);
	  var bytes = new Uint8Array(bin.length);
	  for (var i=0;i<bin.length;i++) bytes[i]=bin.charCodeAt(i);
	  var blob = new Blob([bytes], {{type:'application/json'}});
	  var a = document.createElement('a');
	  a.href = URL.createObjectURL(blob);
	  a.download = '黎善明夜-存档.json';
	  a.click();
	  URL.revokeObjectURL(a.href);
	}})();
	""".replace("{b64}", b64)
	if JavaScriptBridge.has_method("eval"):
		JavaScriptBridge.eval(js)
		_show_toast("已下载存档文件")

func _on_import() -> void:
	_file_dialog.popup_centered(Vector2(720, 480))

func _on_file_selected(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_show_toast("读取文件失败")
		return
	var text := f.get_as_text()
	f.close()
	var save := get_node_or_null("/root/SaveStore")
	if save == null or not bool(save.call("import_from_string", text)):
		_show_toast("存档文件无效")
		return
	_show_toast("存档已导入，点「继续」读取")

func _show_toast(msg: String) -> void:
	_toast.text = msg
	var tw := create_tween()
	tw.tween_property(_toast, "modulate:a", 1.0, 0.2)
	tw.tween_interval(2.0)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.4)

func _log(level: String, msg: String) -> void:
	var l := get_node_or_null("/root/Logger")
	if l != null:
		l.call("write", level, "storage", msg)
