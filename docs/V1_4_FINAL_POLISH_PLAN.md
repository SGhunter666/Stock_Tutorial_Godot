# 《远望交易室》v1.4 终极细节收口计划（Codex / GPT 执行版）

> **定位**：继 WP-1~6、V11、V12、V13 之后，本计划作为 **纯游戏本体质量的最终精修收口（仅 3 个精简 WP）**，聚焦清零剩余的真实体验瑕疵：4 个高频弹窗的窄屏/390px 爆屏缺陷、最后几处浅色与色盲配色漏网、最后 1 张未支持悬停的演示期权曲线图，以及 K 线闪电训练 / 命令面板 / 税务页的轻量闭环打磨。**严禁再新增独立大系统。**

---

## 0. 全局工程约束（所有 WP 必须严格遵守）

1. **自动化测试门禁**：每个 WP 完成后必须运行并 100% 通过：
   - 单元测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
   - 集成测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
   - V14-3 完成后额外补跑 45 日自动通关冒烟：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
2. **双语 100% 键对齐**：`locales/zh_CN.json` 与 `locales/en.json` 键集合与 `{placeholder}` 零差集，无中文界面英文硬编码。
3. **架构边界**：`core/` 下严禁引用任何 UI 节点、主题或本地化工具（`Control`、`CanvasItem`、`SmaKit`、`SmaUiTheme`、`I18n`、`res://ui/`）。
4. **存档与签名向后兼容**：保持 `SAVE_VERSION = 1`，不破坏任何既有方法签名与旧存档。
5. **分辨率与配色实机视觉门禁**：每个 WP 均须通过 `tests/screenshot.tscn` 实机渲染并目视核对 **1440×900**、**1280×720（顶栏单行）**、**390×720（零横向溢出）**、**中英文** 与 **深/浅双主题（及 `intl`/`cn`/`colorblind` 配色）**。
6. **Git 约束**：按 `AGENTS.md` 执行，所有改动默认保留在本地工作区，除非 Hunter 明确要求，否则不要执行 `git commit` 或 `git push`。

---

## 执行总览与建议顺序

| 阶段 | 名称 | 优先级 | 核心目标 |
| :--- | :--- | :---: | :--- |
| **V14-1** | 4 大高频弹窗窄屏自适应 & `SmaPayoffChart` 补齐悬停 | **P0** | 消除 `demo` / `glossary` / `financials` / `command_palette` 在 390px 手机下爆屏；补齐最后 1 张静态曲线图悬停 |
| **V14-2** | 浅色模式与多配色（`intl`/`cn`/`colorblind`）漏网色值清零 | **P0** | 修复 `challenges` / `portfolio` 深绿硬编码徽章在浅色模式对比度崩塌，让 `headline_banner` 响应涨跌配色方案 |
| **V14-3** | 闪电训练技术面复盘、`⌘K` 全域搜索与税务亏损收割联动 | **P1** | 补齐 K 线闪电训练揭晓后的客观技术信号解析、`⌘K` 直搜词典与 12 关微剧本、税务页联动浮亏持仓收割提示 |

---

## V14-1：4 大高频弹窗窄屏自适应 & `SmaPayoffChart` 补齐悬停（P0）

### 1.1 修复 4 个弹窗在 390px / 窄屏下的硬编码超宽爆屏
- **现状问题**：32 个主页面均已通过 390×720 边界检查，但以下 4 个核心弹窗仍硬编码固定宽（640–920 px），在手机或小窗口打开会直接裁切出屏：
  1. `ui/components/demo_dialog.gd`（第 157 行 `panel.custom_minimum_size = Vector2(820, 0)`，第 1043 / 1219 行期权图 `Vector2(640, 180)`）：
     - 参照 `quiz_dialog.gd:47` 改为动态视口钳位：`var vw := get_viewport_rect().size.x`（窄屏 `< 720` 时宽度 `clampf(vw - 16.0, 280.0, 820.0)`，高度限制在 `minf(vh - 24.0, 680.0)` 内并由外层 `ScrollContainer` 纵向滚动）；
     - 内部 `_payoff_chart` / `_payoff_strategy_chart` 与各控件窄屏下 `custom_minimum_size.x` 改为 `0.0`（或 `minf(640.0, panel_w - 48.0)`）并 `SIZE_EXPAND_FILL`，多列参数行在窄屏自动折为单列或 `HFlowContainer`，长文本开启 `AUTOWRAP_WORD_SMART`。
  2. `ui/components/glossary_dialog.gd`（第 39 行 `Vector2(920, 620)`，第 57 行 `list_card.custom_minimum_size.x = 280`）：
     - 面板宽高动态钳位至视口以内；窄屏（`< 720`）时将左侧词条列表与右侧释义由横向分栏切换为纵向堆叠（列表限高 ~180px 可滚动，释义区占剩余高度可滚动）。
  3. `ui/components/financials_dialog.gd`（第 32 行 `Vector2(820, 0)`）：
     - 动态钳位面板宽度与最大高度，窄屏下指标网格降为 2 列、文本自动换行，避免横向溢出。
  4. `ui/components/command_palette.gd`（第 47 行 `Vector2(640, 440)`）：
     - 面板宽高改为 `Vector2(clampf(vw - 24.0, 300.0, 640.0), clampf(vh - 48.0, 280.0, 440.0))`，长结果行开启 `clip_text` / 省略号，确保手机端也可完整使用。
  - 所有 4 个弹窗在视口 `size_changed` 时保持居中不越界，桌面 1440×900 / 1280×720 观感与现有一致。

