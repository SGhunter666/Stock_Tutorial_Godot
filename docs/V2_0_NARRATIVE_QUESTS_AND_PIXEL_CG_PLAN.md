# 《远望交易室》v2.0 史诗叙事、主角背景、RPG 任务系统、多结局与 16-Bit 像素 CG 动画重制计划（Codex / GPT 执行版）

> **定位**：本计划 **100% 专注游戏本体质量与灵魂重塑**，严禁涉及任何发行渠道、商店页、宣发或外部流程。经过 `WP-1~6` 及 `v1.1~v1.5`，本作的模拟撮合、交互图表、多端适配与工程稳定性已达到极高水准；本版本（`v2.0.0`）聚焦解决目前最核心的游戏性短板——**补齐主角身份背景与入行初心、打造 16-bit 像素 CG 动画过场（开场 4 幕动画 + 章节标题卡 + 风暴高潮 + 多结局专属 CG）、重写贯穿四章的完整戏剧主线（彻底消除“新手说明书口吻”与黑五“情景推演”跳戏感）、立起 7 位角色群像与可玩专属支线、重构真正的 RPG 任务志系统，并彻底打通无课锁的双轨多结局与通关落幕演出**。

---

## 0. 全局工程约束与防踩坑红线（所有 WP 必须严格遵守）

1. **自动化测试门禁**：每个 WP 完成后必须运行并 100% 通过：
   - 单元测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
   - 集成测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
   - `V20-3`、`V20-5`、`V20-6` 完成后必须额外跑通自动通关冒烟：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
2. **双语 100% 键对齐与像素字形红线（极易踩坑，必读）**：
   - `locales/zh_CN.json` 与 `locales/en.json` 键集合及 `{placeholder}` 必须 **零差集**；中文界面严禁英文硬编码。
   - **严禁在 `locales/*.json` 或 `data/stories/*.json` / `data/cutscenes/*.json` 中使用任何 Emoji 或超出 BMP 的符号**（`tests/test_i18n.gd` 严格拦截 `unicode > 0xFFFF`、`0xFE0F`、`0x26A0`）。
   - **严格遵守 GB2312 简体子集字形范围**：`tests/test_i18n.gd` 会校验 `locales/*.json` 中出现的每一个汉字都存在于内置裁剪字库 `assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf` / `10px` 中（且文件大小须 `< 2.6 MB`）。撰稿时请使用常见规范简体字；如引入生僻字导致字形缺失，优先替换为常见字（或按 `tools/subset_fonts.py` 规范处理）。
3. **架构分层红线**：
   - `core/` 与 `narrative/` 下 **严禁引用任何 UI 类或节点**（`Control`、`CanvasItem`、`Texture2D`、`SmaKit`、`SmaUiTheme`、`I18n`、`res://ui/`）。所有主角状态、任务判定、角色语录选择、结局评估均放在纯逻辑模块，100% 可 headless 确定性单测。
4. **存档与旧契约 100% 向后兼容**：
   - 保持 `SAVE_VERSION = 1`。所有新增存档数据必须作为**可选嵌套字段**存放于既有顶级字典中：
     - 主角档案：`career["protagonist"]`
     - 四章任务与支线：`career["quests"]`
     - 跨档 CG 画廊与结局收藏：`legacy["unlockedCutscenes"]`
   - 必须在 `app/save_codec.gd` 与 `core/career.gd` / `core/endgame.gd` 中提供完整的 `is_valid()` 与 `normalize_state()` 兜底；加载 v1.5 及更早旧档时，必须根据已有的 `day`、`trades`、`mandate`、`fund`、`black_friday`、`narrative.seen` 自动推断当前所属章节与已完成任务，绝不报错、绝不卡死。
   - **保留全部 30 个既有 `story_id`、核心 `flag` 键名与 `Game.current_objective()` 返回结构**，避免破坏旧档回看与现有调用方。
5. **UI 层级（`z_index`）与自动化测试兼容性**：
   - 现有全局层叠顺序：`_pixel_fx (35)` < `_start_overlay (40)` < `_ff_overlay (45)` < `_dialogue (50)` < 各类弹窗 `(55–74)` < `_headline_banner (85)` < `SmaCrtScanlines (90)`。
   - 新增 **`SmaCutscenePlayer`** 固定使用 **`z_index = 88`**（位于所有界面与头条之上、CRT 扫描线之下），播放时通过 `Game.is_cutscene_active()` 暂停市场时钟与快捷键干扰。
   - **Headless / 自动化测试友好**：在 `DisplayServer.get_name() == "headless"` 下或调用 `Game.skip_cutscene()` / `Game.dismiss_cutscene()` 时，过场动画必须可立即零延迟跳过并触发完成回调，确保 `autoplay_smoke.gd` 与旧集成测试流程不受阻塞。
6. **实机视觉与分辨率门禁**：
   - 每个含 UI/CG 的 WP 均须在 `tests/screenshot.tscn` 增加对应验证入口（`v20-1` .. `v20-6`），实机渲染并**逐帧目视检查** **1440×900**、**1280×720（顶栏保持单行）**、**390×720（零横向溢出）**、**中英文** 与 **深/浅双主题**，重点检查所有像素 CG 镜头是否构图饱满、像素锐利、文字清晰无重叠。
7. **Git 约束**：按 `AGENTS.md` 执行，所有改动默认保留在本地工作区，除非 Hunter 明确要求，不要执行 `git commit` 或 `git push`。

---

## 执行总览与建议顺序

| 阶段 | 名称 | 优先级 | 核心交付物 |
| :--- | :--- | :---: | :--- |
| **V20-1** | 主角身份设定、16-Bit 像素 CG 动画剧场与 4 幕开场过场《09:30 之前》 | **P0** | `core/protagonist.gd`、`SmaPixelCgStage`（原生 `320×180` 像素画布）、`SmaCutscenePlayer`、4 幕开场动画 CG、章节标题幕间卡、主角像素立绘 |
| **V20-2** | RPG 化任务志系统（四章主线链 + 7 位角色专属可玩支线） | **P0** | `core/quests.gd`（双轨自动核验 + 旧档推断）、首页紧凑主线追踪卡、`story_screen` 升级为 5 页签「远望档案与任务志」 |
| **V20-3** | 四章主线剧本深度重写与扩容（去说明书感 + 去黑五演习跳戏感） | **P0** | 重写开篇三章 + 重写《黑色星期五》真危机 + 新增 5 章主线转折与主角/林岚双暗线揭露 + 全剧本接入 `{playerName}` 与主角独白 |
| **V20-4** | 人物群像与交易室鲜活度升级（动态反应语录 + 补齐周衡/王先生支线 + 交易室天气） | **P1** | 补齐 7 人满配支线、`SmaDeskBonds` 实盘行为动态反应台词、`pixel_office_banner` 晴雨天气/奖杯实体化/情绪气泡 |
| **V20-5** | 废除 `u32` 毕业硬锁、统一 7 大多结局、风暴/结局专属像素 CG 与通关致谢 | **P0** | 双轨终章触发、新增警示暗结局 `leverage_echo`、全员告别尾声、黑五风暴 CG + 6 套结局专属像素 CG + 16-bit 滚动致谢卡 |
| **V20-6** | 叙事配乐与过场音效、CG 纪念画廊、`v2.0.0` 版本同步与全量回归验收 | **P1** | 新增序章/终章 2 首 PC-98 芯片乐 + 7 枚过场 SFX、跨档 CG 电影画廊、`v2.0.0` 文档同步与全量测试/视觉门禁收口 |

