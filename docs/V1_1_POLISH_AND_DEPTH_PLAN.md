# 《远望交易室》v1.1 深度打磨、数值平衡与发版计划（Codex / GPT 执行版）

> **背景**：WP-1 至 WP-6（见 `docs/CORE_QUALITY_PLAN.md`，提交 `50a3448`）已完成基础体验止血、界面减负、真实盘面融合、动态对手/同行、微结构/热力图/音频升级，以及学院微剧本与基金四策略差异化。
>
> **本阶段定位**：在现有 **64 个 `core/` 模块、32 个界面、8,620 组双语词条** 的基础上，聚焦 **长局数值与节奏平衡、孤岛子系统（多资产/期权）向核心循环收束、像素交易室活态反馈、1280×720 紧凑桌面顶栏单行化、以及 v1.1.0 文档/截图/发版收尾**。
>
> **核心纪律**：继续严禁新增孤立贴片小游戏；所有新增联动必须复用现有交易所、债券、大宗商品、期权与叙事引擎，保持每一步独立可测、可回滚。

---

## 0. 全局工程约束（所有 WP 必须严格遵守）

1. **三套测试门禁**：每个 WP 完成后必须运行并 100% 通过：
   - 单元测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
   - 集成测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
   - 变更涉及经济、事件或跨日流程时，补跑自动通关冒烟：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
2. **双语 100% 键对齐**：`locales/zh_CN.json` 与 `locales/en.json` 差集必须为 0；禁止在中文界面出现未翻译英文（包括徽标、按钮、错误提示、洞察简报），且占位符 `{...}` 必须双语完全一致。
3. **架构边界**：`core/` 下任何文件严禁引用 UI 节点/主题/工具（`Control`、`CanvasItem`、`SmaKit`、`SmaUiTheme`、`I18n`、`res://ui/`）。
4. **存档向后兼容**：保持 `SAVE_VERSION = 1`。所有新增字段均为可选字段并带 `normalize_*` 兜底；旧存档加载不得报错、不得丢失现有持仓/基金/学院状态。
5. **分辨率视觉门禁**：UI 变更完成后需通过 `tests/screenshot.tscn` 实机渲染并核对 **1440×900（中/英）**、**1280×720（中/英）**、**390×720（中/英）** 以及 **浅色主题（`light`）**，确保零溢出、零裁切、对比度清晰。
6. **Git 约束**：按 `AGENTS.md` 执行，所有改动默认保留在本地工作区，除非 Hunter 明确要求，否则不要执行 `git commit` 或 `git push`。

---

## 执行总览与当前进度

| 阶段 | 名称 | 优先级 | 当前状态 | 核心交付目标 |
| :--- | :--- | :---: | :---: | :--- |
| **V11-1** | 长局数值体检、事件防扎堆与每日收盘战报 | **P0** | **已完成 ✅** | 12 种子 × 120 日审计通过、常规事件扎堆 90→0、收盘战报已验收 |
| **V11-2** | 跨资产与衍生品融入核心玩法 | **P0** | **已完成 ✅** | 基金宏观避险仓（`gov10`/`gold`/`oil`）与 3 项实战生涯任务已验收 |
| **V11-3** | 活交易室与上下文人物反应 | **P1** | **已完成 ✅** | 390px 英文选项无裁切；108 张实机图验证通过；单元、集成、45 日冒烟全绿 |
| **V11-4** | 1280×720 顶栏单行化与长局性能加固 | **P1** | **已完成 ✅** | 1280×720 中英文顶栏均为 56 px 单行；120 日收盘档最大 0.96 MB，密集盘中测试档 2.33 MB |
| **V11-5** | v1.1.0 文档、全套截图刷新与发版验收 | **P2** | **已完成 ✅** | 版本号、双语 README/CHANGELOG 与 18 张展示图已同步，发版前门禁全绿 |

> V11-1 与 V11-2 沿用已验收结果。V11-3 先完成视觉与测试复验，再进入 V11-4 的布局与长局验证。

---

## V11-1：长局数值体检、事件防扎堆与每日收盘战报（P0）

