# Farview Trading Floor (`v2.1.0`) — Living Pixel Trading Floor, Protagonist UX & Gamified Personal Quant Plan

> **Document Purpose**: Complete, Codex/GPT-executable implementation specification for **`v2.1.0`**.
> **Core Design Mandate**: *Farview Trading Floor / 远望交易室* is a **GAME** first — not a spreadsheet terminal with a decorative pixel strip bolted on top. After `v2.0.0` delivered Lu Yuan, 37 stories, 4-chapter RPG quests, 7 endings, and 11 PC-98 pixel CGs, `v2.1.0` turns the **everyday trading room, character interactions, personal quant lab, and daily loop** into a living, immediately readable, deeply tactile game.
>
> **Follow-up Plan**: `docs/V2_2_INSTITUTIONAL_DESK_AND_REPLAYABILITY_PLAN.md` builds cleanly on top of `v2.1.0` to deliver the Unified 3-Book Institutional Trade Desk (`v2.2.0`) and engine-level Origin/Preset gameplay mutators. Complete and verify `v2.1.0` first.

---

## 0. Non-Negotiable Engineering & Quality Gates

1. **Target Version**: Bump `config/version` in `project.godot` (plus `export_presets.cfg`, `CHANGELOG.md`, `README.md`, `README.en.md`) from `v2.0.0` to `v2.1.0`.
2. **Save Backward Compatibility (`SAVE_VERSION = 1`)**:
   - Keep `Game.SAVE_VERSION := 1`.
   - Old `v1.x` / `v2.0.0` saves MUST load cleanly with zero errors and safe defaults for all new fields (`quantBots` level/XP/fundLink, `settings.autoCloseRecap`, floor interaction cooldowns).
3. **Architecture Boundary**:
   - `core/` MUST remain **100% free of UI / `Node` / `Control` / `SceneTree` dependencies** (`RefCounted` pure logic only).
   - All game state mutations go through `Game` (`app/game.gd` or `app/` controllers).
4. **Localization & Font Safety (`tests/test_i18n.gd`)**:
   - Maintain **100% key and placeholder parity** between `locales/zh_CN.json` and `locales/en.json`.
   - **STRICTLY FORBIDDEN** in any locale string or UI text: Unicode Emoji, codepoints `> 0xFFFF`, `0xFE0F`, `0x26A0`, or `0x26A1` / symbols missing from the subsetted Fusion Pixel GB2312 font!
   - Draw ALL floor emote icons (coins, stars, warning triangles, lightning bolts, sweat drops, dark clouds, hearts, tea steam, alpha waves, `!`, `?`) as **crisp pixel-art `_px()` geometry** in `SmaPixelOfficeBanner`, NOT Unicode emoji. For text UI badges, stick strictly to ASCII + GB2312 + already-verified BMP symbols (`★`, `◆`, `●`, `▲`, `▼`, `■`, `□`, `◇`, `·`, `…`).
5. **Mandatory Verification Before Finishing**:
   - Unit tests: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
   - Integration test: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
   - 45-day autoplay smoke: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
   - Multi-resolution visual screenshot verification (`1440×900`, `1280×720`, `390×720`, `zh_CN` & `en`, `dark` & `light`) + manual inspection of rendered PNGs.
   - `git diff --check` must exit `0` with zero stray temp files.
6. **Git Workflow (`AGENTS.md`)**:
   - Keep all changes **local and uncommitted** unless Hunter explicitly asks to stage, commit, or push.

---

## 1. Root Problems Being Solved in `v2.1.0`

Current codebase audit identified five concrete gameplay-feel defects:

