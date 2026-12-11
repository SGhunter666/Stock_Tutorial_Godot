# 《远望交易室》游戏本体质量精修与融合开发计划（Codex 执行版）

> **定位**：本计划只针对**游戏本体质量**（玩法内聚度、核心交互可用性、真实模拟联动、视听质感、细节缺陷与中后期耐玩度），不涉及商店页、发行渠道或外部宣发。
>
> **核心原则**：本项目内容量已经非常充实，当前阶段做**融合、减负与打磨**，严禁再新增孤立的“贴片卡片小游戏”。每个 Work Package（WP）独立可交付、可测试、可回归。

---

## 0. 全局工程约束（所有 WP 必须严格遵守）

1. **双测试套件门禁**：每个 WP 完成后必须运行并 100% 通过：
   - 单元测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
   - 集成测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
2. **双语 100% 键对齐**：`locales/zh_CN.json` 与 `locales/en.json` 必须保持零差集，且不允许引入任何未定义 key 或中文界面英文硬编码。
3. **架构边界**：`core/` 严禁引用任何 UI 类或节点（`Control`、`Theme`、`SmaKit`、`SmaUiTheme`、`I18n` 等），保持纯逻辑与确定性可测试。
4. **存档向后兼容**：保持 `SAVE_VERSION = 1`。所有新增字段均为可选字段，提供默认构造与 `normalize_*` 兜底，旧存档加载不得报错或丢状态。
5. **本地提交约束**：按 `AGENTS.md` 执行，除非 Hunter 明确要求，否则仅保持本地改动，不自动 `git commit` / `git push`。
6. **分辨率回归**：任何 UI 改动完成后，需确保 **1440×900（默认）**、**1280×720（紧凑桌面）** 与 **390px 宽度（移动端）** 均无溢出、无关键按钮被挤出首屏。

---

## 执行总览与建议顺序

| 阶段 | 名称 | 优先级 | 核心目标 |
| :--- | :--- | :---: | :--- |
| **WP-1** | 细节止血：缺失 Key、黑话文案、图表同步、字体描边、时间感与 Toast 队列 | **P0** | 立刻消除所有一眼可见的“工程感/穿帮/掉分项” |
| **WP-2** | 核心交互减负：交易台首屏、仪表盘行动收件箱、横幅自适应折叠与导航收敛 | **P0** | 解决默认分辨率下单按钮出屏、首页卡片爆炸与空间挤压 |
| **WP-3** | 真实盘面融合：统一事件流、真停牌集合竞价、真财报驱动 Q&A 与 IPO 联动 | **P0** | 拆除重复的贴片小游戏，让事件真正改变交易所状态 |
| **WP-4** | 活对手与正循环：动态同行/对手、有重量的心态与专员排班、自营绩效分红 | **P1** | 解决“假直线同行”“作弊顾言”与“炒股不如点看板”问题 |
| **WP-5** | 盘感与视听升级：盘中微结构、热力图层次与耐听多层次 BGM | **P1** | 拉升盯盘可读性、画面爽感与长时游玩听觉体验 |
| **WP-6** | 中后期耐玩度深化：核心课程可玩微关 & 四大基金策略差异化 | **P2** | 把教育内容和基金经营后期做出持续的策略深度 |

---

## WP-1：细节止血与基础品质打磨（P0）

### 1.1 修复缺失 i18n Key 与硬编码英文泄漏
- **排查与补齐缺失 Key**：
  - 在 `locales/zh_CN.json` 与 `locales/en.json` 中补齐 `"wallet.insufficient"`（目前被 `core/ipo_desk.gd`、`core/micro_events.gd`、`core/visitors.gd` 和 `app/game.gd` 作为 error 返回，但词库中缺失）。
  - 扫描 `core/`、`app/`、`ui/` 中所有 `"error": "..."` 与 `I18n.t("...")` 字面量，确保每个可能弹给玩家的 key 都在双语词库中存在（可补充到 `tests/test_i18n.gd` 做静态校验，注意过滤动态拼接前缀）。
