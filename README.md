# 黎善明夜

原创棋盘卡牌 Roguelike。机制内核参考《邪恶冥刻》第一章，全部表达原创。


> **📚 文档**：全部设计/考证文档已归入 [`docs/`](docs/README.md)——含 [瘟疫机制速查](docs/%E7%98%9F%E7%96%AB%E6%9C%BA%E5%88%B6-%E9%80%9F%E6%9F%A5.md)、主设计文档、印记清单、归墟/节点考证档案。以前文档在仓库外，找不到的话从这里进。
> **引擎**：Godot 4.7.2-stable，GDScript。**2D 卡牌/UI + 3D 桌面环境混合管线**（v0.75 起开放 3D；v0.76 地图 + 战斗表现层全面 3D 化，卡牌/纸面内容仍 2D 贴图）。单线程 Web 导出，静态 FTP 直接托管。
> 完整 JS 手搓版（v0.64）已冻结在 `js-handmade-v0.64` 分支，随时 `git switch` 回滚。
>
> **v0.149（2026-12-17）· 节点真·原作化（2D 墨符号 + 右下说明卡）**：用户问「节点为什么不选 2D？像原著一样，再拿个小对照表放右下角」。取证发现纯 2D 木刻符号绘制器 `MapArt.draw_node_icon` 一直在，是 v0.141 实体化时被 `flat3d=true` 关掉让位给 3D 低模——而低模俯视小尺度下必塌成方块圆柱，用户判断正确。落地：符号去圆牌底改**直接画在纸上的墨色剪影**（战斗=木雕面具/精英=盾/商人=钱袋/首领=骷髅面具/篝火/试炼雷），`NodeIconButton` 常驻画符号、去金框发光；3D 节点实体保留为坐标锚点但 `visible=false`（不穿帮），树墙/墨线/棋子/暖光仍 3D；`LegendBar` 重写成**右下角羊皮纸说明卡**（墨符号小样+中文名），节点放大到 60px。改 test_map3d_entity 断言+新增不穿帮断言，**全量 71 套 0 FAIL**；真 GL 截图证纸上墨符号+说明卡+无穿帮。详见档案末章。
>
> **v0.148（2026-12-17）· 地图四反馈精修（蜡烛/路/节点数/对应表）**：v0.147 真换本后用户四条实测反馈——「对应表对不上、两个蜡烛穿帮不美观、路不像路间隔长、节点太少」。逐条取证定位：①蜡烛=`MapStage3D.build` 里两支 `make_candle` 摆件（非 campfire 节点），删除摆件保留暖光点光；②路=贝塞尔切 12 段每段只画 62%，碎且间隔随节点距离拉大，改为**沿折线累计弧长每 0.26 世界单位落一笔 0.17 墨划**，间隔恒定连成一条小路；③节点=骨架 10→**16**（左右支各 2→4、汇合后主路加密到 5，boss 前一层留休整），间距压短、主路左右蛇形避免叠罗汉；④对应表——承认造型偏抽象，靠增加节点密度与可辨认物件缓解。`MapGraph` 长夜加注接线随新拓扑改（a10→加注链→a11，默认 16/长夜 22），boss 前驱保 campfire。改 6 测试断言，**全量 71 套 0 FAIL**；真 GL 截图证蜡烛消失、虚线连路、16 节点可辨。详见档案末章。
>
> **v0.147（2026-12-17）· 地图翻页式沙盘真换本（从 Perlin 长路到一页纸森林夹道）**：v0.141/142/144 三次被骂「换汤不换药 / 比上一版更糟」——病根是我一直换节点外观和路径曲线，从没换「一张全可见长路线图」这个 StS 骨架。经两轮大量取证（v0.145 口碑标杆、v0.146 扫 9792 帧三帧交叉），用户拍板路线 A +「原作有棋子」后动手。**核心判断**：现有「一章章图→翻章」天然对应原作「一页沙盘→翻页」，故把「一章」重定义为「一页」，真换外壳且战斗/卡牌/天气/献祭/存档/翻章契约零改动。落地：`MapGraph.gen_layout` 33 节点 Perlin 长路→**手工菱形骨架 10 节点**（起点→路面小物→骷髅岔→左右支→汇合→boss，集中纸面窄带，seed 控镜像；长夜+N 串支线，默认10/长夜16）；`MapNode3D` 删石座/色环/金环/文字标签→**无标签小实物**（麻袋/木雕面具/捕兽夹/篝火/木桶/引雷针/图腾石/摊位/墓碑/石堆/骷髅图腾）；`MapStage3D` **删暗灯**（整页暖光全可见）+路径改**粗黑短虚线刻痕**（不发光）+松树改**浅黄褐低模锥密集成两道墙夹通道**+相机拉近+四角暗角；`MapScreen` 删节点文字标签/色条/图例（原作无标签）+树生成成紧贴通道的两墙+棋子沿虚线走。探针抓三 bug：菱形 next 错位走不到 boss、树坐标除错 MAP_W 致 90 棵树挤左缘、Variant 类型推断卡死测试——全部实测定位修复。改 6 个测试断言随新形态（非弱化），**全量 71 套 0 FAIL**；真 GL `map_visual.png` 证森林夹道+菱形岔+暖光全可见+无标签实物。详见 [`翻页式沙盘真换本档案`](docs/考证档案/地图翻页式沙盘真换本-从Perlin长路到一页纸森林夹道档案.md)。
>
> **v0.142（2026-12-16）· 地图五块换本（从"换标不换本"到真暗灯与可读性）**：v0.141 后用户点破「换标不换本，换汤不换药」，奖励「大量收集游戏地图资料」，并在五方向全部拍板（可读性/仪式感/未知感/地点感/结构层）。先归档 8 大类地图资料并诊断病根：原作地图的"本"不是 3D，而是可读性编码+暗灯防分析瘫痪+仪式演出+地点差异+lock-key。五块全部落地：T1 语义色/尺寸分级/独立图例条；T2 灯串逐层入场+连线三态+贝塞尔棋子；T3 未揭示节点材质压暗（语义色环都熄灭）；T4 章节纸色/光色/地标（腐木/墓碑）；T5 部分揭示三态+lock-key「古旧毛皮」支线换渡鸦。取证再抓出三个"系统存在但体验不成立"死代码：①暗灯语义色环被跳过仍发光→参与压暗；②图例画在被隐藏的 `_paper` 内→抽独立 HUD；③`revealed_sets()` 游戏代码零调用→接入渲染成三态照明。探针实测 TypeRing 亮度 lit 0.86 / dim 0.30 / locked 0.12 三档，固化测试断言。新增 `test_map_deckbuild` 22/0，`test_map3d_entity` 19/0，全量 71 套零 FAIL。真 GL `map_visual.png` 证暗灯三态+图例+连线三态。分发：GitCode `3f1dfe6` / GitHub source `1c5ac16` / Pages `78e16e3`（pck 21517692→21532140），线上真浏览器 pck 对齐+0 错误。详见 [`地图五块换本档案`](docs/考证档案/地图五块换本-从换标不换本到真暗灯与可读性档案.md) + [`地图资料收集档案`](docs/考证档案/游戏地图资料收集-各派设计与换汤不换药病根诊断档案.md)。
>
> **v0.141（2026-12-16）· 地图实体 3D 重做（从平面蛛网到摊在桌上的卷轴）**：用户立人设「缺德策划」，点破地图「垃圾 + 不好看，换成 3D+2D」。取证发现地图 3D 舞台 v0.76 就存在，但只是空壳：节点/松树/路径全是 2D 平绘圆片，纸面还罩不住节点——与献祭"镜头早就在但没演出"同类。用户拍板「真·实体3D地图」。重做：新增 `core/MapNode3D.gd` 节点造型工厂（16 类：剑碑/篝火/帐篷/法阵/骷髅图腾…按类型不同造型+石座+铜钉），`MapStage3D` 加 `build_map_content()` 生成 3D 节点/松树/纸面刻痕路径、纸面扩至 19.4×10.4 罩住全部 33 节点、相机改斜俯视露实体侧面、专用柔和天光；`MapScreen` 2D 层退让为透明热区+HUD（`flat3d`）。踩坑取证驱动：延迟挂载时序（3D 算到视口外 y=1072）、flat3d 未刷新、垂直俯视塌成圆片、纸面三次扩宽、Variant 类型推断。新增 `test_map3d_entity` 18/0（33 实体↔热区对齐 33/33、重建不泄漏、纯2D回退），全量 70 套零 FAIL。真 GL `v141_01_overview/02_after_move` 证纸面罩全节点+立体松树+节点各异造型+走到战斗节点进战斗。详见 [`地图实体3D重做档案`](docs/考证档案/地图实体3D重做-从平面蛛网到桌上卷轴档案.md)。
>
> **v0.140（2026-12-16）· 新天气「龙卷风」**：用户「加个新天气龙卷风，回合末给所有造物附空袭印记，全场1点伤害，有空袭再+1」。空袭＝本作已有的 `fly`（原作 Airborne/中文凌空，无视对位攻击），直接复用不新造。歧义点「先挂空袭再判有空袭+1」会恒为真——用户拍板**全体固定2点**：严格按字面顺序 ①全场挂fly ②全场1点 ③带fly者（此刻全体）再1点，无隐藏旧印记快照。天气目录 8→9 种（自动进随机池、UI 走 desc 自动可读）。`core/Battle.apply_weather()` 加 tornado 分支（先收集数组防亡语改格漏结算）。新增 `test_tornado` 15/0、`test_v096` 天气断言 8→9，全量 69 套零 FAIL。真 GL `v140_00/01/02` 证结算前后血量（狼4→2空袭、鹿4→2空袭，1血山羊/2血鼠被2点打死）。详见 [`龙卷风天气档案`](docs/考证档案/龙卷风天气-空袭与全体固定两点档案.md)。
>
> **v0.139（2026-12-15）· 献祭符号印章 + 剩余祭品数 + 亡灵骷髅脆骨**：用户看完 v0.138 追三条细化。①**被献祭的特殊符号**：选中造物卡面右上盖一枚程序化原创「祭」字血蜡封（暗红蜡底+金环+血字），下挂贡献滴数 `值1`/`值3`；②**还剩几个献祭**：新增 `_blood_need()` 统一取血费需求，血滴条/hint 显示 `还差 N 滴`（红框不足）/`已足✓`（金框），把原作"还差一个祭品"读感做进 HUD；③**亡灵削弱**：用户「亡灵那么脆却还能一直攻击，太强，加个脆骨」——给骷髅 `skeleton` 挂 v0.92 已有的 `brittle`（攻击一次即自碎产骨，献祭路径不误触发），数值不动仍 1/1，`test_v092` 45/0。真 GL 两图 `v139_01_need_one/02_enough.png` 逐字确认 `+1血 还差1滴` 与 `+4血 已足✓`、两只"祭"印章；全量 68 套零 FAIL。后补真实交互链路取证 `v139_flow_camera_visual.gd`：用户质疑「视角怎么没动」——查出是静态取证图直接注入状态绕过点击所致，真实点击走 `_gui_input`→怼脸 z8.50→5.65、抓血费牌显示「已足」、放牌献祭 z5.35→5.93→8.14 走完运镜；「两造物 4 血」是黑山羊 worthy_sacrifice 值 3 + 狼 1（原作规则）。详见 [`献祭符号与剩余计数与亡灵削弱档案`](docs/考证档案/献祭符号与剩余计数与亡灵削弱档案.md)。
>
> **v0.138（2026-12-15）· 献祭体验重做（会动的镜头 + 活物告别）**：用户点破真因「献祭的镜头压根没有移动」，一句「把原作献祭关键词全取出来拼一起就明白」。拼出原作镜头语言主线＝**怼脸特写活物→停顿对视→刀落强震→下沉跟随→回位**；取证发现镜头系统本就存在，但旧代码每步都断：`sacrifice_altar()` 推的是空坛不是活物、气泡台词是死变量从未画、刀震只在献祭第二只才触发、`sacrifice` 事件镜头不动且立刻被 `_try_play` 的 `release_preset`/`slam_punch` 按回落牌格——所以等于没动。重做：`BattleStage3D` 新增献祭运镜状态机（`focus_sacrifice`/`strike_sacrifice` + 怼脸/刀落/下沉/回位四段，delta 驱动、关镜头跳过、多献祭守卫、对视超时兜底），`BattleScreen` 重排时序（选中怼活物、献祭事件起刀、运镜期间落牌 punch 让位），`SacrificeVoice` 原创从容赴死台词库（逐卡+族群兜底），`_draw_sacrifice_vfx` 画活物低语气泡+拖拽血丝+全盘红晕预警。真 GL 五图数值双证相机 z 8.50→5.65(怼脸)→5.58(刀落)→6.83(下沉)→8.48(回位)、FOV 50→39.8→50；新增 `test_sacrifice_camera` 26/0，全量 68 套零 FAIL 零脚本错误。详见 [`献祭体验重做档案`](docs/考证档案/献祭体验重做-会动的镜头与活物告别档案.md)。
>
> **v0.137（2026-12-15）· 第 2 章解锁（死亡骑士·密林）**：用户「继续向完整版进攻」，两轮拍板锁定做「本作骨架第 2 章」（非原作四冥刻者 2D 像素重制），沿用 3D 木桌。突破「只打磨第 1 章」铁律：`UNLOCKED_CHAPTERS` 1→2，新增 `MapGraph.chapter_two()`（独立 seed/布局/death 灰白主题），章末通关按 `can_advance()` 分流——第一章弹过场翻页、末章走结算。开战 Boss 取当前章节字段（不再硬编码 plague）。死亡骑士「死亡连锁」完整落地（`core/Battle.gd`）：非献祭造物死亡→敌方全场永久 +1/+1 + 玩家全场扣 1 血 + 恐惧（力量 −1/3 回合），嵌套死亡用 pending+守卫收敛清算；BattleScreen 接 `death_chain` 事件显醒目 hint + 音效。修真 bug：翻页后重建地图会被旧存档拉回第一章——翻页前先写下一章起点档。读档入口恢复 chapter_index。新增 `test_death_knight` 26/0、`test_map_flow` 25/0，全量 67 套 headless 零 FAIL；真 GL 三图 `v137_chapter2_map/death_knight_battle/death_chain_fx.png`。第三/四/五章仍断链。详见 [`第2章解锁档案`](docs/考证档案/第2章解锁-死亡骑士密林与翻页链档案.md)。
>
> **v0.136（2026-12-15）· 试玩演示视频**：用户要一个 demo 试玩视频。用 playwright 真浏览器录屏（`tools/record_demo.py`，线上 Pages 实机操作：主菜单→点继续→教学战→献祭低头演出→按铃结算血量变化）+ Godot 真 GL 逐帧渲染（`tools/record_demo_frames.gd`，精确驱动献祭引导①②③三步横幅切换），ffmpeg 合成带中文片头的完整演示。产出 `/workspace/黎善明夜-试玩演示-完整版.mp4`（72s/1280x720/25fps）与 `黎善明夜-献祭引导演示.mp4`（20s），全片解码校验通过。视频不入库（体积大，交付在 /workspace）。
>
> **v0.135（2026-12-15）· 首个可发布试玩版（Web 导出）**：盘点 demo 缺口——内容层已达标（主链闭环/机制全落地/教学引导/六曲音频/存档迁移），唯一硬缺口是 `build/` 产物陈旧（12-12 导出、落后 108 个脚本，发出去会是没有疲劳/审判/挑战难度/献祭引导的旧版）。用户拍板「直接导出发布」：用 Godot 4.7.2 `--headless --export-release "Web"` 重新打包，产物时间戳更新到 12-15 17:56、pck 19.2MB→21.5MB，grep 实证 `SacrificeCoach`/`judgement`/`hunger_wraith` 新代码入包。真浏览器（xvfb+swiftshader）验证：引擎启动/WebGL2 正常、六系统就绪、零脚本错误；交互冒烟点「继续」成功导航 `start→tutorial`、教学战 3D 画面与献祭引导横幅在 Web 上正常显示（图证 `tools/verify_web.png`、`verify_web_tutorial2.png`）。`build/` 按历史做法 gitignore 不入库，静态 FTP 直接托管。

