# 《远望交易室》v1.5 实盘手感与漏网精修计划（Codex / GPT 执行版）

> **定位**：继 WP-1~6、v1.1、v1.2、v1.3、v1.4 之后，本计划作为 **纯游戏本体质量的手感与漏网清零精修（仅 3 个精简 WP）**，严禁新增独立大系统。聚焦清零最后几处真实玩家在连续游玩时会直接碰到的硬伤：开盘跑秒时持仓/税务列表整块重建导致的闪烁与吞点击、剩余 3 个弹窗的像素统一与动态自适应、浅色模式下对白角色名牌低对比度、最后 4 张静态 X 轴折线图悬停读数，以及 PC-98 风格对白语音滴答与游戏内版本号同步。

---

## 0. 全局工程约束（所有 WP 必须严格遵守）

1. **自动化测试门禁**：每个 WP 完成后必须运行并 100% 通过：
   - 单元测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
   - 集成测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
   - V15-3 完成后额外补跑 45 日自动通关冒烟：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
2. **双语 100% 键对齐**：`locales/zh_CN.json` 与 `locales/en.json` 键集合与 `{placeholder}` 零差集，无中文界面英文硬编码。
3. **架构边界**：`core/` 下严禁引用任何 UI 节点、主题或本地化工具（`Control`、`CanvasItem`、`SmaKit`、`SmaUiTheme`、`I18n`、`res://ui/`）。
4. **存档与签名向后兼容**：保持 `SAVE_VERSION = 1`，不破坏任何既有方法签名、节点契约与旧存档。
5. **分辨率与配色实机视觉门禁**：每个 WP 均须通过 `tests/screenshot.tscn` 实机渲染并目视核对 **1440×900**、**1280×720（顶栏单行）**、**390×720（零横向溢出）**、**中英文** 与 **深/浅双主题（及 `intl`/`cn`/`colorblind` 配色）**。
6. **Git 约束**：按 `AGENTS.md` 执行，所有改动默认保留在本地工作区，除非 Hunter 明确要求，否则不要执行 `git commit` 或 `git push`。

---

## 执行总览与建议顺序

| 阶段 | 名称 | 优先级 | 核心目标 |
| :--- | :--- | :---: | :--- |
| **V15-1** | 实盘跑秒零抖动与按钮点击稳定 | **P0** | 消除 `portfolio_screen` 与 `tax_screen` 在行情实时跳动时每 tick `clear_children` 重建导致的悬停闪烁与按钮吞点击 |
| **V15-2** | 剩余 3 弹窗像素统一自适应、浅色对白对比度与折线图 X 轴标签 | **P0** | `postmortem_dialog` 像素化并适配 390px；`office_popup` / `price_alert` 接入 `fit_modal`；修复浅色模式角色名牌低对比度；补齐最后 4 张折线图 `set_x_labels()` |
| **V15-3** | 对白角色像素语音滴答、音频表对齐与 `v1.5.0` 版本同步 | **P1** | 为像素模式对白打字机增加分角色轻柔 PC-98 语音短音；补全 `SFX_KEYS`；同步游戏内版本号与双语变更日志至 `v1.5.0` |

---

## V15-1：实盘跑秒零抖动与按钮点击稳定（P0）

### 1.1 修复 `portfolio_screen.gd` 每 350ms 无条件整块重建持仓/诊断控件
- **现状问题**：`ui/screens/portfolio_screen.gd` 中 `on_tick()` 调用 `refresh()`（节流 `350ms`），进而无条件执行：
  - `_update_long()`（第 620 行 `SmaKit.clear_children(_long_box)`）
  - `_update_short()`（第 664 行 `SmaKit.clear_children(_short_box)`）
  - `_update_other_assets()`（第 701 行 `SmaKit.clear_children(_other_box)`）
  - `_update_diagnostics()`（第 553 行 `SmaKit.clear_children(_diag_biases_box)`）
  在市场时钟 1×/2×/4× 运行期间，每 0.35 秒销毁并重建整张表格与「平半仓 / 全平 / 跳交易台」按钮，导致鼠标悬停闪烁、偶发吞点击和不必要的纹理/节点 GC 抖动。
