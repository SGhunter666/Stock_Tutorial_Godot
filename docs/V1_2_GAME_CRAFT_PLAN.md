# 《远望交易室》v1.2 游戏本体质感与模拟深度提升计划（Codex / GPT 执行版）

> **定位**：本计划 **100% 只针对游戏本体质量**——图表交互专业度、跨资产可视化、衍生品宏观真实联动、盘中盯盘临场感、大资金中后期经营纵深，以及操作手感与关键瞬间反馈。不涉及任何发版渠道、商店页或外部宣发。
>
> **核心原则**：在现有 64 个 `core/` 模块与 32 个界面上做**深度抛光与真联动**，不做孤立贴片小游戏；所有新数据与新视觉均直接源自现有确定性市场/宏观/撮合引擎。

---

## 0. 全局工程约束（所有 WP 必须严格遵守）

1. **自动化测试门禁**：每个 WP 完成后必须运行并 100% 通过：
   - 单元测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
   - 集成测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
   - 涉及跨日结算、期权/期货定价、基金交易或事件链路时，补跑自动通关冒烟：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
2. **双语 100% 键对齐**：`locales/zh_CN.json` 与 `locales/en.json` 键集合与 `{placeholder}` 必须完全一致（零差集），严禁中文界面出现硬编码英文。
3. **架构边界**：`core/` 下任何文件严禁引用 UI 节点、主题或本地化工具（`Control`、`CanvasItem`、`SmaKit`、`SmaUiTheme`、`I18n`、`res://ui/`）。
4. **存档与 API 向后兼容**：
   - 保持 `SAVE_VERSION = 1`。所有新增存档字段均为可选字段并带 `normalize_*` / `save_codec.gd` 兜底；旧存档无损加载。
   - 修改 `core/` 现有函数签名时（如新增 `rate`、`macro` 等参数），必须提供与原常量一致的默认值，保证现有调用方与历史单测无需破坏性改动。
5. **分辨率与双主题实机视觉门禁**：每个含 UI 改动的 WP 均须通过 `tests/screenshot.tscn` 实机渲染并目视核对 **1440×900（中/英）**、**1280×720（中/英，保持顶栏单行）**、**390×720（中/英，零横向溢出）** 及 **浅色主题（`light`）**，且 `reducedMotion = true` 下所有动效安全降级。
6. **Git 约束**：按 `AGENTS.md` 执行，所有改动默认保留在本地工作区，除非 Hunter 明确要求，否则不要执行 `git commit` 或 `git push`。

---

## 执行总览与建议顺序

| 阶段 | 名称 | 优先级 | 核心目标 |
| :--- | :--- | :---: | :--- |
| **V12-1** | `SmaLineChart` 悬停十字准星与多线对比浮窗 | **P0** | 一次性赋予全游戏 11 个界面的折线图精确查数、双线差值与日期/索引读数能力 |
| **V12-2** | 期货与多资产走势可视化 & 强平/基差仪表 | **P0** | 消除期货页与多资产页「无图盲买」，补齐 60 日真实历史走势图与保证金安全垫可视化 |
| **V12-3** | 期权/期货宏观利率真联动 & 组合希腊字母总表 | **P0** | 期权无风险利率与期货持有成本实时挂钩宏观政策利率；期权页新增全账户净 Greeks 与每日 Theta 汇总 |
| **V12-4** | 交易台盘感升级：盘口失衡条（OBI）、档位闪动与逐笔成交流 | **P1** | 接入 `exchange.state["trades"]` 真实主买/主卖成交方向与大单标记，打造高临场感盯盘盘口 |
| **V12-5** | 基金大资金流动性摩擦 & 季度归因档案 | **P1** | 基金大单交易引入真实流动性冲击预警与真实滑点成本；每 21/63 日自动归档可翻阅的基金归因季报 |
| **V12-6** | 高频键盘交易流、情绪峰值视觉分层 & 平仓即时微型复盘 | **P1** | 补齐 `[`/`]` 切票与 `Ctrl/Cmd+Enter` 下单等无冲突快捷键；分层化关键时刻视听反馈与平仓即时复盘卡 |

