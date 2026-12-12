# Godot 迁移可行性核查（2026-12-06 实测）

> 用户决定换 Godot。本文件记录"换之前必须先确认"的硬事实，全部实测/官方文档，不凭印象。

## 一、用户给出的前置条件（已核实）
- **仓库 + token**：`https://gitcode.com/shichencike/temp255.git`，用户 `shichencike`，token 存在 `~/.git-credentials`，`git ls-remote origin HEAD` 实测连通 → 写完可直接 `git push`，无需用户再提供。
- **当前仓库状态**：`main` 分支，最近提交 `ed61257`。工作区有**大量未提交改动**（v0.64 全部代码：battle.js/render.js/css 等 8 个 M + 14 个未跟踪文件）。**换引擎前必须先处理这些**（提交到分支或另存），否则丢失。

## 二、本沙箱能力（实测）
- **桌面**：Xvfb `:1` 1280×800 + openbox + x11vnc(5900) + noVNC(6080) + Chromium CDP(9222)。可跑 GUI 应用。xdotool 可用，已实测能操作 Godot 导出对话框。
- **无公网 IP**：出口 IP 查询空返回；网卡仅 `169.254.x`/`172.17.x`（Docker 内网）。VNC 走平台隧道预览，非公网端口。用户判断正确。
- **Godot 版本**：4.7.2.stable.official.ed1daf0bf，`--version` 跑通。
- **导出模板**：`ghproxy.net` 镜像第一次下成 0 字节；换 `gh-proxy.com` + 断点续传 36 秒下全 1281349702 字节（与 HEAD 的 Content-Range 一致），`unzip -t` 全通过。两个镜像 HEAD 都返回 `bytes 0-1023/1281349702`，可交叉验证大小。装到 `~/.local/share/godot/export_templates/4.7.2.stable`（软链到解压目录）。
  - **教训**：GitHub 直链被拦，必须走 `https://gh-proxy.com/<github-url>` 之类镜像；下完必校验字节数 + zip 完整性。

## 三、Godot Web 导出关键事实（官方文档，多源交叉确认）
来源：docs.godotengine.org `tutorials/export/exporting_for_web.html`（4.3/4.5 版）+ musesgame 镜像 + hosting.md

### 导出产物
- `.html`（入口，可改名 index.html）+ `.wasm`（引擎二进制）+ `.pck`（游戏资源包）+ `.js`（启动代码）+ `.png`（启动图）

### 服务器要求 —— 决定性结论
- **线程版（Use Threads 开）**：需 `SharedArrayBuffer` + 完整跨源隔离，服务器必须发
  `Cross-Origin-Opener-Policy: same-origin` + `Cross-Origin-Embedder-Policy: require-corp`
  → `cheatdusk.xo.je` 是 FTP 静态托管，**加不了头，线程版跑不起来**
  - 原文补充：跨源隔离还意味着**不能有广告/第三方集成**。"the use of multiple threads ... requiring specific server-side headers and complete cross-origin isolation (meaning no ads, nor third-party integrations on the website hosting your game)."
- **单线程版（Godot 4.3+ 官方默认且推荐）**：**任何静态主机直接跑，零特殊配置** ✅
  - 原文："Since Godot 4.3, Godot supports exporting your game on a single thread, which solves this issue... For these reasons, it is the preferred and now default way to export your games on the Web."
  - → **结论：用默认单线程导出，传 FTP 就能玩；这不是妥协，是官方推荐路径**
- **更正（此前凭印象写错）**：PWA 的 service worker **不能**模拟/提供 COOP/COEP 头。
  - 原文：PWA 的 service worker 作用是 "provides a local fallback when no Internet connection is available"（离线缓存），与跨源隔离无关。想用多线程必须服务器真发头，FTP 做不到。
  - 另外 WebGPU、GDExtension 等特性同样需要跨源隔离头 —— 我们都不用，无影响。

### MIME / 压缩
- `.wasm` → `application/wasm`（用错会阻碍启动优化）；`.pck` → `application/octet-stream`
- gzip 后 wasm 约压到 1/4；建议服务器端压缩或预压缩 `.gz`/`.br`

### 已知限制（Web 平台）
- 底层网络不支持（仅 HTTP client/WebSocket/WebRTC）；音频自动播放需用户先点击；麦克风/剪贴板/手柄需安全上下文
- Godot 4 Web 不支持 C#（我们用 GDScript，无影响）
- 无线程版音频用 samples（4.3+ 默认），音效无效果器——对卡牌点击音足够

## 三·补、端到端 Web 导出实证（2026-12-06 实测全通过）
不再靠文档推测，亲手跑通完整链路：

