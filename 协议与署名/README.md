# 《黎善明夜》素材协议与署名清单

> 本文件夹随游戏分发，集中列出本作使用的**全部第三方素材**及其**授权协议、来源、署名**，
> 确保分发合规。本作为非盈利、原创表达的棋盘卡牌 Roguelike；机制内核参考《邪恶冥刻》
> 第一章，但**未使用原作任何美术、音乐、角色或专有名词资产**。

---

## 一、合规总原则

| 原则 | 说明 |
|---|---|
| 不用原作资产 | 不复制《邪恶冥刻》(Inscryption) 的任何美术、音乐、音效、角色名、卡牌具体数值与组合 |
| 只用可验证来源 | 第三方素材来源为公共领域(PD)、Creative Commons 或 SIL OFL，来源链接可查 |
| 需署名则署名 | CC BY 素材在本文件与游戏内「规则页/致谢页」双重署名 |
| 协议随分发 | 各协议全文存于本文件夹，随游戏一并分发 |
| 改造要标注 | 对素材做的处理（去背、染色、缩放、裁切等）在本文件逐项说明 |

---

## 二、素材清单与署名

### 1. 卡面插画（35 张，`data/cards/*.webp`）

#### 1a. 公共领域 19 世纪博物学木刻/蚀刻版画
- **来源**：Wikimedia Commons 等公开馆藏，著作权已过期（Public Domain）。
- **涉及卡**：rat / wolf / viper / skunk / raven / stag / boar / skeleton / boss_death /
  boss_plague / boss_war / boss_famine / bee / moth / golem / fuel / larva 等。
- **处理**：灰度 → 对比度归一化 → 软阈值保留线条 → 透明背景 → 裁边 → 染色为统一暖墨色。
- **协议**：Public Domain（公共领域，无需署名；本作仍主动致谢）。

#### 1b. CC BY 4.0 馆藏蚀刻
- **作品**：A long-horned Whidaw goat. Etching.（长角羊蚀刻）
- **作者/来源**：Wellcome Collection，编号 V0021256，经 Wikimedia Commons：
  `File:A long-horned whidaw goat. Etching. Wellcome V0021256.jpg`
- **涉及卡**：goat（黑山羊）
- **协议**：[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)（署名可用，全文见 `CC-BY-4.0.txt`）
- **署名**：Wellcome Collection / Wikimedia Commons。处理：黑色剪影 + 透明背景，规格 467×231。

#### 1c. 公共领域博物学版画
- **作品**：American cockroach (Blatta Americana)
- **来源**：Wikimedia Commons：`File:American cockroach (Blatta Americana).jpg`
- **涉及卡**：roach（蟑螂）
- **协议**：Public Domain。处理：黑色剪影 + 透明背景，规格 467×231。

#### 1d. 本作原创程序化插画（主权干净，无外部素材）
- **涉及卡**：terrain_fir / terrain_snowfir / terrain_stump / terrain_nugget /
  leaping_trap / bone_lancer / watch_doll / zombie_process / d_process / calamity /
  judgement / pelt / void / hunger_wraith / steam_lance。
- **v0.156 起**：全部经本作 `tools/woodcut_rework.py` 程序化重写为统一木刻排线风格
  （黑底白刻痕，暖墨色 RGB 统一），并去除了原图自带的纸底网格与外框。
- **协议**：本作原创，权利干净。详见 `data/cards/SOURCES.md`。

### 2. 地图与界面图标（`data/icons/*.png`）

