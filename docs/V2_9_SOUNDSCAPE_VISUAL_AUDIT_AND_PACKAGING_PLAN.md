# 《远望交易室 / Farview Trading Floor》v2.9.0 研发执行计划
## 主题：32 小节电影感编曲、交易室环境音层与全站视觉/打包终检收官（Soundscape, Full Visual Audit & Packaging Readiness）

> **基线版本**：`v2.8.0`（commit `bf33619`，`SAVE_VERSION = 1`，单元测试 135,379 项通过，集成测试与 45 日自动通关零漂移，全站 32 页统一 RPG 化）
> **目标版本**：`v2.9.0`（最终收官精修版本，不再新增冗余业务菜单或数值系统）
> **核心原则**：100% 聚焦视听电影感升级、全站 `v2.7`–`v2.8` 新增界面真机多分辨率视觉体检与四平台打包完整性；`core/` 保持零 UI 依赖；`SAVE_VERSION = 1` 全向后兼容；`standard` 基线 45 日自动通关零漂移（Day 46 终值 `$105,803.16`）；`locales/zh_CN.json` 与 `locales/en.json` 保持 100% 键 parity 且所有新增文字 100% 覆盖内置 Fusion Pixel 10px/12px 字形。

---

## 零、问题诊断与收官目标（基于 `v2.8.0` 实测代码）

1. **BGM 编曲篇幅偏短、层次单一（听觉最大提升空间）**
   - `app/audio.gd` 当前采用 16 小节固定循环（`PHRASE_ORDER := [0, 1, 0, 2]`），仅含 Pad + 单轨 Bass + 单轨主旋律，缺乏**副歌推高、桥段转调、副旋律/分解琶音织体与段尾鼓花过渡（Bar 15 / Bar 31 Fill）**，长时间盘中交易听感重复偏快。
   - 开收盘钟声（`market_open_bell` / `day_close`）缺少大厅余韵混响尾音。
2. **缺少环境氛围音层（Ambient Soundscape）**
   - `app/audio.gd` 目前仅有 `Music` 与 `SFX` 两层；盘中活跃交易室、黑五/暴雨危机夜、晨港标题/顶层时刻均没有低侵入式环境音底噪（键盘/行情轻滴答、细雨与远雷、海港微风），画面氛围与听觉沉浸尚未完全齐平。
3. **`v2.7`–`v2.8` 大量新增界面尚未做 12 组实机截图逐张目视体检**
   - `v2.7` 与 `v2.8` 新增了五大核心页简报与风控条、第二季三幕指挥卡、2 张第二季像素 CG 与画册、7 个专业研究页专家条、K 线图上 1:2 止盈止损色带、Tier 4 晨港巅峰顶层室与陆远毕业战报证书，虽已通过无头集成检查，但尚未做 1440×900 / 1280×720 / 390×720 × 中英文 × 深浅主题的真机实拍目检与细微排版/对比度清零。
4. **四端打包资源清单与 CI/Export 一致性缺少自动化门禁**
   - `export_presets.cfg` 与 `.github/workflows/{deploy-web,release}.yml` 覆盖 Windows / macOS / Web / Linux 四端导出，但尚缺一道自动化检查确保 42 段剧情 JSON、8 部影片 JSON、24 张 CG PNG（及其 `.import`）、8 张像素立绘、历史危机 `.json.gz` 与双语词库 100% 不被 `exclude_filter` 误排且导出清单零遗漏。

---

## 一、工作包总览

| 工作包 | 核心交付 | 关键涉及文件 |
|---|---|---|
| **V29-1** | 16-bit PC-98 编曲升级为 **32 小节完整曲式**（主歌/副歌/桥段/尾奏 + 副旋律琶音 + 段落鼓花 + 钟声混响） | `app/audio.gd`, `tests/test_fund_events_and_audio.gd` |
| **V29-2** | 新增 **3 组无缝环境氛围音层**（交易室微响 / 暴雨雷声 / 晨港微风）+ `Ambient` 总线与设置页独立滑块（`SAVE_VERSION = 1` 兼容） | `app/audio.gd`, `app/game.gd`, `ui/main.gd`, `ui/screens/settings_screen.gd`, `locales/zh_CN.json`, `locales/en.json` |
| **V29-3** | 构建 `SMA_VERIFY=v29` 实机 12 组全矩阵体检夹具，覆盖 `v2.7`–`v2.8` 全部新页并逐张目检修复细微视觉/换行/对比度瑕疵 | `tests/staging_fixture_v29.gd`, `tests/screenshot.gd`, `tests/integration.gd`, 以及目检中发现需微调的 `ui/` 文件 |
| **V29-4** | 四平台导出资源完整性门禁 + `export_presets.cfg` / CI / PWA 清单复核 + 清理冗余死代码检查 | `export_presets.cfg`, `tests/test_soundscape_and_release_v29.gd`, `tests/run_tests.gd` |
| **V29-5** | 升级至 `v2.9.0`、更新双语文档、产出最终验收包并跑全套单元 + 集成 + 45 日零漂移验收 | `project.godot`, `export_presets.cfg`, `CHANGELOG.md`, `README.md`, `README.en.md` |

