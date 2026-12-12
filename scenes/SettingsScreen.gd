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
