class_name CreditsCatalog
extends RefCounted
## 开发者与贡献者致谢名单 —— 单一真源（v0.130）。
## 目标：所有署名集中于此，避免"到时候不小心忘记加"。CreditsScreen 与规则页共用。
## 原则：只记真实贡献与真实授权来源；CC0 无需署名但主动致谢；不引用原作任何受版权保护资产。

## 分组结构：{title, entries:[{name, role, note}]}
static func groups() -> Array:
	return [
		{
			"title": "开发者",
			"entries": [
				{"name": "走针", "role": "设计与程序", "note": "本作发起人 / 机制设计 / 实现"},
			],
		},
		{
			"title": "测试员",
			"entries": [
				{"name": "创鼠", "role": "测试", "note": ""},
				{"name": "xyz89073", "role": "测试", "note": ""},
			],
		},
		{
			"title": "美术",
			"entries": [
				{"name": "wudiblus", "role": "画师", "note": ""},
			],
		},
		{
			"title": "音乐（真人作曲 · CC0 公共领域）",
			"entries": [
				{"name": "Écrivain", "role": "标题 · Meadow Thoughts", "note": "OpenGameArt"},
				{"name": "cynicmusic", "role": "地图 · Dark Forest Theme", "note": "OpenGameArt"},
				{"name": "yd", "role": "战斗 · Insistent", "note": "OpenGameArt"},
				{"name": "Emma_MA", "role": "首领 · Determined Pursuit", "note": "OpenGameArt"},
				{"name": "RandomMind", "role": "节点 · The Old Tower Inn", "note": "OpenGameArt"},
				{"name": "TAD", "role": "仪式 · Vampire's Piano", "note": "OpenGameArt"},
			],
		},
		{
			"title": "素材与工具",
			"entries": [
				{"name": "Wikimedia Commons", "role": "19 世纪公共领域木刻版画", "note": "权利过期，零风险"},
				{"name": "Wellcome Collection", "role": "长角羊蚀刻", "note": "CC BY 4.0"},
				{"name": "OpenGameArt.org", "role": "音乐素材平台", "note": "CC0"},
				{"name": "Noto Sans CJK SC", "role": "中文字体", "note": "SIL Open Font License"},
			],
		},
		{
			"title": "致敬",
			"entries": [
				{"name": "《邪恶冥刻》Inscryption", "role": "机制内核灵感", "note": "未使用原作任何美术 / 音乐 / 专名资产"},
			],
		},
		{
			"title": "协作",
			"entries": [
				{"name": "CodeBuddy", "role": "AI 编程协作", "note": "工程实现辅助"},
			],
		},
	]

## 扁平行数（便于测试与布局估算）。
static func total_entries() -> int:
	var n := 0
	for g in groups():
		n += int((g as Dictionary).get("entries", []).size())
	return n