---

## V12-1：`SmaLineChart` 悬停十字准星与多线对比浮窗（P0）

### 1.1 为 `SmaLineChart` 增加可交互悬停查数能力
- **现状问题**：`ui/components/line_chart.gd` 第 31 行固定为 `mouse_filter = Control.MOUSE_FILTER_IGNORE`，导致持仓权益/基准/回撤曲线、基金净值、宏观利率/通胀/国债收益率曲线、量化回测净值、历史危机对照图、微剧本双轮对比图等 **11 个核心页面** 的折线图完全无法鼠标查数。
- **改动位置**：`ui/components/line_chart.gd`（以及需要传入可选 X 轴标签的调用点，如 `portfolio_screen.gd`、`fund_screen.gd`、`macro_screen.gd`、`history_screen.gd`、`quant_screen.gd`）。
- **设计细节**：
  1. 新增可选属性 `var interactive := true`（默认开启，设为 `MOUSE_FILTER_PASS` 以便既能接收鼠标移动/触摸点击，又不阻断外层 `ScrollContainer` 滚轮滚动！）与 `var x_labels: Array = []`、`var primary_label := ""`；提供 `set_x_labels(labels: Array, label: String = "")` 可选方法（不改现有 `set_series` / `set_overlay_series` 签名）。
  2. 支持桌面 `InputEventMouseMotion` 悬停定位最近采样点索引 `_hover_index`，鼠标移出（`mouse_exited`）自动清除；移动端支持点击选中/再次点击清除（不抢占竖向滚动）。
  3. 悬停绘制内容（与 `SmaCandleChart` 的复古像素 CRT 风格统一，深浅主题自适应）：
     - 垂直虚线十字准星 + 主线及所有叠加线（`overlay_values`、`second_overlay_values`）对应采样点的高亮像素圆点；
     - 自动防越界（靠近右侧时自动翻到准星左侧）的紧凑信息浮窗：
       - 顶部显示 X 轴标签（若提供 `x_labels[idx]` 则显示日期/期限，否则显示 `#(idx+1)/N`）；
       - 主线数值（按 `format_mode` 格式化，并附相对起点的累计变动）；
       - 若存在 `overlay_values`：显示叠加线数值 + 主线相对叠加线的差值（如 `+4.2% vs MKT` / `+$1,240`）；
       - 若存在 `second_overlay_values`：同屏展示第三条线数值。
  4. 静态海报导出（`ui/components/report_poster.gd` 等）与 headless 渲染时 `_hover_index == -1`，保持原样输出零干扰。

### 1.2 为高频关键折线图补充 X 轴标签与主线名
- 优先接入 5 个最高频折线图调用点（均为纯只读展示增强）：
  - `ui/screens/portfolio_screen.gd`：权益 / 基准 / 回撤曲线传入每日日期标签（来自 `equityHistory`）与主线名；
  - `ui/screens/fund_screen.gd`：基金单位净值曲线传入交易日标签；
  - `ui/screens/macro_screen.gd`：收益率曲线传入期限标签（`3M / 2Y / 5Y / 10Y / 20Y / 30Y`），利率/通胀 120 日趋势传入日期；
  - `ui/screens/history_screen.gd`：玩家 vs QQQ / 定投对照图传入日期标签；
  - `ui/screens/quant_screen.gd`：回测净值曲线传入交易日标签。

### V12-1 验收标准
- 新增单测或集成断言验证：`SmaLineChart` 接收鼠标移动后 `_hover_index` 精确定位到对应采样点、越界坐标安全钳位、`mouse_exited` 重置为 `-1`、单点/空数组/叠加长度不一致时绝不越界报错；外层 `ScrollContainer` 滚轮滚动不受阻断。
- 实机截图核对 `portfolio`（基准叠加悬停浮窗）、`macro`（收益率曲线悬停）在 1440×900 与浅色主题下浮窗清晰无截断。

