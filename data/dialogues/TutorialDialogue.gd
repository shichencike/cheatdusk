class_name TutorialDialogue
extends RefCounted
## 教程战对话数据 —— 忠实录入设计文档 3.4.1（用户已定稿的原创台词，平静基调）。
## 七段：落座/献祭/骨头/天平/对位/快赢强制/失败引死亡卡。
## 只提供数据；触发时机由上层按教学阶段调用 DialogueDirector 分段播放。

const SPEAKER := "黄昏"

static func build() -> DialogueSequence:
	var lines: Array[DialogueLine] = []

	# ① 落座
	lines.append(DialogueLine.create(SPEAKER, "来了。", "sit"))
	lines.append(DialogueLine.create(SPEAKER, "坐吧。天还长。", "sit"))
	lines.append(DialogueLine.create(SPEAKER, "我不问你为什么到这儿。坐下的，各有各的缘由。", "sit"))
	lines.append(DialogueLine.create(SPEAKER, "先说好——这一局，你会输。别急。输过一次，才算真正开始。", "sit"))

	# ② 教献祭
	lines.append(DialogueLine.create(SPEAKER, "手里那些牌，想让它站上场，得先有东西腾出位置。", "sacrifice"))
	lines.append(DialogueLine.create(SPEAKER, "看见桌上那只老鼠了？点它一下，它会变红——那是选中了献祭。", "sacrifice"))
	lines.append(DialogueLine.create(SPEAKER, "选中会换来一滴血。血，就是打灰狼这类牌的价钱。献过的造物会永远消失。", "sacrifice"))
	lines.append(DialogueLine.create(SPEAKER, "现在，点老鼠献祭换血，再把灰狼拖到空格。手把手，来。", "sacrifice"))

	# ③ 教骨头
	lines.append(DialogueLine.create(SPEAKER, "有的牌不流血。它们倒下时，留下的是骨头。", "bone"))
	lines.append(DialogueLine.create(SPEAKER, "血当场用尽，骨头能攒着。记住这个分别——它决定你能走多远。", "bone"))

	# ④ 教天平
	lines.append(DialogueLine.create(SPEAKER, "胜负不在你杀了多少，在这里。", "scale"))
	lines.append(DialogueLine.create(SPEAKER, "每一格偏差都算数。攒够五格，这一夜就归我了。", "scale"))
	lines.append(DialogueLine.create(SPEAKER, "所以别只顾着打。先看清秤往哪边沉。", "scale"))

	# ⑤ 教对位
	lines.append(DialogueLine.create(SPEAKER, "牌摆在哪，就打向哪。左边对左边，右边对右边。", "position"))
	lines.append(DialogueLine.create(SPEAKER, "空着的那一格，是你能直击他的缝——也是他能直击你的。", "position"))

	# ⑥ 玩家快要赢时（强制手段，务必让它输）
	lines.append(DialogueLine.create(SPEAKER, "……嗯，比我想的快。", "forced"))
	lines.append(DialogueLine.create(SPEAKER, "抱歉。规矩里没写我不能添牌。", "forced"))
	lines.append(DialogueLine.create(SPEAKER, "天还没亮呢。急什么。", "forced"))

	# ⑦ 玩家输掉 · 引出死亡卡（仅元叙事旧存档）
	lines.append(DialogueLine.create(SPEAKER, "看，我说过的。你会输。", "defeat"))
	lines.append(DialogueLine.create(SPEAKER, "太可惜了，下一次注意，留一张死亡卡，用于纪念吧。", "defeat"))
	lines.append(DialogueLine.create(SPEAKER, "把你的名字写上去。", "defeat"))
	lines.append(DialogueLine.create(SPEAKER, "天快亮了。去歇着吧。下一夜，我们再会。", "defeat"))

	return DialogueSequence.create("tutorial", "教学的这一夜", lines, "tutorial_done")
