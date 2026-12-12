# 《远望交易室》v1.3 研究终端可视化与高阶教学闭环计划（Codex / GPT 执行版）

> **定位**：紧接 `v1.2`（提交 `92be1b3`），**100% 专注游戏本体质量**——补齐最后两张不可交互的自定义图表、消灭 ETF/自选/选股器「纯文字列表」视觉断层、升级量化实验室回测可视化、把实战微剧本从 9 关贯通至覆盖全阶段高阶风险的 12 关，以及打磨 K 线事件标记与一键平仓/设提醒闭环。不涉及任何发行渠道、商店页或外部宣发。
>
> **核心原则**：所有数据全部复用现有确定性财务/市场/量化/公司行动引擎，零虚构数据、零孤立贴片小游戏。

---

## 0. 全局工程约束（所有 WP 必须严格遵守）

1. **自动化测试门禁**：每个 WP 完成后必须运行并 100% 通过：
   - 单元测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
   - 集成测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
   - 涉及核心定价、微剧本存档、交易撮合或跨日链路时，补跑自动通关冒烟：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
2. **双语 100% 键对齐**：`locales/zh_CN.json` 与 `locales/en.json` 键集合与 `{placeholder}` 必须完全一致（零差集），严禁中文界面出现硬编码英文。
3. **架构边界**：`core/` 下任何文件严禁引用 UI 节点、主题或本地化工具（`Control`、`CanvasItem`、`SmaKit`、`SmaUiTheme`、`I18n`、`res://ui/`）。
4. **存档与 API 向后兼容**：
   - 保持 `SAVE_VERSION = 1`。所有新增字段均为可选字段并带 `normalize_*` 兜底；旧存档无损加载。
   - 新增返回键或可选参数不得破坏现有单测与既有调用签名。
5. **分辨率与双主题实机视觉门禁**：每个含 UI 改动的 WP 均须通过 `tests/screenshot.tscn` 实机渲染并目视核对 **1440×900（中/英）**、**1280×720（中/英，保持顶栏单行且交易台提交按钮首屏可见）**、**390×720（中/英，零横向溢出）** 及 **浅色主题（`light`）**，且 `reducedMotion = true` 下动效安全降级。
6. **Git 约束**：按 `AGENTS.md` 执行，所有改动默认保留在本地工作区，除非 Hunter 明确要求，否则不要执行 `git commit` 或 `git push`。

---

## 执行总览与建议顺序

| 阶段 | 名称 | 优先级 | 核心目标 |
| :--- | :--- | :---: | :--- |
| **V13-1** | 补齐最后两张静态图表交互（八季财报柱状图 & 行为五维雷达图） | **P0** | 实现全游戏 100% 自定义图表支持悬停查数，财报图支持点击切季 |
| **V13-2** | ETF、自选股与选股器视觉与快捷操作升级 | **P0** | ETF 60 日相对 `MKT` 走势图与权重条；自选与选股器补齐 20 日 `SmaSparkline` 与直设提醒 |
| **V13-3** | 量化实验室回测可视化升级（Buy & Hold 对比 + K 线买卖信号图） | **P0** | 策略回测叠加买入持有基准线与悬停超额读数；支持 K 线买卖点位预览 |
| **V13-4** | 高阶实战微剧本补齐至 12 关 | **P1** | 新增期权裸卖黑天鹅、加息杀估值、过拟合回测 3 个高阶微剧本，贯通全课程中后期 |
| **V13-5** | K 线公司行动标记（除息/拆股）& 交易台一键平仓/右键设提醒 | **P1** | 日 K 补齐 `D`（除息）/`S`（拆股）标记与悬停详情；持仓行快捷平仓与图表右键设提醒 |

---

## V13-1：补齐最后两张静态图表交互（P0）