---

## 二、工作包详细规格

### WP V29-1：32 小节电影感 16-bit PC-98 编曲引擎升级（`app/audio.gd`）

> **性能与兼容硬约束**：
> - 所有旧单元测试（`tests/test_fund_events_and_audio.gd`、`tests/test_climax_staging_and_art_v25.gd`、`tests/test_final_polish_v28.gd`）中对 `SCORES`、`SFX_KEYS`、`music_bar(mood, index)`、`music_duration(mood)`、`resolve_mood(...)` 的断言必须 100% 保持兼容或平滑升级；
> - 合成循环维持非阻塞分帧异步（`_compose_music` 保持 `await get_tree().process_frame` 切片，避免切屏卡顿），并在无头模式（`headless`）下保持零音频分配开销。

1. **曲式从 16 小节升级为 32 小节完整结构**：
   - 将 `PHRASE_ORDER` 升级为 8 乐句 × 4 小节 = **32 小节** 完整曲式：
     - `SECTION_PLAN`（A 主歌 → B 推进 → A' 变奏主歌 → C 副歌高潮 → D 桥段换气 → B' 复归 → C' 强副歌 → E 回旋尾奏，无缝衔回 Bar 0）；
     - 为全部 9 首核心像素配乐（`pixel_title`, `pixel_session`, `pixel_calm`, `pixel_crisis`, `pixel_prologue`, `pixel_finale`, `pixel_quant`, `pixel_duel`, `pixel_apex`）及 `ambient` 提供丰富的 4+ 乐句扩展或确定性八度/琶音变奏，让单首曲目自然循环时长达到 **60–90 秒**，明显消除重复感。
2. **新增副旋律 / PC-98 晶莹琶音织体（`arp` 层）与动态段尾鼓花**：
   - `music_bar(mood, index)` 新增返回字段 `"arp": Array`（由和弦音按节拍生成的轻盈 16-bit 副声部/分解和弦，在副歌 C/C' 与高潮段自动抬升亮度，在桥段 D 抽离留白形成呼吸感）与 `"section": String`（`"verse"` / `"chorus"` / `"bridge"` / `"turnaround"`）。
   - 在 Bar 15 与 Bar 31（半程与终段转折小节）加入紧凑的 16-bit 军鼓/军踩镲滚奏过渡（drum fill），让循环衔接充满真编曲推进感。
   - **音量峰值保护（Soft Limiter）**：在 `_pack_buffer()` 输出 16-bit PCM 前施加柔和软限幅（`tanh` 或平滑压缩曲线），确保多轨叠加（Pad + Bass + Lead + Arp + Drums）绝不破音削顶。
3. **开收盘钟声与重要提示音增加大厅余韵尾音**：
   - 增强 `market_open_bell` 与 `day_close` 的多阶柔和回声尾音（衰减延迟叠音），让 09:30 开盘与 16:00 收盘更具远望交易大厅临场感。

---

### WP V29-2：3 组无缝环境氛围音层 + `Ambient` 独立音量控制

1. **新增 `Ambient` 音频总线与双通道无缝淡入淡出播放器（`app/audio.gd`）**：
   - `_ensure_buses()` 新增 `"Ambient"` 音频总线（与 `"Music"`、`"SFX"` 并列）。
   - 新增 `_ambient` / `_ambient_tail` 双 `AudioStreamPlayer` + `_ambient_fade: Tween`，支持 0.8s 丝滑交叉淡入淡出；`_exit_tree()` 中彻底停止并释放。
   - 新增 3 组纯程序合成、确定性（`SmaRng`）、零外置音频文件依赖的无缝循环环境音（单条约 6–8 秒，首尾做交叉平滑包络确保零咔嗒接缝）：
     1. **`floor_hum`**（交易室微响）：极轻柔低通暖环境底噪 + 稀疏克制的轻脆机械键盘敲击与电传滴答，在盘中活跃交易（`started and not paused and not crisis`）时低声铺底。
     2. **`storm_rain`**（暴风骤雨）：带滤波纹理的连绵细雨沙沙声 + 偶发低沉远雷隆鸣，在黑五危机（`black_friday_active`）、暴跌强平告警（`crisis`）或雨夜剧情（`rival_margin_call`、`black_friday`、`crisis_eve`、`ch3_storm_gathering`）时自动切入。
     3. **`harbor_dawn`**（晨港微风）：极轻柔港湾海风潮汐低噪 + 偶尔一缕极弱远方港钟泛音，在标题主屏（`not started`）、第二季顶层会议室或尾声（`s2_apex_summit`、`epilogue`）时轻柔铺底。
   - 新增纯静态路由函数 `static func resolve_ambient(is_pixel: bool, started: bool, paused: bool, crisis: bool, screen: String, story_id: String = "") -> String`（方便单测直接覆盖全部场景，且非像素模式或静音/音量为 0 时静默返回 `""`）。