---

## V20-1：主角身份设定、16-Bit 像素 CG 剧场与 4 幕开场动画《09:30 之前》（P0）

### 1.1 主角档案与出身背景模块（`core/protagonist.gd` + `app/game.gd` + `ui/main.gd`）
- **新增纯逻辑模块 `core/protagonist.gd`（`class_name SmaProtagonist`）**：
  - 默认姓名不再是冰冷的“见习交易员 / Trainee”，改为有温度的默认角色名：
    - `locales/zh_CN.json`：`player.defaultName` 更新为 `"陆远"`（玩家在开局卡片可留空沿用 `"陆远"`，也可自由输入自定义姓名，向后兼容既有 `settings["playerName"]`）；
    - `locales/en.json`：`player.defaultName` 更新为 `"Lu Yuan"`。
  - 提供 **3 套轻出身背景（`ORIGINS`）**，给主角清晰的起点与共鸣，同时**不破坏实盘初始资金与既有 6 套难度预设的数学平衡**：
    1. `"career_switcher"`（默认，**跨行破局者**）：曾在实业公司做项目核算，早年家里因轻信“稳赚高息理财”蒙受重创；辞职在出租屋苦考半年拿下远望准入席位。起始隐藏线索物件为“折旧的家庭对账单”，在序章与中后期拥有专属独白台词。
    2. `"finance_grad"`（**寒门优等生**）：非名校毕业、背着助学贷款靠死磕真题与模拟盘杀出千人海选；渴望靠专业和纪律改写命运，同样对普通人的积蓄格外敏感。
    3. `"broker_clerk"`（**营业部柜员**）：在券商网点做了两年后台，亲眼见过太多散户追高爆仓与被误导的眼泪；拼尽全力考进远望，只想站到真正的专业交易席上守住底线。
  - 档案状态结构（持久化在 `career["protagonist"]`）：
    ```gdscript
    {
        "originId": "career_switcher", # 3 选 1，默认 career_switcher
        "noteStage": 1,                # 暗线记忆解锁阶段：1(开场留伏笔) -> 2(第2章触动) -> 3(第3章摊牌) -> 4(第4章释怀)
        "cutscenesSeen": [],           # 本存档已看过的过场 ID 列表
    }
    ```
  - 提供 `create_state(origin_id)`、`normalize_state(raw)`、`is_valid(raw)`、`origin_def(id)`、`origin_ids()`。
- **主角像素立绘（`assets/portraits/pixel/protagonist.png` + `assets/portraits/protagonist.png`）**：
  - 生成一张与现有 7 张 `assets/portraits/pixel/*.png`（`96×128` 16-bit PC-98 像素立绘、深蓝底框、1px 清晰轮廓、4×4 Bayer 抖动）**画风完全一致**的主角半身像素肖像（干练深色西装外套、白衬衫、微暖神情、佩戴远望见习工牌，风格中性耐看）；
  - 在 `data/stories/characters.json` 注册 `"protagonist"`（颜色 `"#5eead4"`，aliases 包含 `"陆远"`, `"Lu Yuan"`, `"我"`, `"Me"`, `"Protagonist"`）；
  - 扩展 `ui/components/portrait_animator.gd` 为 `protagonist` 配置精确眼/口像素区域，使其在说话和独白时同样支持眨眼与四拍口型动画！
- **扩展 `Game.localize()` 模板变量替换（`app/game.gd:4590`）**：
  - 在现有 `{initialCash}` 替换基础上，同步支持：
    - `{playerName}` → `display_player_name()`
    - `{originTitle}` → `I18n.t("protagonist.origin.%s.title" % protagonist_origin())`
    - `{fundName}` → 有效基金名（若尚未成立则回退 `I18n.t("fund.defaultName")`）
  - 扩展 `SmaStoryService.current_view()`：当节点 `"speaker"` 含 `{playerName}` 或显式 `"character": "protagonist"` 时，正确解析为 `"protagonist"` 角色 ID 与头像（不依赖硬编码别名，玩家改任何自定义名字都能正确显示主角立绘与打字音！）。
- **开局界面升级（`ui/main.gd` `_show_start_overlay`）**：
  - 姓名输入框默认值提示改为 `陆远（可修改）` / `Lu Yuan (customizable)`；
  - 在姓名行下方新增紧凑的 **3 选 1 出身按钮条（`StartOriginPicker`）** + 1 行简短出身简介（默认展开或紧凑一行，确保 1440×900 / 1280×720 / 390×720 下开始卡片无溢出、无需费力翻找即可点击「开始新的职业生涯」）。

### 1.2 16-Bit 像素电影舞台 `SmaPixelCgStage` 与剧场播放器 `SmaCutscenePlayer`
- **为什么不用粗糙矢量图，也不用依赖外部网络生图**：
  - 打造一个真正的 **原生 `320×180`（16:9）16-bit 像素帧缓冲渲染舞台** `ui/components/pixel_cg_stage.gd`（`class_name SmaPixelCgStage extends Control`）：
    - 使用内部 `SubViewport`（固定逻辑分辨率 `320×180`，`canvas_item_default_texture_filter = TEXTURE_FILTER_NEAREST`）+ 全屏等比居中渲染，**确保每一个像素点都严格落在整数 16-bit 像素网格上**，拥有原汁原味的 PC-98 / GBA / 开罗经典像素电影观感！
    - 复用统一像素美术工具：4×4 Bayer 渐变抖动天空/室内墙面、1px 暗墨勾边、手工像素精灵矩阵（角色剪影、显示器、台灯、咖啡杯、电车、大楼玻璃反光、红色电话机、像素奖杯、绿章）、以及**动态叠加层**（实时落雨斜线、台灯光晕呼吸、热气像素粒子、显示器实时绘制红绿 K 线、滚动 LED 行情带、雷电闪白、屏幕微震 `shake`、像素推进镜头 `camera_offset / zoom`）。
    - **同时预留外挂 PNG 像素画兼容**：若剧本 `shot` 指定了 `"image": "res://assets/cg/<name>.png"` 且文件存在，则自动以 `NEAREST` 采样加载该 PNG 为底图，并在其上方继续叠加实时雨雪/光晕/行情带/粒子/镜头推拉！保证开箱即有极高质量的确定性 16-bit 像素画面，且未来随时可无缝替换手绘 Aseprite 图。