### 1.1 `SmaFinancialChart` 八季财报柱状图交互升级
- **现状问题**：`ui/components/financial_chart.gd` 第 15 行固定为 `mouse_filter = Control.MOUSE_FILTER_IGNORE`，鼠标移到八季柱状图上既看不到精确的营收、净利润、自由现金流与净利率数字，也无法点击柱子切换季度。
- **改动位置**：`ui/components/financial_chart.gd`、`ui/screens/statements_screen.gd`。
- **具体升级**：
  1. 新增信号 `signal quarter_clicked(index: int)` 与 `var interactive := true`（使用 `MOUSE_FILTER_PASS`，保证不阻断外层 `ScrollContainer` 滚轮滚动）。
  2. 悬停某季度柱组（`_hover_index`）时：
     - 高亮该季度的背景列框与净利率节点；
     - 显示自动防越界浮窗：季度标签（如 `2026 Q1`）、营收、净利润、自由现金流、净利率，以及相对上一季/去年同期的营收变化（若历史长度足够）；
     - 鼠标移出（`mouse_exited`）清除 `_hover_index`。
  3. 桌面点击（或移动端点击）柱组时发出 `quarter_clicked(index)`，`ui/screens/statements_screen.gd` 连接该信号直接切换 `_quarter_index` 并刷新下方三张详表与杜邦拆解。
  4. 深浅主题与色盲/涨跌配色兼容，headless 下 `_hover_index == -1`。

### 1.2 `SmaRadarChart` 行为五维雷达图悬停查数
- **现状问题**：`ui/components/radar_chart.gd` 为纯静态绘制，持仓行为诊断页的 5 维得分无法悬停查看精确分数和含义。
- **改动位置**：`ui/components/radar_chart.gd`。
- **具体升级**：
  1. 使用 `MOUSE_FILTER_PASS` 监听鼠标移动与点击，根据指针与各轴顶点/扇区夹角确定最近维度 `_hover_axis`（超出雷达外圈一定半径时清除）。
  2. 悬停某维度时高亮该轴线与顶点像素圆点，并在图表角落/指针旁绘制防越界紧凑浮窗：维度名称、精确得分（如 `78 / 100`）与简短状态评语（优 / 稳 / 待改进，使用双语 i18n）。

### V13-1 验收标准
- 新增测试验证 `SmaFinancialChart` 悬停定位、越界安全钳位、`quarter_clicked` 信号正确触发及 `statements_screen` 联动切换季度；验证 `SmaRadarChart` 悬停轴定位与空/少轴安全兜底。
- 实机截图核对 `statements` 财报柱状图悬停与 `portfolio` 雷达图悬停在 1440×900、1280×720、390×720 及浅色主题无裁切、无重叠。

---

## V13-2：ETF、自选股与选股器视觉与快捷操作升级（P0）

### 2.1 ETF 详情页：60 日相对大盘走势图 & 成分权重可视化条
- **现状问题**：`ui/screens/etf_screen.gd` 选中任意 ETF 后只有纯文字指标和成分股文字表，看不到这只行业 ETF 近两个月是跑赢还是跑输大盘 `MKT`，也没有快速跳去交易台看完整 K 线的入口。
- **改动位置**：`ui/screens/etf_screen.gd`（及 `app/game.gd` 如需封装只读历史切片）。
- **具体升级**：
  1. 在 `_render_detail()` 中新增 **60 日相对大盘走势图**（节点名 `EtfComparisonChartCard`，复用 `SmaLineChart`）：
     - 将所选 ETF 与 `MKT` 近 60 日日线收盘价归一化为累计收益率（%），主线画所选 ETF，叠加线画 `MKT`（若所选就是 `MKT` 则仅画单线），传入日期 `x_labels` 直接享有 V12-1 的悬停超额差值浮窗；
     - 图表旁增加「在交易台看 K 线」按钮（调用 `main.open_ticker(_selected)`）。
  2. 成分股列表中，在每只成分股旁增加紧凑权重比例条（像素风格细条）与点击跳转该成分股交易台的能力。