- **作品**：Lorc 木刻图标集，经 game-icons.net 发布。
- **作者**：Lorc（Lorenzo Petruzzi）
- **来源**：[game-icons.net](https://game-icons.net/)（页面标注 CC BY 3.0）
- **涉及图标**：map_battle / map_merchant / map_campfire / map_elite / map_unknown /
  map_boss / map_bag 等。
- **协议**：[CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)（全文见 `CC-BY-3.0.txt`）
- **署名**：Icons by Lorc / game-icons.net (CC BY 3.0)。游戏内图例与致谢页已署名。
- **处理**：SVG → 透明底 PNG（128px），去黑底、图形染墨褐色（#2b1d0f）。

### 3. 中文字体（`data/fonts/NotoSansCJKsc-Regular.otf`）

- **作品**：Noto Sans CJK SC（思源黑体简体中文）
- **作者/来源**：Google / Adobe，Noto 字体项目
- **协议**：[SIL Open Font License 1.1](https://openfontlicense.org/)（全文见 `SIL-OFL-1.1.txt`）
- **处理**：原样嵌入，未修改字体文件本身；仅用于渲染游戏内文字。

### 4. 音乐（6 首，`data/audio/*.ogg`）

均为 **CC0 公共领域贡献**（可商用/可改/无需署名；本作主动署名）。
来源 [OpenGameArt.org](https://opengameart.org/)，人工作曲（非 AI 生成）。

| 场景 | 曲名 | 作曲家 | 协议 |
|---|---|---|---|
| 标题 menu | Meadow Thoughts | Écrivain | CC0 1.0 |
| 地图 map | Dark Forest Theme | cynicmusic | CC0 1.0 |
| 战斗 battle | Insistent | yd | CC0 1.0 |
| 首领 boss | Determined Pursuit | Emma_MA | CC0 1.0 |
| 节点 node | The Old Tower Inn | RandomMind | CC0 1.0 |
| 仪式 ritual | Vampire's Piano | TAD | CC0 1.0 |

- **协议全文**：`CC0-1.0.txt`
- **处理**：自适应裁剪渐入渐出 + 等功率交叉淡入淡出无缝循环 + 响度归一，转单声道 ogg q2。
- **署名**：游戏内「规则页/致谢页」音乐栏逐一列出。

### 5. 音效

- 全部为本项目**程序化原创合成**（19 段），无外部素材，权利干净。

### 6. 代码与开发

- 游戏代码为本项目原创；开发过程使用 CodeBuddy（AI 编程协作）辅助工程实现。

---

## 三、本作原创声明

- 游戏名称《黎善明夜》、角色、剧情、大部分卡牌命名与画面、印记体系、地图机制、
  天气系统、疲劳/饥饿、黄昏赌局等均为本作原创表达。
- 机制层（献祭、天平判胜、4×3 棋盘、明牌预告、双牌堆二选一抽牌）属**通用游戏设计语言**，
  参考自《邪恶冥刻》第一章的机制内核，但实现与表达完全独立。
- 三套副牌堆（燃料/骷髅/蜜蜂）借用原作供能牌的内核，改为「玩家可三选一 + 有限张数 +
  仅新游戏可选」，属本作原创改造。

---

## 四、协议文件索引

| 文件 | 协议 | 适用素材 |
|---|---|---|
| `CC-BY-4.0.txt` | Creative Commons Attribution 4.0 International | 长角羊蚀刻（goat） |
| `CC-BY-3.0.txt` | Creative Commons Attribution 3.0 Unported | Lorc / game-icons.net 图标 |
| `CC0-1.0.txt` | CC0 1.0 Universal Public Domain Dedication | 6 首 OpenGameArt 音乐 |
| `SIL-OFL-1.1.txt` | SIL Open Font License 1.1 | Noto Sans CJK SC 字体 |
| `Public-Domain.md` | 公共领域说明 | 19 世纪版画、公共领域博物学图 |

> 各协议以官方 URL 为准；本文件夹收录的全文供随分发查阅。

---

## 五、游戏内署名位置

- **规则页 / 致谢页**（`scenes/CreditsScreen.gd`、`data/CreditsCatalog.gd`）：
  开发者、测试员、美术、音乐（6 位作曲家）、素材与工具（Wikimedia Commons /
  Wellcome Collection / OpenGameArt / Noto Sans CJK SC）、致敬与协作。
- **地图图例**：Icons: Lorc / game-icons.net (CC BY 3.0)。
- **卡面来源**：`data/cards/SOURCES.md`（逐卡来源与许可）。