### 1.1 120 交易日多随机种子数值体检工具
- **新建脚本**：`tools/balance_audit.gd`（独立 `SceneTree` headless 工具脚本，不污染运行态游戏逻辑，执行命令：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tools/balance_audit.gd`）。
- **审计内容**（至少跑 12 个确定性种子，每个种子推进 120 交易日）：
  1. **基金四策略横向对比**（`longOnly`、`macro`、`quant`、`marketNeutral`）：
     - 同一种子下，分别模拟「按策略纪律操作」与「消极不合规操作」两类玩家，统计 120 日累计收益率、最大回撤、期末 LP 平均信任、触发熊市赎回潮次数、化解次数、清盘率、管理费 + 业绩报酬总额。
  2. **经营钱包与职级曲线**：
     - 统计 Day 1 → Day 15 → Day 30 → Day 60 → Day 120 的个人现金、权益与经营钱包余额分布，确认自营 21 日绩效分红与专户/工作室成本不会导致无解死锁或失控通胀。
  3. **事件并发密度**：
     - 统计 120 日内每日并发活跃事件数与单日新生成弹窗/头条数（IPO、1v1 对决、停牌、财报问答、访客、董事会事件、对冲特殊情境）。
- **基于实测结果的定向调参**（仅调整确实越界的参数，避免拍脑袋改数值）：
  - 目标健康区间：
    - 合规操作下 4 套策略 120 日清盘率 `< 15%`，且 `marketNeutral` 在熊市种子中最大回撤明显低于 `longOnly`；
    - 120 日内熊市赎回潮平均触发 `0.5 ~ 3.0` 次（既有真实危机感又不频繁刷屏）；
    - 经营钱包在 Day 30 左右能平滑支撑工作室与 1~2 项常规办公升级，而非卡死或溢出。
  - 若某参数偏离目标区间，调整 `core/fund.gd` / `core/wallet.gd` / `core/career.gd` 对应常量，并在 `tests/test_fund.gd` 或 `tests/test_career.gd` 中锁死边界测试。

### 1.2 非危机交互事件防扎堆节流
- **现状问题**：基金开业后，`app/game.gd` 每日推进可能同时触发董事会事件（`SmaFundEvents`）、对冲特殊情境（`SmaHedgeOps`）、楼层访客（`SmaVisitors`）或 1v1 对决（`SmaDuels`），容易出现单日连弹多张头条。
- **改动位置**：`app/game.gd` 跨日推进路径（`_advance_fund()`、`_advance_daily_events()` 等处）。
- **设计规则**：
  - 维护当日新增非危机交互事件计数（如 `_daily_spawned_interactive_events`）：
  - **高优先盘面事件永不节流**：停牌竞价、熊市赎回潮、强平/爆仓、正式财报日。
  - **常规交互事件软节流**：董事会事件、对冲特殊情境、楼层访客、新 1v1 邀约、新 IPO 路演中，**同一交易日最多新生成 1 个**；当日已有新生成时，其余事件延迟至下一交易日再判定，不丢失、不消耗冷却。
  - 在 `tests/test_fund_events_and_audio.gd` 或 `tests/integration.gd` 中验证同日不会连弹多个非危机交互事件。

### 1.3 升级「每日收盘战报」卡片
- **目标**：把分散的收盘反馈收束进首页现有的 `_render_close_recap()`（不新增弹窗、不拉高首屏高度），强化「打完一天有收获」的节奏感。
- **改动位置**：
  - `app/game.gd` `_capture_close_recap()` 与 `_finalize_session_recap()`：
    - 在 `last_close_recap` 中新增可选汇总字段（旧存档缺省不影响渲染）：
      - `walletDelta: float`（当日经营钱包净增减，由收盘前记录的基准余额与收盘结算后差值计算）
      - `mindsetScore: int`、`mindsetState: String`、`disciplineDelta: int`（当日心态状态与纪律分变化）
      - `fundSummary: Dictionary`（仅基金激活时写入：`navChangePct`、`strategyStatus`、`bearActive`）
  - `ui/screens/dashboard_screen.gd` `_render_close_recap()`：
    - 保留现有首行「日期 + 盈亏 + 最佳/最差标的 + 同期排名变动」；
    - 紧跟其下增加一行紧凑徽章流（`HFlowContainer`，节点名 `CloseRecapBadges`）：仅展示当日非零或激活的维度（经营钱包 `+$xxx`、心态状态/纪律变化、基金净值与策略合规徽标）；
    - 继续保留现有 `sessionUpdates` 与 `catalysts` 列表，确保 1440×900 首页首屏高度变化 `< 32 px`。
- **双语词条**：新增 `recap.walletDelta`、`recap.mindsetBadge`、`recap.disciplineDelta`、`recap.fundBadge` 等键到 `locales/zh_CN.json` 与 `locales/en.json`。

### V11-1 验收标准
- 运行 `tools/balance_audit.gd` 输出 12 种子 × 120 日完整统计报告，四策略与钱包曲线均落在健康区间，无 NaN/负资金/异常清盘。
- 单元测试 + 集成测试 + `autoplay_smoke.tscn` 全绿；收盘战报卡在 1440×900、1280×720、390×720 均完整显示且无溢出。

---

## V11-2：跨资产与衍生品融入核心玩法（P0）

### 2.1 基金宏观避险资产配置（国债 / 黄金 / 原油）
- **目标**：让 `core/bonds.gd` 与 `core/commodities.gd` 不再只停留在个人账户的独立页签，而是直接成为**基金（尤其宏观策略）对抗通胀、放缓和熊市赎回潮的实战工具**。
- **改动位置**：
  1. `core/fund.gd`：
     - 定义常量 `MACRO_HEDGE_ASSETS`（3 个标准化避险资产，复用真实定价模型）：
       - `"gov10"`：10 年期国债（价格调用 `SmaBonds.bond_price(SmaBonds.bond_def("gov10"), macro)`，每份按面值单位计价；契合 `slowdown` / `neutral` 宏观周期）
       - `"gold"`：黄金（价格调用 `SmaCommodities.price(SmaCommodities.definition("gold"), day, seed, macro)`；契合 `inflation` / `slowdown`）
       - `"oil"`：原油（价格调用 `SmaCommodities.price(SmaCommodities.definition("oil"), day, seed, macro)`；契合 `inflation` / `expansion`）
     - 在 `account` 中新增可选字典 `"macroHedges": {}`（结构 `{asset_id: {"qty": int, "avgCost": float, "lastPrice": float}}`），在 `create_state()` 与 `normalize_state()` 中做零破坏兜底（旧存档自动补 `{}`）。
     - 新增纯逻辑接口：
       - `static func macro_hedge_quotes(exchange_state: Dictionary, day: int) -> Dictionary`
       - `static func macro_hedge_value(account: Dictionary, hedge_quotes: Dictionary) -> float`
       - `static func buy_macro_hedge(fund: Dictionary, exchange_state: Dictionary, asset_id: String, qty: int, day: int) -> Dictionary`
       - `static func sell_macro_hedge(fund: Dictionary, exchange_state: Dictionary, asset_id: String, qty: int, day: int) -> Dictionary`
       - 约束检查：遵守基金 `minCash` / `leverageLimit` 与单个避险资产上限（如 `<= 30% NAV`）；**`macro` 策略基金买卖宏观避险资产免交易手续费（0 佣金）**，其余策略按 `_trade_fee()` 计费。
     - 将 `macro_hedge_value()` 纳入 `equity()`（兼容两参调用：若调用方未传 `hedge_quotes`，使用持仓内缓存的 `lastPrice` 估值；并在 `advance_day()` 每日收盘刷新 `lastPrice` 并计入 NAV 与净值曲线！）。
     - 在 `strategy_status()` 的 `"macro"` 分支中：将契合当前宏观周期的 `macroHedges` 市值计入 `aligned_val`（`slowdown` 认 `gov10` + `gold`，`inflation` 认 `gold` + `oil`，`expansion` 认 `oil`），让宏观基金真正通过跨资产配置拿到 `aligned` 信任加成与熊市护盾。
     - 在 `core/hedge_ops.gd` 的 `exposure_summary()` 中，将 `macroHedges` 视为低股性 Beta（`gov10: -0.15`, `gold: 0.05`, `oil: 0.25`），计入总敞口与组合 Beta，使对冲台读数完全真实自洽。
  2. `app/game.gd`：
     - 新增包装方法 `fund_macro_hedge_quotes()`、`fund_buy_macro_hedge(asset_id, qty)`、`fund_sell_macro_hedge(asset_id, qty)`，成交后发 Toast、存档并触发 `state_changed.emit("fund")`。
  3. `ui/screens/fund_screen.gd`：
     - 在基金「对冲 / 策略」页签中新增紧凑卡片 `FundMacroHedgeCard`（无需新开顶级导航页）：展示当前宏观周期、3 个宏观避险资产的实时价格、涨跌幅、当前持仓与快捷买入/卖出按钮（`$25k` / `$50k` / 全部平仓），并标注 `macro` 策略的免佣与周期契合提示。

### 2.2 期权与跨资产实战任务接入生涯循环
- **目标**：把 `options`（保护性看跌期权）与 `multiasset`（国债/黄金避险）自然接入玩家主线推进，而非藏在角落菜单。
- **改动位置**：`core/challenges.gd`（或 `core/career.gd` 日常/周期任务池）、`app/game.gd`、`ui/screens/career_screen.gd`。
- **新增 3 项实战导向任务**（在对应功能已解锁后才会进入任务池，绝不给新手发未解锁的死任务）：
  1. `hedge_protective_put`（**财报/持仓保护伞**）：持有正股的同时在期权台买入至少 1 张同标的看跌期权（`put`）；点击任务按钮直达 `options` 并自动选中该持仓标的。
  2. `macro_safe_haven`（**跨周期避险配置**）：当前宏观周期为 `inflation` 或 `slowdown` 时，在个人多资产账户或基金宏观避险仓买入至少 `$5,000` 的 `gov10` 或 `gold`；点击直达 `multiasset` 或 `fund`。
  3. `beta_control_drill`（**中性风控演练**）：基金或个人持仓执行一次 `MKT` 对冲或双腿配对交易，使组合净 Beta 降幅 `>= 0.20`；点击直达 `fund` 对冲页。
- **奖励**：完成后发放经营钱包奖金（如 `$600 ~ $1,200`）+ 学院 XP + 纪律分（通过 `SmaMindset`），并确保可存档、幂等不重复领奖。

### V11-2 验收标准
- `tests/test_fund.gd` 新增测试覆盖：基金买卖 `gov10`/`gold`/`oil` 正确更新现金/权益/NAV；`macro` 策略免佣；通胀期配黄金/放缓期配国债能将 `macro` 策略状态推至 `aligned`；`macroHedges` 在 `SAVE_VERSION = 1` 下完成 JSON 存档/读档无损恢复，旧存档无该字段时正常加载。
- `tests/integration.gd` 覆盖基金页 `FundMacroHedgeCard` 渲染与下单、以及至少 1 项新实战任务从检测到领奖的完整闭环。

---

## V11-3：活交易室与上下文人物反应（P1）

### 3.1 像素交易室世界状态动态响应
- **改动位置**：`ui/components/pixel_office_banner.gd`、`app/game.gd`。
- **具体升级**：
  1. **动态环境与视觉细节**：
     - 基金处于熊市赎回压力期（`fund.bearStress.active == true`）：窗外天空叠加强度克制的警报红暮色调，右侧提示气泡自动切为风控建议（按策略区分：市场中性提示守住 Beta，宏观提示配置国债/黄金，多头提示预留现金）。
     - 基金本交易日获奖（`celebrate_day == day` 且有新奖杯）：左侧荣誉墙金框闪烁微光（`reducedMotion == false` 时），展示夺奖贺词。
     - 顾言爆仓后（`narrative.flags.has("rival_margin_call")` 后 5 个交易日内）：交易室情报轮播与角色吐槽自动反映顾言降杠杆后的真实状态，避免一边刚爆仓一边还在吹「重仓满干」的出戏台词。
  2. **高纪律连胜与大盈利即时反馈**：
     - 玩家 `mindset` 处于 `calm` 且当日纪律加分 `> 0`，或刚通关一个学院微剧本时，老陈 / 林岚在交易室气泡给出短句认可（不弹模态框，零打断）。

### 3.2 新增 3 段里程碑上下文剧情
- **改动位置**：`narrative/story_service.gd`（或对应剧情数据文件，请先核查现有剧情注册表位置）、`app/game.gd`、`locales/zh_CN.json`、`locales/en.json`。
- **设计要求**（每段 4–6 句精炼对话 + 1 个有轻度玩法影响的 2 选 1 决策，每存档通过 `narrative.flags` 仅触发一次）：
  1. `arc_bear_wave_survival`：**首次熬过或化解熊市赎回潮**
     - 角色：苏禾（合规/风控）+ 林岚（导师）
     - 选择：「发布透明致 LP 信」（`+5` 全体 LP 信任） vs 「公开风控压力测试数据」（`+3` LP 信任 + 基金声誉/纪律加分）。
  2. `arc_macro_regime_shift`：**首次经历宏观周期切入通胀或放缓**
     - 角色：老陈（资深交易员）
     - 内容：结合当前实际 `policyRate` 与 `inflation` 讲解股债与黄金跷跷板，顺势引导玩家去 `macro` / `multiasset` / `fund` 宏观避险仓。
  3. `arc_first_season_trophy`：**基金首次赢得赛季奖杯（Top 3）**
     - 角色：顾言 + 陈希 + 林岚
     - 内容：同届对手与导师到场庆贺；选择「把奖金投入投研设备」（经营钱包 `+$500`） vs 「请团队吃庆功宴稳军心」（全体 LP 信任 `+3` + 全员羁绊 `+6`）。
- **防打断原则**：仅在非 fast-forward、非沙盒、非每日冲刺、非教学剧本状态触发；若 fast-forward 中命中条件，延后至快进结束后触发，不卡死 `autoplay_smoke.tscn` 与 `integration.tscn`。

### V11-3 收尾修复与复验
- **已验证通过部分**：`pixel_office_banner.gd` 动态反馈、`arc_bear_wave_survival` / `arc_macro_regime_shift` / `arc_first_season_trophy` 三段剧情与测试（单测 42,689 项、集成 32/32 页、45 日冒烟、双语 8,702 键零差集）均已绿灯。
- **修复前问题**：实机运行 `SMA_VERIFY_WP=v11-3 SMA_SHOT_DIR=/tmp/sma-v11-3-shots /Applications/Godot.app/Contents/MacOS/Godot --path . res://tests/screenshot.tscn` 时，108 张图中以下 2 张触发 `V11-3 STORY OVERFLOW` 并以退出码 `1` 失败：
  - `arc_bear_wave_survival/pixel_390_en`
  - `arc_bear_wave_survival/light_390_en`
  - 根因：`locales/en.json` 中 `"story.arc_bear_wave_survival.stress_data"` 原文为 `"Publish test (+3 trust, +2 rep, +1 discipline)"`，在 390px 英文对话框按钮中末尾 `e)` 被裁切，未通过 `tests/screenshot.gd` 的 `_live_office_dialogue_fits()` 单行宽度校验。