### 2.2 自选股页：20 日迷你走势图 + 一键新建价格提醒 + 距提醒价差
- **现状问题**：`ui/screens/watchlist_screen.gd` 没有迷你走势图，且想为自选股设价格提醒必须先跳去交易台，流转多绕一步。
- **改动位置**：`ui/screens/watchlist_screen.gd`。
- **具体升级**：
  1. 每行自选股嵌入 `SmaSparkline`（近 20 个交易日收盘走势，与 `market_screen.gd` 保持同一视觉语言与涨跌配色方案）。
  2. 每行新增紧凑「提醒」按钮（直接打开现有 `SmaPriceAlertDialog` 并预选该标的，无需离开自选页）；若该标的有未触发提醒，在状态列显示距最近目标价的距离百分比（如 `距上破 +2.4%` / `距跌破 -1.8%`）。

### 2.3 选股器页：20 日迷你走势图与批量加自选
- **现状问题**：`ui/screens/screener_screen.gd` 结果表与新版行情页相比缺少走势微图，筛选完想持续跟踪也只能一只一只点。
- **改动位置**：`ui/screens/screener_screen.gd`。
- **具体升级**：
  1. 结果行新增 20 日 `SmaSparkline` 列（桌面展示，390px 手机端自动折叠或紧凑排布确保零横向溢出）。
  2. 结果卡头新增「全部加入自选（最多前 10 只）」快捷按钮（已全在自选中则显示已加入提示，点击幂等去重并弹单条汇总 Toast）。

### V13-2 验收标准
- `tests/integration.gd` 覆盖 `etf` 相对 `MKT` 图表渲染、`watchlist` 内直接弹出 `SmaPriceAlertDialog` 并展示提醒距离、`screener` 批量加自选幂等去重；390×720 中英文 32/32 页无溢出。
- 实机截图核对 `etf`、`watchlist`、`screener` 在三档分辨率与深浅主题下排版整齐。

---

## V13-3：量化实验室回测可视化升级（P0）

### 3.1 回测同步输出 Buy & Hold 基准曲线并叠加对比
- **现状问题**：`core/quant.gd` `run_backtest()` 虽然算出了期末 `benchmarkReturnPct` 和 `excessReturnPct`，但没有逐日基准权益曲线，`ui/screens/quant_screen.gd` 第 492 行只画了一条策略净值线，看不出策略在回测中段是靠牛市躺赢还是真正躲过了暴跌。
- **改动位置**：
  - `core/quant.gd` `run_backtest()`：
    - 在返回字典中新增可选键 `"benchmarkCurve": Array`（与 `"equityCurve"` 等长，每点 `{"index": candle_index, "day": date, "equity": buy_and_hold_equity}`，从 `cash_start` 按同一起点价格全仓买入持有计算，不改现有 `equityCurve` / `metrics` / `trades` 任何字段）。
  - `ui/screens/quant_screen.gd` `_render_backtest()`：
    - 将 `benchmarkCurve` 作为 `set_overlay_series(..., SmaUiTheme.GOLD, I18n.t("quant.buyAndHold"))` 叠加到回测 `SmaLineChart` 上，并传入日期 `x_labels` 与策略主线名；悬停任意交易日即可同时看到策略净值、买入持有净值与当日超额差值。

### 3.2 回测买卖信号 K 线预览（可折叠）
- **改动位置**：`ui/screens/quant_screen.gd`。
- **具体升级**：
  - 在回测结果卡的净值曲线下方新增一个可切换展开的 **「买卖信号 K 线预览」**（节点名 `QuantSignalChartCard`，默认桌面展开或一键切换按钮控制，避免拉长移动端页面）：
    - 复用 `SmaCandleChart`，载入本次回测使用的同一段日线 `candles`；
    - 把 `result["trades"]` 的 `entryIndex` / `exitIndex` 转换成 `trade_markers`（买点 `B` / 卖点 `S`），直接画在 K 线上，让玩家直观看到均线金叉死叉、RSI 超卖反弹或布林带突破到底买在了哪里、卖飞在了哪里！