- **清除中文模式下的硬编码英文**：
  - `core/staff_skills.gd`：将 `"Guardian Reserve Trust"` 改为 `nameKey`（或在展示层通过 i18n 解析，保持旧存档纯字符串兼容）。
  - `core/fund.gd`：`ROLES` 中的 `"Maya Chen"` 等人名与 `CLIENT_POOL` 中的 `"Northwind Pension"` 等机构名补充 `personKey` / `nameKey`（旧存档回退 `name` 字段）。
  - `core/hedge_ops.gd`：`CURATED_PAIRS` 的 `"tag": "Semi AI vs Legacy"` 等改为走 `key` 对应的本地化文案。
  - `locales/zh_CN.json`：清理混杂英文与过时内容：
    - `start.slotSummary`、路线提示中的 `Rank {rank}` 统一为中文“段位/职级”，并检查存档槽标题为何在 Rank 5 时仍显示“见习交易员”（应使用当前 career rank 对应称号或玩家自定义名，而非固定默认名）。
    - 移除中文提示中裸露的内部路由名 `(statements)`、`(screener)`，改为纯中文页面名。
    - `market.subtitle` 中“与 4 只 ETF”修正为与实际 `SmaEtfs` 数量一致（8 只，或动态 `{etfCount}`）。
    - `portfolio.subtitle` 删除开发黑话“唯一事实来源”，改为玩家向自然文案（如“集中查看现金、持仓成本、收益曲线与风险敞口。”）。
    - `start.footer` 去掉显眼的引擎技术标 `Godot 4`，改为面向玩家的氛围副标（如“确定性市场模拟 · 离线单机可玩”）。
    - `ui/screens/earnings_center_screen.gd` 顶部说明框精简“覆盖 100 家 × 4 季 = 400 份，全周期 4900 份”这类产品说明书式话术，改为简短的交易室预期差研判提示。

### 1.2 修复游戏时间感穿帮（问候语与窗外天色）
- **问候语改用游戏内时钟**：
  - 修改 `ui/screens/dashboard_screen.gd` `_render_header()`（约第 139 行）：移除 `Time.get_datetime_dict_from_system()`，改为按 `game.exchange.state["second"]` 划分交易时段：
    - `0 ~ 7200`（09:30–11:30）：早盘问候（`dashboard.greetingMorning`）
    - `7200 ~ 18000`（11:30–14:30）：午盘问候（`dashboard.greetingAfternoon`）
    - `18000 ~ 23400`（14:30–16:00）：尾盘问候（`dashboard.greetingEvening` 或新增 `dashboard.greetingClose`）
- **修正像素交易室早盘天空过暗**：
  - 修改 `ui/components/pixel_office_banner.gd` `_sky_bands()`（约第 403 行）：
    - 早盘（`ratio < 0.35`）改为明朗晨光蓝金渐变（而非 `#2d1f54` 午夜紫），前景建筑在白天减少亮黄夜景窗比例；
    - 午盘（`0.35 <= ratio < 0.72`）保持明亮晴空蓝；
    - 尾盘（`ratio >= 0.72`）再过渡到紫金黄昏并点亮写字楼灯光；
    - `SmaUiTheme.mode == "light"`（开罗暖阳羊皮纸）时微调窗框与内墙配色，避免突兀黑框。

### 1.3 修复 K 线图与顶部报价不同步
- **图例涨跌幅口径统一**：
  - 修改 `ui/components/candle_chart.gd` `_draw_legend()`（约第 1190 行）：计算当前高亮 K 线涨跌幅时，与 `_draw_tooltip()`（约第 1383 行）保持一致，优先使用**前一根 K 线收盘价** `prev_c` 计算涨跌幅（仅当为第 0 根时回退 `open_price`），消除“顶部 +1.64%、图例 0.00%、悬停浮窗又另一个数”的割裂感。
- **日 K 在当日 09:30 尚未成交时也要反映跳空现价**：
  - 修改 `core/minute_series.gd` `candles()`（约第 251–271 行）：当 `timeframe in ["1D", "1W", "1M"]` 且 `_current_day_candle(series, date)` 为 `null`、但 `opening_price > 0.0` 时，基于 `opening_price` 生成当日预览 K 线（`o/h/l/c = opening_price, v = 0, partial = true`），并确保 `exchange.get_candles()` 传入的是当日最新参考价/开盘价，避免 `earnings_center_screen` 顶部报价 `$176.51` 与下方日 K 停留在昨日 `$173.13` 矛盾。