> **v0.134（2026-12-14）· 献祭入门引导（教学战专属）**：用户反馈"到头来都不知道怎么献祭"。根因不是没做教学，而是手把手献祭教学只在「继续→无存档」的 legacy 教学战里，玩家走的新游戏主链第一战用普通 `BattleScreen`、全程零引导。用户拍板：**新游戏不加引导**（能点进新游戏必然走过教学战），只在教学战强化。新增 `core/SacrificeCoach.gd` 醒目三步引导（点造物献祭→拖血费牌→按铃），横幅大字+当前目标脉冲金框，**叠加不锁操作**、不改教学战门控；走完落 `MetaStore.sacrificeGuideSeen` 跨局不再弹。主链战斗零改动、数值不变。新增 `test_sacrifice_coach` 35/0，全量 66 套 headless 零 FAIL；真 GL `v134_coach_step{1,2,3}_*.png` 三步目视确认。详见 [`献祭入门引导档案`](docs/考证档案/献祭入门引导-教学战专属醒目提示档案.md)。
>
> **v0.133（2026-12-14）· 试玩版就绪度盘点**：用户问"补完开始到第1章就能发试玩版吗（探险留着）"。逐场景取证：主链已全闭环（主菜单→新游戏/黄昏赌局→教学战编排必输+死亡卡→雾沼33节点→战斗→瘟疫骑士通关结算），唯一断点结局对话按用户拍板**保持现状**；探险/屋内活动确认留到正式版。用户拍板"动态镜头这版就做"，复查发现六条早在 v0.97/v0.102 全实现（纠正深度档案 §18.4"尚未实现"过期记载），改为复核＋取证：真GL六机位对比板 `tools/v133_camera_demo_board.png` 证明相机位姿/FOV 逐帧不同、可精确归位。全套 65 套 headless 零 FAIL。详见 [`试玩版就绪度盘点档案`](docs/考证档案/试玩版就绪度盘点-第1章主链与留待项档案.md)。
>
> **v0.132（2026-12-13）· 疲劳机制落地**：设计文档 5.1 的加强版疲劳原是空壳，现补齐——牌堆空后饥饿单位上场并随时间永久 +1/+1 + 每 2 回合自伤天平 1 点（可判负），新增原创 token「饥饿幽魂」卡与程序化木刻卡图。用户拍板：节奏按文档每 2 回合、饥饿一起做、审判黑色讽刺保持。新增 `test_fatigue` 23/0，全套 65 套零 FAIL。详见 [`疲劳机制落地档案`](docs/考证档案/疲劳机制落地-饥饿单位与天平自伤档案.md)。
>
> **v0.131（2026-12-13）· 历史遗留 bug 清零**：用户定位 `Battle._normalize` 的 `"uid": null` 撞上 `Creature.gd` 的 `String(overrides.get("uid", ""))`——`get` 默认值只在键缺失时生效，显式 null 在官方 4.7.2 直接抛错，商店/首领奖励卡抽到手后出牌全炸；同一 `_init` 里 attack/health 都做了 null 判断，唯独 uid 漏了。补齐 uid/is_deathcard 的 null 回退（**改消费者不改数据契约**），并顺手清掉其余历史遗留：静态注册表强引用导致的 headless 退出堆损坏（SIGABRT 134）、3 套过期测试脚手架（教程战句数/台词、焚炉节点 merchant→event、退出码反转/截窗过短）、补齐 `pelt`/`void` 两张缺图。新增 `test_legacy_null` 20/0；**全套 64 套 headless 零 FAIL / 零 SCRIPT ERROR / 退出码全 0**。详见 [`历史遗留bug清零档案`](docs/考证档案/历史遗留bug清零-uid-null与退出堆损坏档案.md)。
>
> **v0.102（2026-12-12）**：**变化之神坐镇桌对面 + 献祭骨坛低头机位**——用户先要求补大量第 1 章图片资料（B 站 720P 实机原片密集抽帧 171 张→留 119 张带时间戳帧，见 `考证资料-邪恶冥刻/09-B站新增图片/`），逐帧确认原作镜头是「预设机位 snap + 推近」、献祭有专属物理空间（低头看骨坛 f_0388s）。据此改造：① **对坐者眼睛换成"变化之神"渡鸦双首**（黄昏麾下诸神，取"真实虚妄变化之神"意象、对应奸奇但不抄 IP）——左首写实黑头+金眼金喙(真实)、右首半透明紫头+空洞眼+残影(虚妄)、中间金色流转珠(变化)；整体放大 2.4x 辨识清晰，台词/献祭时流转加速(`deity_react`)。② **献祭骨坛**实体（八角石坛+骨环+坛面符文+待献祭卡影，原作 f_0388s 复刻），首次选中祭品镜头**低头推到坛前特写**+血溅演出，连续献祭不重复低头（明显但不频繁），结算回位；③ **预设机位 snap**：Enter 看物件切到该物特写机位（天平/牌堆/骨坛），棋盘区仍普通推近。`Stage3DFactory` 加 `make_cone`/`make_bone_altar`/`altar_sacrifice_flash`/`pulse_change_deity`；`BattleStage3D` 加预设机位层(_ps_w/_ps_pos/_ps_look)。**新增 `test_altar.gd` 20/0**；全量 46 套 headless 零 FAIL；真 GL `v102_visual.gd` 4 张截图目视确认双首/骨坛/低头机位清晰无错位。
>
> **v0.101（2026-12-12）**：**镜头会动了 —— 原作交互感的根因补上**——用户点破「镜头都不移动，原作镜头都是会移动的，这样很方便」；定位到此前多轮「不像原作」的真正根因是静态相机（不是机制/摆件/面板）。`BattleStage3D` 加**镜头状态机**（三层叠加、统一目标值+指数逼近）：用户层 W/S 或滚轮前后推拉、A/D 左右平移（限幅 ±1.9/[−0.5,1.35]）；聚焦层方向键跳区域镜头 snap 到锚点、Enter 看详情推近、收起回位；脉冲层献祭刀割推近+抖动、出牌落位轻推回弹（自动衰减）。推近收窄 FOV ≈1.12x，抖动不改命中锚点。`camera_moving()` 为真时 2D 持续重绘，高亮框实时跟随 3D 卡（无投影错位）。操作：W/S/滚轮、A/D（书开时仍翻页优先）、方向键、Enter、R 归位、**V 一键关镜头**；触屏双指捏合推拉/横移平移，单指仍归出牌。**全量 45 套 headless 零 FAIL**（新增 `test_camera.gd` 26/0）；Web 零致命错误；真 GL 像素比对 `verify_camera.py` 证实推近/拉远/平移/聚焦/查看均产生显著画面变化、归位后与初始仅差 0.42，`verify_camera_*.png` 目视构图正常。考证依据与铁律见 `考证资料-邪恶冥刻/第1章-深度机制落地档案.md` §18。
>
> **v0.100（2026-12-11）**：**死亡卡回归纯卡牌 + 读数屏/道具屏暖琥珀 CRT 终端化**——① 承认死亡卡分类错误：它是 `CardCatalog` 里 `kind="item"` 的**卡牌**（`boss_death`，手牌打出走 `play_card → use_item → use_death_card`，元叙事写档全保留），不该占道具屏；从 `ItemCatalog`/`ItemRuntime`/Battle 装配/点击派发中彻底剥离，道具目录**只剩锤子一件物件道具**。② 应"屏幕粗制滥造、显示屏素材一大把"的反馈，把左上读数屏（能量/天气/蜡烛三模式）和右栏道具大屏做成**暖琥珀 CRT 终端**：金属拉丝边框+四角铆钉、磷光辉光文字、横扫描线（每 4 条一条场消隐线）、曲面暗角、玻璃斜向反光、左下电源灯、终端标识 `INV.SYS`，统一琥珀色系呼应"僵尸进程/D进程"系统主题；纯代码绘制（借鉴 MIT CRT Lite 思路），不引入任何外部素材，不动原作美术/字体。扩展 `test_item.gd`（39/0，死亡卡仅按卡牌路径验证）、`test_energy_screen.gd`（32/0，CRT 原语存在性+三模式绘制+死亡卡回归断言，反向加回死亡卡触发 1 FAIL）。真 GL 截图 `tools/v0100_crt_*.png` 目视确认三模式与道具屏 CRT 质感、读数不被电源灯遮挡。**全量 43 套 headless 零 FAIL**，Web 导出零致命错误。