- **修复要求**：
  1. 精简 `locales/en.json` 的 `"story.arc_bear_wave_survival.stress_data"`（保留 3 项奖励含义但缩短约 6–8 个字符，例如 `"Stress test (Trust +3, Rep +2, Disc +1)"` 或 `"Publish test (Trust +3, Rep +2, Disc +1)"`），同时核查 `ui/components/dialogue_panel.gd` 在移动端选项按钮是否也应开启换行/防裁切兜底（确保不影响 `_live_office_dialogue_fits` 判定）；
  2. 重跑 `SMA_VERIFY_WP=v11-3 SMA_SHOT_DIR=/tmp/sma-v11-3-shots /Applications/Godot.app/Contents/MacOS/Godot --path . res://tests/screenshot.tscn`，确认输出 `V11-3 VISUAL CHECK OK` 且退出码为 `0`，并目视检查 `arc_bear_wave_survival_pixel_390_en.png` 与 `arc_bear_wave_survival_light_390_en.png`；
  3. 复跑单元测试与集成测试确认全绿后，即可进入 **V11-4**。

英文选项已缩短，移动端长选项可换行，浅色主题的键盘焦点文字已提高对比度。受限终端启动在 macOS 图形初始化时中止。改用 Godot 4.7.2 编辑器运行同一截图场景和工作包配置，日志输出 `V11-3 VISUAL CHECK OK`，两张英文窄屏目标图均已目视检查。