### 1.2 为 `SmaPayoffChart`（教学演示期权图）补齐悬停读数
- **改动位置**：`ui/components/payoff_chart.gd`（第 14 行当前为 `mouse_filter = MOUSE_FILTER_IGNORE`）。
- **具体升级**：
  - 改为 `MOUSE_FILTER_PASS`（不阻断弹窗内滚动），支持鼠标悬停与移动端点击定位采样点 `_hover_index`，`mouse_exited` 清除；
  - 绘制垂直虚线十字准星、交点圆点与防越界浮窗：显示对应到期标的价格（根据 `low_text`/`high_text` 或新增可选 `set_price_bounds(low_price: float, high_price: float)` 插值，缺省显示相对区间百分比）与精确到期盈亏（按 `SmaFormat.signed_money()` 格式化，盈亏着色遵循 `SmaUiTheme.CRT_POSITIVE` / `CRT_NEGATIVE`）；
  - 在 `demo_dialog.gd` 调用 `_payoff_chart.set_values(...)` 与 `_payoff_strategy_chart.set_values(...)` 时同步传入精确的起止标的价格区间。

### V14-1 验收标准
- `tests/integration.gd` 新增 390×720（中英文）弹窗边界检查：分别打开 `demo_dialog`（至少覆盖 `optionPayoff`、`strategyPayoff`、`orderBook`）、`glossary_dialog`、`financials_dialog`、`command_palette`，验证面板全局矩形完全落在视口内、无子控件超出面板右边界；验证 `SmaPayoffChart` 悬停定位与边界钳位。
- 实机截图核对 4 个弹窗在 390×720 与 1440×900（像素深色 + 浅色主题）均清晰无裁切。

---

## V14-2：浅色模式与多配色（`intl`/`cn`/`colorblind`）漏网色值清零（P0）

### 2.1 修复浅色模式深绿硬编码徽章对比度崩塌
- **改动位置**：
  - `ui/screens/challenges_screen.gd:91`：`Color("#063322")` 替换为 `SmaUiTheme.PANEL`（或主题感知浅/深柔和正色底，确保深色与浅色主题下 `SmaUiTheme.POSITIVE` 文字对比度均 `>= 4.5:1`）。
  - `ui/screens/portfolio_screen.gd:557`：同上，替换 `Color("#063322")` 为主题感知背景色。
- **全仓静态复查**：扫描 `ui/screens/*.gd` 与 `ui/components/*.gd`（排除像素精灵与 CRT 黑框常量），确认不再存在把深色硬编码底色直接配 `SmaUiTheme.POSITIVE` / `NEGATIVE` / `TEXT` 的对比度隐患。

### 2.2 让 `SmaHeadlineBanner` 响应 `intl` / `cn` / `colorblind` 涨跌配色与浅色主题
- **改动位置**：`ui/components/headline_banner.gd` `_palette_for(tone: String)`（第 201–220 行）。
- **具体升级**：
  - `"bull"` 态的边框与强调色动态取自 `SmaUiTheme.CRT_POSITIVE`（或其衍生柔和背景），`"crisis"` 态动态取自 `SmaUiTheme.CRT_NEGATIVE`（或其衍生柔和背景）：
    - 在 `intl`（绿涨红跌）下保持绿牛红危；
    - 在 `cn`（红涨绿跌）下 `"bull"` 为喜庆涨红，`"crisis"` 为警示风险色（可采用醒目深红/琥珀警示以符合中文危机直觉，或与跌色区分清楚并在测试中明确约定）；
    - 在 `colorblind`（蓝涨橙跌）下严格使用蓝涨（`CRT_POSITIVE`）/ 橙警（`CRT_NEGATIVE`），杜绝红绿混用！
  - 确保浅色与深色主题下头条标题、正文与徽标对比度全部 `>= 4.5:1`。

### V14-2 验收标准
- `tests/test_theme.gd` 新增对比度与色盲方案回归断言：验证 `challenges`/`portfolio` 徽章配色在 `dark`/`pixel`/`light` 下对比度 `>= 4.5:1`，验证 `SmaHeadlineBanner._palette_for("bull")` 与 `"crisis"` 在 `colorblind` 下不再使用红/绿硬编码色值且对比度达标。
- 实机截图核对浅色主题下 `challenges`（冲刺激活态）、`portfolio`（无偏差绿徽章）、以及 `colorblind` 下 `headline_banner` 的牛市与危机头条。

