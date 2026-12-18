# 《远望交易室 / Farview Trading Floor》v2.5.0 研发执行计划
## 主题：主线高潮演出、主角美术统一、Boss 战舞台化与标题页重构（Climax Staging, Art Cohesion & Title Overhaul）

> **基线版本**：`v2.4.0`（commit `37895c5`，`SAVE_VERSION = 1`，单元测试 106,413 项通过，集成测试与 45 日自动通关零漂移）
> **目标版本**：`v2.5.0`
> **核心原则**：100% 聚焦游戏本体视听演出与玩法沉浸感；`core/` 保持零 UI 依赖；`SAVE_VERSION = 1` 全向后兼容；`standard` 基线 45 日自动通关零漂移（Day 46 终值 `$105,803.16`）；`locales/zh_CN.json` 与 `locales/en.json` 保持 100% 键 parity 且所有可见中文 100% 覆盖内置 Fusion Pixel 字体字形。

---

## 零、问题诊断与设计目标（均基于 `v2.4.0` 实测代码与资源）

1. **主角像素立绘风格割裂 + 眨眼取色 Bug（最显眼视觉瑕疵）**
   - 7 位同事像素立绘（`assets/portraits/pixel/{lin_lan,gu_yan,chen_xi,su_he,lao_chen,zhou_heng,wang}.png`）均为 `192×256` RGBA（96×128 逻辑像素 × 2 倍硬邻近放大）且统一配有 PC-98 水平扫描线抖动深灰蓝底纹。
   - 唯独主角陆远 `assets/portraits/pixel/protagonist.png` 为 `96×128` RGB（一半分辨率）、平涂纯深蓝底、半平滑线条。在 `v2.4.0` 补齐双人对话后，主角与同事同框切换时画风脱节非常明显。
   - **真实 Bug**：`ui/components/portrait_animator.gd` 在 `configure()` 中按 `pt.x * 2, pt.y * 2` 采样肤色以绘制闭眼眼睑；`protagonist.png` 仅 `96×128`，`RIGS["protagonist"]["skin_pt"] = Vector2i(47, 38)` 乘以 2 后落在 `(94, 76)` 的深蓝背景边缘，导致**陆远每次眨眼眼皮闪烁深海军蓝色**。
2. **45 天主线内部 4 场核心转折缺少高潮 CG**
   - 开场（4 张）、黑五（1 张）、结局（6 张）、角色支线（7 张）均有像素 CG，但主线 1–4 章最具情绪冲击的 4 场转折（一章王先生签专户、二章顾言爆仓停手、三章陆远翻出父亲旧强平单真相、四章毕业委员会听证）全部无 CG 演出。
3. **「黑色星期五」Boss 战与核心事件玩法呈现过于表单化**
   - `ui/screens/black_friday_screen.gd` 目前 0 张 CG、0 位角色立绘反应、0 个警报/情绪特效、0 专属危机音效节奏，作为全篇 45 天最高潮的流动性危机 Boss 战，观感仍像文字单选问卷。
   - 底层已完整实现的「同学 1v1 实盘对决（`core/duels.gd`）」「IPO 路演配售（`core/ipo_desk.gd`）」「停牌竞价与财报 Q&A（`core/micro_events.gd`）」「基金董事会事件（`core/fund_events.gd`）」也缺乏角色站台对峙、VS 血条/领先条与胜负盖章仪式感。
4. **标题页把主菜单与建档配置硬塞在同一张表单**
   - `ui/main.gd` 的 `_build_start_overlay()` 将标题、改名框、3 出身、4 存档槽、6 时代下拉框、二周目徽章、开始/继续按钮全部堆叠在单个 `StartCard` 里，左侧固定为静态林岚立绘，第一眼观感偏向工具软件配置页而非 PC-98 × 开罗商业模拟 RPG。