### V11-3 验收标准
- `tests/test_narrative.gd` 新增 3 段剧情的触发条件、双语文本完整性、选择分支效果与存档幂等性（读档不重复触发）单测。
- `SMA_VERIFY_WP=v11-3` 输出 `V11-3 VISUAL CHECK OK`（退出码 `0`），390px 中英文均无裁切。
- `autoplay_smoke.tscn` 与 `integration.tscn` 全绿，验证新剧情不会卡死自动推进。

---

## V11-4：1280×720 顶栏单行化与长局性能加固（P1）

### 4.1 1280×720 紧凑桌面顶栏单行化
- **现状**：`1440×900` 中英文顶栏已严格单行（`height <= 68 px`），但 `1280×720` 下（`compact == true`，显示左侧 `页面` 菜单钮）`经营钱包` 与 `今日盈亏` 仍会折到第二排，多占约 `42 px` 高度。
- **改动位置**：`ui/main.gd`（`_build_topbar()` 与 `_sync_compact_layout()`）、`locales/zh_CN.json`、`locales/en.json`。
- **具体方案**：
  - 在 `not mobile and width_now < 1360.0`（即 1280×720 紧凑桌面区间）：
    1. 隐藏顶栏非关键文字图标（指标胶囊内的小图标 `m_icon` 在 `< 1360 px` 时隐藏，保留清晰数字与简短标签），并将胶囊内边距收紧为 `(4, 2)`；
    2. 隐藏顶栏版本号副标（`version` caption）并将品牌文字改为更短形式（或仅保留 22px 像素 Logo + 悬停 Tooltip 显示全名，节省 `~85 px`）；
    3. `保存` 与 `通知` 按钮在 `< 1360 px` 桌面采用极简短文案或图标+短字（如 `存` / `通知` 或带清晰 Tooltip 的短标签），确保 4 个核心数字（现金、权益、经营钱包、今日盈亏）与全部播放控制钮在 **1280×720 中英文均严格单行（`topbar.size.y <= 68 px`）**；
    4. 保持 `1440×900`（完整显示品牌名与图标）与 `390×720`（移动布局）体验完全不变。
