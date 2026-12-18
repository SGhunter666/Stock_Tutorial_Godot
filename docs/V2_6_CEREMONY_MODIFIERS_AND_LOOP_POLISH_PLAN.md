# 《远望交易室 / Farview Trading Floor》v2.6.0 研发执行计划
## 主题：高光仪式感、二周目大师词条与全流程爽感打磨（Ceremony, Challenge Modifiers & Loop Polish）

> **基线版本**：`v2.5.0`（commit `ad46d79`，`SAVE_VERSION = 1`，单元测试 106,996 项通过，集成测试与 45 日自动通关零漂移）
> **目标版本**：`v2.6.0`
> **核心原则**：100% 聚焦游戏本体演出完整性、二周目长线耐玩度与日常交易爽感；`core/` 保持零 UI 依赖；`SAVE_VERSION = 1` 全向后兼容；未开启任何词条时 `standard` 基线 45 日自动通关零漂移（Day 46 终值 `$105,803.16`）；`locales/zh_CN.json` 与 `locales/en.json` 保持 100% 键 parity 且所有可见中文 100% 覆盖内置 Fusion Pixel 字体字形。

---

## 零、问题诊断与设计目标（均基于 `v2.5.0` 实测代码）

1. **前半程「第一场实战大戏」演出断层**：
   - `ui/screens/black_friday_screen.gd` 已在 `v2.5.0` 升级为带 `storm_crash` 舞台、流动性压力红条与 4 位同事实时立绘反应的 Boss 舞台；
   - 但玩家在第 3 天遇到的第一场核心实战演出 `ui/screens/opening_gap_screen.gd`（APLA 盘前业绩跳空 `-8%`）仍是 v1.x 纯表单结构：**0 张像素舞台图、0 个角色立绘、0 音效节奏、0 印章结算**，前半段与后半段视听质感存在明显落差。
2. **三大生涯高光时刻缺少仪式感释放**：
   - 晋升新职级（Rank 2–5，尤其 Rank 3 独立工作室 / Rank 5 合伙人）、创立首只公私募基金、赢得季末/年度基金大奖，目前仅在角落飘一行 `spawn_honor` 小浮字，缺少专属授勋/敲钟/颁奖仪式弹窗与同事集体祝贺。
3. **二周目玩法变化与长期收集展示偏薄**：
   - `legacy` 已跨档记录周目数、7 结局、6 时代勋章和两套画册，但开启二周目时除了钱包加成外，缺少可自由组合的**高风险高回报玩法词条（Challenge Modifiers）**与对应的跨档荣誉印记；
   - 同时 `ui/components/pixel_office_banner.gd` 左侧荣誉区目前仅画固定书架/通用奖牌，尚未把玩家跨档赢下的 **6 枚时代勋章、7 结局奖杯与词条大师绶带** 直接挂到交易室荣誉墙上。
4. **日常交易连胜与副玩法（K 线盲打 / 情景短剧本）反馈还可再提一档**：
   - 连续盈利平仓（2× / 3× / 5× 连胜）与纪律止损缺少递增音效、浮字与同事实时喝彩；
   - `ui/screens/flash_trainer_screen.gd` 与 `ui/screens/drill_screen.gd` 缺少老陈/陈曦/苏禾/林岚的像素陪练点评与结算印章。

---

## 一、工作包总览

| 工作包 | 核心交付 | 关键涉及文件 |
|---|---|---|
| **V26-1** | Day 03「开盘跳空实战课」舞台化升级 + 晋升 / 基金敲钟 / 季末颁奖三大高光仪式弹窗 | `ui/screens/opening_gap_screen.gd`, `ui/components/milestone_ceremony_dialog.gd`, `ui/main.gd`, `app/game.gd` |
| **V26-2** | 二周目「大师挑战词条」纯核心模块（4 词条 + 跨档大师印记）+ 建档页词条抽屉与结局罗盘展示 | `core/challenge_modifiers.gd`, `core/presets.gd`, `core/career.gd`, `core/endgame.gd`, `app/game.gd`, `app/save_codec.gd`, `ui/main.gd`, `ui/screens/story_screen.gd` |
| **V26-3** | 交易室顶部「历代荣誉墙」实景可视化 + 荣誉陈列弹窗升级 + 盘中晨昏光影与庆典氛围打磨 | `ui/components/pixel_office_banner.gd`, `ui/components/office_popup_dialog.gd` |
| **V26-4** | 盘中盈利连胜 & 纪律止损爽感反馈 + `streak_up` 音效 + K 线盲打 & 情景短剧本「同事陪练点评与印章」 | `core/mindset.gd`（或 `core/trade_postmortem.gd`）, `app/game.gd`, `app/audio.gd`, `ui/components/pixel_fx.gd`, `ui/screens/flash_trainer_screen.gd`, `ui/screens/drill_screen.gd` |
| **V26-5** | `v2.6.0` 自动化门禁测试、12 组多分辨率实机截图验收、升级版本号与双语文档 | `tests/test_ceremony_modifiers_and_polish_v26.gd`, `tests/staging_fixture_v26.gd`, `tests/run_tests.gd`, `tests/integration.gd`, `tests/screenshot.gd`, `project.godot`, `export_presets.cfg`, `CHANGELOG.md`, `README.md`, `README.en.md` |