### V13-3 验收标准
- `tests/test_quant.gd`（或对应量化单测文件）新增断言：`run_backtest()` 输出的 `benchmarkCurve` 与 `equityCurve` 等长、首点等于 `initial_cash`、末点隐含收益率严格吻合 `metrics["benchmarkReturnPct"]`。
- `tests/integration.gd` 验证回测后 `SmaLineChart` 叠加了基准线、`QuantSignalChartCard` 正确渲染且无 390px 溢出。

---

## V13-4：高阶实战微剧本补齐至 12 关（P1）

### 4.1 新增 3 个中后期高阶教学微剧本
- **现状**：`core/scenario_drills.gd` 目前已有 9 个微剧本，覆盖了第 1–7 阶段的入门与中阶核心坑点，但期权裸卖尾部风险、宏观加息杀估值、量化样本外过拟合三大高阶痛点尚未覆盖。
- **改动位置**：`core/scenario_drills.gd`、`locales/zh_CN.json`、`locales/en.json`、`tests/test_scenario_drills.gd`。
- **新增 3 关（保持与前 9 关完全一致的 6 阶段确定性路径、二刷对比与幂等 XP/实操奖励机制）**：
  1. **`short_vol_tail`（期权裸卖黑天鹅）**
     - 关联单元：`["u24", "u25"]`
     - 设定：起始现金 `$10,000`，标的平稳横盘后突发黑天鹅大幅跳空暴跌且隐波翻倍飙升（`path: [100.0, 100.5, 99.8, 100.2, 84.0, 79.0, 81.5]`，隐波 `[0.24, 0.23, 0.24, 0.25, 0.68, 0.72, 0.62]`）；
     - 3 个决策：`naked_short_put`（重仓卖虚值 Put 赚权利金，触发深亏/强平）、`defined_put_spread`（信用价差买翼保护，严控最大亏损）、`small_covered_put`（极轻仓低杠杆收租）；
     - 教学点：卖期权胜率高但尾部负偏态极强，必须用价差或仓位上限封死极端左尾。
  2. **`rate_shock_duration`（加息杀估值与资产切换）**
     - 关联单元：`["u13", "u14"]`
     - 设定：通胀超预期触发央行连续加息，高估值长久期成长股从 `$100` 阶梯杀估值至 `$78`（`path: [100.0, 96.0, 91.5, 86.0, 82.0, 79.0, 78.5]`），同时防御/黄金/现金稳健抗跌；
     - 3 个决策：`hold_high_pe`（满仓死扛高估值成长股）、`rotate_defensive`（切换 60% 至防御/价值资产 + 现金）、`cash_and_gold`（减仓保留高现金并配黄金避险）；
     - 教学点：利率是资产估值之锚，高贴现率环境下长久期成长股对估值压缩最敏感。
  3. **`overfit_backtest`（过拟合策略与实盘滑点）**
     - 关联单元：`["u27", "u28", "u29"]`
     - 设定：样本外震荡锯齿行情（`path: [100.0, 102.0, 98.5, 101.8, 97.8, 101.2, 99.0]`），检验高频敏感信号来回打脸 + 交易成本侵蚀 vs 低换手稳健规则；
     - 3 个决策：`overfit_high_turnover`（高频追涨杀跌，多笔来回止损吃满滑点手续费）、`robust_low_turnover`（宽阈值过滤噪音，低换手稳健持仓）、`walk_forward_light`（半仓试跑样本外先验证）；
     - 教学点：回测曲线越完美的参数越容易在样本外高频打脸，低换手、样本外验证和交易成本建模才是实盘底线。

