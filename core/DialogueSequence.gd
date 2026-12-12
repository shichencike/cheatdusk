class_name DialogueSequence
extends RefCounted
## 一段完整对话（队列）—— 机制无关：只持有一串 DialogueLine + 完成后的回调动作标识。
## on_finish 是字符串动作 key（如 "enter_map"/"show_ending"），由上层决定做什么，本类不执行。

var id: String = ""
var title: String = ""
var on_finish: String = ""
var lines: Array[DialogueLine] = []

static func create(p_id: String, p_title: String, p_lines: Array[DialogueLine], p_on_finish: String = "") -> DialogueSequence:
	var seq := DialogueSequence.new()
	seq.id = p_id
	seq.title = p_title
	seq.lines = p_lines
	seq.on_finish = p_on_finish
	return seq

func line_count() -> int:
	return lines.size()

func get_line(index: int) -> DialogueLine:
	if index < 0 or index >= lines.size():
		return null
	return lines[index]

func to_dict() -> Dictionary:
	var arr: Array = []
	for line in lines:
		arr.append(line.to_dict())
	return {"id": id, "title": title, "on_finish": on_finish, "lines": arr}

static func from_dict(d: Dictionary) -> DialogueSequence:
	var arr: Array = []
	for item in d.get("lines", []):
		if typeof(item) == TYPE_DICTIONARY:
			arr.append(DialogueLine.from_dict(item))
	return create(
		String(d.get("id", "")),
		String(d.get("title", "")),
		arr,
		String(d.get("on_finish", ""))
	)