5. **听觉情绪还缺「标题晨光」与「同学对决」两段专属场景曲**
   - `app/audio.gd` 已有 6 首像素 BGM，但标题页与日常 calm 共曲、1v1 对决与普通盘中同曲，且黑五危机/对决敲钟缺少高辨识度音效。

---

## 一、工作包总览

| 工作包 | 核心交付 | 关键涉及文件 |
|---|---|---|
| **V25-1** | 重绘陆远 `192×256` PC-98 像素立绘、修复眨眼取色 Bug、升级 8 人表情与光影层 | `assets/portraits/pixel/protagonist.png`, `assets/portraits/protagonist.png`, `ui/components/portrait_animator.gd` |
| **V25-2** | 制作 4 张主线高潮 `320×180` 像素 CG、接入 4 段主线高潮剧情与跨档「主线名场面」画册 | `assets/cg/main_*.png`, `data/stories/{ch1_wang_enters,rival_margin_call,ch3_protagonist_past,graduation,graduation_unfunded,ch4_aftermath_verdict}.json`, `core/protagonist.gd`, `core/endgame.gd`, `app/game.gd`, `ui/components/dialogue_panel.gd`, `ui/screens/story_screen.gd` |
| **V25-3** | 「黑色星期五」升级为 Boss 级舞台演出；1v1 对决 VS 舞台与 IPO/停牌/财报 Q&A/董事会事件角色立绘化 | `ui/screens/black_friday_screen.gd`, `ui/screens/challenges_screen.gd`, `ui/screens/dashboard_screen.gd`, `ui/kit.gd`, `ui/components/pixel_fx.gd` |
| **V25-4** | 重构大气像素标题主屏 + 两步式「身份/时代档案卡」新建生涯流程 + 2 首新 BGM & 3 枚新音效 | `ui/main.gd`, `ui/components/pixel_art.gd`（或 start backdrop 所在组件）, `app/audio.gd`, `locales/zh_CN.json`, `locales/en.json` |
| **V25-5** | 新增 `v2.5.0` 自动化质量门禁测试、多分辨率实机截图验收、升级版本号与双语文档 | `tests/test_climax_staging_and_art_v25.gd`, `tests/run_tests.gd`, `tests/integration.gd`, `tests/screenshot.gd`, `project.godot`, `export_presets.cfg`, `CHANGELOG.md`, `README.md`, `README.en.md` |

---

## 二、工作包详细规格

### WP V25-1：主角像素立绘重构与 8 人立绘微动画升级

#### 1.1 美术资产规格
- **`assets/portraits/pixel/protagonist.png`**（覆盖替换）
  - **尺寸与格式**：严格 `192×256` 8-bit RGBA PNG（以 `96×128` 逻辑像素绘制，最近邻整数 2× 输出，与 `lin_lan.png`、`gu_yan.png` 等 7 张 NPC 像素立绘 100% 同规同格）。
  - **风格对齐**：严格对齐 `assets/portraits/pixel/lin_lan.png` 与 `gu_yan.png` 的 16-bit PC-98 视觉语言：
    - 背景：水平双像素交错扫描线抖动底纹（深青灰 / 深藏青色阶，绝不使用纯平涂蓝底）。
    - 线条与配色：1 逻辑像素深墨轮廓（`#090d16` / `#101726`），3–4 阶硬边皮肤明暗与轻微有序抖动（Bayer dither），避免任何抗锯齿模糊边。
    - 造型延续：年轻短碎黑发、诚恳沉静的深褐眼眸、藏青西装、浅白衬衫、青绿领带、左胸挂着 04 号远望工牌挂绳（保持与开场 CG、桌面小人、立绘设定一致）。
- **`assets/portraits/protagonist.png`**（覆盖替换，供非像素模式使用）
  - 尺寸对齐至 `480×640`（与 `assets/portraits/*.jpg` 一致的比例与清晰度），风格与像素版陆远保持同一人设。