---

## V12-2：期货与多资产走势可视化 & 强平/基差仪表（P0）

### 2.1 多资产 60 日真实历史走势图（国债 / 外汇 / 大宗 / 加密）
- **现状问题**：`ui/screens/multiasset_screen.gd` 四个页签（`bonds`、`fx`、`commodities`、`crypto`）目前全部是纯文字表格，玩家完全看不到资产近两个月是处于周期低位还是高位。
- **改动位置**：
  - `core/bonds.gd`、`core/fx.gd`、`core/commodities.gd`、`core/crypto.gd`：各新增一个纯逻辑历史回溯辅助函数 `history(asset_id, day, seed, lookback := 60) -> Dictionary`（返回 `{"values": Array[float], "dates": Array[String], "high": float, "low": float, "returnPct": float}`），直接复用各自现有的确定性定价公式与 `SmaMacro.world(d, seed)`，**零存档开销、100% 确定性**。
  - `app/game.gd`：新增只读封装 `multiasset_history(tab: String, asset_id: String, lookback: int = 60) -> Dictionary`。
  - `ui/screens/multiasset_screen.gd`：
    - 在每个页签顶部/列表上方增加紧凑的 **精选资产 60 日走势卡**（节点名 `MultiAssetChartCard`，复用 `SmaLineChart` 并接入 V12-1 的悬停日期/价格浮窗）；
    - 默认选中该页签第 1 个资产（或玩家当前已持仓的第一个资产），每行资产增加点击切换图表选中态的高亮按钮；
    - 图表旁同时展示 `60日区间最高/最低`、`60日涨跌幅` 与「当前宏观周期顺逆风说明」（例如国债展示利率敏感度，黄金展示实际利率敏感度，加密展示风险偏好敏感度）。

### 2.2 期货页标的走势、基差与保证金安全垫仪表
- **现状问题**：`ui/screens/futures_screen.gd` 同样没有任何价格图，且开了期货杠杆仓位后缺乏直观的「强平/追保安全距离」提示。
- **改动位置**：
  - `core/futures.gd`：新增纯逻辑辅助 `position_risk_summary(account: Dictionary, spots: Dictionary, available_cash: float, day: int, carry_rate: float = CARRY_RATE) -> Dictionary`，计算总名义敞口、已占用保证金、保证金使用率、可用缓冲现金、以及单合约/整体距保证金缓冲耗尽的**不利波动百分比（Buffer %）**。
  - `ui/screens/futures_screen.gd`：
    - 在顶部增加当前选中标的的 **60 日现货走势图**（复用 `SmaLineChart`，并在图上/图注标明期货价、现货价、基差与年化基差率）；
    - 在持仓卡顶部新增紧凑的 **保证金安全垫进度条**（节点名 `FuturesMarginGauge`，绿/黄/红三色分段：安全 / 偏紧 / 濒临追保），让 15% 保证金的高杠杆风险一眼可见。

### V12-2 验收标准
- 新增核心单测验证 4 类多资产 `history()` 输出长度、有限数值、末尾值严格等于当日报价，且 `SmaFutures.position_risk_summary()` 准确计算敞口与安全缓冲。
- `tests/integration.gd` 覆盖 `multiasset` 四页签切换图表资产与 `futures` 图表/安全垫渲染，且 390×720 中英文无横向溢出。
- 实机截图核对 `multiasset`（国债/黄金/加密）与 `futures` 在 1440×900、1280×720、390×720 及浅色主题的清晰度。

---

## V12-3：期权/期货宏观利率真联动 & 组合希腊字母总表（P0）

