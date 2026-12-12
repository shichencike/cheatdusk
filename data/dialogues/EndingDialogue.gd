class_name EndingDialogue
extends RefCounted
## 结局对话数据 —— 忠实录入设计文档 3.4.2（用户定稿，含用户原话最终台词）。
## 三段：胜负已定 / 打牌的快乐 / 收尾。基调轻松温暖，不做沉重真相揭露。
## 动作提示（放下牌、笑、烛火晃）作为 meta 保留，静音阶段只显示台词。

const SPEAKER := "黄昏"

static func build() -> DialogueSequence:
	var lines: Array[DialogueLine] = []

	# ① 胜负已定
	lines.append(DialogueLine.create(SPEAKER, "……好。这一局，是你赢了。", "win", {"action": "放下最后一张牌，看了很久，然后笑了"}))
	lines.append(DialogueLine.create(SPEAKER, "好久没被逼到这一步了。你打得不赖。", "win"))

	# ② 打牌的快乐
	lines.append(DialogueLine.create(SPEAKER, "我跟你说实话——赢不赢的，我其实没那么在意。", "joy"))
	lines.append(DialogueLine.create(SPEAKER, "有人肯坐下来，陪我把这一局认认真真打完，这夜就不算白过。", "joy"))
	lines.append(DialogueLine.create(SPEAKER, "牌摆上桌，秤动起来，就这么简单。打牌本身就是快乐，不需要什么理由。", "joy"))

	# ③ 收尾（最终台词，用户原话）
	lines.append(DialogueLine.create(SPEAKER, "黄昏永不褪色，所以你想再来一把吗？如果要的话，那么就开新游戏吧。", "final", {"action": "烛火轻轻一晃。画面停在牌桌上。"}))

	return DialogueSequence.create("ending", "天亮之前", lines, "ending_done")