- **零临时文件门禁**：生图/修图中间产物严禁留在工作区，提交前必须清空。

#### 1.2 修复 `ui/components/portrait_animator.gd` 眨眼取色与表情升级
- **重新标定 `RIGS["protagonist"]`**：直接测量新 `192×256` `protagonist.png` 的 `96×128` 逻辑像素坐标（`left_eye`、`right_eye`、`skin_pt`、`mouth`），确保 `img.get_pixel(pt.x * 2, pt.y * 2)` 命中面部真实暖肤色像素（而非头发、眼白或背景），彻底修复陆远眨眼发蓝 Bug。
- **统一采样保护**：在 `configure()` 中改按图像实际尺寸比例换算采样点（`roundi(float(pt.x) * img.get_width() / 96.0)`），防止未来任何尺寸差异再次误采背景。
- **升级情绪表现层（全部遵守 `reducedMotion`）**：
  - 保留原有 4 种核心 mood：`calm`、`focus`、`praise`、`crisis`，并新增 `shock`（惊愕/剧变，用于爆仓、黑五 09:30 缺口、父亲旧账单揭示）与 `smirk`（挑衅/自信，用于顾言领涨、1v1 对决宣言）。
  - `resolve_mood(story_id, body_text)` 扩展识别关键词与剧情 ID：
    - `rival_margin_call` / `ch3_protagonist_past` 关键句可触发 `shock` 或 `crisis`（注意：现有单测 `tests/test_theme.gd:191` 断言 `resolve_mood("black_friday", "Calm text") == "crisis"`，**必须保持完全通过**）。
  - `_draw()` 在 `crisis` / `shock` 下渲染紧凑的像素眉影、冷汗滴或右侧红警边光晕；`praise` 下渲染柔和金星高光；`smirk` 下渲染锐利上扬嘴角微像素与金琥珀角标。所有覆盖层严格局限在立绘框内，不遮挡双眼中心。

---

### WP V25-2：4 张主线高潮像素 CG 与跨档「主线名场面」画册

#### 2.1 四张主线高潮 CG 美术规格（全部 `320×180` RGB8 PNG，单张 ≤ 55 KiB）
严格保持与现有 `assets/cg/char_*.png`、`exam_desk.png`、`storm_crash.png` 一致的 PC-98 16-bit 像素绘画质感、调色盘克制感与清晰构图（画面下半部预留适度暗部缓冲，确保与对话框上下排布协调）：

1. **`assets/cg/main_wang_mandate.png`** — 一章《五万的托付》
   - 场景：远望交易室 04 号工位旁，午后窗光斜洒；王先生推过一份暖米色《专户委托书》与黄铜签字笔，桌角一杯热茶升起微烟，背后 04 号双屏跳动温和绿字。
   - 接入剧情：`data/stories/ch1_wang_enters.json` 签约高潮节点（及 `wang_letter.json` 呼应节点），`cgEffects: {"steam": true}`。
2. **`assets/cg/main_gu_margin_call.png`** — 二章《强平的红光》
   - 场景：深夜 02 号工位，三块显示器同时爆出刺眼赤红强平告警框，顾言扯松领带僵坐在椅前、双手离开键盘，窗外雨丝划过霓虹港湾夜景。
   - 接入剧情：`data/stories/rival_margin_call.json` 爆仓高潮节点，`cgEffects: {"rain": true}`。
3. **`assets/cg/main_old_ledger.png`** — 三章《2015 年的旧回单》
   - 场景：闭市后空荡的交易室，一盏暖琥珀色台灯照亮桌面；陆远双手按着一张发黄折痕的 2015 年强平交割单，旁边摊开着写满风控纪律的远望笔记本。
   - 接入剧情：`data/stories/ch3_protagonist_past.json` 真相揭示核心节点，`cgEffects: {"dust": true}`。