| # | Defect Verified in Current Code | Exact Location |
|---|---|---|
| 1 | **Protagonist is unrecognizable on the trading floor**: Left workstation draws a generic brown-haired back-of-head `TRADER_SEATED` blob (contradicting Lu Yuan's dark navy hair, white shirt, teal tie & badge in `assets/portraits/pixel/protagonist.png`) and clones the identical sprite on the right desk. | `ui/components/pixel_office_banner.gd:108-127, 857-868, 1007` |
| 2 | **Most floor actors are unclickable dead sprites**: Center analysts, right desk, and even **hired specialists flashing a pulsing `!` skill bubble** have ZERO `_hit_test()` regions; clicking them does nothing. | `ui/components/pixel_office_banner.gd:247-298, 1020-1055` |
| 3 | **Zero live trade/PnL reactions & missing story cast**: `_on_fill(_fill)` discards the trade payload completely; Su He, Zhou Heng, and Mr. Wang never appear on the floor; Gu Yan / Chen Xi / Lao Chen only rotate 1-at-a-time on `day % 3` with static bobbing regardless of whether they just gained `+15%` or margin-called. | `ui/components/pixel_office_banner.gd:1304-1344, 1457-1460` |
| 4 | **Trading collapses the pixel floor out of sight**: `PIXEL_OFFICE_COMPACT_SCREENS` auto-shrinks the floor to a 34px text bar on `trade`, `market`, `portfolio`, `fund`, `quant` — the exact screens where players buy/sell/profit/lose! | `ui/main.gd:52-53`, `ui/components/pixel_office_banner.gd:592-622` |
| 5 | **Personal Quant feels like a statistics form, and Homepage/Nav obscures "what to click next"**: `SmaQuantScreen` leads with 18 academic parameters (`SMA`, `R²`, `hidden1/hidden2`); `SmaMain.CORE_NAV` hides `story` and `fund` inside collapsed drawers; `SmaDashboardScreen` stacks 10+ flat cards with no Lu Yuan hero guide or daily close battle-report ritual. | `ui/screens/quant_screen.gd:107-160`, `ui/main.gd:36-47`, `ui/screens/dashboard_screen.gd:65-126` |

---

## 2. Architecture Overview

```
core/floor_director.gd      (NEW, pure RefCounted)
  └─ Computes live presence, seat, pose, pixel emote, overhead badge,
     live stat tag, contextual line, and 2-line floor micro-skits for:
     protagonist + 7 story NPCs + hired specialists + quant server rack.

core/quant.gd / core/quant_bots.gd   (EXTENDED, pure RefCounted)
  └─ Strategy Chip catalog metadata, deterministic target recommender
     ("Chen Xi Picks"), S/A/B/C pre-flight grader, bot XP & Lv.1..3
     progression, and optional fund sub-strategy link.

app/game.gd & app/bot_controller.gd  (EXTENDED)
  └─ Emits `quant_bot_filled(event)` and `floor_event_reacted(event)`;
     exposes `floor_director_state()`, `floor_actor_profile(actor_id)`,
     `cast_floor_specialist_skill(role_id)`, `quant_grade_draft(...)`,
     `quant_recommend_tickers(...)`, `link_quant_bot_to_fund(...)`,
     and `pending_close_recap_dialog()`.

ui/components/pixel_office_banner.gd (UPGRADED)
  └─ Full 8-character + staff + quant rack interactive pixel stage;
     distinct pixel sprites, poses, trade/PnL reactions, floating popups,
     hover nameplates, 2-line micro-skit bubbles, AND live Lu Yuan +
     coworker mini-reaction avatars in `compact_mode`.

ui/components/floor_actor_dialog.gd  (NEW)
  └─ Crisp responsive pixel interaction card for clicking Lu Yuan
     ("Desk-04 Command Card") or any of the 7 story NPCs (animated portrait,
     live P&L/trust/risk status, contextual story-aware line, direct actions).

ui/components/close_recap_dialog.gd  (NEW)
  └─ Snappy 3-second Daily Close Pixel Battle Report modal (PnL, best/worst
     trade, rival rank delta, bot harvest, coworker quip, tomorrow preview).

ui/screens/quant_screen.gd           (UPGRADED)
  └─ 2-Tab layout: [My Quant Rack (Chips + Chen Xi Grade + Live Racks)]
     + [Deep Research Lab (all existing pro modes preserved)].

ui/main.gd & ui/screens/dashboard_screen.gd (UPGRADED)
  └─ Core nav promotes `story` & unlocked `fund`; Lu Yuan Hero Desk Strip
     with unmistakable Next-Action CTA; dashboard declutter; floor pin toggle.
```

---

## 3. Detailed Work Packages

### WP `V21-1` — Pure-Core Living Floor Director & Micro-Theater (`core/floor_director.gd`)

#### Goal
Create a 100% pure, deterministic, UI-free state engine `SmaFloorDirector` (`core/floor_director.gd`) that drives **who is on the trading floor, what they are doing, what expression/emote they show, what badge floats overhead, and what 2-beat ambient micro-skits play**, directly synced to live market prices, `SmaRivals`, `SmaMindset`, `SmaQuests`, `SmaDeskBonds`, `SmaFund`, `SmaMandate`, `SmaStaffSkills`, `SmaQuantBots`, and narrative flags.

#### Character Roster & Presence Rules
All **8 named characters** have dedicated floor zones/seats (gracefully prioritized if viewport width is narrow so Lu Yuan + highest-priority actors are always visible):

| Actor ID | Floor Zone / Seat | Presence Rule | Primary Live Signal Source |
|---|---|---|---|
| `protagonist` | **Desk-04** (Left flagship workstation, always first priority) | Always present | Last fill (`buy`/`sell`/realized PnL), daily return, equity ATH, `SmaMindset` state (`calm`/`focused`/`euphoric`/`tilted`), active quest step |
| `lin_lan` | **Center Lead Desk** (moves beside Desk-04 during Ch.4 Black Friday storm!) | Always present | Chapter progress, Black Friday storm, new trophy/promotion, pending mentor diagnosis or `sq_lin_lan` |
| `gu_yan` | **Aggressive Short-Term Desk** (Right-center window seat) | Present from Day 0 onward (always visible on desktop; visible alongside Chen Xi & Lao Chen!) | `SmaRivals` Gu Yan `returnPct`, `todayPct`, `marginCalled`, `rank == 1`, active rival duel, narrative flags (`rival_mania`, `rival_margin_call`) |
| `chen_xi` | **Quant & Server Corner** (Beside Quant Server Rack) | Present from Day 0 onward | `SmaRivals` Chen Xi `returnPct`/`todayPct`, active `quantBots` running/filling, `sq_chen_xi` |
| `lao_chen` | **Value & Tea Seat** (Window-side quiet desk) | Present from Day 0 onward | `SmaRivals` Lao Chen steady return, market crash (`idx_chg <= -1.5%`) calm contrast, player discipline days, `sq_lao_chen` |
| `su_he` | **Risk Control Desk** (Near center-left divider) | Present from Day 1 onward (always highlighted on risk warnings, high concentration `>25%`, cash `<15%`, margin call, mandate/fund drawdown, Ch.3–4 storm) | Concentration, margin call, fund/mandate drawdown, stop-loss shield fills, `sq_su_he` |
| `zhou_heng` | **Macro Window / World-Clock Spot** | Present from Ch.2 onward, OR on any FOMC / inflation / macro regime shift day, OR once `sq_zhou_heng` unlocks | `SmaMacro` regime (`expansion`/`inflation`/`slowdown`), FOMC tomorrow, macro events, `sq_zhou_heng` |
| `wang` | **Client Lounge / Reception Area** (Beside elevator/trophy wall) | Present whenever `ch1_wang_enters` is ready/seen, OR any client mandate is active/inviting, OR fund has pending redemptions, OR Ch.4 Black Friday / aftermath, OR `sq_wang` is ready | Mandate PnL/drawdown/trust, redemption pressure, Black Friday crisis, `sq_wang` |

> **Important Layout Rule**: Replace the old `day % 3` single-visitor rotation! On desktop (`>= 1100px`), show **Lu Yuan + Lin Lan + Gu Yan + Chen Xi + Lao Chen + Su He** concurrently (plus **Zhou Heng** and **Mr. Wang** in their dedicated spots when active), cleanly spaced across the panoramic trading floor without overlap. On narrower widths (`840..1099px`), smoothly prioritize actors with active badges/reactions first so nothing overlaps or clips.

#### Pose, Emote & Badge Vocabulary (All Deterministic Strings)
- **`pose`**: `"idle"`, `"typing"`, `"cheer"`, `"brag"`, `"sweat"`, `"slump"`, `"sip_tea"`, `"alert"`, `"inspect"`, `"tilt"`, `"celebrate"`
- **`emote`**: `"none"`, `"coin"`, `"star"`, `"sweat"`, `"cloud"`, `"steam_red"`, `"alpha"`, `"tea"`, `"shield"`, `"warning"`, `"heart"`
- **`badge`**:
  - `"story_bang"` — Golden pixel `!` (character has a ready bond side-story or triggered story cue!)
  - `"risk_warn"` — Red pixel warning triangle (urgent margin call, fund/mandate drawdown breach risk, redemption alert, or Black Friday crisis!)
  - `"skill_bolt"` — Green pixel lightning bolt (for hired specialist with a ready active skill!)
  - `"bond_star"` — Cyan pixel star (character is off talk cooldown and ready for a bond chat or has an active side-quest step!)
  - `"guest_q"` — Warm amber `?` (random floor visitor encounter)
  - `"none"`

#### Live Reaction Triggers (`SmaFloorDirector.react_to_event`)
Must support structured reaction events stored in transient UI state (5.5s duration, zero save bloat):
1. **Player Trade Fill (`trade_filled`)**:
   - Buy/open (`realized == 0`): Lu Yuan `pose="typing"`, `emote="none"`, floating label `BUY <TICKER>`. If concentration `>30%`, Su He briefly switches to `pose="alert"`, `emote="warning"`.
   - Profitable close (`realized > 0`): Lu Yuan `pose="cheer"`, `emote="coin"` (or `"star"` if `>= $500` or `+5%`), floating `+$X`; Lin Lan nods (`emote="heart"`/`"star"`); if player overtakes Gu Yan, Gu Yan briefly shows `emote="sweat"`.
   - Loss close (`realized < 0`):
     - If triggered by a stop-loss / risk discipline (`stopTriggered` or loss `< 3%` equity): Lu Yuan `pose="inspect"`, Su He shows `emote="shield"` (praising risk discipline!).
     - If heavy loss (`<= -3%` equity or tilt rising): Lu Yuan `pose="sweat"`, `emote="cloud"`, Lao Chen shows `emote="tea"` (calming presence).
2. **Quant Bot Auto-Fill (`quant_bot_filled`)**:
   - Quant Server Rack flashes bright cyan/green; Chen Xi switches to `pose="cheer"` (profit) or `pose="inspect"` (entry/stop), `emote="alpha"` or `"coin"`, with a short micro-bubble (`<BotChip> <TICKER> +$X`).
3. **Rival Live State (`SmaRivals` synced each day & intraday)**:
   - Gu Yan `marginCalled == true` (for 5 sessions): `pose="slump"`, `emote="cloud"`, red flickering monitor on his desk!
   - Gu Yan `todayPct >= 2.5%` or leading player by `>= 4%`: `pose="brag"`, `emote="coin"`.
   - Gu Yan `todayPct <= -2.5%`: `pose="sweat"`, `emote="steam_red"`.
   - Chen Xi `todayPct >= 1.5%` or `rank == 1`: `pose="inspect"`, `emote="alpha"`.
   - Lao Chen during market drop (`idx_chg <= -1.2%`): `pose="sip_tea"`, `emote="tea"`.
4. **Story Chapter & Choice Reactivity**:
   - Chapter 3 storm gathering (`ch3_storm_gathering` seen or Ch.4 pre-Black Friday): sky darkens, Su He `pose="alert"`, Lin Lan shifts beside Lu Yuan, Wang paces in lounge (`pose="sweat"`).
   - Black Friday survived (`SmaBlackFriday.is_complete`): whole floor celebrates (`pose="celebrate"`, golden confetti + smiles) for that day!
   - Narrative flags from player choices (e.g. confronting Gu Yan, reassuring Wang, committing to Su He's risk guardrails) influence the character's living quote in both floor bubbles and `SmaFloorActorDialog`.

#### 2-Line Ambient Micro-Theater (`SmaFloorDirector.select_micro_skit`)
- Pure function that chooses at most **1 non-blocking 2-beat ambient dialogue skit** per trigger (e.g. Beat 1: Character A says a short <= 26-char quip for 3.5s → Beat 2: Character B replies for 3.5s):
  - At least **14 bilingual micro-skits** covering:
    1. Player big win (`gu_yan` ↔ `lin_lan`)
    2. Player disciplined stop-loss (`su_he` ↔ `protagonist`)
    3. Player heavy loss / tilt (`lao_chen` ↔ `protagonist`)
    4. Gu Yan bragging while leading (`gu_yan` ↔ `chen_xi`)
    5. Gu Yan margin call aftermath (`gu_yan` ↔ `lao_chen`)
    6. Chen Xi quant bot profitable fill (`chen_xi` ↔ `protagonist`)
    7. Market crash / bear stress (`su_he` ↔ `zhou_heng`)
    8. Market rally / bull day (`gu_yan` ↔ `lao_chen`)
    9. Mr. Wang mandate steady profit (`wang` ↔ `lin_lan`)
    10. Mr. Wang drawdown / panic (`wang` ↔ `su_he`)
    11. FOMC / macro regime shift (`zhou_heng` ↔ `chen_xi`)
    12. Chapter 3 crisis eve tension (`lin_lan` ↔ `su_he`)
    13. Black Friday survived celebration (`lin_lan` ↔ `wang`)
    14. Morning opening bell banter (`protagonist` ↔ `lin_lan`)
- Track shown skit IDs per day in transient session memory so skits feel fresh and never spam.

---

### WP `V21-2` — Living Pixel Trading Floor Stage & Compact Reaction Strip (`ui/components/pixel_office_banner.gd`)

#### Goal
Transform `SmaPixelOfficeBanner` from a semi-static backdrop into a lively, crisp, 100%-interactive 16-bit pixel trading room where **every character is instantly recognizable, reactive, and clickable**, and where **compact mode on `trade` STILL keeps Lu Yuan and coworker reactions alive**.

#### Concrete Visual & Interaction Specifications
1. **High-Recognition Protagonist Sprite (`PROTAGONIST_SPRITE`, Desk-04)**:
   - Replace the old brown-haired back-of-head `TRADER_SEATED` at Desk-04 with a bespoke **front / three-quarter seated chibi sprite of Lu Yuan** matching `assets/portraits/pixel/protagonist.png`:
     - Hair: dark navy-black (`#111c33` / `#243b63`)
     - Shirt: crisp white (`#f8fafc`) with **teal-green tie** (`#14b8a6`) and visible **silver ID badge** on chest
     - Expressive 2px eyes that blink, widen on cheer/alert, squint on sweat/tilt!
   - Support distinct animated frames for `typing` (hands tapping, monitor glow pulse), `cheer` (arms raised + jump 2px + pixel coin/star burst), `sweat` (drop beside temple + droop), `tilt` (red steam puffs), and `celebrate`.
   - Remove the duplicate `TRADER_SEATED` clone on the right workstation; replace that zone with **Chen Xi's Quant Desk + Quant Server Rack** and **Gu Yan / Lao Chen desks** so every desk belongs to a real person!
2. **Distinct Pixel Character Palettes & Props for All 7 Story NPCs**:
   - `lin_lan`: warm chestnut-brown hair, tailored navy-slate blazer, holding tablet; shifts near Desk-04 during Black Friday.
   - `gu_yan`: sharp auburn/dark-brown hair, crisp white shirt, bold red tie, dual high-beta charts; visibly **slumps head onto desk** with dark cloud + flashing red CRT when margin-called!
   - `chen_xi`: dark blue-black hair, distinct cyan-glint glasses (`#7dd3fc`), sky-blue cardigan/jacket beside live quant monitors & blinking server rack.
   - `lao_chen`: silver-gray hair, warm olive-green vest/tie, steaming porcelain teacup on desk.
   - `su_he`: sleek dark hair, crisp glasses, teal-trimmed risk blazer, holding a red/amber risk clipboard when warning.
   - `zhou_heng`: mature parted dark-gray hair, warm bronze/tan coat, standing near macro board / world clocks.
   - `wang`: salt-and-pepper hair, warm brown/charcoal suit, holding his briefcase / teacup in the reception/lounge zone.
3. **Pixel-Art Emote Bubbles & Floating PnL Popups**:
   - Draw clean 1px-outlined pixel speech/emote pips directly above the reacting actor (clipped safely inside the banner bounds, never colliding with the LED ticker bar!).
   - When `_on_fill(trade)` or `_on_bot_fill(event)` fires:
     - Parse `trade` (`action`, `ticker`, `qty`, `price`, `realized`, `stopTriggered`) and pass to `SmaFloorDirector.react_to_event(...)`.
     - Spawn a crisp **mini floating label** right above Lu Yuan's Desk-04 (e.g., `BUY APLA`, `+$1,420`, `-$310`, `STOP OK`) rising smoothly for 2.2s (instant static fade in `reducedMotion`).
   - Render active **2-line Micro-Theater** speech bubbles cleanly above the speaking actor (or in the bottom-right live speech box with that actor's pixel portrait!) so text is always crisp, readable, and never overflows the banner height.
4. **100% Complete Hit-Testing & Hover Nameplates**:
   - Store a dynamic `_actor_hits: Array[Dictionary]` rebuilt during layout/draw so **hit boxes are GUARANTEED 1:1 pixel-aligned with rendered sprites** at every window width (`840px` to `2560px`)!
   - Every rendered actor & interactive prop registers a hit rect:
     - `actor` (`protagonist`, `lin_lan`, `gu_yan`, `chen_xi`, `lao_chen`, `su_he`, `zhou_heng`, `wang`)
     - `specialist` (`role_id`: `research`, `quant`, `risk`, `trader`, `macro`, `operations`, `compliance`) — **fixes the unclickable pulsing `!` specialist bug!**
     - `quant_rack` (when bots exist or quant is unlocked)
     - `shop`, `honors`, `pet`, `guest`, `ticker`, `mentor` / `intel`
   - **Hover Feedback**:
     - Draw a clean 2px pixel highlight frame around the hovered actor/object.
     - Draw a crisp **pixel nameplate pill** near the hovered actor (clamped inside banner bounds) showing: `<Name> · <Live Stat or Status> · <Click Hint>` (e.g., `陆远 · 4号席 · 点击查看指引`, `顾言 · 今日 +6.2% · 点击互动`, `苏禾 · 风控提示 · 点击查看`, `量化机柜 · 2台运行 · 点击管理`).
5. **Upgraded Compact Mode (`compact_mode == true`, e.g., on `trade` screen!)**:
   - Increase `COMPACT_HEIGHT` slightly from `34.0` to `42.0` (verified single-row friendly on `1280×720` and `390×720`!) OR keep `38.0` so it stays sleek while showing **LIVE CHARACTER REACTIONS during trading**:
     - Left: Clickable **Lu Yuan mini pixel avatar (`26×26`) + live mood/emote pip** (flashes green/gold on profit, sweat/red on loss/tilt, clickable to open Lu Yuan's Desk Card!).
     - Middle: Live scrolling colored LED ticker tape (clickable per ticker).
     - Right: Active Coworker reaction / micro-skit capsule (with coworker portrait + live 1-line reaction, clickable to open that actor or target page) + `[展开交易室]` button (persists user preference if they click pin/expand so players who want the full animated room visible while trading can toggle it with 1 click!).
   - Also keep `390×720` mobile compact strip cleanly fitting within `390px` width with zero overflow or clipping!

---

### WP `V21-3` — Interactive Character Desk Cards & Lu Yuan Command Card (`ui/components/floor_actor_dialog.gd` + `ui/main.gd`)

#### Goal
Make clicking ANY character on the trading floor feel rewarding, immediate, and deeply tied to the game's RPG progression and live market state.

#### New Component: `SmaFloorActorDialog` (`ui/components/floor_actor_dialog.gd`)
Uses `SmaKit.modal_shell()` + `SmaKit.fit_modal()` (responsive from `1440×900` down to `390×720`, dark & light themes):

1. **Mode A — Clicking `protagonist` ("陆远 · 4号席工作台 / Lu Yuan · Desk-04")**:
   - **Left column**: Large animated pixel portrait (`assets/portraits/pixel/protagonist.png` + `SmaPortraitAnimator` mood synced to live mindset/PnL), Name (`display_player_name()`), Origin title (`protagonist.origin.*.title`), Career Rank & Chapter badge, Note Stage flavor line.
   - **Right column**:
     - **Mindset & Live Status Strip**: Composure meter + current mood badge (`沉着 / 专注 / 亢奋 / 上头`) + direct 1-click mindset recovery button (e.g. `深呼吸恢复心态`) if available and composure `< 85`!
     - **「此刻最建议做的事 / Next Recommended Action」 Hero Card**: Pulls from a unified `Game.next_player_guidance()` resolver (priority order: pending urgent risk/margin review → ready chapter/bond story → active opening desk / mandate / Black Friday milestone → current main quest step → suggested trade/quant action) with **1 unmistakable primary button** that closes the card and executes/navigates immediately!
     - Quick shortcuts row: `查看任务志` | `查看结局罗盘` | `查看职业档案`.
2. **Mode B — Clicking any of the 7 Story NPCs (`lin_lan`, `gu_yan`, `chen_xi`, `lao_chen`, `su_he`, `zhou_heng`, `wang`)**:
   - **Left column**: Large animated pixel portrait (`assets/portraits/pixel/<id>.png` + `SmaPortraitAnimator` expression matching their live floor mood!), Name, Role title, Bond Level bar (`Lv.0..3`, affinity `X/100`) & Lv.3 Perk preview.
   - **Right column**:
     - **Live Trading Room Status Panel** (tailored to each NPC!):
       - `gu_yan` / `chen_xi` / `lao_chen`: Live `SmaRivals` stats — Rank (`#1..#4`), Total Return %, Today %, Max Drawdown %, Margin Call status, and **clickable Top Holdings chips** (clicking e.g. `NVDO` jumps directly to `trade` with `NVDO` selected!).
       - `wang`: Active mandate capital/return/drawdown/trust OR client relationship status.
       - `su_he`: Live portfolio risk snapshot (Cash %, Concentration %, Margin status, Fund Drawdown).
       - `lin_lan`: Current Chapter & Main Quest progress summary.
       - `zhou_heng`: Current Macro Regime (`expansion`/`inflation`/`slowdown`), Policy Rate, Next FOMC countdown.
     - **Living Contextual Dialogue Box**: A sharp, personality-rich quote generated by `SmaFloorDirector.actor_dialogue(actor_id, context)` reflecting **today's market + their own live P&L + recent story flags/choices** (so if Gu Yan just margin-called, or just beat you by `+8%`, or you argued with him in Ch.2, he actually talks about THAT!).
     - **Direct Action Buttons (2–3 crisp actions)**:
       1. If a ready bond personal story or character-linked story is available: **Gold Primary CTA — `★ 开启专属剧情`**, launching the story immediately!
       2. **Bond Chat (`◆ 聊聊近况 (+12 羁绊)` / cooldown badge)**: calls existing `Game.talk_bond_character(actor_id)` directly from the floor without hunting through `story -> bonds`!
       3. **Character-Signature Action**:
          - `gu_yan` → `查看风云榜 / 实盘对决` (`dashboard` rivals or active duel)
          - `chen_xi` → `前往量化机房` (`quant`)
          - `su_he` → `打开风控与持仓` (`portfolio` or `fund` risk)
          - `lin_lan` → `打开导师诊断` (`SmaOfficePopupDialog("mentor")`) or `任务志` (`story`)
          - `lao_chen` → `选股与价值筛选` (`screener`)
          - `zhou_heng` → `宏观与多资产` (`macro`)
          - `wang` → `查看受托专户 / 基金客户` (`fund` or mandate view)
3. **Clicking a Hired Specialist (`hotspot_clicked("specialist", {"role": role_id})`)**:
   - If their active desk skill (`SmaStaffSkills`) is ready: **immediately execute `Game.use_staff_skill(role_id)`** right on the floor with pixel spark burst, `"skill_cast"` SFX, and a rich toast showing the exact intel/effect!
   - If on cooldown: show toast with remaining cooldown days + button/option to inspect Team in `fund`.
4. **Clicking the Quant Server Rack (`hotspot_clicked("quant_rack", {})`)**:
   - Navigate directly to `quant` (My Quant Rack tab) with subtle `"pixel_click"` feedback!

---

### WP `V21-4` — Gamified Personal Quant: Strategy Chips, Chen Xi Pre-Flight Grade & Live Server Racks (`core/quant.gd`, `core/quant_bots.gd`, `app/bot_controller.gd`, `ui/screens/quant_screen.gd`)

#### Goal
Make **Personal Quant** feel like an addictive, approachable, deeply rewarding **pixel strategy-chip & automated trading rack game** — while keeping 100% of the real quantitative backtest/optimization/factor/regression/ML engine intact in a clean second tab!

#### 1. Pure Core Enhancements (`core/quant.gd` & `core/quant_bots.gd`)
- **Strategy Chip Catalog (`SmaQuantBots.CHIP_META`)**:
  - Give all 5 bot strategies rich game-facing metadata:
    - `ma_cross` → **趋势猎手 / Trend Hunter** (`chipColor: "#38bdf8"`, `bestRegime: "trending"`, `weakRegime: "choppy"`, default backtest mapping `smaCross`)
    - `rsi_rebound` → **抄底弹簧 / Dip Spring** (`chipColor: "#4ade80"`, `bestRegime: "oscillating"`, `weakRegime: "downtrend"`, mapping `rsiReversion`)
    - `boll_revert` → **布林捕手 / Band Catcher** (`chipColor: "#fbbf24"`, `bestRegime: "range"`, `weakRegime: "breakout"`, mapping `rsiReversion`/band backtest)
    - `momentum_break` → **动量突击 / Momentum Rush** (`chipColor: "#f97316"`, `bestRegime: "bull_wave"`, `weakRegime: "whipsaw"`, mapping `momentum`)
    - `pairs_spread` → **双龙配对 / Twin Pairs** (`chipColor: "#a855f7"`, `bestRegime: "sector_diverge"`, `weakRegime: "correlation_break"`, pairs spread preview)
- **Chen Xi's Recommended Targets (`SmaQuant.recommend_targets(exchange_state, strategy_id, limit := 3)`)**:
  - Deterministic, fast scanner over active non-delisted companies using recent daily bars (20–60 bars):
    - `ma_cross` / `momentum_break`: scores smooth trend slope + positive momentum + healthy liquidity;
    - `rsi_rebound` / `boll_revert`: scores oversold RSI / lower-band mean-reversion setups with non-collapsing fundamentals;
    - `pairs_spread`: scores same-sector pairs with strong historical correlation and wide current z-score spread!
  - Returns top 3 entries `{ticker, pairTicker, score, reasonKey, reasonParams}` so players NEVER have to blindly guess from 100 tickers!
- **Pre-Flight Grade & Chen Xi Verdict (`SmaQuant.grade_strategy_check(backtest_result)`)**:
  - Deterministic grade calculation returning `{grade: "S"|"A"|"B"|"C", score: 0..100, verdictKey, overfitRisk: bool, recommendedStopPct: float}`:
    - `S` (`>= 82`): Strong Sharpe (`>= 1.4`), positive excess return vs buy-and-hold, controlled drawdown (`<= 12%`), enough trades (`>= 3`), no overfit warning.
    - `A` (`65..81`): Solid positive risk-adjusted edge.
    - `B` (`45..64`): Usable with caution / tight stop-loss recommended.
    - `C` (`< 45`): Weak fit on this ticker — Chen Xi advises switching chip or ticker!
- **Bot Progression & Leveling (`SmaQuantBots`)**:
  - Persist cleanly inside each bot dictionary (100% `SAVE_VERSION = 1` compatible with safe defaults in `normalize_store`):
    - `"xp": int` (gained on every completed round-trip trade: `+25` base, `+40` bonus on profitable close, `+10` on disciplined stop-loss)
    - `"level": int` (`1` = 原型脚本 / Prototype `0..99 XP`, `2` = 实盘算法 / Live Engine `100..249 XP`, `3` = 旗舰引擎 / Flagship Algo `250+ XP`)
    - `"grade": String` (`"S"|"A"|"B"|"C"|""` from its pre-flight inspection!)
    - `"fundLinked": bool` (optional bridge to Formal Fund sub-allocation!)
  - Concrete Lv.2 / Lv.3 gameplay perks (balanced, transparent, fair):
    - `Lv.2`: `-15%` bot execution fee/slippage friction + unlocks Fund Sub-Strategy linking (alongside `A`/`S` grade);
    - `Lv.3`: `-30%` bot execution friction + `maxBudget` raised up to `\$60,000` + gold pixel crown LED on the rack card!
- **Fund Quant Sub-Strategy Bridge (`app/bot_controller.gd` + `core/fund.gd`)**:
  - When Formal Fund is active, players can toggle `link_quant_bot_to_fund(bot_id, enabled)` for up to **2** qualified bots (`grade in ["S", "A"]` OR `level >= 2`).
  - When a fund-linked bot generates a real signal on `step`, it also executes a bounded, risk-checked mirrored fund sleeve trade (capped at `10%` of fund cash / respecting fund concentration & short rules) and tags the trade in fund attribution/journal, while granting `+15` bonus toward `quantDepth` in `SmaQuests.ending_compass`!
- **Live Floor Signal (`Game.quant_bot_filled`)**:
  - Emit `quant_bot_filled(event)` whenever a bot buys, sells, takes profit, or triggers a stop-loss so `SmaPixelOfficeBanner` flashes the Server Rack LEDs, makes Chen Xi pop an excited bubble, and spawns `SmaPixelFx` coin/alpha particles!

#### 2. Redesigned 2-Tab `SmaQuantScreen` (`ui/screens/quant_screen.gd`)
- **Top Header + Mode Switcher**:
  - Clean 2-tab bar with **strict single-active highlight**:
    1. **`我的量化机房 / My Quant Rack`** (Default landing tab!)
    2. **`深度研究实验室 / Deep Research Lab`** (Contains all 5 existing pro modes: Backtest / Optimize / Factor / Regression / ML — zero features removed!)
- **Tab 1 (`我的量化机房`) Flow — 3 Clear Visual Steps**:
  1. **活体机柜区 (Active Quant Server Racks)**:
     - Summary header: Active Racks (`used / maxSlots`), Total Live Bot PnL, Today's Auto-Trades, and Fund-Linked Count.
     - Each deployed bot is rendered as a crisp **pixel server-rack card**: animated/colored status LED (`● 盯盘中` / `▲ 持仓浮盈` / `■ 止损休眠` / `◇ 已暂停`), Strategy Chip badge + **Grade Stamp (`S/A/B/C`)** + **Level bar (`Lv.1 → Lv.2 → Lv.3`)**, ticker (clickable to open chart!), budget & realized+unrealized PnL, latest signal reason in plain language, and action row (`手动跑一步` / `暂停/恢复` / `接入基金子策略` / `平仓拆机`).
  2. **策略芯片选台 (5 Strategy Chip Cards)**:
     - Responsive grid (`3` cols desktop / `1` col mobile) of the 5 tactile chip cards showing pixel accent strip, Nickname, Playstyle, Best Market, Watch-Out Weakness, and selected highlight.
  3. **陈曦精选 + 3 秒实盘体检 + 一键上机 (Configurator & Pre-Flight Inspector)**:
     - Clicking **`★ 陈曦精选推荐`** immediately lists 3 clickable recommended ticker pills with reason tags; clicking a pill fills the target ticker (and pair ticker for `pairs_spread`)!
     - Clean budget (`\$5k / \$10k / \$20k / \$30k`) & stop-loss (`4% / 6% / 8% / 12%`) pills + direction toggle.
     - **`1. 实盘体检试跑` button** → Runs fast backtest and displays a crisp **Chen Xi Inspection Card** with: Chen Xi pixel portrait, large colored **Grade Stamp (`S` Gold / `A` Teal / `B` Blue / `C` Red)**, Return vs Benchmark, Max Drawdown, Overfit check, Chen Xi's plain-language commentary, AND a bright primary **`2. 装入机柜 · 启动实盘`** button!
- Preserve existing control names / compatibility paths so existing unit/integration tests keep passing (update any quant integration assertions cleanly if needed).

---

### WP `V21-5` — Clear "What To Click Next" UX, Nav De-Clutter & Daily Close Battle Report (`ui/main.gd`, `ui/screens/dashboard_screen.gd`, `ui/components/close_recap_dialog.gd`)

#### Goal
Eliminate "I don't know what I look like or what I should click next" by giving the player an unmistakable core loop: **Enter Room → See Lu Yuan & Clear Next Action → Trade / Talk / Run Quant → Close Day Battle Report → Next Day**.

#### 1. Sidebar & Core Navigation De-Clutter (`ui/main.gd`)
- Update `CORE_NAV` so the game's true core loop is ALWAYS immediately visible without opening collapsed folders:
  - `["dashboard", "market", "trade", "portfolio", "story", "fund", "quant", "career"]` (or keep `news` accessible via dashboard/topbar/research group; ensure `1440×900` and `1280×720` sidebar fits cleanly without awkward scroll overflow!).
  - Wait: check if `tests/integration.gd` checks exact `CORE_NAV` membership or legacy nav mode — inspect `test_legacy_nav_mode` and mobile `32/32` screen checks before changing `NAV_GROUPS` so ALL 27 screens remain accessible and every test stays green!
- Add crisp **semantic indicator pips** (drawn safely with BMP `●` / `★` / count text, no emoji!) on `story` (unread quest/story), `fund` (active mandate/redemption/fund alert), and `quant` (active bot alert) so players immediately notice where new gameplay awaits.

#### 2. Homepage「陆远今日桌面」(`ui/screens/dashboard_screen.gd`)
- **Top Hero Card — Lu Yuan Desk Strip (`DashboardHeroCard`)**:
  - Replaces the bare text-only `_render_header()` with a crisp, compact RPG protagonist strip:
    - Left: Lu Yuan pixel portrait (`assets/portraits/pixel/protagonist.png`, `48×64` nearest-neighbor, clickable to open Lu Yuan's Desk-04 Card!) + Greeting + Name + Origin badge + Career Rank + Live Mindset pill.
    - Right: **Primary Next-Action Pill / CTA** from `Game.next_player_guidance()` (clearly stating *what to do right now in 1 short sentence* + 1 green primary button to jump right there!).
- **Clean Section Hierarchy (No More 12-Card Spreadsheet Wall)**:
  - **Above the fold (Core Loop)**:
    1. Lu Yuan Hero Strip (Who I am + What to click next)
    2. Active Urgent / Chapter Card (Opening Desk / Mandate Invite / Black Friday — only the relevant one)
    3. Action Inbox (ONLY shown prominently when non-empty; collapses to a sleek 1-line "今日暂无紧急事项" bar when empty!)
    4. Live 4-Trader Standings (`RivalLeaderboard`) + Portfolio Snapshot side-by-side
  - **Below the fold (Collapsible "更多盘面简报 / More Desk Briefs" drawer, collapsed by default on clean calm days unless an item is urgent)**:
    - Theme Wave, Mindset detail card, Market Pulse, Recent Activity, Corporate Actions, Review Summary — still 100% accessible with 1 click (and `show_first_trade_review` / tests auto-expand if needed!).

#### 3. Daily Close Pixel Battle Report (`ui/components/close_recap_dialog.gd`)
- Add setting `settings["autoCloseRecap"]` (default `true`, normalized cleanly in `Game` & exposed as a toggle in `settings_screen.gd`).
- Trigger conditions (strictly guarded so it NEVER blocks tests, autoplay, or fast-forward!):
  - Fires when a normal interactive trading session closes via `step_day()` or live clock reaching close, **ONLY WHEN**:
    - `settings.get("autoCloseRecap", true) == true`
    - NOT `is_fast_forwarding()`
    - NOT `sandbox_mode` and NOT `daily_sprint_active`
    - NOT `is_cutscene_active()` and NOT `narrative.is_active()` (if a story/cutscene triggers on the new day, story takes priority and recap remains readable on dashboard without stacking modals!)
    - NOT `DisplayServer.get_name() == "headless"` UNLESS explicitly opened via `main.open_close_recap()` (so headless tests can explicitly test opening/closing it without breaking existing multi-day headless tests!).
- **Battle Report Layout** (snappy, readable in 3 seconds, dismissible via `Space`, `Enter`, `Esc`, or button click):
  - Header: `第 X 日收盘战报 / Day X Close Report` + Grade badge (`★ 大胜` / `▲ 稳健盈利` / `● 平盘守纪` / `▼ 回撤复盘`).
  - **4 Crisp Metrics**: Today's Equity Delta (`+$X / +Y%`), Best & Worst Trade of the day (or "今日空仓观望"), Rival Standing Delta (`第 2 名 ▲+1` vs Gu Yan / Chen Xi / Lao Chen), Quant Bots Harvest (if active).
  - **Live Coworker Comment**: One relevant coworker's pixel portrait (e.g., Lin Lan on big win, Su He on clean stop-loss or drawdown warning, Gu Yan when you overtake him, Chen Xi when bots earn, Lao Chen on steady discipline) + 1 sharp bilingual sentence commenting on TODAY's actual numbers!
  - **Tomorrow's Look-Ahead**: Next upcoming catalyst (earnings, FOMC, mandate deadline, or active main quest hint) + 2 buttons: `查看明日看点` (if catalyst exists) and **`继续下一日 (Space)`** (primary).
  - Also add a `"查看昨日战报"` button on Dashboard's close recap card so players can re-open it anytime (and headless integration tests can verify it cleanly!).

---

### WP `V21-6` — Automated Tests, Multi-Resolution Visual Acceptance & Docs (`v2.1.0`)

#### Automated Unit Tests (`tests/test_living_floor_and_quant_v21.gd`, registered in `tests/run_tests.gd`)
1. `SmaFloorDirector`:
   - All 8 story characters have valid metadata, palettes, and deterministic presence rules across Chapters 1–4.
   - Trade fill reactions produce distinct Lu Yuan poses/emotes for buy, profitable close, disciplined stop-loss, heavy loss, and tilt.
   - Rival live states drive distinct poses/emotes for Gu Yan bragging (`todayPct >= 2.5%` / leading), Gu Yan margin-called (`pose == "slump"`, `emote == "cloud"`), Chen Xi outperforming (`emote == "alpha"`), and Lao Chen calm during crash (`emote == "tea"`).
   - Micro-theater selects valid bilingual 2-beat skits without repeating on the same day, with zero Emoji / forbidden codepoints.
   - `Game.next_player_guidance()` returns deterministic non-empty guidance across Day 0, Mandate Day, Fund Active, and Chapter 4.
2. Gamified Personal Quant:
   - All 5 strategy chips have valid `CHIP_META` and bilingual strings.
   - `SmaQuant.recommend_targets()` returns valid, non-delisted tickers for all 5 strategies (including valid `pairTicker` for `pairs_spread`).
   - `SmaQuant.grade_strategy_check()` accurately grades strong (`S`/`A`), medium (`B`), and weak (`C`) backtests.
   - Bot XP & Leveling (`Lv.1 → Lv.2 → Lv.3`) persists through `SAVE_VERSION = 1` serialize/deserialize; legacy saves without `xp`/`level`/`grade`/`fundLinked` normalize cleanly to defaults.
   - Fund sub-strategy linking respects qualification (`A`/`S` or `Lv.2+`), max 2 linked bots, and bounded fund position sizing.
3. I18n parity check: 100% key/placeholder match, zero forbidden glyphs across all new keys.

#### Automated Integration & Visual Verification (`tests/integration.gd` + `tests/screenshot.gd`)
1. Add `_check_v21_living_floor_and_quant(main, failures)` in `tests/integration.gd`:
   - Verify `SmaPixelOfficeBanner` registers real non-empty hit boxes for Lu Yuan, present story NPCs, hired specialists with ready skills, and quant server rack.
   - Verify clicking Lu Yuan opens `SmaFloorActorDialog` in `"protagonist"` mode with Next-Action button; clicking Gu Yan / Lin Lan / Wang opens NPC card with live status & bond talk button; clicking a ready hired specialist triggers their skill!
   - Verify `trade` screen compact mode renders Lu Yuan mini avatar + reaction strip cleanly within desktop (`1440×900`, `1280×720`) AND mobile (`390×720`) bounds.
   - Verify `SmaQuantScreen` defaults to `My Quant Rack` tab, Chen Xi recommendations populate tickers, Pre-Flight inspection shows `S/A/B/C` badge, deploying creates a rack card, and switching to `Deep Research Lab` preserves all 5 pro modes.
   - Verify `SmaCloseRecapDialog` opens cleanly via `main.open_close_recap()`, displays metrics & coworker comment without clipping on `1440×900`, `1280×720`, and `390×720` (`zh_CN` & `en`), and closes cleanly.
2. Extend `tests/screenshot.gd` to capture & visually inspect PNGs across `1440×900`, `1280×720`, `390×720`, `zh_CN`/`en`, `dark`/`light`:
   - `dashboard_v21` (expanded Living Floor with 8 characters + Lu Yuan Hero Strip)
   - `floor_actor_protagonist` (Lu Yuan Desk-04 Command Card)
   - `floor_actor_gu_yan` (Gu Yan interactive card with live holdings/mood)
   - `trade_compact_reaction` (Trade screen with Lu Yuan + coworker compact reaction strip visible!)
   - `quant_rack_v21` (My Quant Rack with 5 Strategy Chips, Chen Xi S/A/B/C Inspection, and Active Server Racks)
   - `close_recap_v21` (Daily Close Pixel Battle Report)
3. Update `project.godot`, `export_presets.cfg`, `CHANGELOG.md`, `README.md`, `README.en.md` for `v2.1.0`.

---

## 4. Acceptance Checklist (Must All Be True Before Reporting Done)

- [ ] Lu Yuan at Desk-04 matches `assets/portraits/pixel/protagonist.png` (dark navy hair, white shirt, teal tie, ID badge) and reacts visibly to buys, profits, losses, stop-losses, and tilt.
- [ ] All 7 story NPCs (`lin_lan`, `gu_yan`, `chen_xi`, `lao_chen`, `su_he`, `zhou_heng`, `wang`) appear on the trading floor per chapter/event rules with distinct pixel art, live P&L/risk expressions, hover nameplates, and clickable `SmaFloorActorDialog` cards.
- [ ] Hired specialists with ready skills are clickable directly on the floor and trigger their skills.
- [ ] `trade` screen compact bar keeps Lu Yuan's live mini-avatar & coworker reaction visible (plus 1-click expand toggle).
- [ ] `SmaQuantScreen` defaults to `My Quant Rack` with 5 strategy chips, Chen Xi picks, S/A/B/C inspection, leveling live racks, floor server-rack linkage, and fund sub-strategy option; all 5 pro research modes remain intact in Tab 2.
- [ ] Homepage hero strip clearly shows Lu Yuan + unmistakable Next Action CTA; daily close battle report works cleanly and never blocks headless/autoplay/fast-forward.
- [ ] Unit tests (`run_tests.gd`), Integration test (`integration.tscn`), and 45-day Autoplay (`autoplay_smoke.tscn`) ALL PASS with zero failures.
- [ ] Rendered screenshots inspected across desktop & `390×720` mobile in both `zh_CN` and `en`, dark and light themes — zero clipping, zero overlap, zero missing glyphs.
- [ ] `SAVE_VERSION = 1` preserved, `core/` free of UI dependencies, `git diff --check` clean, all changes kept local (no stage/commit/push).