### 3.1 期权无风险利率与期货持有成本实时挂钩宏观政策利率
- **现状问题**：`core/options.gd:9` 硬编码 `RISK_FREE_RATE := 0.04`，`core/futures.gd:10` 硬编码 `CARRY_RATE := 0.04`，导致宏观央行加息/降息对衍生品定价完全无效。
- **改动位置**：
  1. `core/options.gd`：
     - `build_chain(company, ticker, quote, day, risk_free_rate: float = RISK_FREE_RATE)`、`option_quote_value(position, spot, day, risk_free_rate: float = RISK_FREE_RATE)`、`option_value(account, spots, day, risk_free_rate: float = RISK_FREE_RATE)`、`option_rows(account, spots, day, risk_free_rate: float = RISK_FREE_RATE)`、`assign_early(..., risk_free_rate: float = RISK_FREE_RATE)` 均增加带默认值 `RISK_FREE_RATE` 的 `risk_free_rate` 可选参数（clamp 到 `[0.0025, 0.15]`）。
     - 新增辅助 `static func rate_from_macro(macro: Dictionary) -> float`：将 `macro.get("policyRate", 4.0) / 100.0` 安全换算为小数利率（缺省回退 `RISK_FREE_RATE`）。
  2. `core/futures.gd`：
     - `futures_price(spot: float, days: int, carry_rate: float = CARRY_RATE)`、`build_chain(ticker, quote, day, carry_rate: float = CARRY_RATE)`、`unrealized_pnl(..., carry_rate: float = CARRY_RATE)`、`apply_variation(..., carry_rate: float = CARRY_RATE)`、`position_rows(..., carry_rate: float = CARRY_RATE)` 均增加带默认值 `CARRY_RATE` 的可选参数，并新增 `static func rate_from_macro(macro: Dictionary) -> float`。
  3. `core/exchange.gd`：
     - 新增内部辅助 `func _macro_rate() -> float`（读取 `macro_world()["policyRate"] / 100.0`），将实时宏观利率透传给所有 `SmaOptions.*` 与 `SmaFutures.*` 调用（开仓、平仓、每日盯市、估值、行权、结算），保证定价口径 100% 统一。

### 3.2 期权全账户组合希腊字母总表（Portfolio Greeks）
- **改动位置**：
  - `core/options.gd`：新增纯逻辑 `static func portfolio_greeks(account: Dictionary, spots: Dictionary, day: int, risk_free_rate: float = RISK_FREE_RATE) -> Dictionary`：
    - 遍历全部未平仓期权合约（多头 `+qty`，空头 `-qty`，均乘以 `CONTRACT_SIZE = 100`）；
    - 返回：`netDelta`（等效正股股数）、`deltaDollars`（等效美元方向敞口）、`netGamma`、`dailyTheta`（每日时间价值净盈亏，美元/日）、`netVega`（隐波每变动 1 个百分点的美元盈亏）、`contractCount`、`riskRatePct`（当前定价所用的实时无风险利率 %）。
  - `app/game.gd`：新增 `option_portfolio_greeks() -> Dictionary`。
  - `ui/screens/options_screen.gd`：
    - 在期权持仓卡上方新增紧凑的 **组合风险总表**（节点名 `OptionPortfolioGreeksCard`）：展示当前定价基准利率（`r = x.xx%`，随央行政策利率联动）、全账户等效股数（Net Delta）、每日时间衰减（Daily Theta，正红负绿/遵循当前色盲与涨跌配色方案）、波动率敏感度（Vega / 1% IV）与 Gamma；
    - 顺手在期货页基差旁标注当前实时持有利率 `r = x.xx%`，让玩家亲眼看到央行加息/降息如何真实改变期权金与期货基差！

### V12-3 验收标准
- 新增单测覆盖：政策利率从 `1.5%` 升至 `6.0%` 时，Call 权利金上升、Put 权利金下降、期货基差同步拉大；不传 `rate` 参数时与历史默认 `0.04` 行为 100% 一致；`portfolio_greeks()` 对多头 Call + 空头 Call（垂直价差）和 Protective Put 的 Delta/Theta/Vega 抵消计算精确。
- `tests/integration.gd` 验证 `OptionPortfolioGreeksCard` 在开仓前后实时更新，且 `autoplay_smoke.tscn` 全绿。