---

## 二、工作包详细规格

### WP V26-1：Day 03 开盘跳空舞台升级 + 三大生涯高光仪式弹窗

#### 1.1 `ui/screens/opening_gap_screen.gd` 全面舞台化（与黑五舞台同级质感）
> **硬约束**：严禁改动 `core/opening_gap.gd` 的整数分账与状态机逻辑；保留全部已有节点名（`Choice_*`、`ConfirmDecision`、`Reflection`、`ExitOutcome`、`SaveReflection`）及 `tests/integration.gd` `_check_opening_gap` 全部路径 100% 通过。

1. **顶部跳空危机舞台（`GapStageBanner`）**：
   - 在页面顶部新增 `16:9` 像素舞台卡片（`288×162` 桌面 / `208×117` 手机，`TEXTURE_FILTER_NEAREST`）：
     - `BRIEFING`（盘前）：显示 `assets/cg/morning_commute.png`（开盘前晨间紧迫感）；
     - `OPEN` / `DECIDED` / `INTRADAY` / `CLOSED` / `REVIEWED`：显示 `assets/cg/floor_entrance.png`（交易室实战对峙）。
   - 舞台右侧显示：
     - **4 阶段标牌**（使用 `SmaUiTheme.speaker_color(...)` 保障深浅双主题 ≥ 4.5:1 对比度）：`09:20 盘前业绩跳空` → `09:30 开盘低开 -8%` → `10:15 盘中二次下探 -16%` → `16:00 尾盘回收结算`。
     - **回撤预算红绿条（`GapDrawdownBar`）**：基于 `drawdown_budget_pct`（8%）与当前实时账户回撤绘制压力条（安全青绿 → 临近预算琥珀 → 击穿预算赤红），使用 `SmaKit.pressure_bar`。
2. **交易室实时人物陪练栏（`GapCastStrip`）**：
   - 使用 `SmaKit.cast_portrait(who, tone)` + `SmaUiTheme.speaker_color(SmaUiTheme.ACCENT)` 名牌：
     - `BRIEFING`：**林岚**（`focus`）—— 叮嘱盘前先看清回撤预算再决定仓位；
     - `OPEN` / `DECIDED`：**陈曦**（`focus`）—— 点出业绩超预期却低开 8% 时的估值与资金博弈；
     - `INTRADAY`：**顾言**（`shock`）—— 盘中再跌到 `-16%` 时失声喊出止损恐慌，制造临场心理压力；
     - `CLOSED` / `REVIEWED`：**林岚**（若守住回撤预算 `praise`，击穿预算 `crisis`）+ 醒目像素结算印章（`GapSeal`，调用 `SmaPixelFx.slam`）。
3. **音效与特效节奏**：
   - 进入 `OPEN` 播 `market_open_bell`，进入 `INTRADAY` 播 `crisis_klaxon`（若击穿预算附带 `SmaPixelFx.spawn_risk_pulse()`），进入 `CLOSED` 播 `stamp_slam`。仅在阶段切换时触发一次，切语言/刷新页面不重复播报。