- **具体升级**（参照 `ui/screens/trade_screen.gd` 的 `_position_key` / `_orders_key` 做法）：
  1. **多头持仓 (`_update_long`) & 空头持仓 (`_update_short`)**：
     - 维护结构签名（例如 `_long_sig` / `_short_sig`，包含：每个标的代码、总股数 `qty`、可用手动股数 `manual_qty`、以及当前主题/配色/语言/移动端状态）与行内可变标签缓存（现价 `last`、市值 `marketValue`、未实现盈亏 `unrealized` 的 `Label` 引用）；
     - 当结构签名未变化时，**不调用 `clear_children`**，仅原地刷新现价、市值、未实现盈亏文本及其 `SmaKit.value_color(...)` 颜色；
     - 当标的增删、股数/可用股数变化、或主题/语言/布局切换时，清空缓存并重建行控件（确保主题/语言切换或移动端重排后视觉完全同步）。
  2. **其他资产 (`_update_other_assets`)**：
     - 维护结构签名（条目分类 + 名称 + 数量 + 目标页 + 主题/配色/语言），结构不变时仅原地更新市值和未实现盈亏 `Label` 文本与颜色。
  3. **行为诊断徽章 (`_update_diagnostics`)**：
     - 维护偏差列表签名（偏差 id + severity 列表 + 主题/配色/语言），未变化时跳过 `clear_children(_diag_biases_box)`，保留现有徽章节点实例。
  4. **顺查其他实时页面**：检查 `watchlist_screen.gd`、`market_screen.gd`、`options_screen.gd`、`futures_screen.gd`、`etf_screen.gd`、`screener_screen.gd`、`multiasset_screen.gd`、`fund_screen.gd`，确认 `on_tick()` 中无额外每 tick 销毁可点击按钮的问题（若发现顺手一并消除）。

### 1.2 修复 `tax_screen.gd` 亏损收割卡片每 tick 重建跳转按钮
- **现状问题**：`ui/screens/tax_screen.gd` 第 196–220 行 `on_tick()` 比较 `rows == _harvest_rows`，因为 `rows` 中每项含实时浮动的 `"unrealizedPnl"`，只要股价每个 tick 跳动 0.01 就会判定不等，反复清空 `_harvest_card` 并销毁重建 `Harvest_<ticker>` 跳转按钮。
- **具体升级**：
  - 区分**标的顺序签名**（`tickers` 序列 + 主题/配色/语言）与**金额更新**：
    - 仅当标的集合/顺序变化（或空/非空状态切换、页面重建）时才重建 `_harvest_card` 内部节点并缓存每个 ticker 对应的浮亏 `Label`；
    - 当标的顺序未变、仅浮亏金额随行情变动时，原地更新该行的浮亏文本与颜色，保证 `Harvest_<ticker>` 按钮实例在行情跳动期间始终稳定可点。

### V15-1 验收标准
- `tests/integration.gd` 新增实盘跑秒稳定回归用例（`_check_v15_tick_stability`）：
  - 在 `portfolio` 持有至少 1 只多头与 1 只空头（并在 `tax` 构造浮亏多头），模拟连续价格变动并触发 `on_tick()`（绕过或越过 `REFRESH_INTERVAL_MS`）：
    1. 断言多头行的平仓按钮 / 行容器、空头行的平仓按钮、`_diag_biases_box` 徽章子节点、以及 `tax_screen` 的 `Harvest_<ticker>` 按钮的 `get_instance_id()` **完全不变**；
    2. 断言对应现价与浮亏文本已实时更新为新价格对应值；
    3. 断言当股数变化或标的从盈利转为浮亏时，控件按预期重建且无残留旧节点；
    4. 点击稳态后的按钮可正常执行操作/跳转。
- 实机截图核对 `portfolio` 与 `tax` 在 1440×900 / 1280×720 / 390×720 及深浅双主题下展示正常、无重影或布局错位。

---