### 1.4 修复像素按钮粗描边糊字 & 浅色模式对比度
- 修改 `ui/theme.gd` `apply_arcade_button()`（约第 387–395 行）：
  - 根据按钮字号动态控制描边：字号 `<= 16px` 时改用 `outline_size = 1`（或 `shadow_offset = (1, 1)` 无粗描边），字号 `>= 20px` 的大号标题按钮最多 `outline_size = 2`，避免 4px 黑描边吞噬 12px 汉字笔画。
  - 针对 `mode == "light"` 优化 `primary` / `buy` / `sell` 按钮底色亮度，保证浅色模式下按钮白字清晰锐利（对比度 ≥ 4.5:1）。

### 1.5 给 Toast 加 FIFO 队列与收盘合并
- 修改 `ui/main.gd` `show_toast()`（约第 1783 行）：
  - 引入 `_toast_queue: Array[String]`（带去重与上限，如最多保留 5 条，超过合并为“另有 N 条动态”），当前 Toast 播完（缩短单条至 `1.8s` 当队列非空）自动弹出下一条，不再直接 `kill()` 吞掉前一条消息。
  - 同时维护一个轻量内存列表 `_recent_toasts`（最近 20 条），允许在状态栏或通知图标点击查看历史消息。
  - 在 `app/game.gd` 收盘结算处（约第 450–530 行），把多条常规收盘零散提示（分红、财报日数量等）整理进 `last_close_recap`，只保留高优先级事件弹 Toast，避免收盘连环弹 7 条。

### WP-1 验收标准
- 运行静态脚本检查：`locales/zh_CN.json` 与 `locales/en.json` 键完全一致，`wallet.insufficient` 等错误码全部有双语翻译。
- 在 1440×900 截图中：09:30 开盘显示早盘问候与明亮晨空；浅色与默认主题按钮汉字清晰无黑糊边；日 K 最新价与报价头一致；连发 3 条 Toast 依次展示不丢失。
- 单元测试 + 集成测试全绿（并新增 `test_i18n` / `test_minute_series` / `test_theme` 对应断言）。

---

## WP-2：核心界面减负与首屏可用性重构（P0）

### 2.1 交易台首屏必见“下单按钮”（1440×900 & 1280×720）
- 修改 `ui/screens/trade_screen.gd`：
  - **移除表单内的误导性“交易室”大绿按钮**：将 `_intro_review` 移出右侧下单表单内部，改为放在顶部报价卡右侧的紧凑行动条（或底部状态条），文案明确为“返回查看首单复盘”（`intro.openReview`），不再在买入/卖出上方出现孤零零的“交易室”。
  - **压缩下单卡垂直密度**：
    - `buy/sell/short/cover` 与 `market/limit/stop/trailing` 保持单行紧凑高度（`28–30px`）；
    - 未解锁提示 `_limit_hint` 仅在用户点击锁定订单类型或收窄为 1 行小字提示时显示；
    - `_mindset_strip` 精简为单行紧凑胶囊（图标 + 状态 + 冷静度 + 仅在非 calm 时展示快捷深呼吸按钮），不额外占 50px 高度；
    - 预估金额 / 手续费合并为双列紧凑行，确保 `_submit_button` 在 1440×900 和 1280×720 下**完全位于右侧面板首屏可见区域内，无需滚动即可一键下单**。
  - 在 `tests/integration.gd` 增加几何断言：1440×900 打开 `trade` 页后，`_submit_button.global_position.y + _submit_button.size.y <= viewport_height`。

### 2.2 像素交易室横幅智能紧凑模式
- 修改 `ui/components/pixel_office_banner.gd` 与 `ui/main.gd`：
  - 给 `SmaPixelOfficeBanner` 增加 `compact_mode: bool`（完整模式 `118px`，紧凑模式 `34px` 仅渲染顶部的 LED 行情跑马灯 + 导师迷你状态条 + 一键展开按钮）。
  - 在 `ui/main.gd` `navigate()` 中：
    - 默认设置新增用户偏好或智能策略：在 `dashboard` 显示完整 `118px` 像素交易室；切换到高频数据页（`trade`, `market`, `portfolio`, `earnings`, `fund`, `options`, `futures`, `quant`, `screener`, `statements`）时自动切入 `34px` 紧凑条，把 84px 宝贵纵深还给 K 线图、个股列表与持仓表；
    - 顶栏「交易室」按钮支持三态/手动锁定（自动 / 始终展开 / 隐藏），兼容旧偏好 `showPixelOffice`。