1. **建最小 2D 项目**：`project.godot`（`gl_compatibility` 渲染 + `default_texture_filter=0` 即 Nearest 像素过滤）+ `Main.tscn`（Control+Label）+ `Main.gd`。`--headless --editor --quit` 导入成功。
2. **生成导出预设**：GUI 打开 Project→Export→Add→Web，Godot 自动生成 `export_presets.cfg`（**字段名以此为准，不凭印象**）：
   - `variant/thread_support=false`（单线程，**默认**）
   - `variant/extensions_support=false`（无 GDExtension，也需跨源隔离，我们不用）
   - `progressive_web_app/ensure_cross_origin_isolation_headers=true`（仅 PWA 启用时生效，FTP 仍发不了头）
   - `script_export_mode=2`、`html/canvas_resize_policy=2`
3. **命令行导出**：`--headless --export-release "Web"` 成功。产物：`index.html`(5.4K) + `index.js`(274K) + `index.wasm`(38M) + `index.pck`(2.6K) + 图标 png。
4. **本地 HTTP + 浏览器验证**：`serve.py` 正确设 `.wasm→application/wasm`；Playwright 带显示 Chromium + swiftshader 加载，控制台打印：
   > `Godot Engine v4.7.2-stable` / `OpenGL ES 3.0 (WebGL 2.0)` / `Build configuration: Emscripten 4.0.20, single-threaded, no GDExtension support.`
   > canvas 1000×700，无错误，屏幕渲染出 "GODOT WEB EXPORT OK / 4.7.2"。

**结论**：Godot → 单线程 Web → 普通静态 FTP 托管 → 浏览器可玩，全链路实证成立。坑：无头 Chromium 缺 WebGL2，必须带显示 + swiftshader（本机 Xvfb 桌面已满足）。

## 四、我对 Godot 的了解程度（诚实评估）
- **知识性了解**：GDScript 语法、节点/场景树、2D 坐标系、导出流程——知道
- **实操**：~~从未做过~~ → **已完成最小 2D 项目从导出到浏览器渲染的全闭环**（见三·补）。可开始重制。
- **仍待补（不装懂）**：GDScript 在真实项目里的信号/节点通信写法细节、像素完美多分辨率适配（含整数缩放/视野）、Web 音频自动播放的点击解锁处理、Godot 的存档 API（FileAccess/user:// 对应 IndexedDB 方案）。这些要在实际重制第 1 章时逐项查官方文档，不凭印象。

## 五、换引擎后仍不自动解决的事
- **原作理解**：163 张图 + v2/v3 三章机制 —— 这些是弹药，但工具再好也得靠人把语义做对（血滴/骨头/三章差异此前搞错）
- **公网访问**：跟工具无关，仍靠平台预览 / FTP 上传

## 六、决策
### JS 版存档分支（2026-12-06 已完成，用户要求"弄分支随时回滚"）
- **分支名**：`js-handmade-v0.64`，提交 `45efd81`，54 个文件（9 M + 45 A，含 31 张卡面）。
- **推送**：`git push -u origin js-handmade-v0.64` 成功，`git ls-remote` 确认远端 `45efd81a6dd... refs/heads/js-handmade-v0.64` 存在。
- **回滚方式**：`git switch js-handmade-v0.64` 即可回到完整 JS 手搓版；该分支只进不退，永久保留。
- `main` 仍是 `ed61257`（更早的 JS 版），当前工作分支是 `js-handmade-v0.64`。

### 第一阶段：Godot 骨架已落地（2026-12-06，commit bf3a972，已推送 origin/main）
用户决定：**不另开分支，直接在 main 干活**（JS 版已有 `js-handmade-v0.64` 分支兜底）。第一阶段选"只搭骨架，不做游戏内容"。已完成：
- main 清空旧 JS 文件，转 Godot 4.7.2 项目。
- `project.godot`：Nearest 像素过滤 + gl_compatibility + 1280×720 viewport + stretch/canvas_items。
- **Autoload 契约**：`EventBus.gd`（Godot 原生 signal 总线，接替 JS signal.js）、`GameState.gd`（流程/断章开关，`UNLOCKED_CHAPTERS=1`）。
- 主场景 `scenes/Main.tscn` 仅验证渲染；目录分层 autoload/core/view/data/scenes/tools。
- Web 单线程导出预设 + `tools/serve.py`（正确 MIME）+ `tools/verify_web.py`（Playwright 断言）。
- **端到端实证通过**：导入 0 错误 → 导出 → 浏览器渲染出中文。

### 骨架阶段踩坑（务必记住）
1. **中文豆腐块**：Godot 默认字体无中文。系统有 `NotoSansCJK-Regular.ttc`（19M，第 2 号=SC），用 fontTools 抽出 SC 存成独立 `.otf`（16M）放 `data/fonts/`，建 `data/default_theme.tres` 引用它，`project.godot` 的 `[gui] theme/custom=` 指向该 Theme。**后续做用字子集化把 16M 压下来**。
2. **首次导入字体报错**：主题在字体生成 `.import` 前加载，第一次 `--headless --editor --quit` 报 "No loader found"，第二次即正常，不影响导出。
3. `.uid` 文件（Godot 给脚本生成的）要一并提交；`.import` 文件也要提交（含自动生成的 uid）。`__pycache__/*.pyc` 不要提交，已入 .gitignore。