## V15-2：剩余 3 弹窗像素统一自适应、浅色对白对比度与折线图 X 轴标签（P0）

### 2.1 `SmaPostmortemDialog` 升级为统一像素自适应模态框
- **现状问题**：`ui/components/postmortem_dialog.gd` 当前继承原生 `AcceptDialog`（`min_size = Vector2i(420, 430)`），不仅样式与全局 `SmaKit.modal_card` 像素体系割裂，而且在 390×720 窄屏下宽度越界。
- **具体升级**：
  - 改为 `extends Control`（与 `SmaFinancialsDialog` / `SmaGlossaryDialog` / `SmaDemoDialog` 一致）：
    - 保留 `class_name SmaPostmortemDialog`、`setup(state: Dictionary, trips: Array)`、`var _chart: SmaCandleChart`、`signal closed`；
    - 为兼容 `portfolio_screen.gd:855`（挂载在 `portfolio_screen` 下、节点名为 `"TradePostmortemDialog"`）及既有测试契约（`screen.get_node_or_null("TradePostmortemDialog")`、`dialog.visible`、`dialog._chart.trade_markers`、`dialog.hide()`、`dialog.queue_free()`）：
      - 使用 `top_level = true`（或全屏 `PRESET_FULL_RECT` 并随视口尺寸同步 `size = get_viewport_rect().size`），设置 `z_index = 64`、`mouse_filter = MOUSE_FILTER_STOP`；
      - 保留 `func popup_centered_clamped(_minsize: Vector2i = Vector2i.ZERO, _ratio: float = 0.92) -> void:` 兼容空壳（显示并触发一次布局适配），这样既有调用方零破坏；
    - 结构：暗色遮罩（点击关闭）+ `CenterContainer` + `SmaKit.modal_card(18)` + `SmaKit.fit_modal(self, panel, Vector2(780, 560))`（节点名 `"DialogPanel"`）+ 标题与关闭按钮 + 内部 `ScrollContainer` + 批次选择器 + `_totals` + `_chart`（`custom_minimum_size = Vector2(0, 220)` 随弹窗宽度自适应）+ `_metrics` + `_diagnosis` + 注释；支持 `Esc` 关闭。

### 2.2 `SmaOfficePopupDialog` 与 `SmaPriceAlertDialog` 接入 `SmaKit.fit_modal()` 动态缩放
- **改动位置**：`ui/components/office_popup_dialog.gd`、`ui/components/price_alert_dialog.gd`。
- **具体升级**：
  1. `office_popup_dialog.gd`：`_panel` 改用 `SmaKit.fit_modal(self, _panel, Vector2(800, 620))`（内部各 tab 滚动区采用 `SIZE_EXPAND_FILL` 替代写死高度，避免 720p 或 390×720 溢出），在 `resized` 时若 `_compact()` 跨越阈值自动调用 `_rebuild_panel()` 重排。
  2. `price_alert_dialog.gd`：面板改用 `SmaKit.fit_modal(self, panel, Vector2(640, 440))`，头部/表单/列表项使用 `SmaKit.flow()` / `SmaKit.wrapped()` 并在 `resized` 时动态适配（不再依赖打开瞬间的单次 `narrow` 布尔值），支持 `Esc` 与点击遮罩关闭。

### 2.3 修复浅色主题下对白角色名牌低对比度
- **现状问题**：`data/stories/characters.json` 中角色强调色（`#4fb3a8`, `#d98c5f`, `#8c9bb5`, `#b08d57`, `#c7a76b`, `#6fa8dc`, `#a0a0a0`）面向深色底设计；`ui/components/dialogue_panel.gd:256-260` 直接将其赋给浅色模式米白底（`SmaUiTheme.BG_DEEP`）上的 `_speaker`，导致如王先生 `#c7a76b`、老陈 `#a0a0a0` 在浅色模式对比度仅 ~2.0:1，难以辨认。
- **具体升级**：
  - 在 `ui/theme.gd` 新增纯色工具函数 `static func speaker_color(raw: Color) -> Color`：
    - 计算与 `BG_DEEP` 的 WCAG 对比度；
    - 当对比度 `< 4.5` 时，保留原始色相（`H`），在 `mode == "light"` 下逐步压低明度 `V`（并适度保持饱和度以免发黑灰），在暗色/像素深色模式下逐步提亮 `V`，直至对比度严格 `>= 4.5:1`。
  - 在 `ui/components/dialogue_panel.gd` 中，将 `_speaker` 文字色与浅色模式下的名牌边框色统一改由 `SmaUiTheme.speaker_color(accent)` 产出（头像框像素暗底 `#08111f` 仍保留原色或确保边框清晰）。