### 2.3 仪表盘“今日行动收件箱 (Action Inbox)”重构
- 修改 `ui/screens/dashboard_screen.gd`：
  - 将目前纵向狂堆的 7 类交互事件卡（`DashboardMarketEvent`、`DashboardBoardroomEvent`、`DashboardHedgeSpecial`、`DashboardVisitorCard`、`DashboardHaltCard`、`DashboardDuelStrip`、`DashboardIpoStrip`）收拢到一个统一的 **`DashboardActionInbox`** 容器中：
    - 顶部为横向紧凑页签栏，仅显示当前**存在待办/活跃项**的分类（附角标与剩余天数，如 `停牌竞价 [1]`、`访客 [1]`、`市场事件 [1]`、`IPO [申购中]`、`1v1 对决`）；
    - 默认自动选中优先级最高的一项（停牌/董事会危机 > 市场事件 > IPO/对决 > 访客）；
    - **测试兼容性处理**：所有活跃事件卡片仍作为子节点挂载在 `DashboardActionInbox` 内并保留原始节点名（`DashboardMarketEvent`、`DashboardHaltCard` 等），切换页签只切换 `.visible`，或在 `tests/integration.gd` 同步适配点击页签，避免破坏现有集成测试查找。
  - 将 `DashboardThemeWave` 和 `DashboardMindsetCard` 整合为同一行的双列紧凑摘要条（桌面端左右并排，移动端纵向堆叠），大幅减少首页总滚动长度（目标：首页总高度缩减 40%+）。

### 2.4 导航瘦身
- 修改 `ui/main.gd`：
  - 将 `roadmap`、`boundaries` 从左侧导航栏移除，改在 `settings_screen.gd` 中提供「版本范围与已知边界」弹窗/入口按钮；保留 `_screens["roadmap"]` / `_screens["boundaries"]` 路由注册，确保直接调用 `navigate()` 的旧代码与测试不受影响。
  - 在 `market_screen.gd` 顶部保留快捷切换（全部 / 自选 / 行业热力图紧凑开关），确保 1440×900 下进入行情页首屏至少能直接看到 5–8 行股票列表（可将默认热力图高度从 `360px` 收紧到 `240–260px`，或支持折叠热力图）。

### WP-2 验收标准
- 1440×900 与 1280×720 下：`trade` 页无需滚动可见并可点击提交订单按钮；`market` 页首屏可见个股列表数据行；`dashboard` 页首屏内可同时看到主目标、行动收件箱与同期风云榜上部。
- 390px 移动端布局无水平溢出，所有按钮可点。
- 单元测试 + 集成测试全绿。

---

## WP-3：拆掉贴片孤岛，让事件真正接入交易所引擎（P0）

### 3.1 停牌集合竞价真锁盘 + 真写回股价
- 修改 `core/micro_events.gd`、`app/game.gd` 与 `core/exchange.gd`：
  - 当 `SmaMicroEvents.spawn_halt()` 生成某标的（如 `LLLY`、`NVDO`、`TSMX`、`MSFY`）的停牌事件时，`app/game.gd` 同步设置 `exchange.state["companies"][ticker]["haltedUntilDay"] = expiresDay`（复用 `SmaExchange.is_trading_halted()`）。
  - 玩家在停牌期间打开 `trade_screen`，顶部明确展示“临停集合竞价中 · 前往参与复牌竞价”提示条并禁止常规连续竞价下单。
  - 当玩家在 `resolve_halt()` 完成决策（或停牌到期自动复牌）时：
    - 解除 `haltedUntilDay = null`；
    - 通过 `exchange.apply_market_catalyst()`（或等价受控价格冲击入口）将竞价产生的真实跳空 `gap` 同步注入该标的 `last` / `fairValue` / 日内开盘与 K 线，并写入新闻流；
    - 玩家在主盘或基金中若原本持有该股票多/空仓，将真实承受这次复牌跳空的盈亏，而不仅限于经营钱包里的 $350~$600 押注。

### 3.2 统一财报电话会与 IPO 流程，消除两套打架系统
- **统一事件源，避免重叠冲突**：
  - 在 `core/market_events.gd` 中，当 `openingPreview`（现代职业模式）启用且 `SmaIpoDesk` / `SmaMicroEvents` 运行时，将旧模板中的重复 `ipo_*` 与静态 `call_*` 退让给统一的新系统（仅保留 `fomc_*` 与 `SmaMarketCatalysts` 真实盘面催化剂如做空报告/逼空），彻底消灭“同时出现两个 IPO、两份不同数据的 NVDO 财报电话会”的割裂感。
  - 保留旧模板定义及历史存档解析能力，保证旧存档与 `test_market_intel.gd` 向后兼容（可通过显式模式参数或开关区分）。