- **集成回归**：在 `tests/integration.gd` `_check_core_quality_wps()` 中，把顶栏单行断言扩展到 **`[Vector2i(1440, 900), Vector2i(1280, 720)] × ["zh_CN", "en"]`**（4 种组合全部 `topbar.size.y <= 68.0` 且无子控件折行）。

### 4.2 120 交易日长局性能与存档体积加固
- **排查与加固**：
  - 核查 `core/exchange.gd`、`core/minute_series.gd`、`core/news.gd`、`core/fund.gd` 在推进 **120 个交易日** 后的：
    1. 存档 JSON 总字节数（目标：120 日职业存档 `< 2.5 MB`，避免 Web `localStorage` / IndexedDB 写入卡顿）；
    2. 单次 `step_day()` 与 `save_game()` 耗时（记录到 `tools/balance_audit.gd` 输出中）；
    3. 确认历史新闻、成交日志、分时缓存、基金事件均有合理裁剪上限且不影响回放（`replay`）与业绩归因（`attribution`）。
  - 在 `tests/test_exchange.gd` 中新增 120 日长局存档体积上限与读档完整性回归用例。

### V11-4 验收标准
- 实机截图确认 `1280×720` 中英文顶栏单行无折行、交易台首屏图表与下单区视野更宽敞。
- 120 日长局存档体积和读档完整性单测通过；全套单元 + 集成测试全绿。