---

## V12-4：交易台盘感升级——盘口失衡条（OBI）、档位跳动高亮与逐笔成交流（P1）

### 4.1 真实逐笔成交流数据接口（零额外存档膨胀）
- **现状**：`core/exchange.gd:338` `_record_trade()` 已经记录了所有真实成交到 `state["trades"]`，包含 `ticker`、`price`、`qty`、`day`、`second`、`time`、`owner`。
- **改动位置**：
  - `core/exchange.gd`：
    - 在 `_execute_book_fill` / `_record_trade` 中补充 `"aggressor": "buy" | "sell"`（取主动发起订单的 `book_side_for_action()`）与 `"isBlock": bool`（单笔成交量 `>= max(300, avgVolume * 0.0005)` 或单笔成交额 `>= $50,000` 标记为大单）；
    - 新增纯只读查询方法 `recent_prints(ticker: String, limit: int = 16) -> Array`（返回最近 N 笔该标的成交，按时间倒序；仅从已有 `state["trades"]` 读取，**不增加新的持久化数组**，对存档体积零膨胀）；
    - 新增 `order_book_imbalance(ticker: String) -> Dictionary`（统计五档买单总量 `bidVol`、卖单总量 `askVol` 与 `ratio = bidVol / max(1, bidVol + askVol)`）。
  - `app/game.gd`：暴露 `recent_prints(ticker: String, limit: int = 16)` 与 `order_book_imbalance(ticker: String)`。

### 4.2 交易台五档盘口增强与实时逐笔成交流 UI
- **改动位置**：`ui/screens/trade_screen.gd`。
- **具体升级**（严格保持 **1440×900 与 1280×720 下提交订单按钮首屏可见**，绝不挤高右侧下单栏！）：
  1. **盘口失衡进度条（`OrderBookImbalanceBar`）**：放在左侧 `_book_card` 顶部（买/卖五档上方，高约 `14 px`），左侧涨色代表买盘占比、右侧跌色代表卖盘占比，附百分比标签（如 `买盘 64% · 卖盘 36%`）。
  2. **五档价量跳动微高亮**：记录上一次各档价格与挂单量，当某档变动时给予 `0.35s` 的柔和背景色衰减脉冲（`reducedMotion == true` 时关闭闪烁，仅更新数值）。
  3. **紧凑逐笔成交流（`TimeAndSalesPanel`）**：放在 `_book_card` 内与五档盘口并排（桌面端左五档、右最近 10 笔成交；390px 手机端在「盘口与持仓」页签下垂直排列）：
     - 每行显示：`时间` · `价格（按主买/主卖遵循涨跌配色）` · `股数`；
     - 玩家自己的成交标 `★`，机构大单标金色徽标（遵循色盲与深浅主题对比度）。

### V12-4 验收标准
- `tests/test_exchange.gd` 新增单测验证 `_record_trade` 正确写入 `aggressor` 与 `isBlock`、`recent_prints()` 返回顺序与字段正确、`order_book_imbalance()` 数值范围 `[0.0, 1.0]` 且与五档总量一致。
- `tests/integration.gd` 验证交易台渲染 `OrderBookImbalanceBar` 与 `TimeAndSalesPanel`，且 **1440×900 与 1280×720 下单按钮首屏可见断言、顶栏单行断言、390×720 零溢出断言全部通过**。

---

## V12-5：基金大资金流动性摩擦 & 季度归因档案（P1）