### 第二阶段：四套系统底座已落地（2026-12-06）
用户定调"先搭系统后建内容"，选了 Logger/Registry/CrashGuard/Resources 四套（Node 场景树用 Godot 原生，不搭模拟层）。全部 headless 自检 **29 通过 / 0 失败**，端到端导出+浏览器渲染通过。

- `autoload/Logger.gd`：四级+分类+环形缓冲(cap 2000)+signal 订阅+query。error/warn 同步 push_error/warning 以便 Web 控制台可见。
- `core/Registry.gd`：非空 id 校验、冲突快速失败、批量注册回滚、enabled 过滤、order 稳定排序。
- `core/Resources.gd`：blood/bone/energy/gem 数据模型 + pay/grant/startTurn/endTurn/snapshot/restore。**语义未写死**，内容阶段按 v2/v3 考证修正（JS 版"燃料油桶"是错的）。
- `autoload/CrashGuard.gd`：Godot 式重设计——JS 的 window.onerror 在 GDScript 不存在；改为显式 capture() + `Engine.capture_script_backtraces()` + `user://crash/` 落盘 + 下次启动提示导出。咬合 Logger.recent()。

### 系统层踩坑（GDScript 特有，务必记住）
1. **`log()` 是 GDScript 内建数学函数**（自然对数，单参数）。自定义 Logger 方法不能叫 `log()`，否则 "Too many arguments" 编译错 → 改名 `write()`。
2. **Autoload 名不能与被解析成 GDScriptNativeClass 的全局名冲突**：`Logger.info()` 在 CrashGuard 里报 "Static function not found in GDScriptNativeClass" → 用 `get_node("/root/Logger")` 取实例再 `.call("write", ...)`。
3. **ScriptBacktrace API 文档领先版本**：4.x 文档列 `get_frame_script_path()`，但 4.7.2 实测无此方法。用 `ClassDB.class_get_method_list("ScriptBacktrace", true)` 枚举真实方法 → 4.7.2 有 `get_frame_count/file/function/line` + `get_language_name/format`，无 `get_frame_script_path`。
4. **`--script` 的 SceneTree 脚本里 `var x := obj.method()` 无法推断类型** → 改显式 `var x: Type = ...`。
5. 导出预设 `exclude_filter="tools/*, *.md"` 排除测试脚本，否则 test_systems.gd 被打包进成品。

### 第三阶段：多端适配底座（2026-12-06，用户指出"基础没打牢，漏了多端"）
用户提问"为何不强制横屏"，采纳——棋盘横向铺开，强制横屏砍掉整套竖屏布局。四档实测全通过。

**关键事实（联网+浏览器实证）**：
1. **网页无法锁定设备物理屏幕方向**：浏览器安全模型，`OS.set_screen_orientation()` 在 Web 上无效。实测确认：orientation=landscape 的导出在竖屏 viewport 里游戏照常渲染（遮罩只是盖住），引擎设置对 Web 画布无强制力。
2. 所以强制横屏靠**两层**：① 引擎层 orientation=landscape + 1280×720 横屏基础分辨率 + `canvas_items`/`expand`；② HTML/CSS 层竖屏旋转遮罩（网页游戏标准做法）。
3. **`html/head_include` 是内联 HTML 内容、不是文件路径**：填路径会把路径字符串原样写进 `<head>`。必须把遮罩的 `<style>+<div>+<script>` 全文转义后写进该字段（每行\n、引号\"）。导出后确认注入成功。
4. 官方多分辨率建议：像素风用 viewport+integer，通用 GUI 用 canvas_items+expand。我们的卡面是 500px 木刻插画（非逐像素素材），用户选 canvas_items+expand；方形 720×720 基础分辨率可同时支持横竖屏，但既然强制横屏就用 1280×720。

**四档验证数据**（`tools/verify_responsive.py`，带显示+swiftshader）：
| 档位 | canvas | 遮罩 | 横向溢出 | 报错 |
|---|---|---|---|---|
| 桌面 1920×1080 | ✅ | 无(对) | 无 | 0 |
| 平板横 1024×768 | ✅ | 无(对) | 无 | 0 |
| 手机横 844×390 | ✅ | 无(对) | 无 | 0 |
| 手机竖 390×844 | ✅ | 有(对) | 无 | 0 |

**待内容阶段注意**：手机横屏 844×390 时 1280×720 viewport 缩到约 0.66×，20px 字缩到约 13px，偏小；内容阶段用响应式字号或提高默认主题 scale。

### 第四阶段：开始界面（2026-12-06，内容阶段第一步）
按设计文档 v0.41 定稿忠实迁移 JS 版 showStart()。启动场景切到 `scenes/StartScreen.tscn`。

