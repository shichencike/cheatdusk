# 防 SL 刷图 · 局种子固化与布局按档复现档案（v0.150）

## 一、需求与拍板

用户原话："一旦走到新地图，必须触发自动保存，否则玩家会用 SL 大法刷地图。"

经开放式多轮确认（用户明确要求"宁可多问也不凭印象开工"），用户拍板四点：

1. "新地图"**两者都算**：新开一局 + 每次翻章。
2. seed **每张一个**，下一张**覆盖**上一张，旧的"留着也没用"。
3. **备份也要刷新**（不留旧图档可回退）。
4. export/import 作弊**不堵**——跨设备迁移优先，硬核改档随他。

## 二、取证诊断（先取证，一行代码未动）

| # | 取证结论 | 证据位置 |
|---|---|---|
| 1 | 当前地图 seed **写死**：第一章 3、第二章 7，每局图一样；当前其实刷不了图。SL 漏洞是"每局随机高熵地图"方案的前置需求。 | `MapGraph.chapter_one/two()` |
| 2 | 存档 `serialize()` 只存 `chapter_index/current_id/visited`，**不存 seed、不存布局**。 | `MapGraph.serialize()` |
| 3 | 真正漏洞：`MapScreen._ready()` 每次进场景都 `unlocked_chapters()` **重新生成布局**。seed 一旦随机化，"退出重进/杀进程重开→继续"就会重摇 → 这才是 SL 刷图主通道，与存不存档无关。 | `MapScreen._ready()` |
| 4 | `SaveStore.write("auto")` 把旧 auto 挤到 `backup.json`，能读 backup 就退回上一张图（UI 未暴露入口，暂安全）。 | `SaveStore.write()` |
| 5 | export/import 存档字符串是跨设备迁移，玩家可导出"进图前"档再导入——用户拍板不堵。 | `SaveStore.export/import` |

**核心判断**：堵 SL 不是"补一次写档"，而是三件事——① seed 进存档、② 布局按存档 seed 重建、③ 重进场景不重摇。只写档等于锁门留窗。

## 三、关键实现决策（开工前再次向用户讲明）

> 翻章 seed **不能"翻的那一刻现摇"**。否则玩家在翻章过场前 SL，再翻一次又摇出新 seed，第二章照样能刷。
> 正确做法：**只在开局摇一次 seed 并立刻固化进存档，之后每章 seed 由"局种子 + 章号"确定性派生。** 任何读档都恢复同一 seed，走到同一决策点看到同一张图，SL 彻底失效——且完全满足用户拍板的"每张一个 seed / 覆盖旧的 / 两处写档 / 备份刷新"。

## 四、代码改动

| 文件 | 改动 |
|---|---|
| `autoload/GameState.gd` | 新增 `run_seed`；`begin_run` 调 `new_run_seed()`（时间^ ticks^ randi，非零）摇一次；`reset_run` 清零 |
| `core/MapGraph.gd` | 新增 `chapter_seed(run_seed, ci)` 派生；`chapter_one/two(extra, seed)` 可传 seed（<0 回落 3/7）；`unlocked_chapters(extra, run_seed)` 按章派生；`run_seed=0` 回落历史 3/7，旧档与既有调用零破坏 |
| `scenes/MapScreen.gd` | `_ready()` 第一件事 `_restore_run_seed_from_save()` 取存档 seed → 用 `unlocked_chapters(extra, run_seed)` 派生布局，杜绝重进重摇；`_save_progress` 增 `run_seed` 字段 + `seal` 参数（翻章传 true）；翻章 `_flip_to_next_chapter` 用 `seal_new_map` |
| `autoload/SaveStore.gd` | 新增 `seal_new_map(state, summary)`：写 auto 后把 backup 也刷成同一份新档，抹掉旧图；不改 `write` 语义（test_foundations 的 backup 断言不受影响） |
| `scenes/WagerScreen.gd` | 开局写档加 `run_seed`，改 `seal_new_map` 封存 |
| `scenes/StartScreen.gd` | 读档恢复 `run_seed` 覆盖 begin_run 临时种子；legacy 档也写 `run_seed` |
| `scenes/TutorialBattleScreen.gd` | legacy 档写 `run_seed` |
| `tools/test_anti_sl.gd`（新增） | 防 SL 专项 19 断言 |

## 五、验证

- `test_anti_sl.gd`：**19 通过 / 0 失败**（派生确定性、同/异 seed 布局、seed 随档往返、封存刷备份、退出重进布局不变）。
- 全量 **72 套 0 FAIL**（重点：`test_map_flow` 25/0、`test_foundations` 62/0、`test_navigation` 30/0、`test_wager` 73/0）。
- Web 真机（Chromium + 软件渲染）：Godot 启动、WebGL2 正常、菜单渲染、控制台 0 错误。
  - 环境坑：agent-browser 默认 Chromium 与系统 chromium 在无 GPU 下拿不到 WebGL2；改用 playwright 自带 chromium + SwiftShader 参数解决。属测试环境问题，与代码无关。

## 六、分发

见提交记录：GitCode 主仓 / GitHub source 源码分支 / GitHub main（Pages Web 包）。