#### 1.2 新增三大高光仪式弹窗：`ui/components/milestone_ceremony_dialog.gd`
- 新建 `class_name SmaMilestoneCeremonyDialog extends Control`，复用 `SmaKit.modal_shell` + `SmaKit.fit_modal`（桌面 `640×420`，手机 `370×560` 内部可滚，确保深浅主题与 390×720 零裁切）：
  - 支持三种仪式类型 `kind`：
    1. **`promotion`（职级晋升授勋）**：展示旧职级 → 新职级金徽标（如 `Rank 3 独立交易工作室` / `Rank 5 基金合伙人`）、本次解锁的核心权能/工位升级条、**林岚 + 同期同事（顾言/陈曦按职级轮换）双立绘祝贺气泡**、`SmaPixelFx.slam` 金色晋升印章。
    2. **`fund_launch`（首只基金敲钟开业）**：展示基金名称、初始管理规模（AUM）、锚定客户、**王先生 + 林岚双立绘开业贺词**、金色「敲钟开业 / BELL RUNG」印章与粒子星爆。
    3. **`season_award`（季末/年度基金颁奖礼）**：展示赛季编号、Peer 排名、本季斩获勋章列表（金奖/银奖/铁盾/LP 首选）、钱包奖金与客户信任涨幅、**林岚 / 陈曦立绘点评**与「荣耀加冕」印章。
- **触发时机与零阻塞安全门禁（关键）**：
  - 在 `app/game.gd` 补发清晰信号（`fund_launched(payload: Dictionary)`、`season_award_earned(record: Dictionary)`；`career_promoted(rank: int)` 已存在）。
  - 在 `ui/main.gd` 中监听上述 3 个信号，**仅当满足全部条件时弹出**：
    - `DisplayServer.get_name() != "headless"`（绝不阻塞任何无头集成或 45 日自动通关测试！）
    - `not Game._fast_forward_active`
    - 未处于剧情对话/过场动画/启动页/黑五或跳空独立模式中（若当前正有剧情弹窗，则排队等待剧情关闭后再弹出，不互相遮盖）。
  - 提供独立工厂方法 `SmaMilestoneCeremonyDialog.open_on(parent, kind, payload)`，方便集成测试与截图脚本直接实例化验收全分辨率布局！
  - 支持 `Enter` / `Space` / `Esc` 与点击主按钮一键关闭，关闭后恢复先前暂停态。

---

### WP V26-2：二周目「大师挑战词条」系统（Pure Core + NG+ 建档集成）

#### 2.1 新建纯核心模块：`core/challenge_modifiers.gd`（零 UI 依赖）
```gdscript
class_name SmaChallengeModifiers
extends RefCounted
```
- 定义 4 条互不冲突、机制清晰的大师挑战词条 `MODIFIERS`：
  1. **`zero_leverage`**（零杠杆铁律 / `No Leverage`）：
     - 规则：禁用融资买入（买单不可动用保证金借款）与高杠杆敞口，只允许自有现金现货交易与合法对冲。
     - 奖励：经验与荣誉分倍率 `+20%`（`xpBonus: 0.20`, `scoreBonus: 0.20`）。
  2. **`double_gap`**（烈焰财报季 / `Volatile Earnings`）：
     - 规则：财报与宏观催化事件冲击幅额外放大 `×1.40`（`eventSeverityMult` 叠乘 `1.40`）。
     - 奖励：经验与荣誉分倍率 `+25%`。
  3. **`iron_drawdown`**（红线风控 / `Razor Drawdown`）：
     - 规则：专户与基金最大回撤红线在时代预设基础上**再收紧 `2.0%`**（最低下限仍由 `SmaPresets.drawdown_limit` 保护为 `4.0%`）。
     - 奖励：经验与荣誉分倍率 `+25%`。
  4. **`demanding_lps`**（苛刻出资人 / `Demanding LPs`）：
     - 规则：客户信任扣分放大 `×1.35`，赎回压力敏感度提升 `×1.25`。
     - 奖励：经验与荣誉分倍率 `+30%`。
- 纯工具方法：
  - `ids() -> Array[String]`
  - `normalize_list(raw: Variant) -> Array[String]`（过滤非法项、去重、固定稳定顺序）
  - `is_valid_list(raw: Variant) -> bool`
  - `combined_mutators(active_ids: Array) -> Dictionary`（无词条时严格返回零增量：`eventSeverityMult = 1.0`、`drawdownTightenPct = 0.0`、`xpMult = 1.0`、`trustPenaltyMult = 1.0`、`redemptionMult = 1.0`、`forbidLeverage = false`、`scoreMult = 1.0`）
  - `tier_for_count(count: int) -> String`（`0 -> ""`, `1 -> "bronze"`, `2 -> "silver"`, `3+ -> "gold"`）
  - `is_unlocked_in_legacy(legacy: Dictionary) -> bool`（`int(legacy.get("cycle", 0)) >= 1` 或 `not legacy.get("unlockedEndings", []).is_empty()`；**一周目玩家可见词条说明与解锁条件预览，二周目自动解锁自由勾选**，同时提供纯参数接口供测试直接开局测试）