---

## V14-3：闪电训练技术面复盘、`⌘K` 全域搜索与税务亏损收割联动（P1）

### 3.1 K 线闪电训练揭晓后的客观技术结构复盘
- **改动位置**：`core/flash_trainer.gd`、`ui/screens/flash_trainer_screen.gd`、`locales/zh_CN.json`、`locales/en.json`。
- **具体升级**：
  - 在 `core/flash_trainer.gd` 中新增纯逻辑函数 `static func analyze_setup(visible_bars: Array) -> Dictionary`（复用 `SmaIndicators` 或纯数学计算，零 UI 依赖）：
    - 基于揭晓前可见的 `visibleBars` 计算客观技术特征（返回 `signals: Array[Dictionary]`，每条含 `key` 与 `params`，最多提取 2–3 条最显著信号）：
      - 均线结构：收盘相对 MA20 位置（`aboveMa20` / `belowMa20`）与 MA5/MA20 多空排列；
      - 动量强弱：RSI(14) 超买（`>= 70`）/ 超卖（`<= 30`）/ 中性；
      - 量能特征：末根成交量相对 10 日均量倍数（放量 `>= 1.5×` / 缩量 `<= 0.65×`）；
      - 布林带位置：触及或突破上轨 / 下轨。
    - 在 `settle()` 返回字典中新增可选键 `"setupSignals"`（不影响旧字段）。
  - 在 `ui/screens/flash_trainer_screen.gd` 揭晓结果区，用紧凑标签行展示这 2–3 条客观技术线索（节点名 `FlashSetupSignals`），让玩家每次猜完立刻看懂「为什么这一段容易延续/反转」，实现真正的以战代练。

### 3.2 `⌘K` 命令面板支持词典词条与 12 关实战微剧本直搜
- **改动位置**：`ui/components/command_palette.gd`、`ui/main.gd`。
- **具体升级**：
  - 当玩家在 `⌘K` 输入关键词搜索时（非空查询），在现有「股票/ETF + 页面 + 快捷操作」之后，额外检索：
    1. **12 关实战微剧本**（来自 `SmaScenarioDrills.DRILLS`，命中标题或英文/中文关键字，回车直接跳转 `drill` 并打开对应剧本）；
    2. **金融词典词条**（来自 `SmaAcademy` / 词典索引，命中中英文术语名时展示前 4 条，回车直接弹出 `SmaGlossaryDialog` 并定位该词条）。
  - 空查询时仍优先展示高频页面、持仓/自选股与快捷操作，不稀释默认结果列表。

### 3.3 税务实验室联动实时浮亏持仓（税务亏损收割提示）
- **改动位置**：`core/tax.gd`、`ui/screens/tax_screen.gd`。
- **具体升级**：
  - 在 `core/tax.gd` 新增纯逻辑 `static func harvest_candidates(positions: Array, limit: int = 5) -> Array`：从当前已持仓多头中筛选存在未实现浮亏（`unrealizedPnl < -1.0`）的标的，按浮亏金额从大到小排序，计算潜在可抵扣亏损额；
  - 在 `ui/screens/tax_screen.gd` 新增紧凑卡片 `TaxHarvestCard`：当账户存在浮亏持仓且当年有已实现盈利/预计 CGT 时（或任何存在浮亏持仓时），列出前 5 只可参考的亏损收割标的（标的、浮亏额、30 天洗售规则提示），附「前往交易台」按钮一键跳转（不直接自动下单，保持教学安全边界）。

### V14-3 验收标准
- 新增单测覆盖：`SmaFlashTrainer.analyze_setup()` 对典型多头放量突破与超买回调序列输出正确信号键；`SmaTax.harvest_candidates()` 正确过滤盈利仓并按浮亏排序；
- `tests/integration.gd` 验证：
  - 闪电训练完成一局后 `FlashSetupSignals` 渲染非空；
  - `⌘K` 搜索 `"iv"` / `"止损"` / `"Beta"` 能搜出微剧本与词典词条并正确跳转/弹窗；
  - 税务页在持有浮亏股时显示 `TaxHarvestCard` 并可一键跳至交易台选中该标的；
- **最终全量门禁复跑**：
  1. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd` -> 0 failures；
  2. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn` -> `INTEGRATION OK`（390×720 中英文 32/32 页 + 4 大弹窗零越界，1440×900 & 1280×720 顶栏单行）；
  3. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn` -> `AUTOPLAY OK`；
  4. 双语词库零差集、`core/` 零 UI 依赖、`SAVE_VERSION = 1`，所有改动保留在本地工作区等待核验。