2. **设置页与持久化集成（`SAVE_VERSION = 1` 100% 兼容）**：
   - `app/game.gd`：`settings` 默认增加 `"ambientVolume": 0.35`，纳入 `GLOBAL_PREFERENCES` 与 `set_audio_volume` 允许键列表（旧档缺少 `ambientVolume` 时自动回落默认值 `0.35`，不破坏旧档校验）。
   - `ui/screens/settings_screen.gd`：音频区在 `musicVolume`、`sfxVolume` 下方新增「环境氛围音量 / Ambient Volume」滑块（`0%–100%`），受总静音开关 `muted` 统一控制。
   - `ui/main.gd`：`_sync_music_mood()` 中同步调用 `audio.set_ambient_mood(...)`，无缝跟随盘中/暂停/黑五/雨夜剧情/标题页切换。

---

### WP V29-3：`v2.7`–`v2.8` 全站新界面 12 组实机截图体检与视觉瑕疵清零

1. **新建 `tests/staging_fixture_v29.gd` 并接入 `tests/screenshot.gd`（`SMA_VERIFY=v29`）与 `tests/integration.gd`**：
   - 覆盖全部 **12 组矩阵**（`1440×900`、`1280×720`、`390×720` × `zh_CN`/`en` × `dark`/`light`），实拍并做布局边界零裁切/零重叠断言，帧清单包含：
     1. `v29_fund_s2`：基金页 `FundPartnerBrief` + `Season2CommandCard`（含顾言对决/主权答辩/做空反击状态）
     2. `v29_career_dossier`：生涯页 `CareerDossierCard` + 陆远像素立绘 + `CareerRankBar` + 林岚诊断条
     3. `v29_academy_mentor`：学院课程页（含导师条与 `AcademyUnitSeal` 通关印章）
     4. `v29_portfolio_risk`：持仓页苏禾风控雷达条 `PortfolioRiskBar` + `PortfolioRiskStrip`
     5. `v29_market_brief`：行情页开盘晨报条 `MarketBriefStrip`
     6. `v29_trade_band`：交易台开启 `TradeChartRulerBtn` 后的 K 线 1:2 止盈止损色带 + `TradeRiskRuler` + 催化脉冲
     7. `v29_research_desk`：专业研究页抽检（财报老陈 / 宏观周衡 / 期权陈曦 / 历史危机苏禾）
     8. `v29_s2_cg_rival` & `v29_s2_cg_summit`：第二季两段全新 PC-98 像素 CG 对话实景
     9. `v29_s2_gallery`：画廊「第二季名场面 2 / 2」
     10. `v29_tier4_floor`：通关第二季后的 **Tier 4 晨港巅峰合伙人室**（金边全景窗 + 第二季双金钉荣誉墙）
     11. `v29_poster_apex`：升级版陆远毕业战报证书（展示陆远立绘、出身、时代、大师词条与巅峰冠印）
     12. `v29_settings_audio`：设置页音频区（含新环境氛围音量滑块）
2. **强制逐张目检与实修**：
   - 截图生成完毕后，**必须实际目视检查全部 12 组关键截图**（重点盯防：390×720 手机端长中文/英文换行挤压、浅色模式下新增标签/按钮对比度、图上标尺在 1280×720 紧凑桌面是否挤占下单按钮、陆远海报底部边距与印章对齐、Tier 4 顶层室标题文字是否超宽）。
   - 发现任何真实视觉瑕疵，直接在对应 `ui/` 文件中修净并重拍复查，直至零异常。

---

### WP V29-4：四平台导出资源完整性自动化门禁