---

## V11-5：v1.1.0 文档、全套截图刷新与发版验收（P2）

### 5.1 版本号与变更文档同步
- **核对并更新**：
  - `project.godot`：`config/version="v1.1.0"`（若 Hunter 指定其他版本号则按指定值）。
  - `CHANGELOG.md`：在顶部新增 `## v1.1.0` 节，清晰汇总自 `v1.0.0` 以来的全部正式更新（专员技能与羁绊支线、交易员心态/对冲台/四大历史危机、IPO 询价/1v1 对决/停牌集合竞价/两阶段财报问答、WP-1~WP-6 品质重构、以及 V11-1~V11-4 跨资产联动与平衡调优）。
  - `README.md` 与 `README.en.md`：
    - 同步更新功能亮点（例如 9 个实战微剧本、4 大差异化基金策略 + 熊市赎回潮 + 宏观国债/黄金/原油避险、3 模式像素交易室、动态同期对手与同行基金、每日收盘战报）；
    - 确保中英文 README 描述一致，无过时数字（如 ETF 数量、微剧本数量、页面数、测试覆盖数）。

### 5.2 刷新 `docs/screenshots/` 全套展示截图
- **执行**：
  - 核查并运行 `tests/screenshot.tscn`（确保覆盖 `docs/screenshots/` 中 README 引用的所有关键截图：`title_screen.png`、`dashboard.png`、`trade.png`、`market.png`、`fund_hall.png`、`license_center.png`、`kairosoft_light.png`、`daily_sprint.png` 等）；
  - 逐张检查生成后的 PNG（尺寸、清晰度、单行顶栏、浅色对比度、无异常 Toast 遮挡、无英文硬编码混入中文截图）；
  - 仅覆盖需要更新的展示截图，不要往仓库提交临时 `/tmp` 截图目录。