> **v0.99（2026-12-11）**：**道具改 2D 大屏 + 移除 3D 钳子**——① 考证确认原作敌方牌堆有限、用完即止（当前 `Battle.gd` 已是此行为，不改）；② 应"3D 道具太费美术"的反馈，**移除桌面老虎钳实体**（`BattleStage3D`/`Stage3DFactory` 删 `make_pincers`/`sync_items`/`hammer_tap`/`has_pincers`），道具改由右栏一块**大屏幕**承载：每格木刻图标（锤子用 hammer.webp，死亡卡用「亡」文字符徽避免卡图缩略糊成白块）+ 名称 + 剩余次数角标 + 可用态边框（亮边可用/暗边压灰），**点哪格用哪格**（按 ItemCatalog id 派发，锤子→砸毁、死亡卡→从手牌打出）。3D 模式大屏只占 info 栏上半（下半留给投影 y≈430 的 3D 牌堆），纯 2D 回退画整栏 + 2D 牌堆。`test_battlescreen` 扩到 15/0（热区与 id 一一对应、次数数据源、图标资源；改坏次数触发 FAIL 反向有效），真 GL 截图 `tools/v099_item_screen.png` 目视确认两格清晰不溢出、点击派发进入 hammer_mode。**全量 43 套 headless 零 FAIL**，Web 导出零致命错误。
>
> **v0.98（2026-12-11）**：**能量屏一屏三用**——左上那块能量显示屏现在可点击循环切换三种读数：**能量 → 天气 → 续关蜡烛 → 能量**。① 能量模式保留原 6 格三态屏与恢复/解锁动画（标题带天气名）；② 天气模式显示当前天气名 + 效果描述（按像素宽度折行）；③ 蜡烛模式画 5 支蜡烛图标（按剩余数点亮、带火焰）+ 读数。切换时有金色高亮边框 + 底部分页点提示，点击热区为能量屏矩形；每场战斗从能量模式起、重入 setup 复位。`BattleScreen` 新增 `_readout_mode`/`_cycle_readout()`，绘制拆为 `_draw_energy_cells`/`_draw_weather_readout`/`_draw_candle_readout`。扩展 `test_energy_screen.gd`（21/0，改坏循环取模触发 3 FAIL 反向有效），真 GL 三模式截图 `tools/v098_readout_*.png` 目视确认。**全量 43 套 headless 零 FAIL**，Web 导出零致命错误。
>
> **v0.97（2026-12-11）**：**统一道具系统 + 移除命运骰与宝石**——① 新建 `data/ItemCatalog.gd`（道具数据单一真源：id/名称/角标/描述/kind/图标/次数）+ `core/ItemRuntime.gd`（每场持有/次数/回合重置/快照），把**锤子**（per_turn 1 次）与**死亡卡**（passive）纳入统一管理，为将来加新道具留出扩展点；`Battle.items` 接入（锤子次数由 ItemRuntime 权威计数，`hammer_enabled`/`hammer_used_this_turn` 保留兼容镜像），`BattleScreen` 道具格与详情改由 ItemCatalog 驱动，`BattleStage3D.sync_items()` 让桌面钳子随持有显隐。② 移除**命运之骰**（卡牌/卡图/道具格/use_dice_of_fate/WagerArt 映射/测试）与**宝石系统**（Resources/BattleResources 的 gem、凝晶印记 gem_condense、费用角标、HUD、规则书文案；存档兼容忽略旧 gem 字段）。新增 `test_item.gd`（42/0，改坏次数触发 9 FAIL 反向有效），`test_battlescreen` 补道具接线断言（11/0）。**全量 43 套 headless 零 FAIL**，Web 导出零致命错误。
>
> **v0.96（2026-12-10）**：**恢复「雨」天气（与「酸雨」是两种独立天气）**——此前代码只有酸雨、漏实现设计文档 4.5 本有的普通「雨」；雨每回合末给双方造物叠 1 层**寒冷**(cold)，寒冷满 5 层则延缓该造物攻击到下回合并清零（与冻结同为跳过范式）。**酸雨完全不变**（仍只叠腐蚀破防+封亡语），不会逆天。寒冷为环境专属印记（不进池/不可转移），补木刻雪花图案。新增 `test_v096.gd`（30/0，改坏叠层+阈值时反向验证有效），印记 54→55、天气 7→8 断言同步。**v0.96.1**：移除设计文档里的「清燃烧 2 层」——本作无燃烧造物印记，属死代码。
>
> **v0.95（2026-12-10）**：**黄昏赌局新条款「灾祸」**——加注后起手牌组塞一张灾祸（0 攻 1 血、献祭值 3；回合结束时若仍在手中，随机烧掉一张其他手牌，本场战斗消失、战后回归），牌组恒 20 张（替换一张基础卡）；**魔法阵两条规则**——首领牌（boss_*）：不可作供体、不可作受体，UI 直接不列出；**伙伴印记重做**——按携带者种族召唤一只同族造物（如狼→犬科），无族（含 boss_plague）则随机择一个现实种族召唤。新增 `test_v095.gd`（46/0，反向验证 9 FAIL 有效），程序化灾祸卡图（主权干净），全量零 FAIL。
>
> **v0.94（2026-12-10）**：**魔法阵 3D 化**——节点装置从「书」升级为真 3D 法阵：三层发光符文环（TorusMesh）+ 12 枚符文刻度 + 四方符文柱 + 悬浮水晶 + 受试立牌，转移成功时符文环脉冲、水晶升腾爆亮、供体立牌焦碎下沉（引雷针/蒸汽阀之后第三个 3D 节点装置）；**僵尸进程**（用户亲创「神卡」）——2 能量 2 攻 1 血，自带**脆骨**（攻击后自碎产骨）+ **厌恶**（原作 Repulsive，考证 purefunc ID21/中文维基：敌方造物无法主动攻击，天气/自爆/反伤仍能命中）+ **残留进程**（专属毁灭语，死亡/献祭/锤击/酸雨都在原地留一个 D进程 0/3 占格）；新增两个印记、两张程序化木刻卡图（主权干净）。新增 `test_v094.gd`（38/0，改坏时 34/4 反向验证有效），全量 40 套零 FAIL，Web 零致命错误。
>
> **v0.93（2026-12-09）**：**殉爆对齐原作 Detonator(ID52)**——死亡时对位(面前)+本方左右相邻各 10 伤，献祭/锤子/战死/酸雨**无差别全触发**（用户拍板，覆盖资料"献祭不触发"），加连锁重入守卫，并修掉 `_damage_adjacent` 只炸第0格的老 bug；**沙尘暴尘埃**（本作原创）——覆 3 层/已有 +3，隔一回合起每回合末扣 ceil(层数/2) 伤、减 1 层，滚雪球式增伤。新增 `test_v093.gd`（32/0，反向验证 14 FAIL），全量 38 套零 FAIL，Web 零致命错误。
>
> **v0.92（2026-12-09）**：照搬原作两个通用印记——**脆骨**（攻击后死亡并产 1 骨，产骨流核心）+ **哨兵**（造物移入对位格打 1 伤，覆盖出牌/上场/召唤/位移四路径）；两张原创承载卡骨枪兵/哨戒木偶（程序化木刻插画，主权干净）。只借机制内核，Sentry Drone 科技卡等原作表达不搬。自爆（殉爆）v0.25.2 已有。新增 `test_v092.gd`（40/0，反向验证 9 FAIL），全量自检零 FAIL，Web 零致命错误。
>
> **v0.91.1（2026-12-09）**：修复教学战 Web 端 `rp_child is null`——`TutorialBattleScreen.gd` 把根节点为 `CanvasLayer` 的 `DialogueBox.tscn` 误转成 `Control` 导致 `add_child(null)`；改为 `CanvasLayer`。新增 `test_tutorial_scene.gd` 走真实实例化路径（10/0，反向验证错误代码 5/5 FAIL），Web 全流程零致命错误。
>
> **v0.91（2026-12-09）**：引雷针 / 蒸汽水阀从纯 2D 弹窗升级为**完整 3D 舞台**——`scenes/NodeStage3D.gd/.tscn` 复用战斗工厂的暗黑木刻桌面，中央摆原创程序化低模装置（八角座+铜柱+放电球+锯齿闪电 / 横躺锅炉+铜箍+炉门+可转阀门轮+压力表+蒸汽球+受试立牌），结算触发雷击/蒸汽爆炸+立牌碎裂动画；界面改左右分栏：左 3D 装置、右半透明面板。装置属「机制借鉴、表达全原创」，无原作素材。新增 `test_node3d.gd`（22/0），全量自检零 FAIL，Web 零致命错误，截图实证见设计文档 v0.91 / `tools/nodeui_*.png`。