#### 2.2 引擎接入与 `SAVE_VERSION = 1` 零漂移保证
- **`core/career.gd`**：`create_state()` / `normalize_state()` 增加可选字段 `"activeModifiers": []`（旧档缺失时默认为 `[]`，`is_valid` 兼容无此字段或合法数组）。
- **`core/presets.gd`**：保持 `rules(id)` 不变，新增 `apply_modifiers(mutators: Dictionary, active_ids: Array) -> Dictionary`，当 `active_ids.is_empty()` 时返回与原字典 100% 数值一致的副本——**确保 `standard` 基线 45 日自动通关 0.00 漂移！**
- **`app/game.gd`**：
  - `selected_modifiers: Array[String] = []`（开局时传入，写入 `career["activeModifiers"]` 并将组合后的 mutators 合并进 `exchange.state["presetMutators"]`、`mandate`、`fund`）。
  - 下单校验：当 `has_modifier("zero_leverage")` 时，若个人买单所需资金超过可用现金（企图触发融资借款），返回清晰双语提示键 `"order.err.zeroLeverage"` 拦截；做空受限或按现金抵押保护。
  - 客户信任扣减与基金赎回：当 `has_modifier("demanding_lps")` 时，按 `trustPenaltyMult`（1.35×）与 `redemptionMult`（1.25×）放大负面波动。
  - 通关归档：在毕业归档（`record_run` / `archive_ending`）时，若 `activeModifiers` 非空，将达成的单条词条 ID 与最高段位印记（`bronze` / `silver` / `gold`）写入 `legacy["unlockedModifierSeals"]`。
- **`core/endgame.gd`**：
  - `create_legacy()` / `normalize_legacy()` 新增可选字段 `"unlockedModifierSeals": []`（兼容所有旧存档，无此字段默认 `[]`）。
- **`ui/main.gd`（`StartSetupView`）**：
  - 在右栏「市场时代档案」下方新增紧凑可折叠抽屉 **`ChallengeModifiersToggle` / `ChallengeModifiersBox`**：
    - 一周目未通关时显示锁图标与激励文案（「完成任一结局解锁二周目大师词条」），展开可预览 4 条词条详情（禁用勾选）；
    - 二周目解锁后支持多选 1–4 条词条，实时显示合成倍率徽章（如 `荣誉倍率 ×1.50 · 银章挑战`）。
    - **兼容约束**：默认折叠，确保不挤高桌面 `StartSetupView`，`1440×900` / `1280×720` 一屏不滚动，已有 `V25` 标题测试 100% 绿灯！
- **`ui/screens/story_screen.gd`**：
  - 在「结局罗盘 Endings」页签的时代勋章下方，新增紧凑的 **`ModifierSeals`** 条，展示 4 条词条与金/银/铜大师段位达成情况。

---

### WP V26-3：交易室「历代荣誉墙」实景可视化与光影氛围打磨

#### 3.1 `ui/components/pixel_office_banner.gd` 实景荣誉墙升级
- 升级 `_draw_left_zone()` 的左侧荣誉墙（Honors Zone，同时保留点击命中区 `zone == "honors"`）：
  - 读取 `game.legacy`（安全空值保护）：
    1. **时代勋章阵（6 枚像素小徽钉）**：按 `SmaEndgame.ERA_MEDALS` 顺序排列 2×3 像素阵列，已解锁用对应时代色发光绘制，未解锁用暗灰槽位占位；
    2. **结局奖杯座**：按已解锁结局数（0 / 1–2 / 3–5 / 6–7）逐级点亮铜杯 → 银杯 → 金杯 → 皇冠金杯（`0` 结局保持简洁书架陈设，绝不显得空洞）；
    3. **大师词条绶带**：若 `unlockedModifierSeals` 含 `bronze` / `silver` / `gold`，在荣誉墙上方挂起对应铜/银/金像素锦旗。
  - **盘中晨昏光影细化**：
    - 利用 `_session_ratio()`（`0.0` 开盘 09:30 → `0.5` 午盘 → `1.0` 收盘 16:00），当 `ratio >= 0.72`（尾盘夕阳）或 `alert`（危机风暴）时，自动点亮交易员台灯暖黄像素光斑与屏幕高光，增强一整天交易的时间流动感（严格遵守 `reducedMotion`）。
    - 当 `celebrate_day == game.get_day()` 时，在交易室上方飘落克制的金色像素彩屑（`reducedMotion` 下静态金星）。

