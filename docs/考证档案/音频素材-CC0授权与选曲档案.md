# 音频素材 · CC0 授权与选曲档案（v0.120，历史）

> **v0.121 更新**：本档案的 kaino.dev 曲库因曲名机械、疑似 AI 生成、缺乏情绪辨识度，已全面替换为 OpenGameArt 真人作曲家作品并新增首领战独立配乐与游戏内署名。现行方案见 [音频素材-CC0真人选曲与署名档案.md](音频素材-CC0真人选曲与署名档案.md)。本文的 CC0 授权论证与无缝循环工艺仍有效。

> 缘起：用户 2026-12-13 纠正——"已知音乐素材，还有公共素材，再从那里也薅一点就行。"
> 此前 v0.119 死守"纯程序化合成"是自我设限；音质远不如现成素材。v0.120 引入 **CC0 公共领域音乐素材**作为氛围层主音源，程序化合成降级为兜底。

---

## 一、版权铁律复核（为什么 CC0 不碰红线）

本项目一贯铁律：**不用原作（《邪恶冥刻》）任何美术/音乐/字体资产**。CC0 素材与此不冲突：

- **CC0 = Creative Commons Zero = 公共领域贡献**：作者放弃全部权利，可商用、可修改、可再分发、**无需署名**。
- 来源是独立素材库，**与原作 Daniel Mullins / Devolver 的配乐（Jonah Senzel，独立版权作品）无任何关系**。
- 与早已使用的"19 世纪公共领域木刻版画"是同一类思路——用公共领域素材，主权干净。

> 结论：CC0 素材 = 公共领域，零版权风险，符合"取结构不取素材、用公共领域资源"的既定立场。

## 二、来源与授权

- **素材库**：kaino.dev/library/music（492 首，全站 CC0 1.0）
- **授权声明**：页面标注 "Free to use, even commercially, with no credit needed. Licence CC0"
- **下载 API**：`https://kaino.dev/api/library/music/<id>/download?format=mp3`
- **下载日期**：2026-12-13
- **诚实标注**：该库曲名机械（Silent Voltage / Northern Satellite 等），**疑似 AI 生成曲目**；但授权为 CC0、可商用、无署名义务，质量经听感/波形验证可用。若后续替换为人工作曲的 CC0 曲目（如 OpenGameArt 的 human-made 曲库），接口不变，直接替换 ogg 即可。

---

## 三、选曲（忠于原作取证的场景情绪）

原作基调（Jonah Senzel 取证）："guitars, folk music, traditional tunings" + "温暖篝火里透出外面的诡异"。选曲按场景情绪与调式匹配：

| 场景 | 素材 id / 曲名 | 风格 · 情绪 · 调式 | 落点 |
|---|---|---|---|
| menu 标题 | `acoustic-folk-02` Silent Voltage | Acoustic folk · Warm · A minor · 80BPM | 孤独拨弦、温暖里带阴影 |
| map 地图 | `celtic-folk-07` Silent Ritual | Celtic folk · Mysterious · A minor · 126BPM | 传统调弦、"something outside" |
| battle 战斗 | `dark-ambient-01` Analog Runner | Dark ambient · Ominous · E minor · 52BPM | 低沉压迫、呼应 Leshy 轰鸣 |
| node 篝火 | `acoustic-folk-08` Velvet Forest | Acoustic folk · Nostalgic · G major · 84BPM | 温暖怀旧、篝火感 |
| ritual 仪式 | `ambient-03` Northern Satellite | Ambient · Ethereal · C minor · 61BPM | 空灵留白、死亡仪式 |

## 四、技术处理（无缝循环）

原始曲目是 90~150s 完整曲，首尾有渐入渐出，直接循环会静音断档。处理流程：

1. **自适应裁剪**：按秒算 RMS，取音量 ≥ 峰值 55% 的稳定区间，掐掉渐入渐出（menu 裁到 2~62s、battle 25~140s 等）。
2. **wrap-crossfade**：尾部 1.5s 与头部 1.5s 等功率交叉淡化，循环点变成相邻采样。
3. **响度归一**：峰值归一到 -1dBFS，消除曲间音量差。
4. **转码**：单声道 Ogg Vorbis q2（44.1kHz），5 首共约 3.7MB（Web/APK 友好）。
5. **循环**：`AudioStreamOggVorbis.loop = true`，无重播空隙。

波形图 `tools/v120_loop_seamless.png` 验证：五首循环点两侧均有声、幅值连续、无静音断档、无振幅突跳。

## 五、架构（真实优先 / 程序化兜底）

`AmbienceDirector`：
- 新增 `_track` 轨播 CC0 整曲，`play_ambience` 默认优先真实曲目；
- 真实曲目加载失败（文件缺失/平台不支持）→ 自动回退 v0.119 的程序化 music+air 双轨；
- `set_use_real_tracks(false)` 可手动切回程序化；
- 背景音乐开关、音量、偏好持久化对真实曲目轨同样生效。

## 六、验证

- `tools/test_ambience.gd` **44/0**：验证 CC0 整曲加载（AudioStreamOggVorbis）+ 程序化降级双路径、无缝 loop、状态机、开关、偏好、降级安全。
- `tools/test_audio.gd` **18/0**：19 段一次性音效不受影响。
- 波形图证无缝；全量 ogg 经 ffprobe 校验时长/格式。