## 当前状态：v0.86 第 1 章「献祭经济按原作校正 + 造物图鉴」· 普通1血/三血印记3血+献祭产骨 + 蟑螂/黑山羊/骷髅1攻/燃料2血

> **v0.86 用户纠错落地**：查证 Fandom《Blood》《Unkillable》后更正——献祭价值固定 1/3 血（与血量脱钩）+产 1 骨；不死之虫非专属、献祭也回手。造物图鉴：C 键或顶栏按钮打开，A/D 翻页。全量 31 套自检 0 失败。详见 `造物图鉴.md` 与考证档案 §12。
>
> **v0.85 数值现实化**：危险→攻/体质→血 + 对数压缩 1-5（真实动物可复现，虚构造物保持设计值，下方声明保留）。

> **v0.84 美术氛围层**：昏黄烛光明暗对比 + 木纹桌面 + 暗角聚焦 + 献祭血迹演出（下方声明保留）。
>
> **数值方法**（单一真源 `data/RealWorldStats.gd`，考证档案 §11）：生命 = log₁₀体重压缩、攻击 = log₁₀危险指数压缩到 1-5。9 种真实动物有现实依据（体重/咬合力/毒液来源可查），石傀/骷髅/机器/Boss 等虚构造物沿用设计值。结果：飞蛾 1/1、蝰蛇 2/2、渡鸦 2/3、灰狼 3/4、野猪 4/4、雄鹿 3/4。费用经现实公式校验与原值一致故未强改。`test_realworld.gd` 保证公式↔卡表一致，全量 30 套自检 0 失败。

