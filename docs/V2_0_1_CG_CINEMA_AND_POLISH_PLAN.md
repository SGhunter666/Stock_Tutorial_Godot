# 《远望交易室》v2.0 像素 CG 美术跃升、多镜终局演出与实机缺陷清零计划（Codex / GPT 执行版）

> **定位**：紧接 `v2.0.0`（V20-1 ~ V20-6）实机截图与源码复核结果，本计划 **100% 专注把 `v2.0.0` 从“功能跑通”拉升到“视觉、演出与细节零瑕疵”**，不新增独立业务系统。核心解决三大痛点：
> 1. 清零实机审查发现的 **5 项真实 Bug 与残留文件**（任务志 5 页签卡死同时亮绿、羁绊副标题残留“5 篇”、致谢卡回撤带 `+` 号与归档静默失败、根目录遗留 2.47 MB `generated_images/` 垃圾原图、程序化兜底 CG 穿帮）；
> 2. 消除目前 **精美 PC-98 主角立绘（`protagonist.png`）与简陋几何方块 CG（`draw_rect()`）之间的巨大画风断层**——制作 11 张与主角立绘完全同一画质水准的 **16-bit PC-98 真像素 CG 底图（`assets/cg/*.png`，精确 `320×180`）**，并升级 `SmaPixelCgStage` 的实时动态光影/天气/电梯/印章/行情动画叠加层；
> 3. 将目前偏薄的 **黑五风暴 CG 与 6 套结局 CG** 从“1 镜 2 句”扩写为饱满的 **2–3 镜电影分镜**，并把电影画廊升级为带 `16:9` 真实像素缩略图的经典 RPG 收藏册。

---

## 0. 全局工程约束与防踩坑红线（所有 WP 必须严格遵守）

1. **自动化测试门禁**：每个 WP 完成后必须运行并 100% 通过：
   - 单元测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
   - 集成测试：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
   - `V20P-4` 完成后必须补跑 45 日自动通关冒烟：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
2. **双语与像素字形红线**：
   - `locales/zh_CN.json` 与 `locales/en.json` 键集合与 `{placeholder}` 零差集，无英文硬编码；
   - 严禁 Emoji 与非 BMP 符号（`unicode > 0xFFFF`、`0xFE0F`、`0x26A0`）；仅使用 GB2312 常见规范简体汉字，守卫 `tests/test_i18n.gd` 字体子集全覆盖。
3. **像素 CG 美术与体量铁律（极其重要）**：
   - 全部 11 张底图均存放于 `res://assets/cg/<name>.png`，必须严格统一为 **1990s 日本 PC-98 16-bit 视觉小说像素画风**（与 `assets/portraits/pixel/protagonist.png`、`lin_lan.png` 同一笔触、深靛蓝/暖琥珀影调与清晰暗墨勾边）；
   - **底图内严禁包含任何可读文字、字母、数字或乱码标志**（如 `FARVIEW`、`PASSED`、`DESK-04`、`-18.4%`、`NVDO` 一律由 Godot `SmaPixelCgStage` 使用内置像素字体动态叠加渲染，彻底杜绝 AI 乱码且完美支持中英切换！）；
   - 每张底图经 Python / Pillow 规范化处理为 **精确 `320×180` 像素、RGB PNG、48~64 色调色板量化 + 细腻有序抖动、单张文件体积 `< 65 KB`**（11 张总计 `< 700 KB`，保证桌面与 Web HTML5 秒开）；
   - **严禁遗留生成原图**：处理生成 `assets/cg/*.png` 后，必须彻底删除 `generated_images/` 等一切临时生图目录及其 `.import` 文件。
4. **架构与兼容红线**：
   - `core/` 零 UI/主题/I18n 依赖；
   - 保持 `SAVE_VERSION = 1` 与全部既有存档/测试签名向后兼容；版本号保持 **`v2.0.0`**（本次即 `v2.0.0` 终极收口版）。
5. **实机逐张目视门禁**：
   - 必须通过 `tests/screenshot.tscn` 实机渲染全部 11 张像素 CG、5 张章节标题卡、修复后的任务志/画廊/致谢卡（覆盖 **1440×900 / 1280×720 / 390×720、中/英、深/浅主题**），并**逐张打开 PNG 目视检查**，发现任何畸形、乱码文字、裁切或错位必须重做至完美。