- **新增数据驱动像素过场剧场 `ui/components/cutscene_player.gd`（`class_name SmaCutscenePlayer extends Control`）**：
  - 挂载在 `ui/main.gd` 顶层，`z_index = 88`，`PRESET_FULL_RECT`，`mouse_filter = MOUSE_FILTER_STOP`。
  - 视觉布局（完美适配桌面宽屏与 390×720 竖屏）：
    - 纯黑影院底幕 + 顶部紧凑信息栏（左侧电影章标如 `PROLOGUE · 09:30 之前`，右侧 `[跳过 ESC]` 像素按钮）；
    - 中央 **16:9 像素电影视窗**（带 2px 暗金/冷蓝 PC-98 外框与微妙 2.35:1 上下黑边，在 390×720 竖屏下宽度贴合屏幕、居中展示完整 16:9 像素画面不裁切）；
    - 底部 **PC-98 剧场字幕栏**（左侧可选 64×84 像素说话人立绘窗 + 说话人名牌 + 逐字打字机双语台词 + 底部镜头指示点 `● ○ ○ ○` 与 `[继续 Space]` 按钮）；
    - 镜头切换支持 `0.35s` 像素黑屏淡入淡出（`reducedMotion` 下直接瞬切）；
    - 打字机每 2 个有效字触发 `Audio.play_talk_blip(char_id)`，镜头进入时触发指定 `sfx`（如 `cg_stamp`、`cg_train`、`cg_elevator`）与 `bgmMood`；
    - 快捷键：`Space / Enter / 左键`（打字未完先补全本句，已完推进下一句/下一镜），`Esc` 直接跳过整段过场并发出 `finished(cutscene_id, skipped)` 信号。
- **过场剧本目录与加载器**：
  - 新增 `data/cutscenes/` 目录存放纯 JSON 分镜脚本，通过 `Game.play_cutscene(cutscene_id, on_finished_tag := "")`、`Game.skip_cutscene()`、`Game.is_cutscene_active()` 统一调度；
  - 每次播完或跳过自动记录进 `career["protagonist"]["cutscenesSeen"]` 与跨档 `legacy["unlockedCutscenes"]`（供画廊重播）。

### 1.3 制作并实装 4 幕开场像素 CG 动画《09:30 之前》（`data/cutscenes/opening_prologue.json`）
- **触发时机**：点击标题页「开始新的职业生涯」调用 `Game.new_game_preset()` 时（仅正式职业模式触发；沙盒模式与每日冲刺不播；headless 下不阻塞自动化流程）：
  1. 先播 `opening_prologue`（4 幕连续像素 CG 动画，约 12 句精炼有力的台词）；
  2. 结束后自动闪现 **第一章像素标题卡**（`CHAPTER I · 入席：第一张工牌`）；
  3. 标题卡结束后无缝弹出第一章开篇对话 `opening`（林岚站在交易大厅里正式交付席位），随后进入仪表盘开始 Day 1！
- **4 幕像素分镜精确美术与剧情规格（每镜必须精雕细琢，320×180 原生像素构图）**：
  - **Shot 1 — `scene: "exam_desk"`（深夜台灯 · 半年苦考）**
    - 画面构图：深靛蓝雨夜窗外远景城市霓虹（4×4 Bayer 渐变 + 动态斜落像素雨丝 + 偶发远楼亮窗）→ 左侧堆满书本与画满红叉的金融实务/风控考卷 → 中央暖琥珀色台灯光锥照亮伏案的主角背影与摊开的笔记本 → 桌角冒出 2px 像素热气的咖啡杯 + 压在书角露出一截红印的**旧对账单**。
    - 剧情台词（2–3 句，含根据 `originId` 变化的 1 句专属背景独白）：交代主角并非天之骄子，在出租屋里对着几千页财报、K 线与风控题库死磕了整整半年，只为挤进全城录取率不足百分之一的「远望交易室」公开席位；离家前把那张折得发白的旧对账单夹进笔记本，暂不点破原因，只留一句“这一次，我一定要站到牌桌里面看清楚”。
  - **Shot 2 — `scene: "exam_passed"`（凌晨放榜 · 考核通过）**
    - 画面构图：暗室中发亮的复古 CRT 显示器特写，屏幕内像素排布《远望交易室 · 资格准入终试》准考证与姓名 `{playerName}`，底部绿色像素进度条从 60% 推至 100%，随后一声清脆厚重的 `cg_stamp`，带白色高光的像素印章 **「PASSED · 准予入席」** 略微倾斜砸落屏幕上，迸出金色像素星火并触发轻微屏幕震动。
    - 剧情台词（2 句）：凌晨 05:12，屏幕终于亮起绿色通过通知——“席位编号 DESK-04 · 报到时间：周一 08:45”。无数个自我怀疑的深夜，终于在这一刻有了回响。
  - **Shot 3 — `scene: "morning_commute"`（晨曦电车 · 初见远望大厦）**
    - 画面构图：紫蓝渐变为金橙的破晓天空（Bayer 抖动晨曦 + 缓慢漂移的像素云）→ 中景金融区摩天楼群缓缓视差移动，最中央高耸的玻璃幕墙大楼顶部亮着像素灯牌 `FARVIEW` → 前景高架桥上，一列暖色车窗的 16-bit 像素通勤电车从左向右匀速驶过（车窗光斑流动 + 轻柔 `cg_train` 轨道韵律声）。
    - 剧情台词（2 句）：早班电车穿过清晨的金融区。车窗映出主角略显青涩却坚定的脸——从今天起，告别过去的生活，走进真正的资本市场。
  - **Shot 4 — `scene: "floor_entrance"`（推门入席 · 交易大厅全景）**
    - 画面构图：前景两扇冷钢色电梯门从中央向两侧滑开（`cg_elevator`）→ 豁然露出宏伟明亮的 16-bit 远望全景交易大厅：顶部红绿实时滚动 LED 股票行情带（`NVDO +2.4%`、`APLA -0.6%`、`MKT +0.4%`）、三排多联显示器发着蓝绿荧光、落地窗外晴空金融城；大厅前景站立林岚、顾言、苏禾像素剪影，随后林岚立绘浮现在字幕框左侧。
    - 剧情台词（2 句）：键盘声、电话铃声、跳动的报价声同时涌来。林岚转过身递来第一张工牌：“欢迎来到远望交易室，{playerName}。离 09:30 开盘还有十五分钟——你的新人生，现在开始。”
- **章节标题幕间卡场景（`scene: "chapter_card"`）**：
  - 统一驱动 4 章与终章的开章全屏像素电影标题卡（根据章节参数切换不同主色调与专属背景剪影：第 1 章破晓青金 + 交易工牌、第 2 章暖木琥珀 + 存折与茶杯、第 3 章深蓝金辉 + 远望徽章大楼、第 4 章暗红雷云 + 骤跌红盘、终章晨光灿金 + 远望之海），显示章节编号、中英双语主副标题，配短促主题和弦。

### V20-1 验收标准
- 新增单测 `tests/test_protagonist_and_cutscenes.gd`：
  - 验证 `SmaProtagonist` 3 套出身定义、归一化、坏数据兜底与存档往返；
  - 验证 `data/cutscenes/opening_prologue.json` 结构完整、全部双语字段非空、所有引用 `scene` 均在 `SmaPixelCgStage.SUPPORTED_SCENES` 中登记；
  - 验证 `Game.localize()` 正确替换 `{playerName}`、`{originTitle}`、`{fundName}`；
  - 验证 `assets/portraits/pixel/protagonist.png` 存在且 `data/stories/characters.json` 正确解析 `protagonist`。
- `tests/integration.gd` 新增 `_check_v20_cutscene_flow`：验证新开局正确拉起 `SmaCutscenePlayer`、点击推进/跳过后正常进入 `opening` 对话、在 1440×900 / 1280×720 / 390×720 下零越界，且 `autoplay_smoke.tscn` 零阻塞通过。
- `tests/screenshot.tscn` 新增 `v20-1` 模式，输出开局出身选择卡 + 开场 4 幕每一镜（`exam_desk`、`exam_passed`、`morning_commute`、`floor_entrance`）+ 第一章标题卡的高清截图（桌面 1440×900 & 手机 390×720）并目视核验构图精美度。