**实现要点**：
1. **背景定位**：CSS `background-position:71% 53%/cover` 在 Godot 无直接等价。`_relayout()` 里手算：scale=max(vp/img)，图左边缘=(vp.w-w)*0.71、上边缘=(vp.h-h)*0.53（background-position 百分比语义：图上 P 点对齐容器 P 点）；火焰热区钉在容器 (0.71vp.w, 0.53vp.h)。监听 `size_changed` 重算。实测横屏三档火焰位置都对齐。
2. **图标**：Godot 不直接吃 SVG 纹理 → 用 cairosvg 把 5 个 SVG 烘焙成 46×66 PNG（首次生成 96×128 太大撑满底部盖住"继续"文字，缩到 46×66 修正）。图标用 `Button`+`StyleBoxFlat`（暗底+淡绿描边+阴影）做木牌质感，非裸剪影。
3. **拖拽点燃**：JS 用 `setPointerCapture` 保证按钮外松手也能收到事件。Godot 里按钮 `gui_input` 收不到按钮外松手 → 把 release 处理移到场景级 `_input()`，无论松手在哪都能 `_finish_drag()`。残影跟随、接近火焰暖白高亮、火焰脉动、烧尽后执行动作，全部实测。
4. **元叙事**：`autoload/MetaStore.gd` 用 `user://meta.json` 存解锁状态（新游戏初始灰、玩过一局解锁）。自检 7/0。注意 headless 自检写的是桌面 app_userdata，与 Web 的 IDBFS 隔离，互不影响。

**踩坑（新增）**：
- `TextureButton` 没有 `expand_mode` 属性（那是 TextureRect 的），删掉。
- `btn.icon.modulate` 写法存疑（Texture 非 CanvasItem），但实测灰化/高亮视觉正确（disabled 自动灰化 + theme 生效），暂保留；StyleBox 改为缓存避免每次重建。
- 验证脚本坐标必须实证：HBox 居中后 5 按钮中心 x≈524/582/640/698/756，火焰热区≈(909,382)。曾误用 664 拖拽超出第 3 按钮边界 1px 导致没命中，误判为代码 bug——坐标要对截图实测，别估。
- 探针脚本里 `PlaceholderTexture2D.new()` + `get_theme_color_list()` 在 headless 会挂起/不存在，别用。

**验证**：渲染零错误、点按触发 continue、拖拽点燃触发 settings、元叙事 7/0、系统 29/0、多端四档全通过。成品包测试脚本未混入。

### 第五阶段：第二层系统底座 —— 印记 / 地图 / 存档（2026-12-06，用户指出"印记、地图存档也是系统，也要打基础"）
用户拍板两项：① 印记两套都要（卡牌 Sigil + 地图强化印记）；② 存档=自动 + 手动槽位。全部按"机制无关、只搭骨架不填内容"实现，具体内容（41+4 印记、四骑士章布局、概率数值）留内容阶段。

**新增文件（全部 core/ 纯逻辑，除 SaveStore 为 autoload）**：
| 文件 | 职责 |
|---|---|
| `core/SigilDef.gd` | 单条印记定义：16 个 hook 常量 + 8 分类 + exclusive/environmental 归属 + apply Callable 注入位。内容阶段填具体印记 |
| `core/SigilRegistry.gd` | 包装 Registry，加 by_hook/thunder_pool(引雷池)/is_obtainable。id 冲突快速失败复用 |
| `core/SigilSet.gd` | 卡牌运行时持有的印记 id 列表 + 天生标记 + 2 次转移上限 |
| `core/SigilDispatcher.gd` | hook 分发器：按注册 order 触发匹配印记的 apply(ctx)，不写任何具体效果 |
| `core/SigilEnhancer.gd` | 第二套：印记获得链路——引雷针(随机非专属)/魔法阵(供体全转+2次上限)/图腾追加，概率注入可测 |
| `core/CardInstance.gd` | 模板+变更字段，承载 SigilSet，分层存档枢纽（未变更只存 id 字符串，变更存 id+字段） |
| `core/MapGraph.gd` | 节点图：reachable/enter(不回头)/at_chapter_boss/can_advance(断链守卫 UNLOCKED_CHAPTERS=1)/serialize/restore + 确定性 hash01 |
| `autoload/SaveStore.gd` | 版本化存档：自动+3 手动槽+一份覆盖式 backup，原子写入，**校验原始文本** |

**关键设计（对齐已考证的设计文档/JS 版）**：
- 两套印记分工：第一套=战斗中的能力触发（hook）；第二套=地图上的获取/转移（来源）。归属通则 v1.6：非显式 exclusive 即普通可获得；引雷池=非专属非环境；魔法阵受体最多 2 次转移、天生不计入。
- 存档设计文档 8.4：分层存储（未变更牌只存 ID）+ 只保留一份 backup（每次把上一份 main 挤到 backup，防 G 级历史）。Godot 无 IndexedDB，meta 由 MetaStore 承担、完整存档用 user:// JSON。