6. **Git 约束**：严格遵守 `AGENTS.md`，所有改动保留在本地工作区，不擅自 `git stage` / `commit` / `push`。

---

## 执行总览与建议顺序

| 阶段 | 名称 | 优先级 | 核心目标 |
| :--- | :--- | :---: | :--- |
| **V20P-1** | 清零 v2.0.0 全部 5 项实机审查 Bug 与垃圾原图 | **P0** | 修复任务志 5 页签卡死亮绿、羁绊“5 篇”过时文案、致谢卡 `+回撤` 与归档静默失败、删除 `generated_images/`、修正兜底 CG 穿帮 |
| **V20P-2** | 制作 11 张 `320×180` PC-98 真像素 CG 底图 + 实时动画叠加层升级 | **P0** | 彻底消灭几何方块画风断层，打造与 `protagonist.png` 同级画质的 11 张 16-bit 像素 CG，并接入实时雨/雷/电梯/印章/行情/热气/微尘动画 |
| **V20P-3** | 扩写黑五风暴与 6 套结局多镜分镜 + 画廊像素缩略图升级 | **P1** | 将 7 部 1 镜短片升级为 2–3 镜递进电影演出（含核心角色收束台词），并在电影画廊展示真实 `16:9` 像素缩略图 |
| **V20P-4** | 全量自动化回归、体量守卫与 3 分辨率实机逐帧视觉验收 | **P0** | 补齐图片/分镜/页签/致谢单测与集成断言，实机截图逐张核对全部 CG 与界面，全量测试绿灯收口 |

---

## V20P-1：清零 v2.0.0 全部 5 项实机审查 Bug 与垃圾原图（P0）

### 1.1 修复 `story_screen.gd` 5 页签切换后全部卡死亮绿
- **现状问题**：`ui/screens/story_screen.gd:585-596` 的 `select_tab(id)` 仅执行 `_buttons[id].set_pressed_no_signal(true)`。Godot 的 `set_pressed_no_signal(true)` 不会自动取消同一 `ButtonGroup` 下其他按钮的按下态，导致玩家依次切过页签后，顶部多个页签同时保持绿色高亮。
- **具体修复**：
  - 将第 590 行替换为循环同步全部页签按钮状态：
    ```gdscript
    for key in _buttons:
        _buttons[key].set_pressed_no_signal(key == id)
    ```
  - 同时确认 `_build()` 创建的 `ButtonGroup` 保持有效（可存为成员变量 `var _tab_group := ButtonGroup.new()` 以避免局部变量生命周期隐患）。

### 1.2 修正羁绊页副标题残留“5 篇”穿帮文案
- **现状问题**：`locales/zh_CN.json:7997` 与 `locales/en.json:7997` 的 `bond.panelSubtitle` 仍写着 `"并可解锁 5 篇多分支专属剧情"` / `"play 5 branching side stories"`，紧贴在上方 `支线已完成 0 / 7` 徽章下方，直接穿帮。
- **具体修复**：
  - `locales/zh_CN.json`：`bond.panelSubtitle` 更新为 `"通过日常交流、研报提交、专户结项与基金评奖积累默契度。达到 Lv.3（55 点）激活永久协同加成，并可解锁 7 篇专属个人剧情。"`
  - `locales/en.json`：`bond.panelSubtitle` 更新为 `"Build synergy through desk talks, investment memos, completed mandates, and fund awards. Reach Lv.3 (55 pts) for permanent passive perks and play 7 character side stories."`
  - 全仓检索 `locales/*.json`，核实没有其他提及旧版“5 位同事 / 5 篇支线 / 6 大结局”的过时数字（如发现一并同步至 7 人 / 7 篇 / 7 大结局）。