---

## V20-2：RPG 化任务志系统——四章主线链 + 7 位角色可玩支线（P0）

### 2.1 纯逻辑任务引擎 `core/quests.gd`（`class_name SmaQuests`）
- **核心设计原则**：彻底告别“干巴巴的单句导航提示”，建立一套**完全与真实游戏行为联动、双轨制（实盘或学院皆可推进）、随时可追踪进度、完成即发奖并推进剧情**的 RPG 任务系统。
- **数据结构（持久化于 `career["quests"]`，`SAVE_VERSION = 1` 兼容）**：
  ```gdscript
  {
      "currentChapter": 1,               # 1..4，5 代表已入终章/通关自由模式
      "announcedChapters": [1],          # 已播放过开章像素标题卡的章节号
      "claimedMainSteps": [],            # 已领奖的主线步骤 ID（幂等防重）
      "sideQuests": {                    # key = side_quest_id
          "lao_chen_limit": {"status": "available", "progress": 0, "target": 1, "completedDay": -1},
          ...
      },
      "endingReadiness": {},             # 缓存最近一次计算的多结局倾向快照（纯展示用）
  }
  ```
- **四章主线任务链（`MAIN_CHAPTERS`）**——每章由 3 个清晰可验证的里程碑组成，每完成 1 步发放轻量经营钱包/XP 激励与 Toast，每章 3 步达成即自动解锁章末转折剧情并推进至下一章（播下一章标题卡）：
  - **第 1 章《入席：第一张工牌》**（`ch1`）：
    1. `ch1_first_fill`：完成首笔模拟成交并保存交易计划或复盘（条件：`tradeCount >= 1` 且 `not intro["receipt"].is_empty()` 或 `day >= 1`）；
    2. `ch1_apla_preview`：经历 Day 03 APLA 业绩预告并撑过跳空开盘（条件：`day >= SmaEarnings.OPENING_PREVIEW_DAY`）；
    3. `ch1_desk_standing`：站稳交易席位——累计 3 笔成交 **或** 通过任意 1 门执照/课程考核（条件：`tradeCount >= 3 or unitsDone >= 4 or licensesCount >= 1`）。
    - *章末收束*：解锁第 2 章（并配合 Day 05 触发 `ch1_wang_enters`）。
  - **第 2 章《筹码：别人的钱》**（`ch2`）：
    1. `ch2_sign_wang`：签下退休教师王先生的 \$50,000 专户委托（条件：`mandateActive or mandatesDone >= 1 or fundActive`）；
    2. `ch2_deliver_mandate`：守住回撤红线并成功交付首份客户委托（条件：`mandatesDone >= 1 or fundActive`）；
    3. `ch2_build_studio`：晋升 Rank 3 并组建迷你工作室招募首位专员 **或** 达成 Rank 4 实盘资历（条件：`studioStaffCount >= 1 or careerRank >= 4 or fundActive`）。
    - *章末收束*：触发 `ch2_old_fund_rumor`（七年前旧案流言），解锁第 3 章。
  - **第 3 章《暗流：掌舵的重量》**（`ch3`）：
    1. `ch3_launch_fund`：晋升并正式创立「远望一期」基金（或走独行自营路线达成 Rank 5 + 30 个交易日 + 累计 25 笔成交）；
    2. `ch3_client_pledge`：完成客户风险披露与信任抉择（`story_seen: "client_trust"`，独行路线对应完成 1 次高阶挑战或 `day >= 35`）；
    3. `ch3_weather_shift`：见证顾言爆仓 / 经历一次宏观或市场浪潮切换并做好风控防线（条件：`story_seen: "rival_margin_call"` 或 `story_seen: "crisis_eve"` 或 `day >= 35` 且完成至少 1 笔对冲/避险/保护性期权/止损单）。
    - *章末收束*：触发 `ch3_storm_gathering`，解锁第 4 章。
  - **第 4 章《风暴：黑色星期五》**（`ch4`）：
    1. `ch4_face_storm`：直面《黑色星期五》流动性风暴（触发风暴 CG 并进入危机战役，独行无基金路线对应达成 Rank 5 + `day >= 50` 或通过 `u32`）；
    2. `ch4_survive_verdict`：完成《黑色星期五》两波危机抉择与灾后清算（`blackFridayDone == true`，或独行路线达成终局门槛）；
    3. `ch4_enter_finale`：站上远望终章答辩台，揭晓最终命运与专属结局 CG（`graduated == true`）。
- **7 位核心角色专属可玩支线（`SIDE_QUESTS`）**——每条支线都有明确解锁时机、真实玩法验收条件、剧情奖励与羁绊加成（`+22` 羁绊、`+XP`、经营钱包奖励，并直接解锁对应角色专属个人剧情）：
  1. `sq_lao_chen`（**老陈 · 《盘口的耐心》**，第 1 章第 3 日解锁）：用**限价单（Limit Order）**完成 1 笔成交（不靠盲目追市价单）。
  2. `sq_gu_yan`（**顾言 · 《五日锋芒赌约》**，第 1 章第 4 日解锁）：发起并打完 1 场与顾言或同期的实盘对决（`duels.wins + duels.losses + duels.draws >= 1`）。
  3. `sq_su_he`（**苏禾 · 《防线不是摆设》**，第 2 章解锁）：在实盘中执行 1 次真实风控动作（成功下过 OCO/止损单，或买入保护性看跌期权，或持有国债/黄金避险资产）。
  4. `sq_wang`（**王先生 · 《安心的收益》**，第 2 章解锁）：以最大回撤 `< 5%` 交付 1 份客户专户，或在基金中达成客户平均信任 `>= 85`。
  5. `sq_chen_xi`（**陈曦 · 《样本外的真相》**，第 2 章第 11 日解锁）：在量化实验室运行至少 1 次策略回测，并启用 1 台实盘量化机器人或完成 1 笔基金多空配对交易。
  6. `sq_zhou_heng`（**周衡 · 《顺风与逆风》**，第 3 章解锁）：查看宏观驾驶舱并在实盘中完成至少 1 笔跨资产配置（国债/黄金/原油/外汇/期货任意 1 笔）或持有顺周期行业仓位。
  7. `sq_lin_lan`（**林岚 · 《七年前的旧卷宗》**，第 3 章解锁，前置完成任意 2 条其他角色支线）：累计查看至少 5 家公司财务报表并在复盘手账中为至少 1 笔交易写下标签或笔记；完成后解锁林岚深度回忆对话，并点亮真结局《远望灯塔》的关键旗标 `lin_lan_truth_unlocked = true`！
- **纯函数评估与旧档迁移**：
  - `SmaQuests.evaluate(quests_state, snapshot) -> Dictionary`：输入纯数据快照，返回 `{changed, newSteps, chapterAdvancedTo, completedSideQuests, chapterSummary, endingCompass}`，完全不碰 UI；
  - `SmaQuests.ending_compass(snapshot) -> Dictionary`：计算玩家当前 4 维结局倾向（`fiduciaryTrust` 受托信誉、`alphaScale` 规模锋芒、`quantDepth` 量化深度、`discipline` 风控纪律）与最接近的结局提示，让玩家对“怎么打出不同结局”心中有数！

