extends Node
## 对话导演（autoload）—— 纯逻辑层：注册序列、逐句推进、逐字显示节奏、发信号。
## 不持有任何 UI 节点；呈现完全交给订阅信号的 DialogueBox。可 headless 测试。
## 致敬原作：台词逐句推进、无配音（本阶段静音，只做字幕）；说话者默认该序列的 speaker。

signal dialogue_started(sequence_id: String, title: String)
signal line_began(speaker: String, text: String, index: int, total: int)
signal line_typing(index: int, shown_chars: int, total_chars: int)  # 逐字进度（UI 与自检用）
signal line_completed(index: int)
signal dialogue_finished(sequence_id: String, on_finish: String)

## 逐字速度：每秒字数。原作字幕逐字浮现，此处可配置，静音阶段仅驱动视觉。
var chars_per_second: float = 24.0

var _sequences: Dictionary = {}   # id -> DialogueSequence
var _active: DialogueSequence = null
var _line_index: int = -1
var _typed_chars: int = 0
var _elapsed: float = 0.0
var _running: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	# 内置对话数据（设计文档 3.4 定稿台词）：教程战 + 结局
	register(TutorialDialogue.build())
	register(EndingDialogue.build())

func _process(delta: float) -> void:
	if not _running or _active == null:
		return
	var line := _active.get_line(_line_index)
	if line == null:
		return
	var total := line.text.length()
	if _typed_chars >= total:
		return  # 等玩家确认推进
	_elapsed += delta * chars_per_second
	var new_chars := mini(int(_elapsed), total)
	if new_chars != _typed_chars:
		_typed_chars = new_chars
		line_typing.emit(_line_index, _typed_chars, total)

# ---------- 注册 ----------
func register(seq: DialogueSequence) -> bool:
	if seq == null or seq.id.is_empty():
		return false
	if _sequences.has(seq.id):
		push_error("DialogueDirector: 重复 id %s" % seq.id)
		return false
	_sequences[seq.id] = seq
	return true

func register_all(seqs: Array) -> bool:
	# 批量注册，冲突回滚（与 Registry.gd 一致）
	for seq in seqs:
		if seq == null or _sequences.has(seq.id):
			return false
	for seq in seqs:
		_sequences[seq.id] = seq
	return true

func has(sequence_id: String) -> bool:
	return _sequences.has(sequence_id)

func get_sequence(sequence_id: String) -> DialogueSequence:
	return _sequences.get(sequence_id) as DialogueSequence

func all_ids() -> Array:
	return _sequences.keys()

# ---------- 播放控制 ----------
func play(sequence_id: String) -> bool:
	var seq := get_sequence(sequence_id)
	if seq == null or seq.line_count() == 0:
		push_warning("DialogueDirector: 无可用序列 %s" % sequence_id)
		return false
	_active = seq
	_line_index = -1
	_running = true
	dialogue_started.emit(seq.id, seq.title)
	_advance_line()
	return true

## 按阶段播放：从某序列里筛出指定 stage 的句子临时成段播放。
## 教学战分 7 段，战斗系统做好后按教学阶段调用；本阶段先备好接口。
func play_stage(sequence_id: String, stage: String) -> bool:
	var seq := get_sequence(sequence_id)
	if seq == null:
		return false
	var subset: Array[DialogueLine] = []
	for line in seq.lines:
		if line.stage == stage:
			subset.append(line)
	if subset.is_empty():
		return false
	_active = DialogueSequence.create(seq.id + ":" + stage, seq.title, subset, seq.on_finish)
	_line_index = -1
	_running = true
	dialogue_started.emit(_active.id, _active.title)
	_advance_line()
	return true

## 推进到下一句；若当前句还没显示完，先补完（点击跳过逐字动画）。
func advance() -> void:
	if not _running or _active == null:
		return
	var line := _active.get_line(_line_index)
	if line != null and _typed_chars < line.text.length():
		_typed_chars = line.text.length()
		line_typing.emit(_line_index, _typed_chars, line.text.length())
		return
	_advance_line()

func _advance_line() -> void:
	_line_index += 1
	if _line_index >= _active.line_count():
		_finish()
		return
	var line := _active.get_line(_line_index)
	_typed_chars = 0
	_elapsed = 0.0
	line_began.emit(line.speaker, line.text, _line_index, _active.line_count())

func _finish() -> void:
	var sid := _active.id
	var act := _active.on_finish
	_running = false
	_active = null
	_line_index = -1
	_typed_chars = 0
	dialogue_finished.emit(sid, act)

func stop() -> void:
	# 中断（不触发 on_finish），用于场景切换前清场
	_running = false
	_active = null
	_line_index = -1
	_typed_chars = 0

# ---------- 查询（自检/调试用） ----------
func is_running() -> bool:
	return _running

func current_index() -> int:
	return _line_index

func current_line() -> DialogueLine:
	if _active == null:
		return null
	return _active.get_line(_line_index)

func typed_chars() -> int:
	return _typed_chars

## 不推进地强制显示完当前句（自检用，跳过计时等待）。
func force_complete_line() -> void:
	if not _running or _active == null:
		return
	var line := _active.get_line(_line_index)
	if line == null:
		return
	_typed_chars = line.text.length()
	line_typing.emit(_line_index, _typed_chars, line.text.length())