- **2-Stage 财报电话会 Q&A 绑定真实 `SmaEarnings` 财报**：
  - 修改 `core/micro_events.gd` `spawn_qa()` 与 `app/game.gd` 收盘逻辑：
    - 当真实市场当天（`exchange.news_today()`）有公司披露季报（`kind == "earnings"`）时，优先以该公司的**真实财报数据**（`ticker`, `surprisePct`, `guidance`, `preRunupPct`, `gmDeltaBps`, `capexYoYPct`, `reactionReason`, `impact`）动态组装 2-Stage Q&A：
      - 第一阶段 3 个分析师提问对应真实财报维度（毛利率 / 指引与CapEx / 估值与抢跑），选中真正主导该次 `reactionReason` 的关键问题即为 `sharp` 线索；
      - 第二阶段预判结果直接对照该次真实财报的 `impact` 方向（且披露后若玩家在真盘顺势/逆势持仓，研判思路与真实 K 线完全一致）。
    - 仅在长空窗期（无公司发季报）才使用原 6 套模板兜底，并标注为“同业电话会纪要”避免与持仓财报事实冲突。

### 3.3 IPO 申购台与真实市场板块强联动
- 修改 `core/ipo_desk.gd` 与 `app/game.gd`：
  - 上市首日溢价与上市后 5 日走势不再纯靠独立随机数，而是挂钩 `exchange.state` 中**同行业成分股当日真实涨跌幅均值**（`sector_avg_return`）+ 宏观利率与当前 `SmaMarketThemes` 浪潮。
  - 在路演信息卡中明确展示该行业当前实时估值与近 5 日板块走势，让玩家真正通过“看大盘和板块冷暖”来决定打新、申购基石还是放弃。

### WP-3 验收标准
- 单元测试（更新并扩充 `tests/test_ipo_duels_micro.gd`）：
  - 验证停牌生成后 `exchange.is_trading_halted(ticker) == true`，常规下单被拒；复牌后 `is_trading_halted == false` 且 `exchange.quote(ticker)["last"]` 真实反映复牌跳空。
  - 验证真实财报日触发的 Q&A 标的、EPS 惊喜度与 `SmaEarnings` 记录 100% 一致。
  - 验证职业模式运行 30 天内不再同时出现两套冲突 IPO 或两场冲突 NVDO 财报会。
- 单元测试 + 集成测试全绿。

---

## WP-4：活对手、真实同行竞争与正循环经济（P1）

### 4.1 升级同期对手（去作弊 Alpha + 动态轮动调仓 + 增量缓存）
- 修改 `core/rivals.gd`：
  - 移除顾言写死的作弊常量 `earlyAlpha: 0.0038`（改为高波动成长股精选 + 2.0x–2.2x 真实杠杆，使其前期领跑完全源于真实行情弹性与激进风格，而非凭空印钱）。
  - 为三位对手引入**基于当前市场状态的周期轮动篮子**（每 12 天随 `SmaMarketThemes` 与个股近 15 日动量/股息率动态选股，纯确定性函数）：
    - 顾言：高贝塔热点浪潮追涨组合（激进杠杆，遇回撤真实爆仓降杠杆）；
    - 陈曦：热门板块低波质量 + 风险平价组合；
    - 老陈：高股息 + 防御价值轮动组合。
  - 在 `rivals.gd` 或缓存层避免每次 `on_tick` / `leaderboard()` 从 Day 0 全量循环重算几十天历史（按 `(seed, dayIndex)` 缓存截至昨日收盘的对手净值快照，盘中仅叠加今日实时涨跌）。