### 2.2 UI 升级：首页主线追踪卡 + 剧情页重构为「远望档案与任务志」
- **首页（`ui/screens/dashboard_screen.gd`）**：
  - 在 `_render_objective()` 中升级卡片视觉层级（金青双像素边框 + 醒目 `第 X 章` 像素角标 + 章节主标题 + 2~3 条紧凑勾选子步骤列表 `■ / □` + 下一步直达按钮 + `[任务志]` 快捷按钮），让玩家一打开仪表盘，1 秒内就知道“我现在在第几章、剧情走到哪、下一步干什么最推进故事”。
  - 当有角色支线刚可领奖或刚解锁时，左侧导航栏 `剧情 / Story` 亮起金色 `[★]` 角标。
- **剧情页升级（`ui/screens/story_screen.gd`）**：
  - 原先一个极长的垂直滚动页重构为清晰的 **5 个顶部像素页签**（保持移动 390px 换行不溢出、保留既有节点名兼容测试）：
    1. `quests`（默认，**任务志**）：四章主线进度树（已通关章节折叠可展开，当前章节高亮显示全部步骤与剧情梗概）+ 7 位角色专属支线卡片（含角色小头像、委托背景一句话、实时进度条、一键跳转执行按钮、达成后直接点击触发角色剧情/领奖）；
    2. `chapters`（**剧情回看**）：按**序章 / 第一章 / 第二章 / 第三章 / 第四章 / 终章 / 角色支线**分组展示全部章节（不再是一锅粥平铺列表！），未解锁显示悬念锁标，已解锁支持只读重播；
    3. `bonds`（**人物与羁绊**）：主角档案卡（含主角像素头像、出身简介、暗线笔记随章节逐步显露）+ 7 位核心角色羁绊、动态语录与关系图谱；
    4. `endings`（**结局图鉴与路线罗盘**）：整合 4 维结局倾向罗盘 + 全部 7 大结局卡片（已达成点亮彩色像素勋章与重播结局 CG 按钮，未达成给出不剧透的路线指引如“提示：路演诚实披露 + 风暴守住客户 + 严控回撤”）；
    5. `gallery`（**CG 电影画廊**）：在 V20-6 接入，支持重播全部已解锁的像素 CG 动画！

### V20-2 验收标准
- 新增单测 `tests/test_quests.gd`：验证 4 章主线逐步推进、双轨条件（纯实盘无需 `u32` 也能完整从 Ch1 推到 Ch4）、7 条角色支线进度与幂等领奖、旧存档自动推断章节与步骤、结局罗盘计算准确。
- `tests/integration.gd` 验证首页主线追踪卡渲染勾选进度、`story_screen` 5 个页签切换流畅且在 390×720 中英文零越界。
- `tests/screenshot.tscn` 新增 `v20-2` 截图验证任务志、章节分组、人物档案与结局罗盘。

---

## V20-3：四章主线剧本深度重写与扩容（彻底注入灵魂与戏剧张力）（P0）

### 3.1 叙事风格铁律（给编剧/实现者的硬标准）
1. **零“UI 操作说明书”台词**：严禁角色说出“点击左上角按钮”“回交易室看首单复盘卡片”这类破坏世界观的界面指令。角色只讲人话、讲市场、讲利害、讲情绪；具体操作引导交给下方的任务卡片。
2. **彻底清除《黑色星期五》的“模拟演习/情景推演”跳戏感**：
   - 免责声明依然完整保留在标题页与设置页，但**故事世界内部必须 100% 认真演出**——王先生托付的是真积蓄，黑色星期五是真金融海啸，顾言爆仓是真跌落谷底，林岚七年前的旧伤是真人生重量。
3. **让主角真正开口说话与思考**：每章至少 2~3 个节点由主角（`"character": "protagonist"`，speaker 为 `{playerName}` 或 `{playerName} · 内心独白`）接话、反问、犹豫或表态，让玩家强烈感到“这就是我在演主角”。
4. **双暗线贯穿四章、前后呼应**：
   - **主角暗线**（笔记本里的旧家庭对账单）：序章闪过 → 第 1 章埋下“对夸大收益本能反感” → 第 2 章见王先生存折时首次动摇 → 第 3 章向林岚摊牌往事 → 第 4 章直面与当年受害者一模一样的客户危机；
   - **林岚暗线**（七年前远望旧基金清盘）：第 1 章冷静克制藏而不露 → 第 2 章茶水间流言首次曝光 → 第 3 章深夜复盘承认“赌错杠杆” → 第 4 章揭开“主动清盘保全数百个普通家庭”的完整真相并正式交棒。

### 3.2 重写既有关键主线剧本（保留原 `id` 与核心 `flag`，中英双语高质量重写）
- **第一章重构**：
  - `data/stories/opening.json`（保留首节点林岚发言且中文含 `"远望"`、≤12 步达首选择以兼容单测）：接在 4 幕开场 CG 之后，写活新人报到的紧张感——林岚递来席位钥匙并点出后天 APLA 业绩预告是新人第一道考题；顾言端着冰美式路过，调侃“靠笔试卷考进来的书呆子先活过三天再说”；主角首次回击/表态并选定 `path`（`value` vs `momentum`）。
  - `data/stories/first_trade.json`：删掉干涩的 UI 提示，改为真实下单落地后的心跳感——成交回报亮起，老陈端着保温杯走过，说自己入行第一单手都在抖；顾言嘲笑你仓位太小，林岚只问你一句话：“如果现在行情反向跳空 5%，你的止损位在哪里？”
  - `data/stories/day_one.json`：首日收盘、交易大厅灯光暗下来一半，林岚、顾言与主角围绕“隔夜风险”第一次理念碰撞，确立 `mission_day1`。
- **第二章重构**：
  - `data/stories/rival_mania.json`、`data/stories/earnings_paradox.json`、`data/stories/tilt_intervention.json`、`data/stories/research.json`：加入 `{playerName}` 与主角独白，把市场波动和人物关系紧紧缠在一起（苏禾深夜送热咖啡不只是安慰，而是分享她刚入行时替客户算错保证金的阴影；老陈用一壶茶讲透为什么“好财报也会暴跌”）。
- **第三章重构**：
  - `data/stories/client_trust.json`：大幅加强戏剧张力——王先生掏出手写老存折问“最坏还剩多少”，顾言急着插话画 35% 年化大饼，主角想起自己笔记本里那张旧对账单，必须在“守底线拿小规模（`high`）”与“顺水推舟拿大认购（`low`）”之间亲手做决定。
  - `data/stories/rival_margin_call.json`：把顾言爆仓写成全剧极具震撼力的转折戏——平日最不可一世的天才交易员盯着屏幕强平红字沉默不语，手边咖啡洒了一桌，主角决定是落井下石、沉默离开，还是递出一张纸巾拉他一把（新增旗标 `gu_mercy`，影响终章顾言去向！）。
  - `data/stories/crisis_eve.json`、`data/stories/wang_letter.json`、`data/stories/short_mirror.json`、`data/stories/leverage_night.json`：全面接入 `{playerName}`、加深人物交锋与暴雨将至的压迫感。
