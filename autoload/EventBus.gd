extends Node
## 全局信号总线 —— 接替 JS 版 src/core/signal.js。
## 逻辑层只发信号，视图层只订阅，二者不直接互相持有引用。
## 骨架阶段先声明第 1 章战斗/流程会用到的契约信号，实现阶段再补充。

# ---- 流程 ----
signal game_started(player_name: String, difficulty: String)
signal chapter_entered(chapter_index: int)
signal chapter_completed(chapter_index: int)
signal returned_to_menu()

# ---- 战斗 ----
signal battle_started(encounter_id: String)
signal card_played(card_id: String, slot: int)
signal sacrifice_committed(removed_card_ids: Array)
signal scale_changed(net_value: int)          # 天平净差，范围 -5..+5
signal resources_changed(snapshot: Dictionary) # {blood, bone, fuel, energy}
signal bell_rung()
signal battle_finished(result: String)        # "win" / "lose"

# ---- 视图反馈 ----
signal fx_requested(fx_id: String, payload: Dictionary)
signal log_emitted(level: int, message: String)

func emit_log(level: int, message: String) -> void:
	log_emitted.emit(level, message)