### 4.2 让基金同行排行榜随真实市场波动
- 修改 `core/fund.gd` `leaderboard()`（约第 420 行）：
  - 签名扩展为 `static func leaderboard(fund: Dictionary, day: int, exchange_state: Dictionary = {}) -> Array`（保留 2 参调用兼容旧单测）。
  - 当传入有效 `exchange_state` 时，5 家同行基金不再按 `pow(1 + annual, days/252)` 画直线，而是依据各自风格模型跟踪真实市场基准与板块收益：
    - `northstar`（稳健平衡）：`0.65 * market_ret + 0.02 * t + low_noise`
    - `quantedge`（量化成长）：`0.85 * tech_health_ret + factor_alpha`
    - `macroline`（宏观对冲）：按 `SmaMacro.world()` 利率/通胀周期对冲回撤，熊市抗跌
    - `cedarrock`（激进多头）：`1.25 * market_ret + high_vol`（牛市凶猛、熊市同样大回撤）
    - `steady`（绝对收益）：低 Beta 债券/现金类收益
  - 修改 `app/game.gd` `fund_leaderboard()` 传入 `exchange.state`，使排行榜与季度/年度基金颁奖（`SmaEndgame.evaluate_season_award`）在牛市与熊市都公平且有竞技张力。

### 4.3 让心态系统与专员行动产生“真正的策略取舍”
- **心态系统增加实际手感与约束（`core/mindset.gd` + `ui/screens/trade_screen.gd`）**：
  - `tilted`（上头）状态：
    - 交易台右侧下单卡边框微弱红光警示；
    - 下单仓位占比 ≥ 15% 时，提交按钮变为需二次点击确认（“心态波动中 · 再次点击确认下单”），防止玩家无感冲动重仓；
    - 若玩家在 `tilted` 状态先执行冷静动作或减仓止损，给予正向纪律分与更高复盘评分；若已处于 `calm` 且 `composure >= 70`，点击调节动作不再无限刷 XP（`xp = 0`），杜绝“把深呼吸当经验提款机”。
  - `focused`（心流）状态：除 XP 加成外，在 `trade_screen` 报价头显示额外一条简洁的盘口/动量辅助洞察，给予实实在在的盘感奖励。
- **专员行动改为有限周期带宽（`core/staff_skills.gd`）**：
  - 引入“本周期团队行动配额”（每 5 个交易日 `2` 次行动点，迷你工作室 `1` 次，升级办公室或扩编至 5 人以上为 `3` 次），取代“7 个角色 CD 一到全点一遍领工资”的纯打卡模式；
  - 将操作部/交易员/量化等纯发固定现金的技能改弱直接白嫖额，加强其对真实业务的增益（如降低滑点窗口、提前揭示下期主线浪潮、精准定位高动量/高预期差标的）。

### 4.4 打通主盘盈利向经营钱包的正向激励
- 修改 `core/career.gd` & `app/game.gd`：
  - 在每 21 个交易日的职业考核结算（`evaluate_period`）时，依据主盘本期**真实收益率、超额收益（跑赢大盘）与回撤控制**，计算一笔“自营交易绩效分红”（例如超额收益的 2%~4%，有合理上限如 `$300 ~ $4,500`）打入经营钱包 `SmaWallet.credit(..., "alpha_bonus", day)`。
  - 主盘现金与收益率保持 100% 纯净不被污染，但炒股实力强的玩家能明显更快升级办公室、聘请专员、挑战尊享陈设。

### WP-4 验收标准
- 新增单测验证：熊市测试场景下同行基金也会出现负收益/回撤，玩家守住低回撤可夺冠；顾言无隐形作弊 Alpha；心态在满冷静时不可无限刷 XP；主盘超额盈利能在周期考核中转化为经营钱包绩效分红。
- 单元测试 + 集成测试全绿。

---

## WP-5：盘中微结构、视觉层次与听觉耐久度升级（P1）

### 5.1 盘中微结构与可读性增强
- 修改 `core/exchange.gd`（`_update_factors`、`_choose_simulated_order`、`_sample_intraday_quotes`）：
  - 引入**日内三段波动/成交量曲线**：开盘前 30 分钟（`0..1800s`）波动率 ×1.45、成交更活跃；午盘（`7200..16200s`）缩量 ×0.75；尾盘 30 分钟（`21600..23400s`）机构调仓波动 ×1.30。
  - 增加**温和的突破动量反馈**：当某股放量站上当日高点或 `ema * 1.012` 且处于当前 `SmaMarketThemes` 热门板块时，提高模拟趋势交易者顺势挂单比例，让均线、量能和盘口深度具备真实可观察的信号价值（注意保持确定性 RNG 种子与测试稳定性，仅在 `openingPreview` 模式或可配置参数下启用以免破坏老种子回归测试）。

