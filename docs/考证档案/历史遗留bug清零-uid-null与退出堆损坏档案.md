# 历史遗留 bug 清零档案 —— uid=null 语义断裂、退出堆损坏与过期测试脚手架（v0.131）

> **用户命题（2026-12-13）**：商店/首领奖励拿到的卡出牌会炸。根因不是奖励逻辑，而是
> `_normalize` 给每个从字符串 id 抽来的手牌条目塞了 `"uid": null`，而 `Creature.gd:61`
> 写的是 `String(overrides.get("uid", ""))`。用户点出最有说服力的一点：
> `Creature._init` 的注释自己写着「overrides 里的 null 表示用模板默认（照搬 JS 的 ?? 语义）」——
> `attack/health` 两行都老老实实做了 null 判断，唯独 `uid` 这行漏了，同一函数内语义不一致。
> **用户拍板**：「这是一个历史遗留的 bug，咱们要先把历史遗留的 bug 全都修复一下，
> 不能再让历史遗留接着摆着了，全要修复了。」

## 一、根因证实（不是猜测，是引擎实测）

Godot 4.7.2.stable.official.ed1daf0bf 下逐一实测：

```gdscript
var n: Variant = null
String(n)  # SCRIPT ERROR: Invalid call. Nonexistent 'String' constructor.
int(n)     # SCRIPT ERROR: Invalid call. Nonexistent 'int' constructor.
float(n)   # SCRIPT ERROR: Invalid call. Nonexistent 'float' constructor.
bool(n)    # SCRIPT ERROR: Invalid call. Nonexistent 'bool' constructor.
```

`Dictionary.get(key, default)` 的默认值**只在键不存在时生效**。
`Battle._normalize()`（Battle.gd:226）返回的是显式 null 键：

```gdscript
return {"id": String(x), "sigils": null, "attack": null, "health": null, "uid": null}
```

于是 `Creature._init` 里 `overrides.get("uid", "")` 拿到的是 null 而不是 `""`，
`String(null)` 直接抛错；`is_deathcard` 的 `bool(null)` 同理。
这也解释了旧测试的「历史遗留失败」：`test_battlescreen`、`test_tutorial_flow`
用真实牌组走抽牌链路时必然中招，而 `test_judgement` 等手塞 `{"id": "judgement"}`
的测试没有 uid 键，反而一路绿灯——**测试反而把 bug 藏起来了**。

## 二、修复清单（全部落地，逐项可验）

| # | 历史遗留问题 | 位置 | 修复 |
|---|---|---|---|
| 1 | `uid`/`is_deathcard` 漏做 null 回退，同函数语义不一致 | `core/Creature.gd:61-62` | 与 attack/health/sigils 一致：先取 `Variant`，`null` 回退 `""`/`false`；保留 `boss_death` 按卡牌 id 判定 |
| 2 | `test_battlescreen`/`test_tutorial_flow` 因 #1 脚本错误退出 | 上方两测试 | #1 修好后 25/0、16/0；不是测试问题 |
| 3 | `test_dialogue` 2 项过期断言：教程战仍断言 21 句 /「这叫献祭」 | `tools/test_dialogue.gd:29,40` | v0.101 教学献祭死结修复把献祭段 3→4 句，v0.126 去说教删了术语台词；断言同步为 22 句 +「选中会换来一滴血」「点老鼠献祭换血」 |
| 4 | `test_cremation_entity` 用 merchant 节点测焚炉 | `tools/test_cremation_entity.gd` | v0.128 起 merchant 已改赌场柜台商店，焚炉入口只剩 event；测试改 setup("event")，10/0 |
| 5 | **引擎退出堆损坏**：headless 测试即使全过也 SIGABRT(134)，日志 `corrupted size vs. prev_size in fastbins` / `malloc_consolidate(): unaligned fastbin chunk detected` | `autoload/GameState.gd` + `core/Battle.gd:396` | 根因＝`Battle` 的静态 `_fallback_registry` **强引用** autoload 持有的 `SigilRegistry`，退出时静态脚本变量与 autoload 成员释放顺序冲突。加 `GameState._exit_tree() → Battle.configure_registry(null)` 退出前解引用。修前 3 套测试 SIGABRT，修后 64 套退出码全 0 |
| 6 | 卡图缺 2 张：`pelt`（毛皮）、`void`（虚无） | `data/CardArt.gd` + `data/cards/*.webp` | PIL 程序化木刻线描补齐（500×583 RGBA，透明底，无外部素材），映射进 ART 表；`test_cardart` 从 33/35 变 35/35 |
| 7 | `test_deathcard`/`test_ragnarok_framing` 退出码反转：`quit(cond and 0 or 1)` / `quit(cond and 1 or 0)` | 两测试尾部 | GDScript 的 `and/or` 返回操作数本身，零失败时反而 quit(1)；改 `quit(1 if fail > 0 else 0)` |
| 8 | `test_graveyard` 断言只截 300 字符，漏掉 10 行后的 `_start_death_ritual()`；且重复实例化 autoload GameState 刷「id 冲突」 | `tools/test_graveyard.gd` | 截窗 900 字符并按 `if left > 0 → return → _start_death_ritual()` 顺序判定；复用已就绪的 autoload 避免二次注册。24/0，冲突 0 |