### 5.1 基金大资金交易的真实流动性冲击成本与大单预警
- **现状问题**：`core/fund.gd` 里 `build_plan()` 算过 `impact`，但基金手动 `buy()` / `sell()` 目前只按 `SmaOffice.execution_price` 成交，无论基金规模 100 万还是 1,000 万、无论买大盘蓝筹还是小盘股，几乎没有冲击滑点差异，削弱了大资金管理的策略意义。
- **改动位置**：
  - `core/fund.gd`：
    - 新增纯逻辑 `static func liquidity_impact(ticker: String, qty: int, price: float, execution_improvement_pct: float = 0.0) -> Dictionary`：
      - 基于 `SmaCompanyCatalog.get_company(ticker).get("avgVolume", 1000000.0)` 计算单笔成交占比 `participationPct = qty / avgVolume * 100.0`；
      - 当 `participationPct <= 0.25%`（小单或蓝筹）时冲击为 `0%`；超过 `0.25%` 后按平方根冲击模型线性/次线性增加滑点（上限封顶 `1.50%`，受交易员/TWAP 的 `execution_improvement_pct` 减免最高 40%）；
      - 返回 `{"participationPct": float, "impactPct": float, "impactCost": float, "tier": "low" | "moderate" | "high"}`。
    - 在 `SmaFund.buy()`、`SmaFund.sell()`、`SmaFund.short_sell()`、`SmaFund.cover_short()` 中计入 `impactPct` 滑点，并把 `impactCost` / `slippagePct` 记入成交记录（旧测试小单 100 股 `participationPct < 0.25%`，冲击为 `0%`，完全不破坏现有单测！）。
  - `ui/screens/fund_screen.gd`：
    - 在基金手动交易区下方显示实时预估流动性冲击提示（仅当 `tier != "low"` 时高亮警示「大单冲击约 X.XX%，建议分批或换高流动性标的 / 开启 TWAP 技能」）。

### 5.2 基金季度归因档案（Quarterly LP Report Archive）
- **改动位置**：
  - `core/fund.gd`：
    - 在基金状态新增可选数组 `"quarterlyReports": []`（在 `create_state()` 与 `normalize_state()` 中兜底，上限保留最近 16 季，兼容 `SAVE_VERSION = 1`）；
    - 在 `advance_day()` 中每满一个业绩周期（复用 `SmaEndgame.AWARD_INTERVAL = 60` 交易日，或首个满 21 日月结时若尚无记录也可在 60 日季结统一写入——建议严格按每 `SmaEndgame.AWARD_INTERVAL`（60 交易日）自动生成一份只读季报快照）：
      - 记录：`season`、`day`、`date`、`nav`、`navPerUnit`、`periodReturnPct`、`alphaPct`、`maxDrawdownPct`、`strategy`、`strategyStatus`、`bearWaves`、`contributions`（复用 `attribution()` 的 `market`/`sector`/`cash`/`fees`/`selection`）、`peerRank`、`totalPeers`。
  - `ui/screens/fund_screen.gd`：
    - 在基金「风控与归因」页签中新增紧凑的 **历史季报档案卡**（节点名 `FundQuarterlyReportsCard`），按倒序展示最近 4 季核心归因摘要（收益 / Alpha / 选股贡献 / 策略合规 / 同行排名），让长期经营有清晰的「业绩年鉴」。

### V12-5 验收标准
- `tests/test_fund.gd` 新增单测：小单蓝筹冲击为 `0`；大单小盘股触发 `moderate`/`high` 冲击且 TWAP/执行改善确实降低冲击；每 60 交易日自动归档季报、归档数据与 `SAVE_VERSION = 1` 存读档兼容、旧存档无 `quarterlyReports` 时正常加载。
- 实机核对基金交易区大单冲击提示与归因页季报卡在 1440×900 / 390×720 及浅色主题排版清晰。

---

## V12-6：高频键盘交易流、情绪峰值视觉分层 & 平仓即时微型复盘（P1）

### 6.1 高频键盘交易流（零快捷键冲突）
- **现有键位核查**（严禁冲突）：
  - 全局（`ui/main.gd`）：`Space` 暂停、`1`–`5` 调速、`N` 下一日、`M` +1分、`F1` 帮助、`F11`/`Alt+Enter` 全屏、`Ctrl/Cmd+S` 保存、`Ctrl/Cmd+K` 命令面板、`Esc` 关闭弹窗。
  - 交易台（`ui/screens/trade_screen.gd`）：`B` 买入、`S` 卖出、`Esc` 退出画线/标尺。