### 1.3 修复 `SmaCutscenePlayer` 通关致谢卡最大回撤带 `+` 号与归档失败静默
- **改动位置**：`ui/components/cutscene_player.gd`。
- **具体修复**：
  1. 第 205 行：将 `SmaFormat.pct(snap.maxDrawdownPct, 2)` 改为 `SmaFormat.pct_plain(snap.maxDrawdownPct, 2)`，避免非零回撤被错误显示为 `最大回撤 +5.40%`；
  2. 第 205 行核对 `day` 展示：`maxi(1, int(snap.day) + 1)`，确保哪怕在 Day 0 测试场景下也显示自然正整数交易日；
  3. 第 242–245 行 `archive_and_exit()`：接收 `var res: Dictionary = Game.archive_career_ending(false)`；若 `not bool(res.get("ok", false))`，通过 `Game.toast_requested.emit(I18n.t(String(res.get("error", "endgame.archiveTooEarly"))))` 弹出明确双语提示（检查 `core/endgame.gd` / `app/game.gd` 返回的错误码，确保每个错误码在双语词库均有翻译）。

### 1.4 清理根目录残留的 2.47 MB `generated_images/` 目录
- 彻底删除 `generated_images/exec-b1faed89-daf1-435a-837c-96679c3c38d5.png`、`generated_images/exec-b1faed89-daf1-435a-837c-96679c3c38d5.png.import` 及整个 `generated_images/` 目录。
- 检查 `assets/portraits/protagonist.png` 与 `assets/portraits/pixel/protagonist.png`：保留游戏实际引用的正式头像文件（确认 `assets/portraits/protagonist.png` 体积合理，如其为 MB 级原图，按其他 `assets/portraits/*.jpg` 规格压缩至合理尺寸如 `<= 120 KB` 或 `256×340` 左右以控包体）。

### 1.5 修正程序化兜底 CG 的两处穿帮（保留无图安全回退）
- `ui/components/pixel_cg_stage.gd:290`：将 `tower()` 中的 `"FV04"` 替换为 `"FARVIEW"`（略加宽塔楼灯牌黑底框 `w = 50` 确保清晰不截断）；
- `pixel_cg_stage.gd:382-391`：`ending_beacon` 兜底绘制中的奖杯柜改为靠左侧暗木室内墙柜绘制，不再悬空在玻璃窗外。

### V20P-1 验收标准
- `tests/integration.gd` 新增页签互斥断言（切换 `quests / chapters / bonds / endings / gallery` 后，仅有当前页签 `button_pressed == true`）与致谢卡回撤无 `+` 号断言；
- 确认 `generated_images/` 不存在；双测试套件全绿。

---

## V20P-2：制作 11 张 `320×180` PC-98 真像素 CG 底图 + 实时动画叠加层升级（P0）

### 2.1 像素美术生产规范（严格对齐 `protagonist.png` / `lin_lan.png`）
- **生成与像素化管线**：
  1. 以 **16:9 宽屏构图** 为每张场景生成高质量 **1990s 日本 PC-98 16-bit 像素画风动漫场景插画**（提示词明确要求：`16-bit PC-98 Japanese visual novel pixel art illustration, crisp pixel shading, retro anime aesthetic, deep indigo and warm amber cinematic lighting, clean dark outlines, 16:9 widescreen, strictly NO text, NO letters, NO numbers, NO watermarks`）；
  2. 使用 Python (`Pillow`) 后处理为严格统一的 16-bit 资产：
     - 等比居中裁剪至精确 `16:9` → 先缩放并适度锐化再以 `NEAREST` / `BOX` 规范到精确 **`320×180`**；
     - 进行受控 **48~64 色自适应量化（`Image.Quantize.MEDIANCUT` / `FASTOCTREE` + 轻微有序抖动，避免色块脏噪）** 后转回 `RGB` 保存优化 PNG 至 `assets/cg/<name>.png`；
     - 核验每张图精确为 **`320×180`** 且单张体积 **`< 65 KB`**；
     - **每一张生成后立刻目视检查**（用图像检查确认无乱码文字、无扭曲人脸/怪异手指、主体构图留出 Godot 叠加动画空间），不合格必须重生成；
     - 全部完成后立即删除所有临时高分辨率生成原图！