**踩坑（新增，务必记住）**：
1. **存档 checksum 不能对「解析后的 payload 重新序列化」求 hash**：JSON 解析会把整数转 float、精度漂移，重序列化文本与写入时不同 → 误判损坏档。**正确做法**：文件格式=首行 checksum + 后续正文 JSON，checksum 直接对原始正文文本求 hash，读取时按首行分离后原样比对，零重序列化。
2. **backup 语义**：必须在写新 main「之前」把旧 main 挤到 backup；写完之后再复制的是新档，违背"上一份备份"。首次无旧档时用本次内容作初始备份。
3. `var loaded := save.read()` 在 SceneTree `--script` 里无法推断返回类型（方法返回 Dictionary 但跨脚本推断失败）→ 显式 `var loaded: Dictionary = ...`。
4. **重复 id 注册会 push_error 打红字**（即使测试预期失败）——这是快速失败设计，属正常，不是 bug。

**验证**：新增底座自检 62/0（`tools/test_foundations.gd`），系统 29/0、元叙事 7/0 无回归；Web 重新导出后浏览器渲染零错误、SaveStore autoload 正常加载。成品包排除 tools/。

### 第六阶段：五图标落地 + 场景路由 + 地图骨架（2026-12-06）
用户拍板：五个图标全接、范围=界面+路由+地图骨架（不含战斗）；exit 分平台（桌面退出进程 / Web 回标题）。

**新增文件**：
| 文件 | 职责 |
|---|---|
| `autoload/SceneRouter.gd` | 场景路由：`navigate`(压栈)/`back`(弹栈)/`replace`(清栈进地图)/`exit_app`(分平台)；`dry_run` 开关供 headless 测栈逻辑 |
| `core/UIFactory.gd` | 三界面共用暗木色面板/标题/按钮/互斥选项组，统一视觉 |
| `scenes/RulesScreen.gd/.tscn` | 规则文本（忠实 JS showRules） |
| `scenes/SettingsScreen.gd/.tscn` | 存档导出/导入 + 返回；Web 导出走 JavaScriptBridge base64→Blob 下载，桌面写 user:// |
| `scenes/NewGameScreen.gd/.tscn` | 名字输入 + 难度三档(设计文档 8.10 实质差异文案) + 副牌堆三选一 → begin_run + 写档 + 进地图 |
| `scenes/MapScreen.gd/.tscn` | 地图骨架：节点按钮 + 黑色短划虚线(多段 Line2D) + 当前高亮 + 可达判定 + 点击自动存档 + 返回标题 |
| `autoload/SaveStore.gd` | 加 `export_to_string`/`import_from_string`（导入借探针槽校验，失败回滚） |
| `autoload/GameState.gd` | 加 `side_deck`/`run_mode`/`begin_run()` |

**接线**：`StartScreen._do_action` 全部走路由——规则/设置/新游戏压栈；继续读 auto 档（有档读档、无档 legacy 教学战）后 replace 进地图；退出分平台。

**踩坑（新增）**：
1. **`HBoxContainer.alignment` 用 `BoxContainer.ALIGNMENT_CENTER`**，不是 `HORIZONTAL_ALIGNMENT_CENTER`（后者是 Label/Button 的枚举）。headless 自检不构建 UI 没暴露，浏览器导出编译时报 Parse Error——**界面改动必须浏览器验证，headless 测不到**。
2. **`Array[String].pop_back()` 返回 Variant**，`var x := ...` 在当错误处理 → 显式 `var x: String = String(...)`。
3. **接线后旧验证脚本前提失效**：点按 continue 从 toast 变成真切场景，脚本后续点击落在地图界面 → 交互验证要在两次交互间重载页面。
4. **Line2D 是连续折线、无内建虚线**：黑色短划虚线用多条独立 Line2D 每段 6px、间隔 12px 模拟。
5. **验证坐标必须截图实测**：rules/settings 的"返回"按钮中心都在 (640, 476)，猜 520/560 都点不中，导致后续验证全停在错误界面（三张截图字节数相同即是信号）。
6. **节点字形 ◈/✕/⚡ 在 Noto Sans CJK SC 抽离子字体里缺字形**，显示为方块——骨架阶段不影响功能，内容阶段换图标贴图解决。

**验证**：导航自检 29/0（`test_navigation.gd`）；四套自检累计 127 项全绿；浏览器导航闭环（规则往返/设置往返/继续→地图/exit Web 分支）零错误；菜单交互回归通过；多端四档全通过。

### 第七阶段：对话/台词系统（2026-12-06，用户"聊天不是那个聊天，是人物发言像原作"）

**先正名 + 实证**：用户指的不是即时通讯，是角色台词呈现。查证原作：Leshy **无配音**，靠「字幕 + 低音模拟说话」，玩家只看得见他的眼睛；台词逐句推进、像讲故事。项目已有设计文档 3.4 定稿的黄昏原创台词（教程战 7 段 + 结局 3 段，平静基调，明确**不是**原作疯癫话痨）。用户拍板：**两者都要（系统底座 + 原作式字幕呈现）、静音只做字幕、接入全部 10 段台词**。