1. **新增单元测试：`tests/test_soundscape_and_release_v29.gd`（注册至 `tests/run_tests.gd`）**：
   - **32 小节编曲与软限幅门禁**：
     - 校验全部 10 首 BGM（9 首像素曲 + `ambient`）的 `music_duration(mood)` 精确等于 `barSeconds * 32.0`；
     - 校验 `music_bar(mood, 0..31)` 返回完整 `harmony` / `bass` / `melody` / `arp` / `section`，且至少存在 2 个不同 `section` 与非空 `arp`；
     - 实际合成验证短样本无 `NaN`/爆音削顶（峰值严格在 `[-1.0, 1.0]`）。
   - **环境氛围音门禁**：
     - 校验 `resolve_ambient(...)` 对标题页（`harbor_dawn`）、活跃盘中（`floor_hum`）、暂停/阅读（`""`）、黑五或雨夜剧情（`storm_rain`）、非像素模式（`""`）均返回精确键；
     - 校验 3 组环境音生成器输出的 `AudioStreamWAV` 均 `loop_mode == LOOP_FORWARD`、长度 `>= 4.0s`、波形非静音、首尾接缝平滑无明显跳变。
     - 校验 `ambientVolume` 缺失旧档回落默认 `0.35` 且新档保存/重载无漂移。
   - **四平台导出清单硬门禁（静态校验 `export_presets.cfg` 与全部运行时资产）**：
     - 解析 `export_presets.cfg`，校验 Windows / macOS / Web / Linux 全部 4 个预设均存在、版本号严格匹配 `project.godot`（`2.9.0.0` / `2.9.0`）；
     - 枚举项目全部运行时核心资产（42 份 `data/stories/*.json` + `manifest.json` + `triggers.json`、8 份 `data/cutscenes/*.json`、2 份 `data/scenarios/*.json`、全部 `data/history/*.json.gz`、24 张 `assets/cg/*.png` + `.import`、8 张 `assets/portraits/pixel/*.png` + `.import`、2 份 Fusion Pixel `.ttf`、2 份 `locales/*.json`），断言：
       1. 全部文件真实存在且非空；
       2. 没有任何运行时资产路径被任意预设的 `exclude_filter` 误匹配排除；
       3. `.json.gz` 与第三方许可文件均被 `include_filter` 显式覆盖；
       4. 无残留临时生图目录或 `.tmp` 文件。
   - **双语与字形门禁**：
     - 校验 `locales/zh_CN.json` 与 `locales/en.json` 100% 键 parity，全部新增中文键 100% 覆盖 Fusion Pixel 10px/12px 字体字形。
2. **如本机存在 Godot 导出模板，附跑导出冒烟**：
   - 若 `~/.local/share/godot/export_templates/4.7.2.stable` 或 `~/Library/Application Support/Godot/export_templates/4.7.2.stable` 存在 Web 导出模板，额外执行一次导出包校验（产物写入临时目录 `/tmp` 或 `.godot/`，严禁污染工作区）；若未安装本地模板，明确在验收报告中注明，以 CI 工作流 + 导出清单门禁为准。

---

### WP V29-5：版本升级、文档定版与全量验收

1. **版本与文档更新**：
   - `project.godot`：`config/version="v2.9.0"`
   - `export_presets.cfg`：四端 `2.9.0.0` / `2.9.0`
   - `tests/test_fund_events_and_audio.gd`：同步断言版本号 `v2.9.0` 与 32 小节曲式
   - `CHANGELOG.md`、`README.md`、`README.en.md`：补齐 `v2.9.0` 中英双语说明
2. **生成本地验收包 `.godot/v2.9.0-acceptance.zip`**（包含全部 V29 12 组实机截图、可浏览索引页与完整测试日志，绝不提交到 Git）。

---

## 三、最终交付验收清单（全部通过方可结束）

- [ ] Godot 4.7.2 无头单元测试全绿：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
- [ ] Godot 4.7.2 无头集成测试全绿（含 V25 / V26 / V27 / V28 / V29 全部矩阵）：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
- [ ] 45 日自动通关全绿且 `standard` 基线零漂移（Day 46，最终权益 `$105,803.16`，11/11 检查点一致）：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
- [ ] `SMA_VERIFY=v29` 全部 12 组实机截图完成目视复核，零裁切、零重叠、零对比度瑕疵、零缺字
- [ ] 全部 10 首 BGM 升级为 32 小节编曲 + 3 组环境音（`floor_hum` / `storm_rain` / `harbor_dawn`）+ 设置页 `ambientVolume` 滑块可用
- [ ] 四平台 `export_presets.cfg` 资源与版本一致性门禁全通过
- [ ] `locales/zh_CN.json` 与 `locales/en.json` 100% 键 parity，零缺字、零禁用符号
- [ ] `core/` 零 UI 依赖，`SAVE_VERSION = 1` 旧档兼容，`git diff --check` 通过
- [ ] **Git 边界**：所有改动保留在本地工作区，不 `stage`、不 `commit`、不 `push`（由最终复核后统一提交）。