### 4.2 兼容性与单测更新
- 注意 `SmaScenarioDrills.DRILLS` 数量从 `9` 增至 `12`，确保：
  - `tests/test_scenario_drills.gd` 更新数量断言（`9 -> 12`），新增 3 关确定性路径、最优/最差决策对比、关联单元映射及存档往返测试；
  - 既有 9 关的 `drill_for_unit` 首匹配映射保持不变（`u24` 仍先返回 `iv_crush`，`drills_for_unit("u24")` 返回 `["iv_crush", "short_vol_tail"]`）；
  - 学院目录中 `u13`、`u14`、`u27`、`u28`、`u29` 自动亮起 `⚡` 微剧本徽标并在课程正文上方展示演练卡片。

### V13-4 验收标准
- 12 关全部可通过单测与 UI 演练流程，旧存档仅完成前 9 关时正常读档（显示 `9/12`），无报错。

---

## V13-5：K 线公司行动标记 & 交易台快捷闭环（P1）

### 5.1 日 K 线补全除息（`D`）与拆股（`S`）公司行动标记
- **现状**：日 K 线目前在 `trade_screen.gd` 中仅画了财报标记（`earnings`），但玩家看到股票因除息或拆股出现价格跳空时，图表上没有标注原因。
- **改动位置**：`ui/components/candle_chart.gd`、`ui/screens/trade_screen.gd`（数据源直接读 `exchange.state` / `SmaCorporate` 真实已发生及即将发生的分红/拆股记录，不造假事件）。
- **具体升级**：
  - 在 `trade_screen.gd` 构建 `event_markers` 时，同步收集当前标的的**已派息/除息日**（`kind: "dividend"`，图标标 `D`，附每股分红金额）与**已执行拆股日**（`kind: "split"`，图标标 `S`，附拆股比例如 `2:1`）；
  - `SmaCandleChart` 按不同色标渲染 `E`（财报，金色）/ `D`（除息，青绿色）/ `S`（拆股，紫蓝色），悬停对应 K 线时在顶部/浮窗展示公司行动说明。

### 5.2 交易台持仓一键全平 & K 线右键直设价格提醒
- **改动位置**：`ui/screens/trade_screen.gd`、`ui/components/candle_chart.gd`。
- **具体升级**：
  1. **持仓行一键平仓按钮**（`_position_box`）：在每条当前标的持仓行（多头或空头）右侧新增紧凑按钮「全平」（`FlattenPositionBtn`）：
     - 为防手滑误触，采用**轻量二次点击确认**（首次点击变为「确认全平？」持续 3 秒，再次点击按市价单全额卖出多头或买回平空，停牌时禁用）；
     - 同样走 `Game.submit_order()` 全套撮合、心态、复盘条与特效链路。
  2. **K 线右键 / 长按菜单直设价格提醒**：
     - 在 `SmaCandleChart` 右键/长按价格快捷菜单（已有快捷限价买/卖、画水平线）中新增一项 **「在此价位设提醒（$xxx.xx）」**；
     - 自动根据点击价位高于或低于当前最新价判定方向（`above` / `below`），直接调用 `Game.add_price_alert(ticker, direction, price)` 并弹清晰确认 Toast（重复或越界按现有校验返回错误提示）。

### V13-5 验收标准
- `tests/integration.gd` 新增覆盖：
  - 日 K 线展示 `dividend` / `split` 事件标记；
  - 交易台持仓「全平」按钮首次点击进入确认态、二次点击真实平仓且触发平仓微型复盘条；
  - K 线右键菜单「在此价位设提醒」真实写入 `Game.alerts` 且自动选对 `above`/`below` 方向；
- **最终全量门禁复跑**：
  1. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd` -> 0 failures；
  2. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn` -> `INTEGRATION OK`（390×720 中英文 32/32 页，1440×900 & 1280×720 顶栏单行且下单按钮首屏可见）；
  3. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn` -> `AUTOPLAY OK`；
  4. 双语词库零差集、`core/` 零 UI 依赖、`SAVE_VERSION = 1`，所有改动保留在本地工作区等待核验。