4. **`assets/cg/main_graduation_hearing.png`** — 四章《结业评议厅》
   - 场景：清晨阳光穿透远望玻璃会议室百叶窗，长桌尽头林岚、苏禾、周衡、王先生并肩注视桌中央合上的陆远风险归档册，光束穿过空气浮尘。
   - 接入剧情：`data/stories/ch4_aftermath_verdict.json` 与 `data/stories/graduation.json` / `graduation_unfunded.json` 宣判高潮节点，`cgEffects: {"dust": true}`。

#### 2.2 剧情呈现优化（`ui/components/dialogue_panel.gd`）
- 当前 `_show_plate()` 展示 CG 时会隐藏 `_portrait_frame`，若同一场高潮 CG 连续多句由不同角色接力对话，玩家仅靠文字名牌辨认说话人。
- **优化**：当 CG 展示且节点存在有效 `character`（如 `protagonist` / `gu_yan` / `lin_lan`）时，在名牌左侧嵌入一枚紧凑的 `28×28`（桌面）/ `22×22`（手机）像素头像徽章（或仅保留清晰名牌 + 角色主题色边线），确保 CG 面积不缩水且 390×720 手机端零溢出。
- 为 `_draw_cg_frame()` 补齐 `dust` 暖光浮尘粒子（现有默认金点已很接近，可显式按 `dust` / `rain` / `steam` 精细化渲染，保持 `reducedMotion` 静态无动画）。

#### 2.3 跨档解锁与画册集成（`SAVE_VERSION = 1` 向后兼容）
- **`core/protagonist.gd`**：新增常量 `MAIN_CGS`：
  ```gdscript
  const MAIN_CGS := [
      {"id": "main_wang_mandate", "storyId": "ch1_wang_enters", "chapter": 1},
      {"id": "main_gu_margin_call", "storyId": "rival_margin_call", "chapter": 2},
      {"id": "main_old_ledger", "storyId": "ch3_protagonist_past", "chapter": 3},
      {"id": "main_graduation_hearing", "storyId": "ch4_aftermath_verdict", "chapter": 4},
  ]
  static func main_cg(id: String) -> String:
      return "res://assets/cg/%s.png" % id
  ```
- **`core/endgame.gd`**：
  - `create_legacy()` / `normalize_legacy()` 新增可选数组字段 `"unlockedMainCgs": []`（旧存档无该字段时自动补空数组，且若传入 `seen` 故事表或 `runs` 中已达对应章/已看过对应 `storyId`，自动追溯补发解锁，保持与 `unlockedCharacterCgs` 一致的迁移体验）。
  - `is_valid` / `save_codec` 不破坏任何已有 `SAVE_VERSION = 1` 旧档测试。
- **`app/game.gd`**：当播放包含 `MAIN_CGS` 中任一 `storyId`（含 `graduation` / `graduation_unfunded` 映射到 `main_graduation_hearing`）且走到含该 `cg` 的节点或完成该剧情时，自动将对应 `id` 记入 `legacy["unlockedMainCgs"]` 并持久化跨档画册。
- **`ui/screens/story_screen.gd`**：
  - 在「画廊 Gallery」页签下（8 部影片 `_gallery` 与 7 张角色支线画册 `_album` 之间）新增 **`MainChronicleAlbum`**（`主线名场面  X / 4` / `Main Chronicle Stills  X / 4`），每张卡片展示 `112×63` 像素缩略图、章节标签、未解锁提示，已解锁支持点击大图鉴赏弹窗（复刻角色 CG 鉴赏弹窗体验）+ 一键重播对应主线剧情。

---

### WP V25-3：黑色星期五 Boss 战舞台化 + 高潮事件角色对峙升级

#### 3.1 `ui/screens/black_friday_screen.gd` 全面升级为 Boss 战舞台
> **硬约束**：严禁修改 `core/black_friday.gd` 的整数分账与状态机规则；保留全部已有节点名（`BfChoice_*`、`BfReflectionInput`、`BfReviewSubmit`）与 `_check_black_friday` 集成测试路径 100% 通过。

