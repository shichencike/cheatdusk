# 音频素材 · CC0 真人选曲与署名档案（v0.121 现行）

> 缘起：用户 2026-12-13 二次纠正——"从公共素材里挑点有用的，别那种纯机械，让每一首音乐都有自己的用武之地，让玩家感觉这就是最适合的。"
> v0.120 虽引入 CC0 素材，但取自 kaino.dev 的曲库——曲名机械（Silent Voltage / Northern Satellite）、疑似 AI 批量生成、每首没有明确"为谁而生"。v0.121 全面替换为 **OpenGameArt 真人作曲家作品**，一人一曲、一曲一时刻。

---

## 一、为什么弃用 AI 曲库、改真人作曲

| 维度 | v0.120 kaino.dev | v0.121 OpenGameArt 真人曲 |
|---|---|---|
| 作者 | 无署名、曲名机械编号 | 具名作曲家，作品有个人风格 |
| 生成方式 | 疑似 AI 批量生成 | **100% 人工作曲**（indieguild 人工精选清单背书） |
| 情绪辨识度 | 泛泛的"Warm/Mysterious"标签 | 波形/频谱可证的性格差异（见下） |
| 用武之地 | 一首曲子贴到多个场景 | **一曲一时刻，场景各司其职** |
| 授权 | CC0 | CC0（公共领域，可商用/可改/无需署名；本项目主动署名） |

原作拿 IGF 音效奖的内核从来不是"音色多"而是**"每处声音都有它该在的地方"**——这就叫"用武之地"。v0.121 把这条落到音乐层。

---

## 二、六首真人曲 · 情绪指纹取证（波形 + 频谱）

选曲不靠曲名主观判断，用波形包络与频谱主峰客观确认性格（图证 `tools/v121_candidates_fingerprint.png`、`tools/v121_loop_seamless.png`）：

| 曲目 | 作曲家 | 波形包络 | 频谱主峰 | 客观性格 | 用武之地 |
|---|---|---|---|---|---|
| Meadow Thoughts | Écrivain | 成组拨奏、渐弱呼吸 | 166/221Hz | 稀疏、留白、独奏竖琴 | **标题 menu** — 孤身一人坐在桌前 |
| Dark Forest Theme | cynicmusic | 段落推进起伏 | 66/93/175Hz | 悬疑、叙事、吉他+弦乐 | **地图 map** — 翻山越岭、林中有东西 |
| Insistent | yd | 周期性心跳脉冲 | 110/165Hz | 低沉压迫、暗环境 | **普通战 battle** — 心跳加速的紧绷 |
| Determined Pursuit | Emma_MA | 持续紧张 + 后段爆发 | 83–129Hz 密集和声 | 号角、管弦、冲锋 | **首领战 boss** — 骑士登场、史诗对决 |
| The Old Tower Inn | RandomMind | 密集均匀 | 88Hz 铺底 + 175Hz | 热闹、温暖、中世纪民谣 | **节点 node** — 篝火酒馆、喘息补给 |
| Vampire's Piano | TAD | 由弱渐强再散落 | 88/175Hz | 孤寂、剧情感、独钢琴 | **死亡仪式 ritual** — 闭眼、一声火、成卡 |

### 为什么这样配是"最适合"

- **普通战 vs 首领战拆开**（本次最关键升级）：此前两战共用一首，首领登场毫无听觉仪式感。现在普通战是心跳式暗环境（Insistent），首领战切换成号角管弦冲锋（Determined Pursuit）——玩家一听到管弦起来，就知道"这场不一样"。这是可玩性里最直接的情绪信号。
- **地图用叙事曲而非循环铺底**：Dark Forest 有段落推进感，配合"翻地图、找节点"的探索节奏；原作取证里"something outside while you're inside"的诡异，正是吉他+弦乐的悬疑质感。
- **篝火节点用热闹民谣**：The Old Tower Inn 是密集均匀的中世纪合奏，对应蒸汽水房/回炉造卡这些"怪物篝火旁歇脚"的实体场景——温暖但不属于人类。
- **死亡仪式用孤钢琴**：Vampire's Piano 从弱到强再散落，正好托住"光笼罩→闭眼→一声火焰→成死亡牌"的四段留白。

---

## 三、授权与署名

- **授权**：六首均为 **CC0（Creative Commons Zero）公共领域贡献**，可商用、可修改、可再分发，无需署名。来源 OpenGameArt.org，人工精选清单见 indieguild.dev/free-game-music（明确标注"human-made, no AI"）。
- **本项目主动署名**：CC0 不强制署名，但用户拍板"游戏内 credits 署名"——既是对真人创作的尊重，也契合"要真人不要机械"的价值取向。署名落在**规则页底部「音乐（真人作曲 · CC0）」栏**（v0.121），六位作曲家与曲名逐一列出。
- **不碰原作资产**：本项目从不使用《邪恶冥刻》原作的任何音乐。上述曲目均为独立作曲家为其他作品创作的原创曲，仅借其情绪气质，与原作音乐无版权与旋律关联。

| 场景 | 曲名 | 作曲家 | 来源 |
|---|---|---|---|
| 标题 menu | Meadow Thoughts | Écrivain | OpenGameArt |
| 地图 map | Dark Forest Theme | cynicmusic | OpenGameArt（作者游戏 Pixelsphere 配乐） |
| 普通战 battle | Insistent | yd | OpenGameArt |
| 首领战 boss | Determined Pursuit | Emma_MA | OpenGameArt |
| 节点 node | The Old Tower Inn | RandomMind | OpenGameArt |
| 死亡仪式 ritual | Vampire's Piano | TAD | OpenGameArt |

---

## 四、工程落地

- **无缝循环**：每首经自适应裁剪（按 RMS 掐掉渐入渐出）+ 等功率 wrap-crossfade（首尾 sin/cos 交叉 1.5s）+ 响度归一（峰值 0.89），转单声道 ogg q2。循环点差值实测 50–553（满幅 32767），头尾幅值连续、无静音断档（波形图证 `tools/v121_loop_seamless.png`）。六首共 1.7MB。
- **场景槽位**：`AmbienceDirector.SCENES` 从 5 扩到 6，新增 `boss`；`play_ambience()` API 不变。真实曲目优先，加载失败自动回退 v0.119 程序化双轨（boss 亦有专属降级配方）。
- **首领战切换时序**：战斗是 `MapScreen` 用 `add_child` 打开的 overlay，**不走 SceneRouter**——v0.120 及以前战斗时实际一直播地图曲（既有断层）。v0.121 在 `BattleScreen.setup()` 检测 `battle.boss` 主动切 boss/battle；`MapScreen._on_battle_done()` overlay 关闭后恢复 map（死亡仪式会自行覆盖成 ritual）。教程战内嵌同一 BattleScreen，`boss` 为空 → 正确走 battle。
- **验证**：`test_ambience` 51/0（六场景真实曲目 + 程序化降级双路径 + boss 切换状态机）、`test_audio` 18/0；导航/地图/仪式/战斗核心回归全过；规则页署名真 GL 截图确认 720p 不裁切（`tools/v121_rules_credits.png`）。