**新增文件**：
| 文件 | 职责 |
|---|---|
| `core/DialogueLine.gd` | 单句：speaker/text/stage/meta（动作提示），机制无关 |
| `core/DialogueSequence.gd` | 队列：id/title/on_finish/lines；on_finish 是动作 key 不执行 |
| `autoload/DialogueDirector.gd` | 纯逻辑：注册/播放/逐句推进/逐字计时（`chars_per_second`）/5 个信号；`play_stage()` 供战斗按阶段触发 |
| `scenes/DialogueBox.gd`（脚本 autoload） | 底部木牌字幕：说话者暖琥珀名 + 正文逐字浮现 + 点击/空格推进；静音 |
| `data/dialogues/TutorialDialogue.gd` | 教程战 21 句（7 段），忠实录入 3.4.1 |
| `data/dialogues/EndingDialogue.gd` | 结局 6 句（3 段），含用户原话最终台词，忠实录入 3.4.2 |
| `tools/test_dialogue.gd` / `verify_dialogue.py` | headless 34 项 + 浏览器闭环验证 |

**接线**：教学战"继续"→ 先播落座段（sit，4 句）→ `dialogue_finished` → 进地图；其余 6 段留 `play_stage("tutorial", stage)` 接口给战斗系统。结局序列已就绪，等最终 Boss 战胜利触发。

**踩坑（新增）**：
1. **CanvasLayer 脚本做 autoload 全局常驻**，字幕框才能在任何场景显示；直接用 .tscn 需注册路由，工具验证场景会被 `exclude_filter` 排除，故弃用 .tscn 改脚本 autoload。
2. **PanelContainer `mouse_filter=STOP` 会吞掉点击**，`_unhandled_input` 收不到 → 必须 `panel.gui_input.connect(...)` 才能点字幕推进（键盘空格仍走 `_unhandled_input`）。
3. **逐字速度 24 字/秒**，短句（如"来了。"）几乎瞬间显示完，验证脚本的"补完+推进"两次点击节奏要按句长调整，多点几次更稳。
4. **接线后 `verify_navigation.py` 的"继续→地图"断言失效**（现在先播对话），已更新为点继续后推进落座段再断言——与第六阶段"接线后旧脚本前提失效"同类问题。

**验证**：对话自检 34/0；五套累计 161 项全绿；浏览器：点继续→落座段字幕逐字渲染（截图确认暖琥珀说话者名 + 正文 + "点击继续"提示）→ 4 句推进 → 自动进地图、字幕消失，零错误；导航回归 + 多端四档全通过。

### 第七阶段修正：字幕呈现对齐原作（2026-12-06，用户指出"这就是对话框，不是原作那个"）

**用户质疑**：① 当前是带木牌框的对话框，应把透明度提到极高、只留字；② 为何加"黄昏"这个名字——"原作莱西说过自己叫莱西吗？赶紧查资料"。

**联网实证**（详见 `/workspace/邪恶冥刻-对话呈现与自报姓名考证.md`，8 条来源交叉印证）：
1. **第一章莱西从不自报姓名**——维基百科"though this information is not told to the player"、NamuWiki"does not reveal his name... revealed upon entering Act 2"、Inscryption Wiki Act I 引语无名字、触乐实机叙述第一章全程叫"神秘人"。自报姓名只在 **Act II**："Behold me. I am Leshy, The Scrybe of Beasts."
2. **原作对话不是对话框**——无配音，字幕 + 低音模拟说话；只露眼睛，说话时眼睛转橙色漩涡（"beams sentences into the player's head"）；**字幕无姓名标签、无可见边框**（wiki 里的"— Leshy"是编者标注，非游戏 UI）。

**修正 `scenes/DialogueBox.gd`**：
- 去掉 `StyleBoxFlat` 木牌框/边框/阴影，`bg_color` alpha 降到 0.18（近全透明），只留文字；文字居中、24px 暖米白 + 1px 黑描边保可读。
- **删除 `speaker_label`**，画面不再显示说话者名；数据层 `speaker` 参数保留为元数据（`_on_line_began(_speaker, ...)`），供未来多角色系统用。
- 提示文字淡化（13px 低对比）。

**关于"黄昏"名字的澄清**：它是设计文档 3.4 用户亲自定的主持人角色名（对应原作莱西），非我编造；错在**做成画面上的姓名标签**——既无原作依据，又破坏第一章"身份是谜"的叙事。名字保留在设定/数据里，画面不显示。

**验证**：实拍截图确认木牌框/阴影/"黄昏"标签全部消失，只剩浮在画面上的字（"来了。"+ 极淡提示）；对话自检 34/0、四套回归 127 项全绿；浏览器对话闭环 + 导航回归 + 多端四档零错误。

### 第八阶段：开始界面拖拽点燃重做（2026-12-06，用户"把卡牌再改一改"）