> **v0.84（2026-12-07 晚）**：用户「看似不错实际差很多」，罚我去 B 站+权威资料找东西，选「混合：氛围+公共领域版画」路线。搜证（B站 cv43228650 缸脑评测 / TapTap 决堤之BUG 美术日志 / Inscryption Modding Wiki）结论：差距不在摆位/卡面，在**氛围层**（昏黄烛光、暗角、描边二分、木纹纸张材质、献祭演出）。卡面核查为 19 世纪公共领域蚀刻版画真品、不换。四改全程序化：①CRT 后处理从纯黑覆盖→暖冷分级+椭圆暗角+颗粒；②桌面贴程序化木纹；③环境光压暗 0.55→0.28 + 主烛光聚焦 + 右命烛/棋盘补光；④献祭格颤抖+血迹喷溅（加 `_process` 持续重绘）。全量 29 套自检 0 失败，Web `verify_v084.py` 零致命错误，截图实证木纹/明暗/可读性。社区开放属实但是二创工具链非资产授权，铁律不变。考证见上级档案 §10。

## 历史：v0.83 第 1 章「相机俯角与铃铛归位校正」· 低坐姿视角 + 左侧天平铃铛书垂直一线

> **v0.83（2026-12-07 晚）**：用户拷问「铃铛怎么偏到卡牌、相机不像第 1 章」。重读第 1 章资料 + 投影数学双证：v0.82 铃铛 x=-3.9 投影贴住棋盘第一列卡牌、相机俯角 41° 偏鸟瞰。本版①**相机低坐姿**：`make_perspective_camera(5.5,8.5,f50,look-1.0)` 俯角 41°→30°，棋盘远行 y305/近行 y530、让出手牌；②**铃铛归位**：x=-4.8/z=0.4 投影天平正下方、离棋盘 120px，左侧天平→铃铛→书垂直一线；③**眼睛补偿** y2.6/z-6.2 回画面上方 y≈96；④手牌锚点 z5.6→3.8（旧值新相机下出屏）、副牌堆 x7.4→6.8（避贴边），所有锚点随相机重算、光标框仍套实物。全量 29 套自检 0 失败，Web `verify_v083.py` 零致命错误。考证见上级档案 §9。

## 历史：v0.82 第 1 章「方向键桌面光标导航 + 物件按原作重排」· ↑↓←→移动光标查看天平/道具/牌堆/预告区/手牌

> **v0.82（2026-12-07 晚）**：用户指出物件位置错、牌堆道具仍是 2D，要求「像原作一样用方向键移动光标查看」。查证：原作 PC 是 point-and-click 光标查看，PS5 制作人原话「snap between views with the analog stick」正是方向键方案的官方依据。本版①**方向键光标导航**：11 区域世界锚点+邻接表，↑↓←→吸附切换（↑预告/↓手牌/←天平铃铛书/→道具牌堆），金框准星套在实物上，Enter 弹真实详情（天平净差/牌堆剩余/道具/预告牌/命数），Esc 收起；②**物件按原作重排**：左天平→铃铛→书，右道具→红蓝主副牌堆→两支命蜡烛（右远角）；③**去 2D**：`_draw_right_panel` 在 3D 模式 return，牌堆道具全是桌面 3D 实体。全量 29 套自检 0 失败（新增 `test_cursor_nav` 34/0），Web `verify_v082.py` 零致命错误，截图实证光标框+真实详情+右侧实体。方案见 `重构方案-v0.82.md`，考证见上级档案 §8。
>
> **v0.81（2026-12-07 傍晚）**：用户「有这味儿了，75%，但左边/右边不像原作，手牌要扇形，那眼睛是谁？」——查证原作第 1 章截图后确认：透视骨架对了，但左右 2D 面板挡住桌面实物。本版①**左侧**撤掉血/骨/燃料/能量/宝石栏与重复天平刻度，只留小净差纸签，3D 天平/铃铛/书完整露出并重排；资源读数集中到顶部一行 HUD。②**右侧**撤掉羊皮纸「战斗须知」面板与金边框，露出桌面实体牌堆（`make_deck_stack`）+钳子+命蜡烛，提示改底部带底衬单行。③**手牌**扇形 ±1.6°→±15°、牌互相遮挡、弧形排布。④**对坐者**：解释原作是莱西 Leshy（本作仍称「对坐者」，用户说黄昏还没慌）；移除顶部一排"黑珠子"灌木/叶球、头影缩到最小，只剩一双眼睛。6 套自检全绿（`test_stage_factory` 21/0、`test_stage3d` 28/0），Web `verify_v081.py` 零致命错误，`verify_v081_battle.png` 实证。方案见 `重构方案-v0.81.md`。纯 2D 回退保持原样。
>
> **v0.80（2026-12-07 下午）**：透视全场景重构——真透视相机 + 世界固定 4×3 棋盘（近大远小梯形）+ 2D/3D 四角投影对齐 + 三件实体恢复竖立 + 暗绿氛围 + 对坐者眼睛 + 手牌前景。全量 28 自检 0 失败，Web 零致命错误。详见上级设计文档 v0.80 声明。
>
> **v0.79（2026-12-07 早）**：用户批评前几版「和原版一个天上一个地下、改了跟没改似的」——根因是布局骨架从没按原作动过。本版按查证资料重做：①**左侧三件立体实体**——黄铜双秤盘天平（砝码=牙齿、净差±5判胜）、铃铛、摊开的印记书；关键突破是把天平/铃铛绕 X 轴倾 -65°/-55° 让正面朝向正交相机，**立柱/横梁/双秤盘完整可见**（此前 70° 俯视把立柱压扁，正是「3D 跟没加似的」根因）；②**右侧**道具区（锤/骰/亡三格）+ 双牌堆（主/副+张数）+ 记命蜡烛；③**印记书浮层** `core/SigilBook.gd`——45 印记羊皮纸对开双页、A/D 翻页、右键查卡；④**完整原作键位**——空格结算 / A D 翻书 / Esc / 右键详情，触屏按钮全保留。全量 28 自检 0 失败（`test_sigilbook` 11/0、`test_battle_keys` 10/0），Web `verify_v079.py` 零致命错误，`verify_v079_battle.png`/`verify_v079_book.png` 截图实证。详见上级设计文档 v0.79 声明。