### 2.2 11 张核心 `assets/cg/*.png` 清单与构图设计
| 文件名 | 用途场景 | 16:9 画面构图要求（严禁任何烘焙文字！） | Godot 实时动画叠加层 |
| :--- | :--- | :--- | :--- |
| `assets/cg/exam_desk.png` | 序章镜 1（深夜苦考） | 狭小出租屋窗边木书桌，窗外雨夜紫蓝霓虹金融城，暖琥珀台灯照亮左侧成摞习题本与纸页、桌角白瓷杯、以及半露红印折痕的旧纸单；黑发青年（深蓝外套/白衬衫背影）伏案学习。 | `rain` 斜雨 + `glow` 台灯光晕呼吸 + `steam` 咖啡热气 + 轻缓镜头推近 |
| `assets/cg/exam_passed.png` | 序章镜 2（凌晨放榜） | 昏暗房间内一台 90 年代复古厚框灰白 CRT 显示器正面特写，屏幕中央为**大块干净深青蓝空白显示区**（严格无文字！），桌边放着铅笔与咖啡杯，屏幕光映亮桌面。 | `examOverlay`（屏幕内精准排版中英文准考证标题、`DESK-04 / {playerName}`、`MON 08:45`、动态推进绿条、1.2s 时重重砸落的 `PASSED / 准予入席` 绿章 + 星火 + 轻震！） |
| `assets/cg/morning_commute.png` | 序章镜 3（晨曦电车） | 紫蓝渐变为金橙的破晓天空与金融区玻璃摩天楼群，前景高架桥上一列精致日系复古电车驶过，画面右偏中有一栋挺拔标志性金融塔楼（塔顶留暗蓝灯牌区，无文字）。 | `pan` 镜头缓移 + `clouds` 缓飘云层 + `towerSign` 在塔楼顶部渲染锐利像素金字 `FARVIEW` + 晨光尘埃 |
| `assets/cg/floor_entrance.png` | 序章镜 4（推门入席） | 明亮宏伟的 16-bit 证券交易大厅全景，整齐的多联 CRT 交易工位泛着青蓝荧光，落地窗外晴朗晨光金融城，前景走廊站立三位气质鲜明的同事像素剪影（干练女主管林岚、微侧头自信男交易员顾言、冷静眼镜女风控苏禾），画面最上方留深蓝行情带区域（无文字）。 | `elevator` 开场金属电梯门向两侧滑开动画 + `ticker` 顶部实时滚动红绿 LED 股票行情带（`NVDO +2.4%`、`APLA -0.6%`、`MKT +0.4%`） |
| `assets/cg/storm_crash.png` | 第四章风暴爆发 CG | 暴雨雷电夜的远望交易大厅，窗外铅灰风暴云与闪电划过夜空，三联交易巨屏映出紧张深红暗光，前景深木桌右侧放着一部复古红色办公电话机，左侧暗影中立着一位风衣女性背影（无文字）。 | `rain` 疾雨 + `lightning` 周期闪电闪白与微震 + `crashOverlay` 中屏动态瀑布红 K 线与 `-18.4%` 警报脉冲 + `redLed` 电话红灯急闪 |
| `assets/cg/ending_iron_guardian.png` | 真结局《远望灯塔》 | 金色破晓阳光倾泻进远望交易大厅，全景窗外红日初升照亮海湾与金融城，前景暖木桌上放着一杯温热桂花茶与一枚精致金色大厅钥匙，林岚与主角并肩背影面向朝阳，左侧木质荣誉架陈列闪光金杯（无文字）。 | `particles` 金色晨尘 + `steam` 热茶白气 + 柔缓微推镜头 |
| `assets/cg/ending_legend_titan.png` | 巅峰结局《时代巨擘》 | 摩天大楼顶层全景玻璃幕墙夜景，脚下是璀璨浩瀚的金融城万家灯火与霓虹天际，主角身穿剪裁精良的深色西装单手插兜静立窗前背影，右侧玻璃隐约映出柔和绿金走势光韵（无文字）。 | `particles` 夜空星光与城市楼灯闪烁 + 缓慢微推 |
| `assets/cg/ending_quant_architect.png` | 智械结局《算法建筑师》 | PC-98 赛博深蓝青色调量化机房长廊，对称高耸服务器机柜透出冷青光晕，尽头全景控制台主屏泛着幽蓝网格光，主角与短发女量化研究员（陈曦）并肩背影立于屏前（无文字）。 | `serverLeds` 机柜呼吸绿青光点 + 主屏细腻青色阶梯曲线微动 |
| `assets/cg/ending_boutique_master.png` | 独行结局《自由掌舵人》 | 橘紫夕阳海景落地窗边的暖木个人书房，窗外平静海面驶过一叶小帆，桌面整洁摆放双联复古像素显示器、机械键盘与热咖啡杯，静谧而自由（无文字）。 | `steam` 咖啡热气 + `waterShimmer` 海面像素金波微闪 + 暖色微尘 |
| `assets/cg/ending_crisis_survivor.png` | 幸存/启航结局《雨后清晨》 | 暴雨初歇的清晨交易室窗台，云隙洒下清澈蓝金斜射阳光，窗外雨后湛蓝海天与微湿玻璃，桌面摊开一本精致皮面交易笔记本、一支钢笔、一只热杯与一枚擦亮的素面金属工牌（无文字）。 | `particles` 斜射阳光尘埃 + 窗外缓落余滴 |
| `assets/cg/ending_leverage_echo.png` | 警示暗结局《杠杆的回声》 | 深夜全部熄灯的空旷交易大厅，清冷月光透过百叶窗在桌面与地板切出凌厉斜影，黑屏电脑与一只凉透的孤杯静止在暗影里，桌角暗红电话机静默无声（无文字）。 | `redLedSlow` 孤单慢频闪烁的未接来电红灯 + 极慢冷色尘埃 |