### 2.4 为最后 4 处 `SmaLineChart` 补齐 `set_x_labels()` 悬停坐标标签
- **改动位置**：
  1. `ui/screens/replay_screen.gd`（第 190–198 行）：为 `curve` 每个点传入 `SmaCalendar.iso_date(int(point["day"]))` 作为 `x_labels`，主序列名使用本地化标签（如 `I18n.t("replay.equity")`）。
  2. `ui/screens/black_friday_screen.gd`（第 180–184 行）：传入与 `nav_points` 等长的时刻标签数组（第 0 项为 `I18n.t("gap.previousClose")`，后续项为对应 `String(p["time"])`）。
  3. `ui/screens/opening_gap_screen.gd`（第 165–169 行）：传入与 `prices` 等长的时刻标签数组（同上）。
  4. `ui/screens/drill_screen.gd`（第 95–99 行走势图 & 第 136–140 行两次尝试对比图）：传入阶段标签数组（例如 `"T1"`, `"T2"`, ..., `"Tn"`，长度与序列对齐），并传入主序列图例名。

### V15-2 验收标准
- `tests/test_theme.gd` 新增断言：遍历 `data/stories/characters.json` 全部 7 位角色色值，在 `dark` / `pixel` / `light` 三种主题下验证 `SmaUiTheme.speaker_color(col)` 与 `SmaUiTheme.BG_DEEP` 对比度全部 `>= 4.5:1`。
- `tests/integration.gd`：
  - 将 `SmaPostmortemDialog`、`SmaOfficePopupDialog`（`mentor`/`shop`/`honors`/`visitor`）、`SmaPriceAlertDialog` 纳入 390×720 中英文弹窗边界检查（面板居中、完全落在 `(0, 0, 390, 720)` 内、无子控件超出右边界，且窗口从 1440×900 缩至 390×720 时动态重排不越界）；
  - 验证 `replay`、`black_friday`、`opening_gap`、`drill` 的 `SmaLineChart` 均已填充等长 `x_labels` 且悬停读数非空。
- 实机截图核对：390×720 与 1440×900 下的 `postmortem` / `office_popup` / `price_alert` 弹窗（深浅双主题），以及浅色主题下的王先生/老陈对白名牌清晰度。

---

## V15-3：对白角色像素语音滴答、音频表对齐与 `v1.5.0` 版本同步（P1）