1. **顶部危机剧场幕布（`BfCrisisStage`）**：
   - 在页面顶部嵌入 `16:9` 像素舞台面板，载入 `assets/cg/storm_crash.png`（`TEXTURE_FILTER_NEAREST`），桌面高度适中（如 `160–188px`，确保一屏内无需过多滚动即可看到核心操作与决策按钮），手机端紧凑（`118px`）。
   - 舞台叠层实时渲染：
     - **阶段态势标牌**：`09:20 盘前紧急简报` → `09:30 开盘断崖` → `11:00 赎回挤兑高峰` → `15:00 收盘清点`（高亮警示色阶：金 → 橙 → 炽红 → 翡翠/琥珀结算）。
     - **流动性压力红条（Liquidity Pressure Gauge）**：根据当前阶段快照中的基金回撤与赎回比例实时拉升，危急区间配静态高亮边（非 `reducedMotion` 时微脉冲）。
2. **交易室实时人物反应栏（`BfCastStrip`）**：
   - 使用真实 `assets/portraits/pixel/*.png` + `SmaPortraitAnimator`（紧凑 `48×64` 像素框），按阶段动态切换主发言角色与台词气泡：
     - `BRIEFING`：**林岚**（`focus`）—— 盘前坐镇交代流动性底线；
     - `OPEN_0930` / `AFTER_0930`：**苏禾**（`crisis`）+ **顾言**（`shock`）—— 实时通报卖盘深度塌陷与同业踩踏；
     - `CRUNCH_1100` / `AFTER_1100`：**王先生**（`crisis` / `calm`，严格依据 `state.clientTrust == "high"` vs `"low"` 展示截然不同的来电台词：信任高时稳住赎回，信任低时情绪急迫催单）；
     - `CLOSED` / `REVIEWED`：**林岚**（按结果触发 `praise` / `crisis`）+ 醒目像素结算印章（稳住净值 / 惊险过关 / 惨痛教训）。
3. **危机听觉与特效反馈**：
   - 进入 `black_friday` 屏幕时 `SmaAudio.resolve_mood` 保持锁定 `pixel_crisis`。
   - 推进到 `OPEN_0930`、`CRUNCH_1100` 时播放新音效 `crisis_klaxon` 并调用 `SmaPixelFx.spawn_risk_pulse()`；完成 `CLOSED` 结算提交复盘时播放 `stamp_slam` 并触发结果弹窗浮字。

#### 3.2 同学 1v1 实盘对决「VS 擂台化」（`ui/screens/challenges_screen.gd` & `ui/screens/dashboard_screen.gd`）
- 在对决发起与进行中卡片顶部加入 **VS 双人像素对峙头（`DuelVsHeader`）**：
  - 左：`protagonist.png`（陆远 + 当前收益 %），中间金色像素 `VS` 徽章，右：对手像素立绘（`gu_yan.png` / `chen_xi.png` / `lao_chen.png` + 对手当前收益 %），底部一条双色实时拉锯进度条直观显示谁领先。
  - 配一条随领先/落后动态变化的对手垃圾话/敬意台词（中英双语），开始对决播放 `duel_gong`，获胜播放 `stamp_slam` / `achievement`。
- Dashboard 上的 `_render_duel_strip()` 同步显示紧凑的对手头像 + 实时差值条 + 一键直达对决擂台按钮。

#### 3.3 交易大厅高危事件卡片角色化（`ui/kit.gd`）
- 为 `build_ipo_desk_card`、`build_halt_auction_card`、`build_earnings_qa_card`、`build_fund_event_card`、`build_market_event_card` 增加轻量角色锚点头栏（`40×53` 像素头像 + 角色身份标签 + 事件紧迫度色条）：
  - IPO 路演配售 → **周衡**（宏观/承销视角）
  - 停牌集合竞价 → **苏禾**（风控/流动性视角）
  - 财报电话会 Q&A → **陈曦**（因子/预期差视角）
  - 基金董事会危机 → **林岚 / 王先生**（按事件类型映射）
  - 重大市场事件（FOMC / 独角兽 IPO / 财报夜）→ 对应同事出面简报