### 5.2 市场热力图视觉张力升级
- 修改 `ui/components/market_treemap.gd` `_tile_color()`（约第 97 行）：
  - 将生硬的 3 档低饱和混色（`UP_SHADES := [0.30, 0.50, 0.72]`）升级为平滑感知色阶：`0.15% ~ 5.0%` 连续映射混合权重 `0.18 -> 0.86`；
  - 对涨跌幅 `>= 3.0%` 的领涨/领跌龙头绘制高亮像素边框；对属于当前主线热点板块的标题栏加金色微标，让玩家扫一眼热力图即可锁定今日资金主战场。

### 5.3 升级程序合成 BGM 的听觉耐久度
- 修改 `app/audio.gd`：
  - 将目前 3 轨共用同一组 8 和弦的 16 小节单调循环，升级为：
    - **独立和声进行与旋律动机**：`pixel_session`（明快 PC-98 融合爵士律动）、`pixel_calm`（温暖舒缓电钢风格）、`pixel_crisis`（紧迫切分低音 + 小调张力）；
    - **轻量合成打击乐层**：加入低音量高频白噪过滤 hi-hat 与短促三角波底鼓脉冲（保持柔和不刺耳，受 `musicVolume` 统一控制）；
    - **清晰市场节点音效**：开盘敲钟（`market_open_bell`）与收盘铃声区分度更强，强化“开盘—交易—收盘”的仪式感。
  - 确保依然零外部大体积资产依赖，且在 headless 模式下不执行音频合成（不拖慢测试）。

### WP-5 验收标准
- 现有 `test_exchange.gd`、`test_treemap.gd`、`test_fund_events_and_audio.gd` 全部通过（确保传统种子确定性回归测试零破坏）。
- 视觉截图检查 `market.png` 热力图色阶层次分明。

---

## WP-6：教学微战役化与基金中后期深度（P2）

### 6.1 核心学院课程接入 2 分钟可玩微实操
- 扩展 `core/scenario_drills.gd` 与 `ui/screens/drill_screen.gd` / `ui/screens/academy_screen.gd`：
  - 挑选 4 门最具代表性的核心课程（**止损与仓位纪律**、**财报利好出尽陷阱**、**看跌期权保护对冲**、**保证金强平风险**），为每门课制作 1 个 3~4 步决策 + 同行情复盘对比的短小可玩微剧本（复用 `SmaOpeningGap` / `SmaScenarioDrills` 的成熟架构）。
  - 在对应课程页提供“先实战体验再答题”入口，完成后直接计入课程进度与实操经验，把“看书做单选”变成“玩中学”。

### 6.2 拉开四大基金策略的玩法与考核差异
- 修改 `core/fund.gd`、`core/hedge_ops.gd` 与 `ui/screens/fund_screen.gd`：
  - 为 4 种策略设定专属客户考核维度与加成（在建基界面与风险监控页清晰展示）：
    - `longOnly`（股票多头）：重点考核相对基准超额收益（Alpha）；
    - `marketNeutral`（市场中性）：重点考核组合净 Beta 是否维持在 `[-0.25, +0.25]` 区间，达标获得稳定客户信任与低波动口碑奖；
    - `macro`（全球宏观）：跨资产（债券/大宗/外汇）配置计入基金对冲加分，高通胀/加息周期具备抗回撤优势；
    - `quant`（量化多因子）：启用基金量化再平衡计划时享执行费率折扣与额外因子透明度提示。
  - 当大盘连续暴跌（例如 10 日跌幅超过 8%）且基金回撤显著时，在常规经营期也会动态触发小型赎回潮压力，促使玩家真正运用现金缓冲、对冲与客户沟通技能，而不只依赖一次性的《黑色星期五》战役。

### WP-6 验收标准
- 新增微实操剧本单元测试与基金策略差异单元测试。
- 单元测试 + 集成测试全绿。

---

## 最终全量回归清单（全部 WP 完成后执行）

1. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`（0 failures）
2. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`（0 failures）
3. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`（长程冒烟无崩溃）
4. 重新生成并人工/视觉抽检核心截图（`title_screen`, `dashboard`, `trade`, `market`, `earnings`, `portfolio`, `fund_hall`, `kairosoft_light`），确认 1440×900 与移动端均达到上线级视觉与交互标准。