- **第四章重构（核心重头戏）**：
  - `data/stories/black_friday.json`：
    - 首节点 speaker 改为 `"远望交易大厅 · 暴雨夜"` / `"Farview Trading Floor · Storm Night"`（无立绘旁白，保留 `test_narrative.gd` 零 portrait 断言），彻底删除 `【年度压力测试】` 与 `【情景推演】`！
    - 描写海外清算黑天鹅引发全市场流动性骤停、交易厅电话此起彼伏、顾言黯然交回权限卡、王先生凌晨颤抖来电（严格按 `client_trust == "high"` / `"low"` 呈现截然不同的信任托付 vs 崩溃质问！）、苏禾报出 30% 赎回缺口、林岚直视主角双眼说出七年前的秘密、主角说出自己的初心并做出 `crisis_choice`（`protect` 优先全额兑付 / `attack` 满仓抄底豪赌 / `gate` 启动流动性门槛条款缓冲）。
  - 同步更新 `locales/zh_CN.json`、`locales/en.json` 中 `bf.*` 词条与 `ui/screens/black_friday_screen.gd`，去除局内“压力测试/情景推演”违和措辞（保留复盘对照按钮用于纯玩法重演对比）。

### 3.3 新增 5 章主线承转剧本（全部注册进 `data/stories/manifest.json` 与 `triggers.json`）
1. `data/stories/ch1_wang_enters.json`（《第一章尾声 · 退休教师的存折》）：Day 5 签单前/解锁王先生专户时触发，正式引出第二章主冲突，并让主角的“旧对账单”第一次在内心独白中被触动（`noteStage -> 2`）。
2. `data/stories/ch2_old_fund_rumor.json`（《第二章转折 · 七年前的旧闻》）：完成首份委托或组建工作室后触发，深夜茶水间里听见关于林岚七年前清盘旧基金的锋利传闻，苏禾严词打断，埋下第三章的追寻悬念。
3. `data/stories/ch3_protagonist_past.json`（《第三章核心 · 笔记本里的旧账单》）：创立基金后或推进至第三章中段触发，深夜加班时林岚无意看见主角笔记本里的旧对账单，主角根据出身背景（`text_by_flag` 响应 `originId`！）向林岚敞开真实入行初心，林岚第一次说出“我当年输的不是方向，而是杠杆与傲慢”（`noteStage -> 3`）。
4. `data/stories/ch3_storm_gathering.json`（《第三章终幕 · 山雨欲来》）：第三章后期触发，周衡在白板前圈出收益率倒挂与信用利差飙升，陈曦警告所有历史因子相关性正在同时失效，窗外乌云压城，直接铺垫第四章《黑色星期五》。
5. `data/stories/ch4_aftermath_verdict.json`（《第四章终幕 · 风暴之后》）：完成可玩《黑色星期五》危机战役后自动触发，根据你在战役中选择的 `protect` / `gate` / `attack` 与真实存活净值，演出次日清晨的交易厅残局与王先生/苏禾/林岚的即时反应（`noteStage -> 4`），紧接着引导进入终章答辩与多结局！

### V20-3 验收标准
- 更新 `tests/test_narrative.gd` 断言（同步最新 `stories.size()`、`triggers.size()`、`characters.size()`），并新增覆盖：
  - 全部 5 章新主线剧本可正常加载、无死链节点、中英文本非空；
  - `black_friday.json` 不再包含 `"压力测试"` / `"情景推演"` / `"STRESS TEST"` / `"Scenario call"` 等跳戏字样；
  - 主角独白节点正确解析为 `character == "protagonist"` 且 `{playerName}` 模板替换生效。
- `tests/test_i18n.gd` 全绿（含字形覆盖与零非法字符）。

---

## V20-4：人物群像立体化、7 人满配支线与像素交易室情绪联动（P1）

### 4.1 补齐最后 2 条核心角色专属支线剧情（凑齐 7 人满配）
现有 5 条角色支线（`gu_comeback`、`chen_factor_lab`、`lao_chen_crash_tea`、`su_he_stress_test`、`lin_lan_partner_talk`）全部接入 V20-2 支线任务完成触发，并新增：
1. `data/stories/zhou_heng_cycle_notes.json`（**周衡 · 《灰犀牛的手稿》**）：完成周衡支线 `sq_zhou_heng` 后解锁——周衡带你翻看他收藏了三十年的手绘利率与通胀周期笔记，讲述 1987、1997、2008 每次繁荣顶部的相似狂热，让你做出周期观选择（`zhou_lesson` 旗标）并赠予宏观研判洞见。
2. `data/stories/wang_tea_and_ledger.json`（**王先生 · 《一罐桂花茶》**）：完成王先生支线 `sq_wang` 后解锁——王先生带着老伴亲手炒的桂花茶来到交易室，回忆起教书四十年的学生们，轻声说“你和那些只催我买高收益产品的人不一样”，彻底温暖并治愈主角的旧伤！
- 同步将 `zhou_heng` 与 `wang` 纳入 `SmaDeskBonds.CHARACTERS`（由 5 人扩展至完整 **7 位核心角色羁绊系统**，完全兼容旧存档 `normalize_state()` 补齐新角色初始 `0` 好感！）。

### 4.2 角色“看得到你的操作”——实盘动态反应语录（`core/desk_bonds.gd`）
- 新增纯函数 `static func contextual_quote(char_id: String, ctx: Dictionary, talk_count: int) -> String`：
  - `ctx` 包含：`pathFlag`、`hasTechOverweight`、`shortWins`、`liveBots`、`drawdownPct`、`avgTrust`、`fundActive`、`guMarginCalled`、`mindsetState`、`chapter`。
  - 每位角色除 3 条基础日常语录外，新增 **3~4 条条件触发的动态语录**（双语写入 `locales/*.json`），例如：
    - `lao_chen`：当 `pathFlag == "value"` 且你却重仓高 P/E 成长股时调侃你“嘴上说做价值，手比顾言还诚实”；当你用限价单耐心低吸时点头称赞；
    - `gu_yan`：当 `guMarginCalled == true` 前后态度发生鲜明反差（前期嘴硬挑衅，爆仓后变得沉静真诚、甚至向你请教仓位控制）；
    - `su_he`：当账户回撤 `< 3%` 且 `mindsetState == "focused"` 时难得露出一丝肯定；当回撤偏大或处于 `tilted` 时立刻严厉提醒你停手喝水；
    - `chen_xi`：当你部署了实盘量化机器人时点评你的策略纪律与样本外稳健度；
    - `lin_lan`：随当前章节 `1 -> 4` 递进给出贴合当前剧情阶段的导师寄语。

### 4.3 像素交易室“活起来”（`ui/components/pixel_office_banner.gd`）
- **窗外实时市场天气系统**（纯像素 `_draw()`，遵循 `reducedMotion`）：
  - 当大盘当日跌幅 `<= -2.0%`、或处于熊市赎回潮、或处于第 4 章风暴期间：窗外天空转铅灰、出现斜向 16-bit 像素雨丝与偶发远空微闪，办公室角落提示灯微亮；
  - 当账户创历史新高（`equity > peak` 且当日大涨）或刚拿赛季奖杯：窗外呈晴朗金辉，漂浮细小金色像素光尘。
- **荣誉架奖杯实体化**：左侧书架/荣誉柜根据 `SmaEndgame.total_fund_trophies(game.fund)` 与已解锁结局数，逐枚点亮真实可辨认的 16-bit 金/银像素奖杯（不再永远画固定静态图）。
- **角色动态情绪角标**：当有角色支线可领奖、或某同事对你刚成交的订单有动态反应时，像素小人头顶跳动金色 `[!]` 或 `[♪]` 像素小气泡，点击直达对应交互。