**需求**：用户要改五个图标的拖拽——去掉"必须拖到蜡烛上"的判定，改为拖出图标就冒小火、松手时只要不在原位附近就燃烧进入。先问清三处（用户拍板）：**只去掉判定、保留火焰脉动光圈作视觉反馈**；**点按仍直接进**；**程序化火苗 + 图标变暖**（不依赖外部素材）。

**改动 `scenes/StartScreen.gd` + 新增 `core/DragFlame.gd`**：
- 删除 `_in_flame()` 与 `_drag["over"]`，燃烧判定改为"松手点距原位 > `BURN_DISTANCE`(36px)"；`DRAG_THRESHOLD`(8px) 内仍算点按直接进。
- `core/DragFlame.gd`：程序化三层火舌（外橙红/中橙黄/内亮黄）+ `_process` 抖动重绘，贴在拖拽残影顶部；拖出即点亮、图标变暖、蜡烛光圈同步脉动（纯视觉，不参与判定）。
- 燃烧动画中火苗随残影缩放淡出；回弹时关闭火苗。

**验证**：浏览器三态全通过——拖远到非热区(500,500)仍燃烧进 settings（证明不再依赖热区）、拖近(19px)回弹无动作、点按 continue 直进；实拍截图确认残影变暖+顶部小火苗。五套自检 161 项全绿；导航/多端/对话浏览器回归零错误。

### 第九阶段：卡牌燃烧特效（2026-12-06，用户"现实中有卡牌燃烧魔术，搜一搜搬上来"）

**联网取证**（不凭印象）：theory11 魔术师实操帖给出烧牌真实过程——"touch the flame to **one corner** of the card… burn across the card"（一角点起、横向烧过）、"**smoke pour from the top**…before it **bursts into flames**"（先冒烟再爆燃）、烧完只剩 "blackened bits of card"（焦黑碎片）。NIST 白索引卡实验 + 燃烧波理论印证：火沿纸面自我传播、前沿从冷到热、纸受热炭化变黑卷曲。山东卫视《奇迹时刻》科学揭秘同样描述"挥发→冒烟→爆燃"。

**实现**（`core/CardBurn.gd`，纯 `_draw`、无 shader、保 Web 兼容）：
- 网格烧牌 8×12：每格按"到左下起火角的归一化距离"延迟着火，实现**一角起火→沿边蔓延**；着火后暖亮→炭黑。
- 纸牌底板 `CARD_BASE`（暗木绿）：图标是透明 PNG，必须垫不透明底板才像"一张完整的牌被烧"（首版无底板，火只在符号下方空白处烧，实拍发现后补）。
- 冒烟：燃烧格上方升灰烟，随时间向右飘散（首版竖直柱，实拍后改为右飘）。
- 爆燃：p∈[0.41,0.59] 强度峰值，牌中心橙色多层光晕 + 火舌骤大（首版光晕在起火角、太弱，实拍后移到牌中心增强）。
- 焦黑碎片：格子炭化后碎成小多边形，带余烬红点、上扬后受重力下落、旋转淡出（首版颜色 0.09 太暗融进背景，实拍后提亮到 0.28 + 余烬点）。
- 进度 `advance(delta)` 供 headless 自检与逐帧驱动；`start()` 回调里 `_do_action` 进场景。

**踩坑**（全部靠浏览器逐帧实拍发现，headless 测不出——界面视觉改动必须浏览器验）：
1. 透明 PNG 符号 + 无底板 → 火"烧在空处"，不像烧牌 → 补不透明底板。
2. 爆燃光晕太弱且位置错（固定在起火角）→ 移到牌中心增强。
3. 碎片太暗（0.09）融进暗木背景看不见 → 提亮 + 余烬红点。
4. 烟竖直柱不自然 → 随高度向右飘散。

**验证**：自检 `test_cardburn` 114/0（阶段划分/着火时序左下→右上/碎片晚于着火/爆燃窗口/回调）；六套累计 275 项全绿。浏览器逐帧实拍确认五阶段（起火/蔓延/爆燃/碎片/进场景），零脚本错误；菜单交互/导航/对话/多端回归全通过。

### 第十阶段：推翻双牌堆 → 单一牌组 + 背包系统底座（2026-12-06，用户"双牌堆不好玩不还原，按第2章逻辑只有牌组+背包"）

**起因**：用户发现既然战斗场景按原作第2章逻辑，那"主牌堆+副牌堆三选一"的抽牌设计既不好玩也不还原，要求推翻。联网专题考证（`/workspace/邪恶冥刻-第2章牌组与背包机制考证.md`，14 条来源）确认：原作第2章**无副牌堆**，只有单一牌组（20 张）+ 收藏池 inventory，Alter Deck 左侧牌组/右侧背包、点左卸下点右装备；"20 张"冲突实为"收藏池可超 20 vs 当前牌组恰好 20"的混淆。用户拍板 5 点：① 牌组固定 20（三档难度统一）；② 背包上限 60（原作无限，防存档膨胀）；③ 疲劳保留（基于天平、属资源层，不受战斗场景推翻影响）；④ 锤子原作第2/3章才有、第1章无；⑤ 奖励区分保留、牌组张数统一。