## 历史状态：v0.78 场上卡牌搬进 3D 桌面 · 卡面烘焙成纹理贴 3D quad

> **v0.78（2026-12-06 深夜）**：用户拍板"大工程就是大工程，继续"——把 v0.77 暂缓的"卡牌贴 3D 桌面"落地。①新增 `core/CardFacePainter.gd` 卡面绘制单一真源（2D 手牌与 3D 卡面共用，零漂移）；②新增 `core/CardFaceBaker.gd` 用一次性 SubViewport 把 2D 卡面烘焙成 ImageTexture、按签名缓存；③新增 `core/BoardCards3D.gd` 让 12 个场上槽位的卡面成为躺在桌面的 3D quad（顶面烘焙卡面 + 侧边厚度 + 接触阴影），与天平/烛台共享纵深、正确遮挡；④2D 层只留献祭/冻结等高亮叠加，手牌与拖拽判定保持 2D（原作手牌即手持物）。`test_stage3d` 26/0、`test_cardbaker` 10/0、`test_battlescreen` 8/0、全量 0 失败，Web 端到端 `verify_card3d.py` 零致命错误、`verify_card3d.png` 实证 6 张卡面清晰对齐。诚实边界：正交俯视下卡面视觉仍是平铺纸牌（与原作一致），可见立体物是 v0.77 的天平/铃铛/烛台/眼睛。详见上级 `黎善明夜-设计文档.md` v0.78 声明。

## 历史状态：v0.77 立体天平落地 · 天平/铃铛/蜡烛成桌上真 3D 物件

> **v0.77（2026-12-06 深夜）**：用户批评"3D 加了跟没加似的，人家的 3D 是立体的天平"——核查属实，v0.76 的 3D 只是垫底背景布。本版：①移除 2D 天平本体，3D 横秤放大移到左侧面板后方、砝码（牙齿）随净差落盘；②桌面加宽到 x±11 覆盖全屏，消除面板背后灰虚空；③桌对面加抽象发光眼睛（对坐者）；④铃铛/钳子/记命蜡烛立体化到桌边，蜡烛随 `player_candles` 熄灭；⑤左右面板收缩+半透明让桌面露出。`test_stage3d` 24/0、全量 0 失败、Web 端到端零致命错误，`verify_stage3d.png` 实证左侧立体天平可见。**技术取舍**：2D Canvas 恒盖 3D + 透视会挤走道具，故保持正交相机、靠物件造型+面板让位实现立体感。

## 历史状态：v0.76 大重构完成 · 地图 + 战斗表现层 3D 化

> **v0.76（2026-12-06）**：用户拍板"地图换成 3D、战斗界面全部换成 3D、原作怎么做我就怎么做"，三岔口确认"忠实原作混合 + 骨架保留"。A→E 五阶段全落地：
> - **A** `Stage3DFactory`（共用低模桌面工厂）+ `Stage3DUtil`（2D↔3D 坐标映射）——`test_stage_factory` 21/0；
> - **B** 战斗 3D 道具（横秤随天平倾斜/铃铛弹跳/老虎钳开合/烛台群）+ CRT 后处理，卡面/天平读数仍 2D——`test_stage3d` 22/0；
> - **C** 地图羊皮纸 3D 化（`MapStage3D` 桌面+两端卷轴、`PawnMesh` 立体棋子、棋子沿 3D 纸面行走）+ 2D 纸内容半透明——`test_map3d` 19/0，探针 `MapShotProbe` 截图实证；
> - **D** `PerfGuard`（桌面/Web 不强制锁帧、移动端减烛光、战斗/地图独立回退开关）；
> - **E** 全量 headless 0 失败、战斗 Web 端到端 `verify_stage3d.py` 零致命错误、地图探针截图确认。
>
> 诚实边界：3D 层是"满屏 2D UI 下垫 3D 桌面/卷轴/道具"，卡牌/读数/节点图标仍 2D 平贴——这是原作混合管线，非全 3D。详见上级 `黎善明夜-设计文档.md` v0.76 声明与 `重构方案-v0.76.md`。

## 历史状态：v0.75 重构启动 · 3D 桌面场景层已落地

> **v0.75（2026-12-06，进行中）**：两项重大方向修正——①**解除"禁 3D"铁律**：卡牌游戏无大量 3D 渲染、压力极小（用户实证：2016 入门本能跑原作）；原作本身就是 low-poly 3D 小屋 + 2D 卡 + 后处理的混合管线。改为**3D 桌面环境 + 2D 卡牌/UI**（3D 只渲染桌面/烛台/暗木背景，卡牌/UI 保持 2D 叠加，不进 3D 坐标系）。②**砍掉"战斗残局化"**：原作第 1 章没有残局设计，此前 6~8 个预设残局模板是错误原创，已废弃；解题点由机制自然长出。③抽牌改双牌堆二选一抽 1 张（推翻"抽满 5 张"，那是第 2 章逻辑）。
> 本轮已落地：`scenes/BattleStage3D.gd/.tscn`（程序化低模桌面 + 正交俯视相机 + 2 支发光蜡烛 + 黄铜件，全 Static 烘焙光/无动态阴影/零外部资源）；`BattleScreen` 延迟挂载 3D 层（避开 Web 单线程 PackedScene 嵌套实例化竞态），卡槽/面板改半透明让 3D 木桌透出；`_use_3d` 一键回退开关。自检 `tools/test_stage3d.gd` **15/0**，浏览器 `tools/verify_stage3d.py` 证实 3D 桌面在 Web 正常渲染、2D UI 正常盖上去、零致命错误。渲染管线已是 gl_compatibility（Web 友好），未改动。详见 `黎善明夜-设计文档.md` v0.75 前置声明与 `重构方案-v0.75.md`。

## 当前状态：v0.73 四处视觉提质完成（卡面/印记/天平/地图）

> **v0.74（2026-12-06）**：棋子走到节点才进入（`_walking` 锁输入 + 沿路弹跳行走，自检 `test_walk`）；献祭原作化（费用改血滴/骨/水滴图形计数、选中红罩+「+N血」、资源栏血滴对比条、血滴闪光）；锤子/铃铛换木刻插画（`data/art/*.webp` + `ToolButton` 羊皮纸圆牌图标按钮）；教学战落地（`TutorialDirector` 7 段固定剧本 + 编排必输 + 手把手门控 + 战败发死亡卡，`test_tutorial` 14/0，浏览器 `verify_tutorial.py` 闭环零错误）；补齐 `DialogueBox.tscn` 原作式逐字字幕。21 套 headless 自检全过。硬约束：**难度是底座、挑战叠加其上，不拆开**。详见上级 `黎善明夜-设计文档.md` v0.74。

## 当前状态：开始界面已完成（内容阶段第一步，历史记录）

系统底座 + 多端适配 + **开始界面**已落地。已完成：