### V20-4 验收标准
- 扩展 `tests/test_skills_bonds_tenders.gd`：验证 7 人羁绊归一化、旧 5 人存档无损升级补全 `zhou_heng` / `wang`、`contextual_quote()` 在不同实盘状态下返回对应动态语录键且全部双语存在。
- `tests/screenshot.tscn` 新增 `v20-4` 截图验证暴雨天气像素交易室、满杯荣誉架与 7 人羁绊页。

---

## V20-5：彻底统一 7 大多结局、废除 `u32` 硬锁、高潮/结局像素 CG 与通关落幕（P0）

### 5.1 废除 `u32` 毕业硬锁，打通双轨终章触发（`data/stories/triggers.json` + `app/game.gd`）
- **彻底解决纯实盘玩家打不出结局的痛点**：
  - `graduation`（基金掌舵人终章）触发条件改为：
    - `story_seen: "black_friday"` 且 `not story_seen: "graduation_unfunded"`，并且满足以下 **任意一条**：
      - `unit_complete: "u32"`（学院通轨），**OR**
      - `black_friday_complete: true` 且 `day_gte: 42`（实盘通轨，打完黑五即可自然步入终章答辩！），**OR**
      - 玩家在任务志点击 `[开启终章答辩]` 主动推进（打完黑五后即亮起该入口，给玩家自由掌控通关节奏的权利！）。
  - `graduation_unfunded`（自由独行交易者终章）触发条件改为：
    - `fund_active: false` 且 `not story_seen: "black_friday"`，并且满足：
      - `unit_complete: "u32"`（保留既有 `test_narrative.gd` 断言完全不变！），**OR**
      - `day_gte: 55` 且 `career_rank_gte: 5` 且玩家主动点击任务志的 `[以自由交易者身份结业]`（避免在玩家正想攒钱建基金时强行提前结束！）。
  - 在 `narrative/story_service.gd` `evaluate()` 中新增只读条件支持 `"black_friday_complete"`、`"ending_id"`、`"origin_id"`（向后兼容，无宿主方法时安全回退）。

### 5.2 统一故事结局与生涯 7 大多结局（`core/endgame.gd`）
- 将原有 6 结局扩展为 **7 大完整可玩结局**（新增极具戏剧冲击力的警示暗结局 `leverage_echo`），并让 `SmaEndgame.evaluate_ending(snapshot)` 同时读取可选剧情旗标（缺省时 100% 兼容既有 `tests/test_endgame.gd` 用例！）：
  1. **`leverage_echo`（特殊暗结局 · 《杠杆的回声》）** — *优先于普通幸存触发，仅在显式失德/失控时达成*：
     - 达成路径：(`clientTrustFlag == "low"` 且 `crisisChoiceFlag == "attack"`) **或** (`fundCloseReason` 为 `drawdown` / `leverage` / `unpaidRedemption` 违约清盘且 `crisisChoiceFlag == "attack"`)。
     - 结局含义：你活成了林岚七年前最怕看到的噩梦——用别人的信任去豪赌翻本，最终留下空荡熄灯的交易厅与未接来电红光；直接激发开启二周目 NG+ 改写命运的强烈冲动。
  2. **`iron_guardian`（真结局 · S · 《远望灯塔 · 铁壁受托人》）**：
     - 达成路径：`blackFridayDone` + `rank >= 5` + `maxDrawdownPct <= 8.0` + (`hasIronShield` 或 `avgTrust >= 82.0` 或 `mandatesDone >= 2`)，且若走过主线抉择时未触发失信（`clientTrustFlag != "low"` 且 `crisisChoiceFlag != "attack"`）。
     - 若额外点亮了林岚支线真相 `linLanTruthUnlocked == true` 且 `clientTrustFlag == "high"`，获得金色副徽标 **「★ 真结局 · 薪火相传」**！
  3. **`legend_titan`（巅峰结局 · S · 《时代巨擘 · 华尔街新王》）**：
     - 达成路径：`fundActive` + `rank >= 6` + (`hasGoldPodium` 或 `fundReturnPct >= 12.0` 或 `netReturnPct >= 25.0`) + `maxDrawdownPct <= 15.0` + `prestigeCount >= 2`。
  4. **`quant_architect`（智械结局 · A · 《算法建筑师》）**：
     - 达成路径：`rank >= 4` + `netReturnPct >= 0.0` + (`hasQuantCluster` 或 `liveBots >= 2` 或 `quantPlanEnabled`)。
  5. **`boutique_master`（独行/精品结局 · A · 《自由掌舵人》）**：
     - 达成路径：(`fundActive` 或 `mandatesDone >= 3` 或 `rank >= 5`) + `netReturnPct >= 0.0`。
  6. **`crisis_survivor`（砥砺结局 · B · 《风暴幸存者》）**：
     - 达成路径：`blackFridayDone` 或 `mandatesDone >= 1` 或 `day >= 30`。
  7. **`steady_apprentice`（初心结局 · C · 《启航交易员》）**：基线兜底结局。

### 5.3 重写终章剧情（`graduation.json`、`graduation_unfunded.json`、`epilogue.json`）+ 全员告别群像
- **`graduation.json`**：
  - 使用 `text_by_flag` / `unit_complete: "u32"` 区分学院全通评语与实盘晋升评语（绝不对纯实盘玩家硬说“完成了 32 单元”）；
  - 深化林岚公开七年前旧案真相的高光演讲，并由顾言（根据 `gu_mercy` 表现不同情绪）、苏禾、周衡、陈曦、王先生轮番回应，最后主角选定未来方向 `ending_path`。
- **`epilogue.json`**：
  - 不再只是干巴巴的 flag 复述！重构为三段式动人终幕：
    1. **笔记本合上**：主角翻到夹着旧家庭对账单的那一页，写出属于自己的最后一条交易准则（呼应开局出身与最终结局）；
    2. **全员逐一告别群像**：按玩家一路做出的关键抉择与羁绊等级，呈现林岚、顾言、苏禾、王先生、老陈、陈曦、周衡的专属收束对话；
    3. **正式揭晓结局封印**：触发 `SmaCutscenePlayer` 播放**对应结局的专属 16-bit 像素 CG 动画 + 通关致谢落幕卡**！

### 5.4 新增 7 套高潮与多结局专属 16-Bit 像素 CG 动画 + 通关滚动致谢
在 `SmaPixelCgStage` 新增以下 7 套 `320×180` 像素电影场景并配齐中英双语 `data/cutscenes/*.json`：
1. **`black_friday_storm.json`（`scene: "storm_crash"`）** — 第四章风暴爆发 CG（触发 `black_friday` 时先播）：
   - 构图：电闪雷鸣的暴雨夜金融城窗景（斜向疾雨 + 周期闪电闪白 + `cg_thunder`）→ 交易大厅整面监控墙同步打印瀑布式暴跌红 K 线与 `-18.4%` 警示闪烁 → 桌角一部红色内线电话剧烈震动、未接来电指示灯狂闪 → 背景一闪而过七年前林岚孤身立于红盘前的叠影。