- **新增高频键位**（仅在无文本框焦点、无模态弹窗时生效）：
  - 交易台 `[` 与 `]`：快速切换到上一只 / 下一只标的（优先循环自选股，自选为空则循环持仓股，否则循环已解锁股票）；
  - 交易台 `Ctrl+Enter` / `Cmd+Enter`：快捷提交当前订单（需与正常按钮走同一套风控、上头二次确认与校验链路）；
  - 交易台 `L`：在市价单与限价单之间快速切换（若限价单已解锁）；
  - 同步更新帮助弹窗（`F1`）的快捷键说明文案（中英文对齐）。

### 6.2 情绪峰值视觉分层（`SmaPixelFx`）
- **改动位置**：`ui/components/pixel_fx.gd`、`ui/main.gd`、`app/audio.gd`。
- **具体升级**（全部遵循 `reducedMotion`，headless 下静默跳过）：
  1. **大额止盈庆祝**：平仓实现盈利 `>= 账户权益 3%`（或 `>= $3,000`）时，触发金色大星芒粒子 + 醒目金色大号收益飘字（区别于普通成交小飘字）；
  2. **止损保命护盾**：止损单或追踪止损触发并成功截断亏损（且未触发强平）时，飘出青金色「护盾止损」反馈（强化正向纪律教育）；
  3. **风险红边脉冲**：触发追保、强平或熊市赎回潮警报时，在视口四边叠加一次 `0.6s` 克制的柔和暗红警示框脉冲（不遮挡按钮与文字，仅作边缘提示）。

### 6.3 平仓即时微型复盘条（Trade Desk Post-Close Micro-Review）
- **现状问题**：`core/trade_postmortem.gd` 已能算出单笔已平仓交易的复盘归因，但藏在持仓页深处；玩家在交易台平完一笔仓后看不到即时反馈。
- **改动位置**：
  - `core/trade_postmortem.gd`：新增纯逻辑 `static func latest_closed_summary(account: Dictionary, wave: Dictionary, mindset: Dictionary) -> Dictionary`（提取最近一笔已平仓股票轮次：标的、方向、持有天数、实现盈亏与收益率、手续费/滑点占比、是否顺应当前主线浪潮、以及一句简短教学标签 key，如 `postmortem.tag.cleanTrend` / `postmortem.tag.stopHonored` / `postmortem.tag.tiltOversize` / `postmortem.tag.feeDrag`）。
  - `ui/screens/trade_screen.gd`：在订单提交反馈下方（或报价区可关闭的紧凑一行，不抬高下单按钮！）在玩家刚平仓时展示一条 **单行可关闭微型复盘条**（节点名 `TradeCloseMicroReview`），附「查看完整复盘」按钮直达持仓页日志。

### V12-6 验收标准
- 单元测试覆盖 `SmaTradePostmortem.latest_closed_summary()` 各类标签判定与空账本兜底；
- 集成测试覆盖：交易台 `[` / `]` 切票（文本框聚焦时不误触）、`L` 切换限价/市价、`Ctrl/Cmd+Enter` 提交订单、平仓后 `TradeCloseMicroReview` 正确出现且不把提交按钮挤出 1440×900 / 1280×720 首屏；
- 最终全量门禁复跑：
  1. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd` -> 0 failures；
  2. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn` -> `INTEGRATION OK`（390×720 中英文 32/32 页，1440×900 & 1280×720 中英文顶栏单行）；
  3. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn` -> `AUTOPLAY OK`；
  4. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tools/balance_audit.gd` -> 12 种子 × 120 日全指标通过；
  5. 双语词库零差集，`core/` 零 UI 依赖，`SAVE_VERSION = 1`，所有改动保留在本地工作区。