### 开始界面（设计文档 v0.41 定稿，忠实迁移 JS 版）
- `scenes/StartScreen.tscn` + `scenes/StartScreen.gd`：昏暗木屋牌桌背景铺满 + 顶部低调游戏名 + 底部 `– 继续 –` 与 5 个纯图标（新游戏/继续/设置/规则/退出）
- 交互：点按直接进入 / 拖到烛火点燃（残影跟随、接近火焰暖白高亮、火焰脉动、烧尽后进入）——两种都经浏览器实测
- 元叙事：`autoload/MetaStore.gd`（`user://meta.json`）新游戏初始灰、玩过一局解锁并持久保存（自检 7/0）
- 关键实现：`_relayout()` 复刻 CSS `background-position:71% 53%/cover`，让图上火焰点始终对齐容器同百分比点，避免宽高比变化时热区漂移
- 素材：`data/art/menu-bg.webp`（JS 版提取）+ `data/icons/*.png`（5 个 SVG 图标用 cairosvg 烘焙，46×66）
- 验证：`tools/verify_menu.py`（渲染）、`tools/verify_menu_interact.py`（点按+拖拽断言）、`tools/test_meta.gd`（元叙事自检）
- **五个图标的落地场景（难度选择/设置/规则/地图）为后续阶段，当前只发信号 + toast 反馈**——遵循"先搭系统后建内容"

### 前置底座

- Godot 项目配置（`project.godot`）：像素完美（Nearest 过滤）、WebGL2 兼容渲染、1280×720 viewport
- **四套系统底座**（接替 JS 版，均经 headless 自检 29 项全通过）：
  - `autoload/Logger.gd` — 分级/分类日志、环形缓冲、信号订阅、查询
  - `autoload/CrashGuard.gd` — 崩溃快照（Godot 式：主动 capture + 脚本回溯 + `user://` 落盘 + 下次启动提示导出）
  - `core/Registry.gd` — id 冲突快速失败、批量回滚、排序查询
  - `core/Resources.gd` — 四资源数据模型与通用结算接口（语义留待内容阶段按考证修正）
- Autoload 契约：`EventBus`（全局信号总线）、`GameState`（流程/断章开关，仅解锁第 1 章）
- 全局中文字体主题 `data/default_theme.tres`
- **多端适配底座**：强制横屏
  - `project.godot`：1280×720 横屏基础分辨率 + `canvas_items`/`expand` + orientation=landscape
  - `html/rotate_notice.html`：竖屏旋转提示遮罩，经 `export_presets.cfg` 的 `html/head_include` 内联注入导出 HTML
  - 关键事实：网页无法锁定物理屏幕方向（浏览器安全模型），`OS.set_screen_orientation()` 在 Web 无效；真正兜底靠 CSS 遮罩
  - `tools/verify_responsive.py`：四档验证（桌面/平板横/手机横正常，手机竖屏出遮罩）——全通过
- 启动场景：`scenes/StartScreen.tscn`（`Main.tscn` 保留为骨架验证用）
- Web 单线程导出预设 `export_presets.cfg`（已排除 tools/ 与 md）
- 五图标已落地：规则/设置/新游戏难度选择/地图骨架场景 + `SceneRouter` 路由（压栈/回退/替换/分平台退出）
- **对话/台词系统**：`DialogueDirector`（逻辑）+ `DialogueBox`（底部木牌字幕，逐字/静音）+ 黄昏台词（教程战 21 句 / 结局 6 句）；教学战落座段已接"继续"入口
- **卡牌燃烧特效** `core/CardBurn.gd`：程序化网格烧牌（一角起火→沿边蔓延→炭化→冒烟→爆燃→焦黑碎片飘散），无 shader/Web 兼容；替换开始界面旧的"缩小变暗"动画
- **单一牌组+背包底座**（v0.65 推翻双牌堆）：`DeckConfig`（牌组20/背包60）+ `Deck`（单一牌组）+ `Collection`（背包/收藏池）+ `DeckEditor`（Alter Deck 两向转移、失败回滚）；三档难度牌组统一20张、疲劳/奖励保留属内容与资源层
- **开局流派发卡** `core/StarterDeck.gd`：开局三选一（燃料/骷髅/蜜蜂）重定义为流派选择 → 进地图按流派发 20 张牌组+背包卡，按难度过滤稀有卡（奖励区分）；`GameState` 持有起手牌组并入档，旧瓶装新酒
- 自检 `tools/test_systems.gd` + `test_foundations.gd` + `test_navigation.gd` + `test_dialogue.gd` + `test_cardburn.gd` + `test_deck.gd` + `test_starter.gd` + `test_map.gd` + `test_map_flow.gd` + `test_fx.gd` + `test_nodeevents.gd` + `test_nodescene.gd` + `test_battle.gd` + `test_battlescreen.gd` + `test_battle_route.gd` + `test_cardart.gd` + `test_wager.gd` + `test_visual.gd` + `test_sigilart.gd` + `test_walk.gd` + `test_tutorial.gd` + **v0.76 新增：`test_stage_factory.gd` / `test_stage3d.gd` / `test_map3d.gd`** + 端到端 `verify_web.py` / `verify_navigation.py` / `verify_dialogue.py` / `verify_cardburn.py` / `verify_map.py` / `verify_unfold.py` / `verify_fx.py` / `verify_nodes.py` / `verify_battle.py` / `verify_hammer.py` / `verify_wager.py` / `verify_tutorial.py` / **`verify_stage3d.py`（战斗 3D Web 端到端）**

> **v0.76 3D 自检命令**：`godot --headless --script tools/test_stage_factory.gd`（21/0）、`test_stage3d.gd`（22/0）、`test_map3d.gd`（19/0）；战斗 3D Web 端到端 `xvfb-run -a python3 tools/verify_stage3d.py`（零致命错误）；地图 3D 渲染探针 `xvfb-run -a godot tools/MapShotProbe.tscn`（输出 `tools/map_probe.png`）。回退开关：战斗 `BattleScreen.gd` 的 `_use_3d`、地图 `MapScreen.gd` 的 `_use_3d_map`，设 false 即退回纯 2D。