**锤子考证纠错**：联网实证用户断言正确、我之前"原作第2章无道具"错误——Wiki 原文 "The Hammer is a tool in Act II and Act III"；第1章小屋墙上那把"cannot be used, only vibrate when touched"（只是摆设）。已在设计文档 v0.65 声明中更正。

**实现（机制无关骨架，不填卡牌内容）**：
- `core/DeckConfig`：20/60 常量集中，避免散落。
- `core/Deck`：单一牌组，固定 20 张容量约束、按索引/id 移除、分层存档（`CardInstance.to_save_record`）。
- `core/Collection`：背包/收藏池，上限 60 张，has/count/remove。
- `core/DeckEditor`：Alter Deck 两向转移——`equip`（背包→牌组，加已有）/`unequip`（牌组→背包，减已装备）+ 按 id 版本；满额拒绝且**失败回滚绝不丢牌**；`to_save/from_save` 分层往返。
- `tools/test_deck.gd` 35/0（容量、两向转移、越界拒绝、满额回滚、分层往返）。

**关键设计**：牌组张数与难度解耦（统一 20），奖励区分/疲劳属内容与资源层、本轮只确认保留不写死数值；三章断链铁律不变。

### 第十一阶段：三选一保留为「开局流派」+ 按流派发卡（2026-12-06，用户"问副牌堆有什么用？选完进地图给相关卡不就行了，灵活变通才是王道"）

**起因**：我上一轮说"`GameState.side_deck` 与 `NewGameScreen` 副牌堆三选一 UI 属旧设计、内容阶段需移除"——用户批评理解死板。正解：**三选一保留**，但概念换用——它不再是"战斗里抽牌的副牌堆"，而是**开局流派选择**：选完流派（燃料/骷髅/蜜蜂）→ 进地图时按流派发相关卡牌。战斗里依旧是单一牌组+背包，两者不冲突。

**实现**：
- `core/StarterDeck`：流派→发卡条目注册表（deck/collection 两池，条目含 rarity），按难度过滤稀有卡实现**奖励区分**（normal 全保留 / hard 稀有减半 / extreme 无稀有）；`generate()` 产出恰好 20 张牌组+背包补充卡（超 60 截断），`build_editor()` 一键建 DeckEditor。卡 id 用占位键、机制无关，内容阶段替换。
- `GameState`：持有 `deck_editor` + `_starter`，`begin_run()` 按流派+难度生成起手牌组；新增 `deck_save_data()`/`card_count()` 供写档。读档时用存档实际牌组覆盖（保留中途增删）。
- `NewGameScreen`：三选一 UI 文案改为"开局流派（决定起手卡牌）"，标签去旧张数；`_on_start` 写档时写入 `deck`+`collection` 分层记录、card_count 填真实值。
- `StartScreen`：教学战（legacy/锁燃料流派）同样发卡；读档恢复牌组。
- `tools/test_starter.gd` 21/0（三流派生成/难度奖励递减/牌组20/背包截断/未知流派/直建编辑器）。

**关键认知**：所谓"推翻双牌堆"推翻的是**战斗抽牌机制**（不再二选一抽牌、没有副牌堆这个牌堆），不是推翻**开局三选一这个 UI 交互**——它换语义后继续用。这是"机制与 UI 解耦、旧瓶装新酒"的灵活复用。

**验证**：八套 headless 自检累计 **331 项全绿**；浏览器发卡闭环（`tools/verify_starter.py`）：选 fuel → 日志 `side=fuel deck=20 bag=8` → 落座段 → 进地图，零错误；导航/菜单/对话/多端回归通过。

### 后续计划
在 main 上继续。地图骨架已能进能走能返回，节点结算、战斗场景仍是占位——按 163 张图/v2/v3 三章考证作为规范，用 Godot 原生节点/信号重制第 1 章战斗与节点事件，不凭印象。战斗的牌组/背包层已就绪（Deck/Collection/DeckEditor，固定20+背包60+Alter Deck），内容阶段按第2章考证填卡池、抽弃循环、疲劳数值、奖励降级。对话系统已就绪且呈现对齐原作（无框字幕、无姓名标签）：教学战按 `DialogueDirector.play_stage("tutorial", stage)` 挂 7 段、Boss 胜利触发结局段；教学战走完解锁「新游戏」的链路（需战斗胜利触发 `MetaStore.unlock_new_game()`）也留内容阶段。卡牌燃烧特效已成型（网格程序化烧牌，可复用于战斗卡牌离场动画）。三选一已按用户"灵活变通"的指示保留并重定义为**开局流派选择**（见第十一阶段）：选完流派 → 进地图时发对应卡牌，不再是战斗抽牌的副牌堆。回滚 JS 版随时 `git switch js-handmade-v0.64`。