- 全部采用 `SmaKit.adaptive_stack` / 紧凑横排，严格验证 `390×720` 手机端不挤出视口、不遮挡决策按钮。

---

### WP V25-4：标题主屏与两步式建档重构 + 2 首新 BGM & 3 枚新音效

#### 4.1 标题页双阶段视觉重构（`ui/main.gd`）
> **架构与兼容关键**：打破单个拥挤表单，但**完整保留自动化与测试友好的显式节点名和快捷入口**，桌面 `1440×900`、`1280×720` 一屏不滚动，手机 `390×720` 优雅纵向滚动且主按钮首屏可见。

- **背景升级（`SmaPixelStartBackdrop`）**：
  - 保留并强化 PC-98 黎明港湾交易所天际线像素背景，增加慢速呼吸的写字楼暖灯、底部远望行情跑马灯光带（`reducedMotion` 时静止清晰），避免任何杂乱干扰文字可读性。
- **阶段一：标题主屏（`StartTitleView`，首次打开游戏默认呈现）**
  - **视觉主焦点**：左侧展示全新 `192×256` 陆远像素立绘框（可配微妙的「远望 04 号工位」铭牌），右侧展示大号像素主标题《远望交易室 / Farview Trading Floor》、副标题与时代氛围标语。
  - **精简主菜单按钮（清晰分层）**：
    1. `▶ 继续当前生涯`（`StartContinueCareer`）：若当前槽有档，直接在其下方用金青小卡展示 **槽位号 · 陆远 · 第 X 天 · 时代名 · 当前净值**；无档则禁用并提示新建。
    2. `★ 开启新生涯`（`StartOpenSetup`）：点击平滑切换到阶段二「档案建卡页」（播放 `card_flip` 音效）。
    3. 紧凑 **4 存档槽切换条**（带实心/空心点，切换时实时刷新上方「继续当前生涯」摘要）。
    4. 二周目传承徽章（`StartLegacyBadge`，仅当有跨档记录时显示）+ 一键语言（中/EN）与主题（深/浅）微按钮。
- **阶段二：生涯建档页（`StartSetupView`）**
  - 顶部带 `← 返回标题` 按钮（`StartBackToTitle`），主体采用桌面双栏 / 手机单栏布局：
    - **左栏「交易员档案」**：陆远像素立绘预览 + 姓名输入（`StartPlayerName`）+ **3 张出身身份卡**（`StartOriginPicker`，选中态金框高亮）+ 出身特性数值条（`OriginTrait`）与背景简介。
    - **右栏「市场时代档案」**：**6 种时代切换器**（保留 `CareerPresetToggle` / `StartPreset` 兼容能力，同时提供清晰的时代卡片预览：起始资金、时代规则 `RunRules`、已获时代勋章 `★` 标记）。
    - **底部主 CTA**：`▶ 推开交易室大门`（`StartNewCareer`）—— 保持与原有 `StartNewCareer` 同名！
- **兼容说明**：
  - 为确保不破坏任何已有外部调用逻辑：在 `ui/main.gd` 提供清晰方法 `open_start_setup()`，同时更新 `tests/integration.gd` 与 `tests/screenshot.gd` 验证**先看到标题主屏 → 点进入建档页 → 选出身与时代 → 开局**的完整流程。