#### 3.2 `ui/components/office_popup_dialog.gd` 荣誉陈列卡增强
- 点击交易室荣誉墙打开 `honors` 弹窗时，新增清晰分组展示：
  - **本档战绩与办公室成就**（保留全部现有功能）；
  - **跨档历代陈列（Legacy Wall）**：时代勋章（`X / 6`）、结局奖杯（`X / 7`）、赛季冠军杯总数、大师词条印记（`X / 4`），附一键跳转「结局罗盘」按钮。

---

### WP V26-4：盘中连胜/止损爽感反馈 + 副玩法「同事陪练点评」

#### 4.1 盈利连胜与纪律止损反馈
- **状态追踪（`SAVE_VERSION = 1` 兼容）**：
  - 在 `core/career.gd`（或 `core/mindset.gd`）中新增可选整数字段 `"winStreak": 0`、`"bestWinStreak": 0`（旧存档默认 `0`，零影响交易成交价、净值与自动通关基线）。
  - 在 `app/game.gd` 个人平仓结算时更新：
    - 若 `realized > 0.01`：`winStreak += 1`，刷新 `bestWinStreak`；当 `winStreak` 达到 `2 / 3 / 5`（及之后每 3 连胜）时，触发 `streak_up` 音效、通过 `SmaPixelFx.spawn_streak(streak, realized)` 弹出像素连胜浮字，并在交易室触发同事实时喝彩气泡（2 连胜顾言、3 连胜陈曦、5+ 连胜林岚）。
    - 若 `realized < -0.01`：`winStreak = 0`；但若该笔平仓属于**纪律止损**（由止损单触发或单笔亏损控制在账户净值 `2.5%` 以内且未处于 `tilted` 状态），触发苏禾克制的「纪律护盘」提示浮字与安抚提示，强化正向风控爽感。
- **新增音效（`app/audio.gd`）**：
  - 在 `SFX_KEYS` 与 `_build_streams()` 中新增 `streak_up`（清脆上行三连音 FM 街机奖赏音，非静音、可与 `pixel_coin` 区分）。

#### 4.2 K 线盲打 & 情景短剧本「同事陪练点评 + 印章」
- **`ui/screens/flash_trainer_screen.gd`**：
  - 在揭晓结果区域 `_reveal_box` 顶部新增 **`FlashCoachStrip`**（`SmaKit.cast_portrait` + `SmaUiTheme.speaker_color(SmaUiTheme.ACCENT)` 名牌 + 陪练点评 + `FlashSeal` 评级印章 `S / A / B / C`）：
    - 顺势做多/做空大赚（Combo ≥ 2 或大盈）→ **陈曦**（`praise`，评量价/趋势共振）+ `S / A` 印章 + `SmaPixelFx.slam` + `streak_up` 音效；
    - 精准 `Pass` 避开震荡陷阱 → **老陈**（`praise`，评空仓耐心）+ `A` 印章；
    - 方向判断失误亏损 → **苏禾**（`crisis` / `focus`，点出止损纪律与仓位控制）+ `C` 印章。
- **`ui/screens/drill_screen.gd`**：
  - 在短剧本简报与复盘卡片加入对应主题导师的 **`DrillCoachStrip`**（按剧本 ID 映射林岚 / 苏禾 / 周衡 / 老陈的像素头像与点评）+ 复盘结算像素印章（`DrillSeal`，调用 `SmaPixelFx.slam`），深浅主题与 390×720 手机端零溢出。

---

### WP V26-5：自动化门禁测试、12 组实机截图验收与 `v2.6.0` 发布

#### 5.1 新增单元测试：`tests/test_ceremony_modifiers_and_polish_v26.gd`（注册至 `tests/run_tests.gd`）
1. **大师挑战词条门禁**：
   - `SmaChallengeModifiers` 4 条词条定义完整；空数组 `combined_mutators([])` 严格等于零增量（`eventSeverityMult == 1.0`, `drawdownTightenPct == 0.0`, `xpMult == 1.0`, `forbidLeverage == false`）。
   - `SmaPresets.apply_modifiers` 组合不同时代与词条后的数值精准无误，最低回撤红线仍守住 `>= 4.0%`。
   - `zero_leverage` 实际拦截超出可用现金的融资买单并允许全额现金买单；`demanding_lps` 放大信任扣减；`iron_drawdown` 正确收紧专户与基金红线。
   - `is_unlocked_in_legacy` 校验一周目未通关返回 `false`、通关任意结局或 `cycle >= 1` 返回 `true`。