2. **`ending_iron_guardian.json`（`scene: "ending_beacon"`）** — 真结局《远望灯塔》CG：
   - 构图：破晓金光穿过落地窗洒满远望交易大厅，窗外初升像素红日照亮港湾与高楼，前景林岚将金色钥匙放在交易桌上并肩与主角望向窗外，桌边是一杯冒着暖气的桂花茶，左侧荣誉架摆满闪烁星光的金色奖杯。
3. **`ending_legend_titan.json`（`scene: "ending_titan"`）** — 巅峰结局《时代巨擘》CG：
   - 构图：摩天楼顶层落地玻璃窗全景，主角背影立于深蓝金色星夜与万家霓虹灯火的金融城之巅，身旁巨屏泛着柔和绿金净值攀升曲线。
4. **`ending_quant_architect.json`（`scene: "ending_quant"`）** — 智械结局《算法建筑师》CG：
   - 构图：PC-98 赛博青蓝调量化机柜长廊，LED 指示灯规律呼吸闪烁，主屏流动着平滑向上的阶梯像素阿尔法曲线，主角与陈曦剪影并肩核对代码。
5. **`ending_boutique_master.json`（`scene: "ending_freedom"`）** — 自由掌舵人 CG：
   - 构图：夕阳橘紫海天窗景下的个人木质交易书房，双屏安静运行绿色复利走势，窗外像素海面波光粼粼、远帆缓缓滑过。
6. **`ending_crisis_survivor.json`（`scene: "ending_dawn_after_rain"`）** — 风暴幸存者 / 启航交易员 CG：
   - 构图：暴雨初歇的清晨窗台，云层裂开透出柔和蓝金光柱，桌面摊开一本写满红蓝批注的交易手账与一枚擦亮的见习工牌。
7. **`ending_leverage_echo.json`（`scene: "ending_dark_floor"`）** — 警示暗结局《杠杆的回声》CG：
   - 构图：全部熄灯的空旷交易大厅，清冷月光穿过百叶窗切出斜影，只剩桌角一台黑屏显示器和一颗孤独闪烁的红色未接来电 LED，画面克制却后劲极强。
- **通关落幕致谢卡（`EndingCreditsOverlay`，集成在 `SmaCutscenePlayer` 结局尾帧）**：
  - 结局 CG 播放完后，平滑浮现 16-bit 金边落幕档案：印章砸落显示最终结局名称与评级、本局生涯核心数字（交易日、最终净值、最大回撤、主角出身、达成主线）、简短优雅的滚动致谢名单，以及 3 个按钮：
    - `[导出毕业纪念海报 PNG]`（直连 `SmaReportPoster`）
    - `[开启二周目 NG+ 传承]`（自动归档本次结局进入 `legacy` 并带奖金返回标题页）
    - `[留在交易室继续经营]`（关闭落幕进入自由无尽模式）

### V20-5 验收标准
- 更新并扩展 `tests/test_endgame.gd`：
  - 验证 7 大结局（含 `leverage_echo`）优先级与判定准确，原有 6 结局单测输入全部保持预期结果；
  - 验证旧存档无 `unlockedCutscenes` 字段时 `normalize_legacy()` 安全补全。
- 扩展 `tests/test_narrative.gd`：
  - 验证纯实盘路径（`u32 = false` + `black_friday` 完成 + `day >= 42`）能顺利触发 `graduation` → `epilogue`，彻底解除 `u32` 硬锁；
  - 验证 `graduation_unfunded` 原有 `u32` 断言继续通过。
- `tests/screenshot.tscn` 新增 `v20-5` 截图矩阵，实机渲染全部 7 套新增像素 CG（黑五风暴 + 6 种结局 CG）与通关落幕致谢卡，目视核验构图、色彩对比度与 390px 窄屏适配。

---

## V20-6：叙事配乐与过场音效、CG 纪念画廊、`v2.0.0` 版本同步与全量回归（P1）

### 6.1 音频与芯片配乐升级（`app/audio.gd`）
- 新增 2 首高耐听度 16-bit PC-98 FM 芯片曲目至 `SCORES`（遵循现有 4 乐句多和弦织体，循环无缝淡入淡出）：
  - `"pixel_prologue"`：温暖略带孤勇的凌晨电钢 + 柔和三角波低音（用于开场 4 幕动画与主角回忆戏）；
  - `"pixel_finale"`：开阔明亮的破晓大调和弦主题（用于正面结局 CG 与致谢滚动；暗结局 `leverage_echo` 复用低沉慢速 `pixel_crisis` 或缓慢降调变体）。
- 补全 7 枚过场与主角专属程序化音效并同步登记入 `SFX_KEYS`（守卫单测零遗漏）：
  - `talk_protagonist`（加入 `TALK_VOICES["protagonist"]`，温暖清晰中音 `keys` ~490Hz）
  - `cg_alarm`（短促柔和电子表嘀声）
  - `cg_stamp`（清脆厚重像素盖章落地声）
  - `cg_train`（柔和双拍铁轨节奏）
  - `cg_elevator`（明亮二音电梯开门叮咚）
  - `cg_thunder`（低频过滤白噪雷鸣）
  - `cg_bell_ring`（金融交易所清亮开盘铜钟）

### 6.2 跨存档「CG 电影画廊」（`ui/screens/story_screen.gd` 第 5 页签 `gallery`）
- 展示全部 8 套像素电影过场卡片（开场《09:30 之前》、风暴《黑色星期五》与 6 套结局 CG），用迷你像素缩略图或标题徽章标明解锁状态；
- 已解锁（存在于本存档 `cutscenesSeen` 或跨档 `legacy["unlockedCutscenes"]`）可随时点击 `[重播 CG]` 唤起 `SmaCutscenePlayer` 欣赏；未解锁显示优雅剪影与不剧透的解锁条件提示。

### 6.3 版本同步与全量质量门禁（`v2.0.0`）
- 同步以下文件版本号与双语更新日志至 **`v2.0.0`**：
  - `project.godot`：`config/version="v2.0.0"`
  - `export_presets.cfg`：全部平台版本字段同步为 `2.0.0` / `2.0.0.0`
  - `CHANGELOG.md`：顶部新增 `## v2.0.0` 中英双语条目，清晰汇总主角背景、16-bit 像素开场/风暴/结局 CG 动画、四章完整主线剧情、7 人满配支线与 RPG 任务志、以及双轨 7 大多结局体系。
  - `README.md` 与 `README.en.md`：同步当前版本说明与核心内容计数表（剧情章节数、7 人羁绊与支线、7 大多结局、像素 CG 剧场）。
- **最终全量验收门禁（缺一不可）**：
  1. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd` → **0 failures**；
  2. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn` → **`INTEGRATION OK`**（1440×900 & 1280×720 顶栏单行；390×720 中英文全页面 + 过场剧场 + 任务志 + 全弹窗零越界）；
  3. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn` → **`AUTOPLAY OK`**（验证新开局、45 日至终局全流程、存档读档与传承归档零报错）；
  4. `tests/screenshot.tscn` 全量实机渲染 `v20-1` .. `v20-6`，人工目视逐张检查全部像素 CG 画面、主角立绘、四章标题卡、任务志与深浅/中英界面无穿帮、无裁切、无糊字；
  5. 确认双语词库键与占位符零差集、无非法字符与缺字、`core/` 零 UI 依赖、`SAVE_VERSION = 1` 向后兼容旧存档、`git diff --check` 零告警；所有改动保留在本地工作区等待核验。