### 2.3 升级 `SmaPixelCgStage` 动态叠加层与镜头语言（`ui/components/pixel_cg_stage.gd`）
- 保留原有全部程序化绘制函数作为 `plate == null` 兜底，重点完善 **`plate != null` 时的电影动态叠加管线**（遵循 `frozen / reducedMotion`）：
  1. **灵活镜头运动**：支持每个 `shot` 可选配置 `"zoomStart"`（默认 `1.0`）、`"zoomEnd"`（默认 `1.06`）、`"panStart": [x, y]`、`"panEnd": [x, y]`，实现远景→近景缓推或横向视差移镜（`frozen` 时定格在视觉最饱满的中间/终点帧）；
  2. **按 `shot` 字段叠加精细 16-bit 动画层**：
     - `"rain": true`：细腻斜向像素雨丝（在 `storm_crash` 加密加疾）；
     - `"lightning": true`：周期性柔和闪电闪白 + 轻震；
     - `"glow": [x, y, radius]`（或 `true`）：暖琥珀柔和呼吸光晕；
     - `"steam": [x, y]`：精致像素热气袅袅上升；
     - `"elevator": true`：开场前 `1.6s` 两扇金属电梯门从中央向两侧平滑滑开（`frozen` 时完全敞开，确保截图展示完整大厅！）；
     - `"ticker": true`：顶部深墨条上流畅滚动的红绿 LED 股票行情带；
     - `"examOverlay": true`：精准对齐 `exam_passed.png` 显示器中央区域，绘制清晰中英文准考证、动态绿进度条与 1.2s 砸落的 `PASSED / 准予入席` 像素印章 + 金色星火 + 屏幕微震；
     - `"towerSign": [x, y]`：在 `morning_commute.png` 远望主塔灯牌位置绘制锐利像素金字 `FARVIEW`；
     - `"crashOverlay": true`：在 `storm_crash.png` 屏幕区域轻柔叠加动态红 K 线与闪烁 `-18.4%` 警示标（不再粗暴遮挡整张画！）；
     - `"redLed": [x, y]` / `"redLedSlow": [x, y]`：精准对齐电话机位置的红光脉冲指示灯；
     - `"serverLeds": true`：机房两侧规律呼吸的微青光点；
     - `"particles": true`：金色晨尘 / 星空闪烁点。
  3. **章节标题卡底图升级**：`chapter_card` 自动加载对应章节的 `assets/cg/*.png` 底图（Ch1=`morning_commute`、Ch2=`exam_desk`、Ch3=`floor_entrance`、Ch4=`storm_crash`、Ch5=`ending_iron_guardian`）+ 优雅半透明深色压暗遮罩 + 锐利像素标题栏（`F A R V I E W / 0N` + 中英主副标题），质感瞬间跃升！

### V20P-2 验收标准
- 全部 11 张 `assets/cg/*.png` 存在、精确 `320×180`、每张 `< 65 KB`、无任何临时原图残留；
- 通过 `tests/screenshot.tscn` 实机渲染全部 11 个场景 + 5 张章节标题卡并**逐张目视检查**：画风与 `protagonist.png` 高度和谐、零 AI 乱码文字、叠加文字/印章/红灯位置精准对齐底图视觉焦点。