### 5.3 最终发版前全量门禁
1. 运行 `tools/balance_audit.gd` 确认 12 种子 × 120 日全指标通过。
2. 运行 `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd` -> 0 failures。
3. 运行 `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn` -> `INTEGRATION OK`（390×720 中英文 32/32 页，1440×900 & 1280×720 中英文顶栏单行）。
4. 运行 `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn` -> `AUTOPLAY OK`（45 交易日全检查点通过）。
5. 静态校验：`locales/zh_CN.json` 与 `locales/en.json` 键差集为 `0`，`core/` 零 UI 依赖，`SAVE_VERSION = 1`。
6. 保持改动在本地工作区，向 Hunter 汇报每个 WP 的改动摘要、测试结果与实机截图核验结论，等待 Hunter 指示再 `git commit` / `git push` 或打 `v1.1.0` Release Tag。

### v1.1.0 本地验收结果

- Godot 4.7.2 单测通过 42,718 项。集成测试通过，390×720 中英文各覆盖 32/32 页。1440×900 和 1280×720 双语桌面顶栏均为单行。
- 45 日自动通关通过全部 11 个检查点。12 个种子各运行 120 个交易日，96 次基金运行符合审计门槛。四种策略的合规组清盘率均为 0%，平均触发 1.21 次熊市赎回潮，常规互动事件同日扎堆为 0。
- 第 120 日收盘档最大 964,128 字节。含全市场密集盘中数据的回归档为 2,328,305 字节，保留日线、分时、回放与基金状态。最终审计记录平均写档 105.25 ms，完整单日快进 9.98 秒。
- 18 张展示 PNG 完成实机重渲染与目视检查。三种分辨率、双语和像素／浅色主题的最终布局复验通过。
- 8,705 个双语词条无键差集、重复键或占位符差异。64 个 `core/` 脚本无 UI 依赖，`SAVE_VERSION` 保持 1。