2. **存档与跨档兼容门禁（`SAVE_VERSION = 1`）**：
   - 构造不含 `activeModifiers`、`unlockedModifierSeals`、`winStreak`、`bestWinStreak` 的旧版 `v2.5` 存档，经 `normalize_state` / `normalize_legacy` 与 JSON 双轮序列化后完全有效且零漂移。
   - 毕业结算带有 1 / 2 / 3 条词条时，分别正确解锁对应词条 ID 与 `bronze` / `silver` / `gold` 段位印记。
3. **连胜与音频门禁**：
   - 连续盈利平仓正确递增 `winStreak` 与 `bestWinStreak`，亏损平仓清零 `winStreak` 但保留 `bestWinStreak`。
   - `streak_up` 在 `SmaAudio.SFX_KEYS` 注册且生成波形非静音。
4. **双语与字形门禁**：
   - `locales/zh_CN.json` 与 `locales/en.json` 100% 键 parity，零禁用符号/Emoji，全部新增中文 100% 命中内置 Fusion Pixel 12px/10px 字体字形。

#### 5.2 集成测试与实机多分辨率截图验收（`tests/integration.gd`、`tests/staging_fixture_v26.gd`、`tests/screenshot.gd`）
- **集成测试新增 `_check_v26_ceremony_modifiers_and_polish(main, failures)`**：
  - 覆盖 `1440×900`、`1280×720`、`390×720` × `zh_CN`/`en` × `dark`/`light`（12 组全矩阵），校验零裁切、零重叠、零文字截断：
    1. `opening_gap_screen.gd` 四阶段渲染 `GapStageBanner`、`GapDrawdownBar`、`GapCastStrip` 及结算 `GapSeal`；
    2. `SmaMilestoneCeremonyDialog` 三种仪式（`promotion`、`fund_launch`、`season_award`）弹窗完整可见、不越界、可正常关闭；
    3. `StartSetupView` 展开 `ChallengeModifiersBox`（一周目锁定提示 + 二周目勾选词条实时更新倍率）正常开局；
    4. `flash_trainer_screen.gd` 揭晓态展示 `FlashCoachStrip` + `FlashSeal`，`drill_screen.gd` 展示 `DrillCoachStrip`；
    5. `pixel_office_banner.gd` 在满荣誉跨档状态下正常绘制荣誉墙且点击可打开荣誉陈列卡。
- **实机截图采集（`SMA_VERIFY=v26`）**：
  - 覆盖 12 组分辨率/语言/主题，输出：`opening_gap_0930_v26`、`opening_gap_closed_v26`、`ceremony_promotion_v26`、`ceremony_fund_v26`、`title_modifiers_v26`、`flash_coach_v26`、`drill_coach_v26`、`floor_trophy_wall_v26`。
  - 逐批目视核查截图，确认浅色/深色主题按钮与文字对比度清晰、桌面顶栏单行、手机端首屏按钮可达、零缺字零错字。

#### 5.3 版本与文档更新
- `project.godot`：`config/version="v2.6.0"`
- `export_presets.cfg`：`2.6.0.0` / `2.6.0`
- `CHANGELOG.md`、`README.md`、`README.en.md`：补齐 `v2.6.0` 中英双语说明。

---

## 三、最终交付验收清单（全部通过方可结束）

- [ ] Godot 4.7.2 无头单元测试全绿：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
- [ ] Godot 4.7.2 无头集成测试全绿（含 V26 全部 12 组分辨率/语言/主题校验）：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
- [ ] 45 日自动通关全绿且 `standard` 基线零漂移（Day 46，最终权益 `$105,803.16`，11/11 检查点一致）：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
- [ ] 12 组实机截图全部核查通过，确认深浅双主题对比度清晰、零裁切、零重叠、零缺字
- [ ] `locales/zh_CN.json` 与 `locales/en.json` 100% 键 parity，零缺字、零禁用符号
- [ ] `core/` 零 UI 依赖，`SAVE_VERSION = 1` 旧档兼容通过，`git diff --check` 通过
- [ ] **Git 边界**：如由外部协作者执行，改动保留在本地工作区，不擅自 `stage` / `commit` / `push`（由最终验收后统一提交）。