#### 4.2 新增配乐与音效（`app/audio.gd`）
- **2 首新 16-bit PC-98 合成 BGM（加入 `SCORES`）**：
  1. `pixel_title`：温暖清澈的晨港 FM 电子钢琴 + 三角波低音，BPM 适中（`barSeconds: 2.8`），用于未开局的标题主屏与建档页。
  2. `pixel_duel`：紧张利落的 16-bit 竞速切分脉宽领奏 + 紧促底鼓（`barSeconds: 1.95`），用于处于 `challenges` 页面且存在进行中 1v1 对决/锦标赛时的热血氛围。
- **3 枚新街机像素音效（加入 `SFX_KEYS` 与 `_build_streams()`）**：
  1. `crisis_klaxon`：双音警报脉冲（用于黑五 `09:30` / `11:00` 冲击与强平风险警报）。
  2. `duel_gong`：清脆金属擂台开赛/终场钟声（用于 1v1 对决开战与结算）。
  3. `card_flip`：轻盈短促纸页/档案翻页音（用于标题页切建档页、画册翻看大图）。
- **`resolve_mood(...)` 路由更新**：
  - 保持现有 5 参数默认签名 `resolve_mood(is_pixel, started, paused, crisis, screen, duel_active := false)`，完全向后兼容所有旧调用方：
    - `not started` 且 `is_pixel` → `"pixel_title"`（非像素仍返回 `"ambient"`）。
    - `crisis` → `"pixel_crisis"`（黑五、暴跌危局优先最高）。
    - `started and screen == "challenges" and duel_active` → `"pixel_duel"`。
    - `started and screen == "quant"` → `"pixel_quant"`。
    - 其余逻辑与 v2.4 完全一致。
  - 在 `ui/main.gd` 刷新配乐时自动将 `Game.black_friday_active` 并入 `crisis`，并将 `not Game.active_rival_duel().is_empty()` 传给 `duel_active`。
  - 同步检查并更新 `tests/test_fund_events_and_audio.gd`，确保 8 首像素 BGM（含 `pixel_title`、`pixel_duel`）与全部新增 SFX 均有波形非空、可播放与路由断言。

---

### WP V25-5：自动化质量门禁、实机多分辨率截图验收与发布

#### 5.1 新增单元测试：`tests/test_climax_staging_and_art_v25.gd`（注册到 `tests/run_tests.gd`）
1. **美术与立绘硬门禁**：
   - `assets/portraits/pixel/protagonist.png` 存在、能正常加载、精确尺寸 `192×256`（与 7 位 NPC 像素立绘尺寸一致）。
   - `SmaPortraitAnimator` 对全部 8 位角色采样 `skin_pt` 均落于真实暖肤色区间（校验 `r > b + 0.08` 且亮度合理，永不再出现陆远眨眼采样到深蓝背景的回归）。
   - 全部 4 张 `assets/cg/main_*.png` 存在、精确尺寸 `320×180`、单张文件 ≤ 60 KiB。
2. **主线 CG 剧情与跨档迁移门禁**：
   - 校验 4 张主线 CG 已正确绑定到 `ch1_wang_enters`、`rival_margin_call`、`ch3_protagonist_past`、`ch4_aftermath_verdict` / `graduation` / `graduation_unfunded` 的节点 `cg` 字段，且 `SmaStoryService` 实际吐出的 `view.cg` 路径均存在。
   - 校验 `SmaEndgame.normalize_legacy` 对 `v2.4` 旧存档（不含 `unlockedMainCgs`）自动补齐并可按历史已看剧情追溯解锁，JSON 双轮序列化零漂移。
   - 校验 `SmaProtagonist.MAIN_CGS` 数量为 4 且路径全部有效。
3. **音频门禁**：
   - 校验 `pixel_title`、`pixel_duel` 在 `SmaAudio.SCORES` 中完整可合成、`crisis_klaxon` / `duel_gong` / `card_flip` 在 `SFX_KEYS` 中注册且非静音。
   - 校验 `resolve_mood` 针对未开局标题页、黑五危机、进行中对决、量化实验室、普通盘中、暂停页均返回精确 mood。