## 三、新增回归封口

`tools/test_legacy_null.gd` **20/0**，锁死这次的语义契约：

1. `_normalize("wolf")` 仍带显式 `uid=null`——**不靠改数据绕过**，而是要求消费者自己健壮；
2. `Creature.new(..., {"uid": null, "is_deathcard": null})` 回退 `""`/`false`，模板攻血不受影响；
3. 真实链路：字符串牌堆 → `draw_to_target()` → `play_card()` → 造物落位 uid 为空串；
4. 商店/首领奖励卡 `judgement`/`calamity`/`goat` 抽到手后都能打出（审判按设计自毁，落位为空正确）；
5. 带 uid 的锻造死亡牌仍能登记 `deathcard_vitals` 战前基线。

反向有效性：把 `Creature.gd` 的 uid 回退改回 `String(overrides.get("uid", ""))`，
本测试第 3/4/5 组立刻 Script Error——证明封的是真 bug，不是假绿。

## 四、全量验证

- **64 套 headless 自检全过**：零 FAIL、零 SCRIPT ERROR、零堆损坏、退出码全 0。
- 关键回归：`test_battle` 47/0、`test_battlescreen` 25/0、`test_tutorial_flow` 16/0、
  `test_dialogue` 34/0、`test_cremation_entity` 10/0、`test_cardart` 35/35、
  `test_graveyard` 24/0、`test_deathcard` 23/0、`test_ragnarok_framing` 15/0、
  `test_judgement` 32/0、`test_legacy_null` 20/0。
- 引擎：Godot 4.7.2-stable official；`godot --headless --editor --quit` 导入两张新卡图无警告。

## 五、诚实边界

- 修复 #1/#5 属于**生产代码**： null 语义与退出期引用生命周期。
- 修复 #3/#4/#7/#8 属于**测试脚手架**：产品行为本身正确，是断言过期或退出码写法错误。
- #5 的堆损坏在 v0.130 HEAD 基线即可稳定复现（干净 worktree 里用最小 `quit(0)` 脚本
  + `GameState._ready()` 的 `Battle.configure_registry(sigil_registry)` 一步触发），
  非本次引入；`_exit_tree()` 解引用后彻底消失。
- 新卡图为程序化原创线描，权利干净，见 `data/cards/SOURCES.md` v0.131 条目。

## 六、v0.131 复核审计（用户质疑「确定修完了？」后的二次彻查）

不靠记忆、按引擎行为重新穷举全仓 `.get()` 强转点位，结论如下：

| 类别 | 点位 | 判定 |
|---|---|---|
| 已触发同类 bug | `Battle._normalize` 的 `uid`→`Creature` | #1 已修（唯一真 bug） |
| `Object.get()` 读类型化属性 | `BattleScreen:770/1946` 的 `side_deck`（`String` 默认 `""`）、`SigilBook:54/66/108/109` 读 `SigilDef.id/name/category/desc`（均 `String` 默认 `""`） | 安全：`Object.get` 取的是属性值，非 null；且 GDScript 的 `Object.get` 只接受单参，无法套用字典默认值误区 |
| Dictionary 无默认值强转 | `NodeScreen:858/962` 的 `bool(r.get("ok"))` | **同模式隐患**：`grant_blueprint_item` 当前所有返回分支都带 `ok`，不会触发；但补 `false` 默认值零成本，已加固 |
| null 节点占位 | `BoardCards3D:52` 的 `{top:null, side:null, shadow:null}` | 安全：全部走 `!= null` / `is_instance_valid` 判断，不强转 |
| 显式 null 模板字段 | `CardCatalog:100` 的 `runtimeCost:null` | 安全：`Creature`/`CardInstance` 均先取 `Variant` 再判 null 回退 `{}`，消费点 `.get(k, default)` 带默认值 |
| tools/ 里的裸强转 | 各测试读自己构造的字典 | 安全：键由测试自身保证存在，非生产路径 |

**本次改动：**
1. `scenes/NodeScreen.gd` 两处 `bool(r.get("ok"))` → `bool(r.get("ok", false))`（消除同模式隐患，非已触发 bug）。
2. `tools/test_legacy_null.gd` 增设「源码不变量」5 条断言（20→25）：
   `Creature.uid/is_deathcard` 的 `*_v != null` 回退不可退化、`NodeScreen` 不得出现裸 `bool(r.get("ok"))` 且必须带 `false` 默认值、`_normalize` 的 `uid:null` 契约保持。**任何一处被改回旧写法，测试立刻 FAIL**，把「修完了」从口头承诺变成机器守护。

**复核验证：** 全套 64 套 headless 仍零 FAIL / 零 SCRIPT ERROR / 零堆损坏 / 退出码全 0；`test_legacy_null` 25/0。

**诚实结论：** 历史遗留中真正会在游戏里触发的 `String(null)`/`bool(null)` bug 只有 `uid` 一处，v0.131 已修且封口；其余为安全的类型化属性读取或防御性加固。至此该类问题在源码层面已清零并有回归守护。