---

## V20P-3：扩写黑五风暴与 6 套结局多镜分镜 + 画廊像素缩略图升级（P1）

### 3.1 扩写 7 部过场剧本（从 1 镜 2 句升级为 2–3 镜电影演出）
保留全部既有 `id`、`title`、`bgmMood` 与双语高质量文学调性，将以下 7 份 `data/cutscenes/*.json` 扩充为 **2–3 镜递进分镜**（充分利用 `image` + 镜头焦段推近 `zoomStart/zoomEnd` + 角色立绘对话，每部 5–7 句精炼有力的台词，全部严格遵循 GB2312 字形与禁 Emoji）：
1. `data/cutscenes/black_friday_storm.json`（**2 镜 5 句**）：
   - 镜 1（`storm_crash.png` 远景、`zoomStart: 1.0 -> 1.04`、`rain + lightning + crashOverlay`）：凌晨 04:17 清算行倒下、流动性瞬间蒸发、屏幕瀑布飘红；
   - 镜 2（`storm_crash.png` 推近聚焦电话、`zoomStart: 1.08 -> 1.14`、`redLed`）：苏禾报出三成赎回缺口、主角攥紧电话、林岚冷静接起：“七年前，我让它响了十七声。这一次，我陪你一起接。”
2. `data/cutscenes/ending_iron_guardian.json`（**3 镜 6 句**）：
   - 镜 1（`ending_crisis_survivor.png` 晨光手账、`particles`）：天亮之前最后一笔赎回款到账，主角在旧对账单背面写下最后一行；
   - 镜 2（`ending_iron_guardian.png` 全景大厅、`particles + steam`）：王先生和老伴终于安心睡下，苏禾合上风控本难得笑了；
   - 镜 3（`ending_iron_guardian.png` 缓推窗外朝阳、`zoomStart: 1.06 -> 1.12`）：林岚把钥匙放在热桂花茶旁：“七年前的结，今天解开了。明早，你来开门。”主角轻声应答接过薪火。
3. `data/cutscenes/ending_legend_titan.json`（**2 镜 5 句**）：
   - 镜 1（`ending_legend_titan.png` 远景万家灯火）：站上全城之巅，四号席的窗口已缩成远处一颗微弱光点；
   - 镜 2（`ending_legend_titan.png` 近景推镜）：顾言举杯致敬、苏禾轻声提醒“风越大的地方越要留现金”，主角记下四号席那盏灯的位置。
4. `data/cutscenes/ending_quant_architect.json`（**2 镜 5 句**）：
   - 镜 1（`ending_quant_architect.png` 远景机柜、`serverLeds`）：整排绿灯亮起，系统半秒完成风险再平衡，彻底隔绝盘口噪音；
   - 镜 2（`ending_quant_architect.png` 推镜）：陈曦推了推眼镜：“把最坏的那条样本外路径再跑一遍。”主角微笑点头：“规则替我们扛住情绪，我们替客户守住边界。”
5. `data/cutscenes/ending_boutique_master.json`（**2 镜 5 句**）：
   - 镜 1（`ending_boutique_master.png` 夕阳海景、`steam`）：收盘钟落，窗外一艘帆船正赶着晚风回港，不追喧嚣的排名只守自己的复利曲线；
   - 镜 2（`ending_boutique_master.png` 推镜）：主角关掉双屏、把旧对账单收进抽屉，给家里拨通一通久违的电话。
6. `data/cutscenes/ending_crisis_survivor.json`（**2 镜 5 句**）：
   - 镜 1（`ending_crisis_survivor.png` 雨后窗台、`particles`）：屋檐还在滴水，笔记本里每一页红字都是真金白银换来的学费；
   - 镜 2（`ending_crisis_survivor.png` 推镜）：老陈递来一杯热茶，主角把工牌擦得发亮：“翻过这一页，明天还有开盘。”
7. `data/cutscenes/ending_leverage_echo.json`（**2 镜 5 句**）：
   - 镜 1（`ending_leverage_echo.png` 熄灯空厅、`redLedSlow`）：没有人回来收走桌边凉透的杯子，月光斜照在空椅子上；
   - 镜 2（`ending_leverage_echo.png` 推镜特写红灯）：电话上那盏红灯一下又一下闪烁，林岚在门口留下轻轻一声叹息；主角低声自语：“如果能回到那个早晨……”——自然引导至致谢卡的二周目重来按钮！

