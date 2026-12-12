class_name DialogueLine
extends RefCounted
## 对话单句 —— 机制无关的最小数据单元。
## speaker: 说话者名（如"黄昏"）；text: 台词正文；stage: 所属阶段标记（教程战分段用）；
## meta: 扩展位（表情/动作提示等），本阶段不解释，留给内容阶段。

var speaker: String = ""
var text: String = ""
var stage: String = ""
var meta: Dictionary = {}

static func create(p_speaker: String, p_text: String, p_stage: String = "", p_meta: Dictionary = {}) -> DialogueLine:
	var line := DialogueLine.new()
	line.speaker = p_speaker
	line.text = p_text
	line.stage = p_stage
	line.meta = p_meta.duplicate(true)
	return line

func to_dict() -> Dictionary:
	return {
		"speaker": speaker,
		"text": text,
		"stage": stage,
		"meta": meta.duplicate(true),
	}

static func from_dict(d: Dictionary) -> DialogueLine:
	return create(
		String(d.get("speaker", "")),
		String(d.get("text", "")),
		String(d.get("stage", "")),
		d.get("meta", {})
	)