4. **双语与字形门禁**：
   - 新增键在 `locales/zh_CN.json` 与 `locales/en.json` 零差集，不含 Emoji / 非法符号，且全部新增中文文本 100% 命中 `assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf` 字形表。

#### 5.2 集成测试与多分辨率实机截图（`tests/integration.gd` & `tests/screenshot.gd`）
- **集成测试新增 `_check_v25_staging_and_title(main, failures)`**：
  - 验证标题主屏 `StartTitleView` → 点击 `StartOpenSetup` 进入 `StartSetupView` → 切换 3 出身与 6 时代 → 点击 `StartBackToTitle` 返回 → 再进入点 `StartNewCareer` 正常开局。
  - 验证 `black_friday_screen.gd` 在 `BRIEFING`、`OPEN_0930`、`CRUNCH_1100`、`CLOSED` 四阶段均正确渲染 `BfCrisisStage`（非空纹理 `storm_crash.png`）与 `BfCastStrip`（角色头像可见），且在 `1440×900`、`1280×720`、`390×720` × `zh_CN`/`en` × `dark`/`light` 全部零裁切、零重叠、零文字截断。
  - 验证 `challenges_screen.gd` 活跃对决渲染 `DuelVsHeader`（双人头像 + 领先条），`story_screen.gd` 画廊页渲染 `MainChronicleAlbum`（`4 / 4` 主线 CG 缩略图有效），4 段主线高潮对话的 `ClimaxCG` 正确加载对应 `main_*.png` 且零布局冲突。
- **实机截图采集（`SMA_VERIFY=v25`）**：
  - 覆盖 `1440×900`、`1280×720`、`390×720` × 中英文 × 深浅主题：
    - 标题主屏（`title_landing_v25`）
    - 生涯建档页（`title_setup_v25`）
    - 黑色星期五 09:30 与 11:00 Boss 舞台（`black_friday_0930_v25`、`black_friday_1100_v25`）
    - 4 张主线高潮 CG 对话实景（`dialogue_main_cg_*_v25`）
    - 画廊「主线名场面」页（`gallery_main_cgs_v25`）
    - 1v1 同学对决 VS 擂台（`duel_vs_v25`）
  - 逐批目视检查截图，确认零黑块、零画风割裂、零按钮遮挡、零字形方块、桌面顶栏保持单行、手机主操作首屏可达。

#### 5.3 版本与文档更新
- `project.godot`：`config/version="v2.5.0"`
- `export_presets.cfg`：`2.5.0.0` / `2.5.0`
- `CHANGELOG.md`、`README.md`、`README.en.md`：补齐 `v2.5.0` 中英双语说明。

---

## 三、最终交付验收清单（全部通过方可结束）

- [ ] Godot 4.7.2 无头单元测试全绿：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
- [ ] Godot 4.7.2 无头集成测试全绿（含 V25 标题、黑五舞台、对决 VS、4 主线 CG 布局校验）：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
- [ ] 45 日自动通关全绿且 `standard` 基线零漂移（Day 46，最终权益 `$105,803.16`）：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
- [ ] 12 组分辨率/语言/主题实机截图检查通过，确认零裁切、零重叠、零缺字
- [ ] `assets/portraits/pixel/protagonist.png` 为 `192×256` RGBA、与 7 位 NPC 画风统一且眨眼肤色正常；4 张 `assets/cg/main_*.png` 为 `320×180` RGB8 PNG 且单张 ≤ 55 KiB，无任何临时生图文件残留
- [ ] `locales/zh_CN.json` 与 `locales/en.json` 100% 键 parity，零缺字、零禁用符号
- [ ] `core/` 零 UI 依赖，`SAVE_VERSION = 1` 旧档兼容性测试通过，`git diff --check` 零问题
- [ ] **Git 边界**：如由外部协作者执行，改动保留在本地工作区，不擅自 `stage` / `commit` / `push`（由最终验收后统一提交）。