### 3.2 同步绑定 `opening_prologue.json` 全部 4 镜 `image` 字段
- 在 `data/cutscenes/opening_prologue.json` 4 个镜头分别绑定：
  - Shot 1: `"image": "res://assets/cg/exam_desk.png", "rain": true, "glow": true, "steam": [254, 126]`
  - Shot 2: `"image": "res://assets/cg/exam_passed.png", "examOverlay": true`
  - Shot 3: `"image": "res://assets/cg/morning_commute.png", "pan": true, "particles": true`
  - Shot 4: `"image": "res://assets/cg/floor_entrance.png", "elevator": true, "ticker": true`
  *(具体坐标微调以实机截图为准，确保叠加元素与底图严丝合缝！)*

### 3.3 升级「电影画廊」展示真实 `16:9` 像素缩略图（`ui/screens/story_screen.gd`）
- 在 `_render_log()` 渲染 `_gallery` 时：
  - 为每张影片卡片采用紧凑横排（桌面左图右文、390px 窄屏自动纵排防溢出）：
    - 左侧放置 `112×63`（16:9）像素边框缩略图窗：已解锁直接加载该影片首镜 `image`（`TEXTURE_FILTER_NEAREST`、`STRETCH_KEEP_ASPECT_COVERED`）；未解锁展示深靛蓝锁标剪影框；
    - 右侧展示序号、影片标题、镜头数徽标（如 `4 镜` / `3 镜`）与 `[重播 CG]` 按钮或解锁提示。

### V20P-3 验收标准
- 全部 8 部影片在画廊可正常渲染缩略图与点击重播，全部多镜切换流畅、台词配音与音效精准同步；
- 390×720 中英文下画廊零横向溢出。

---

## V20P-4：全量自动化回归、体量守卫与实机逐帧验收（P0）

### 4.1 补齐自动化测试守卫
- **更新 `tests/test_protagonist_and_cutscenes.gd`**：
  1. 遍历全部 11 张 `assets/cg/*.png`，断言：`ResourceLoader.exists(path)`、加载为 `Image` 后精确尺寸 `Vector2i(320, 180)`、单张文件体积 `< 65536` 字节；
  2. 遍历 `SmaProtagonist.FILMS` 全部 8 部 JSON，断言：每个 `shot` 的 `image` 均指向已存在 `assets/cg/*.png`、全部风暴与结局影片 `shots.size() >= 2`、所有中英台词非空且无非法字符；
  3. 断言项目根目录不存在遗留 `generated_images/` 目录（`not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://generated_images"))`）。
- **更新 `tests/integration.gd`**：
  1. 在任务志测试中连续点击 5 个页签，断言每一步有且仅有当前选中页签 `button_pressed == true`；
  2. 打开 `EndingCreditsOverlay`（构造非零回撤如 `5.4%`），断言显示文本包含 `"5.40%"` 且不包含 `"+5.40%"`；
  3. 验证电影画廊缩略图节点存在且在 390×720 中英文下无越界。

### 4.2 实机视觉逐帧核验与最终全量门禁
- 在 `tests/screenshot.tscn` 新增 `v20p` 核验入口，渲染并**逐张目视检查**：
  - 全部 11 张带动态叠加的实机像素 CG 画面（1440×900 & 390×720，重点核对 `exam_passed` 绿章位置、`morning_commute` 塔楼 `FARVIEW` 招牌、`storm_crash` 电话红灯与 `-18.4%` 对齐度）；
  - 5 张使用新底图的章节标题卡；
  - 修复后的 `story_screen` 5 页签（确认单选高亮正常、`bonds` 显示 7 篇、`gallery` 展示真实像素缩略图）与 `EndingCreditsOverlay`（确认回撤无 `+` 号）；
- **最终全量门禁复跑**：
  1. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd` → **0 failures**；
  2. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn` → **`INTEGRATION OK`**；
  3. `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn` → **`AUTOPLAY OK`**；
  4. 确认双语词库零差集与全字形覆盖、`core/` 零 UI 依赖、`SAVE_VERSION = 1`、`git diff --check` 零告警、无 `generated_images/` 残留；所有改动保留在本地工作区等待核验。