### 3.1 `app/audio.gd` 补齐 `SFX_KEYS` 并新增分角色 PC-98 语音滴答
- **改动位置**：`app/audio.gd`、`ui/components/dialogue_panel.gd`。
- **具体升级**：
  1. 在 `app/audio.gd` 的 `SFX_KEYS` 常量中补齐已合成但漏登记的 `"peak_profit"` 与 `"stop_shield"`，保持 `SFX_KEYS` 与 `_streams` 完整一致（新增单测守卫两者零遗漏）。
  2. 在 `app/audio.gd` 新增角色语音配置常量 `TALK_VOICES`（纯数据，便于单测验证）并程序化合成 8 枚柔和短音（单音时长 `0.024–0.032s`，音量 `0.055–0.070`，短起音 `0.003s` 柔和衰减，绝不尖锐刺耳）：
     - `lin_lan`（沉稳知性中音 `tri` ~520Hz）
     - `gu_yan`（利落偏亮 `pulse` ~610Hz）
     - `su_he`（轻快清脆 `keys` ~660Hz）
     - `zhou_heng`（厚重低沉 `tri` ~340Hz）
     - `wang`（温和中低 `fm` ~390Hz）
     - `chen_xi`（精准清冷 `keys` ~560Hz）
     - `lao_chen`（醇厚低暖 `tri` ~300Hz）
     - `default`（旁白/通用中性 `tri` ~460Hz）
  3. 提供公开方法 `func play_talk_blip(char_id: String = "") -> void`：
     - headless、未 `_built`、静音或 `_sfx_volume <= 0.001` 时直接返回；
     - 内置最小间隔节流（例如 `TALK_BLIP_MIN_MS := 65`），防止长句或高帧率下叠音破音；
     - 对同一角色施加极轻微的确定性/循环音高微偏（±3% `pitch_scale`），听感自然不机械。
  4. 在 `ui/components/dialogue_panel.gd` 中：
     - 保存当前说话人 `_current_char_id`；
     - 在 `_start_typewriter()` 使用 `tween_method`（或按字符计数推进的 `_update_typewriter(count: int)` 回调）推进 `_text.visible_characters`，每推进 `2` 个非空白/非标点字符且 `SmaUiTheme.is_pixel()` 且非 `reducedMotion` 时调用 `Audio.play_talk_blip(_current_char_id)`；
     - `_finish_typewriter()` / 隐藏 / 切节点时立即停止，绝不在跳过对话后残留声音。

### 3.2 游戏内版本号与双语文档同步至 `v1.5.0`
- **改动位置**：
  - `project.godot`：`config/version="v1.5.0"`
  - `export_presets.cfg`：`application/file_version="1.5.0.0"`、`application/product_version="1.5.0.0"`、`application/short_version="1.5.0"`、`application/version="1.5.0"`
  - `CHANGELOG.md`：在顶部新增 `## v1.5.0` 中英双语条目，简明清晰汇总 v1.2（交互式折线图、多资产走势、宏观联动衍生品、盘口逐笔、基金冲击与季度归因、交易快捷键与即时复盘）、v1.3（财报/雷达图交互、ETF/自选/选股器迷你走势、量化基准与买卖信号 K 线、12 关实战微剧本、公司行动标记与快捷提醒）、v1.4（4 大弹窗窄屏适配、期权演示图悬停、浅色与色盲对比度收口、闪电训练技术信号、`⌘K` 全域搜索、税务亏损收割）及 v1.5（实盘零抖动、全弹窗像素统一、浅色对白可读性、角色语音滴答）。
  - `README.md`（第 42 行）与 `README.en.md`（第 23 行）：更新当前版本号与 `CHANGELOG.md#v150` 锚点链接（仅同步版本信息，不改动项目结构或新增外部分发内容）。

### V15-3 验收标准
- 音频单测回归（新增或扩展 `tests/test_audio.gd` / 既有音频测试）：
  - 验证 `SFX_KEYS` 与实机合成流键对齐（包含 `peak_profit`、`stop_shield` 及全部 `talk_*`）；
  - 验证 `Audio.TALK_VOICES` 覆盖 `data/stories/characters.json` 全部 7 位角色 + `default`；
  - 验证 `play_talk_blip()` 在 headless 下零报错且节流逻辑正常；
  - 验证 `ProjectSettings.get_setting("application/config/version")` 为 `"v1.5.0"`。
- **最终全量门禁复跑**：
  1. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd` -> 0 failures；
  2. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn` -> `INTEGRATION OK`（1440×900 & 1280×720 顶栏单行；390×720 中英文 32/32 页 + 全弹窗零越界；实盘 tick 稳定检查通过）；
  3. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn` -> `AUTOPLAY OK`；
  4. 实机截图核对 `V15-1` / `V15-2` / `V15-3`（含标题页/设置页 `v1.5.0` 显示、浅色对白名牌、390px 复盘弹窗、实时持仓与税务页）；
  5. 双语词库键与占位符零差集、`core/` 零 UI 依赖、`SAVE_VERSION = 1`、`git diff --check` 零告警；所有改动保留在本地工作区等待核验。