系统自检：`godot --headless --script tools/test_systems.gd`（29 通过 / 0 失败）
第二层底座自检：`godot --headless --script tools/test_foundations.gd`（62 通过 / 0 失败，印记两套/地图/存档）
导航自检：`godot --headless --script tools/test_navigation.gd`（29 通过 / 0 失败，路由栈/导出导入/开局）
对话自检：`godot --headless --script tools/test_dialogue.gd`（34 通过 / 0 失败，注册/逐句/逐字/阶段/台词完整性）
燃烧自检：`godot --headless --script tools/test_cardburn.gd`（114 通过 / 0 失败，阶段/着火时序/碎片/爆燃/回调）
牌组背包自检：`godot --headless --script tools/test_deck.gd`（35 通过 / 0 失败，容量/两向转移/失败回滚/分层往返）
开局发卡自检：`godot --headless --script tools/test_starter.gd`（26 通过 / 0 失败，三流派/背包20/稀有随难度降级但不减总数）
地图逻辑自检：`godot --headless --script tools/test_map.gd`（14 通过 / 0 失败，33节点/确定性/29分叉/走到boss/断链）
地图流程自检：`godot --headless --script tools/test_map_flow.gd`（19 通过 / 0 失败，发卡→存档→读档→通关解锁→断链）
FX 系统自检：`godot --headless --script tools/test_fx.gd`（15 通过 / 0 失败，注册表26/API/编排/降级/无3D）
节点结算自检：`godot --headless --script tools/test_nodeevents.gd`（37 通过 / 0 失败，水房炸率/引雷上限/魔法阵转移/事件给牌/rng确定性）
节点界面自检：`godot --headless --script tools/test_nodescene.gd`（8 通过 / 0 失败，五类界面实例化+按钮点击链路+返回回调）
战斗核心自检：`godot --headless --script tools/test_battle.gd`（37 通过 / 0 失败，21真实卡/抽满5张/献祭=生命/天平判胜/天气/锤子/45印记hook/Boss/骰子）
战斗界面自检：`godot --headless --script tools/test_battlescreen.gd`（8 通过 / 0 失败，场景实例化+渲染+按铃+出牌）
战斗接线自检：`godot --headless --script tools/test_battle_route.gd`（6 通过 / 0 失败，地图battle节点→战斗层→胜负信号）
元叙事自检：`godot --headless --script tools/test_meta.gd`（7 通过 / 0 失败）
开始界面交互：`python3 tools/serve.py` 后 `DISPLAY=:1 python3 tools/verify_menu_interact.py`（点按 + 拖拽断言）
导航验证：`python3 tools/serve.py` 后 `DISPLAY=:1 python3 tools/verify_navigation.py`（五图标闭环 + exit 分平台）
对话验证：`python3 tools/serve.py` 后 `DISPLAY=:1 python3 tools/verify_dialogue.py`（落座段逐字 + 推进 + 进地图闭环）
燃烧验证：`python3 tools/serve.py` 后 `DISPLAY=:1 python3 tools/verify_cardburn.py`（逐帧截图确认起火/蔓延/爆燃/碎片五阶段）
地图验证：`python3 tools/serve.py` 后 `DISPLAY=:1 python3 tools/verify_map.py`（选 fuel→牌组20+背包20→进第1章33节点地图，零脚本错误）
展开动画验证：`DISPLAY=:1 python3 tools/verify_unfold.py`（展开播完→节点可点→进度存档）
FX-lab 验证：`DISPLAY=:1 python3 tools/verify_fx.py`（设置→特效实验室→分组播放展开特效，零脚本错误）
节点交互验证：`DISPLAY=:1 python3 tools/verify_nodes.py`（进地图→点 a3 事件节点→浮字结算给牌→返回地图，零脚本错误）
卡面插画自检：`godot --headless --script tools/test_cardart.gd`（21 通过 / 0 失败，20 张木刻版画 webp 覆盖 21 卡）
战斗验证：`xvfb-run -a python3 tools/verify_battle.py`（教学战→进地图→点 a4 战斗节点→拖拽出牌→按铃结算→回合推进，零脚本错误，截图确认第1章木刻插画风棋盘/明牌预告/黄铜横秤中文无豆腐块）
锤子验证：`xvfb-run -a python3 tools/verify_hammer.py`（出牌→点「锤子(1次)」→砸己方造物→日志确认100伤死亡，零脚本错误）
赌局自检：`godot --headless --script tools/test_wager.gd`（70 通过 / 0 失败，14条款/筹码/聚合/叠加难度/发卡效果/升级/契约牌流程接线）
赌局视觉：`xvfb-run -a godot --script tools/wager_visual.gd`（渲染横向契约牌界面截图，确认木刻插画+羊皮纸卡面+筹码进度条+底部按钮）
印记图案自检：`godot --headless --script tools/test_sigilart.gd`（v0.94：54 条印记全部有专属木刻图案、8 类色系互不相同、纯2D）
v0.94 专项自检：`godot --headless --script tools/test_v094.gd`（38 通过 / 0 失败，僵尸进程脆骨+厌恶+原地留D进程全路径 + 3D 魔法阵装置）
视觉系统自检：`godot --headless --script tools/test_visual.gd`（10 通过 / 0 失败，木纹/羊皮纸/暗角/光晕纹理非纯色可复现、主题样式可用、纯2D）
棋子行走自检：`godot --headless --script tools/test_walk.gd`（7 项全过，点击先锁定→棋子沿路移动→到位才进入节点、锚点正确）
教学战自检：`godot --headless --script tools/test_tutorial.gd`（14 通过 / 0 失败，7 阶段推进/门控/固定剧本/快赢强制必输/战败引死亡卡）；浏览器闭环 `tools/verify_tutorial.py`（落座对话→按铃→编排必输→发死亡卡→回主菜单，零脚本错误）
战斗视觉截图：`xvfb-run -a godot --path . --script tools/battle_visual.gd`（渲染攻血徽章 + 印记图案 + 黄铜天平倾斜态，输出 `tools/battle_visual.png`）
地图视觉截图：`xvfb-run -a godot --path . --script tools/map_visual.gd`（渲染羊皮纸 + 松树 + 曲线虚线 + 木刻节点 + 小兵棋子，输出 `tools/map_visual.png`）
全局视觉：`core/TextureForge.gd`（程序化木纹/羊皮纸/暗角）+ `core/VisualTheme.gd`（暗木烛金羊皮纸统一语言）+ `UIFactory` 升级（六界面木纹面板）；挑战/战斗/地图/节点/规则/菜单逐界面截图验收（v0.72）
发卡验证：`python3 tools/serve.py` 后 `DISPLAY=:1 python3 tools/verify_starter.py`（选 fuel→开局 deck=20 bag=8→进地图）
多端验证：`python3 tools/serve.py` 后 `DISPLAY=:1 python3 tools/verify_responsive.py`（四档全通过）

## 目录约定

```
autoload/   全局单例：Logger / EventBus / GameState / MetaStore / SaveStore /
            SceneRouter / DialogueDirector / DialogueBox(脚本) / CrashGuard
core/       逻辑层：Registry / Resources / SigilDef / SigilRegistry / SigilSet /
            SigilDispatcher / SigilEnhancer / CardInstance / MapGraph / UIFactory /
            DialogueLine / DialogueSequence / DragFlame / CardBurn /
            DeckConfig / Deck / Collection / DeckEditor / StarterDeck（内容后续填）
view/       视图层：棋盘/卡牌/天平等节点脚本（后续填）
data/       数据层：字体主题、开始界面素材（art/icons）、dialogues/ 台词；卡牌/印记/Boss 后续填
scenes/     场景：Main / StartScreen / RulesScreen / SettingsScreen /
            NewGameScreen / MapScreen（战斗场景后续填）
build/      Web 导出产物（.gitignore 忽略）
tools/      验证/辅助脚本
```

## 开发工作流

```bash
# 1. 本地编辑后，命令行导出单线程 Web 到 build/
godot --headless --export-release "Web"

# 2. 启动本地 HTTP（正确 MIME：wasm→application/wasm）
python3 tools/serve.py

# 3. 浏览器验证渲染（需带显示 + swiftshader，无头模式缺 WebGL2）
DISPLAY=:1 python3 tools/verify_web.py
```

导出产物可整个 `build/` 目录 FTP 上传到 `htdocs`，无需服务器特殊配置
（单线程版不需要 COOP/COEP 头；`.wasm` 需 `application/wasm` MIME）。

## 已知待办

- ~~五个图标的落地场景未接~~（v0.66 已全接：新游戏/继续/设置/规则/退出五图标均可进对应场景）。
- ~~开始界面 BGM 尚未接入~~（v0.119 已接：`data/audio/menu.ogg` 等六曲 + CC0 署名，见音频档案）。
- 拖拽火焰光圈是暖黄方形 ColorRect，原作是圆形虚线脉动；视觉细节后续打磨，功能语义已对。
- 资源语义待内容阶段按 v2/v3 考证修正（第 1 章血/骨/能量/宝石，JS 版的"燃料油桶"是错的）。
- 存档系统（ persisted deck/delta）尚未在 Godot 落地；`user://` 读写已实测可用，Web 上由 Emscripten IDBFS 提供，届时实证。
- 中文字体 `NotoSansCJKsc-Regular.otf` 约 16MB（pck 14MB）；后续按实际用字做子集化，减小 Web 体积。
- 首次导入新字体时 Godot 会报一次 "No loader found"（主题在字体生成 .import 前加载），第二次导入即正常，不影响导出。

## 铁律

- 只打磨第 1 章原创内容；第 2/3/4/终章代码保留但断链（`GameState.UNLOCKED_CHAPTERS = 1`）
- 通关结算回主菜单
- 联网实证，不凭印象，不造专名；2D 卡牌/UI + 3D 桌面环境混合管线（v0.76 起，原「不用 3D」已作废）
