# Farview Trading Floor (`v2.3.0`) — Full-Arc Era Stories, Living Walking Floor, 7 Character Side-Story Pixel CGs & Ceremony Audio/FX Plan

> **Document Purpose**: Complete, Codex/GPT-executable implementation specification for **`v2.3.0`**.
> **Prerequisite**: Builds cleanly on `v2.2.0` (`b2677fa`).
> **Core Goal**: Elevate the three remaining pure-game-quality ceilings:
> 1. **Full-Arc Era Storytelling**: Carry all **6 Career Presets** (`standard`, `bootstrap`, `whipsaw`, `high_rates`, `crisis_gauntlet`, `iron_fiduciary`) from opening hooks all the way through **Chapters 2–4, Black Friday, Graduation, Epilogue, Credits & Legacy Era Medals**.
> 2. **Truly Alive Walking Trading Floor**: Upgrade the 8-character trading floor from seated poses to **ambient aisle walking & visits** (Lin Lan patrolling to Desk-04, Mr. Wang entering the reception lounge, Gu Yan pacing/boasting on streaks) PLUS **direct overhead live P&L mini-bubbles** above NPCs (`+12.4%`, dark margin-call smoke, alpha pulse, steaming tea).
> 3. **7 Character Side-Story PC-98 Pixel CGs + Climax Stamp Ceremony & Audio Depth**: Create **7 bespoke `320×180` PC-98 pixel-art CG illustrations** for all 7 colleagues' personal side stories (displayed live during climax dialogue nodes + collectible in the cross-save Gallery), paired with tactile **S/A/B/C & Close-Report pixel stamp slam animations, graded SFX, and richer chapter/climax audio feedback**.

---

## 0. Non-Negotiable Engineering & Quality Gates

1. **Target Version**: Bump `config/version` in `project.godot` (plus `export_presets.cfg`, `CHANGELOG.md`, `README.md`, `README.en.md`) from `v2.2.0` to `v2.3.0`.
2. **Save Backward Compatibility (`SAVE_VERSION = 1`)**:
   - Keep `Game.SAVE_VERSION := 1`.
   - New legacy archive fields (`unlockedCharacterCgs`, `eraMedals`) MUST normalize cleanly to `[]` / `{}` on older saves and migrate retroactively from already-completed `bonds.completedStories` and archived `legacy.runs`!
   - `standard` preset determinism and 45-day autoplay checkpoints MUST remain **100% zero-drift**.
3. **Architecture Boundary**:
   - `core/` MUST remain **100% free of UI / `Node` / `Control` / `SceneTree` dependencies** (`RefCounted` only).
4. **Localization & Font Safety (`tests/test_i18n.gd`)**:
   - **100% key and placeholder parity** between `locales/zh_CN.json` and `locales/en.json`.
   - **STRICTLY FORBIDDEN**: Unicode Emoji, codepoints `> 0xFFFF`, `0xFE0F`, `0x26A0`, `0x26A1`, or any glyph absent from the bundled GB2312 Fusion Pixel fonts.
   - All floor bubbles/stamps use crisp pixel primitives + verified BMP symbols (`★`, `◆`, `●`, `▲`, `▼`, `!`, `?`, `+`, `-`, `%`).
5. **Pixel Art Asset Discipline (`assets/cg/`)**:
   - Every new character CG plate MUST be a real, cohesive **16-bit PC-98 pixel-art illustration** (`320×180`, `FORMAT_RGB8` PNG, `< 65 KB` per image, matching `assets/cg/*.png` and `assets/portraits/pixel/*.png`, **ZERO baked-in AI text gibberish**).
   - Delete any temporary raw image generation workspace/files before finishing (never leave `generated_images/` in repo).
   - Update `tests/test_protagonist_and_cutscenes.gd` plate count & budget assertions cleanly (`11` cinema plates + `7` character CG plates = `18` plates, total `< 1,200,000` bytes).
6. **Mandatory Verification Before Finishing**:
   - Unit tests: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
   - Integration test: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
   - 45-day autoplay smoke: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
   - Multi-resolution visual screenshot verification (`1440×900`, `1280×720`, `390×720`, `zh_CN` & `en`, `dark` & `light`) with direct PNG inspection.
   - `git diff --check` clean; keep all changes **local and uncommitted** per `AGENTS.md`.

---

## 1. Detailed Work Packages (`V23-1` .. `V23-5`)

### WP `V23-1` — Full-Arc Era Storytelling & Legacy Era Medals (`data/stories/*.json`, `core/endgame.gd`, `core/floor_director.gd`, `ui/components/cutscene_player.gd`, `ui/screens/story_screen.gd`)

#### Goal
Make all **6 Career Presets** (`standard`, `bootstrap`, `whipsaw`, `high_rates`, `crisis_gauntlet`, `iron_fiduciary`) resonate narratively from **Chapter 1 all the way through Black Friday, Graduation, Epilogue, Credits, and the Cross-Save Legacy Archive** — not just Day 0–2!

#### Concrete Specifications
1. **Mid-Game & Climax Era Reactions (`text_by_flag` with `preset_id`)**:
   - Enrich the following key story scripts (leaving `standard` default text 100% untouched for zero regression!):
     - `data/stories/ch2_old_fund_rumor.json`: Add `preset_id` variants referencing why the old fund rumor hits differently in this era (e.g., `iron_fiduciary` links directly to the strict covenant; `bootstrap` contrasts your $30k climb against old reckless leverage; `high_rates` connects to funding squeeze; `whipsaw` to rumor-driven whip-saws; `crisis_gauntlet` to overnight brokerage failures).
     - `data/stories/ch3_storm_gathering.json`: Add `preset_id` variants on Zhou Heng / Su He's storm warning matching the active era's macro tension.
     - `data/stories/black_friday.json`: Add `preset_id` variants on Lin Lan's crisis opening & survival verdict acknowledging the exact era pressure you weathered.
     - `data/stories/ch4_aftermath_verdict.json`: Add `preset_id` commentary from Wang / Lin Lan on surviving the era.
     - `data/stories/graduation.json` & `data/stories/graduation_unfunded.json`: Add `preset_id` recognition lines on completing your career in that regime.
     - `data/stories/epilogue.json`: Add an era epilogue block (`text_blocks_by_flag` or `text_by_flag`) celebrating the specific era you conquered alongside your ending and origin!
2. **Floor Colleague Mid/Late-Game Era Awareness (`core/floor_director.gd`)**:
   - Extend `actor_dialogue(id, ctx)` so non-standard presets also trigger subtle era commentary from `zhou_heng` (`high_rates` / `crisis_gauntlet`), `gu_yan` (`whipsaw` / `bootstrap`), and `su_he` (`iron_fiduciary` / `crisis_gauntlet`) when no higher-priority storm/margin/lead condition overrides them.
3. **Cross-Save Era Conquest Medals (`core/endgame.gd` + `cutscene_player.gd` + `story_screen.gd`)**:
   - Add pure `SmaEndgame.ERA_MEDALS` mapping each of the 6 presets (`standard`, `bootstrap`, `whipsaw`, `high_rates`, `crisis_gauntlet`, `iron_fiduciary`) to an Era Conquest Medal (`id`, `titleKey`, `descKey`, `colorHex`).
   - Persist `unlockedEraMedals: Array[String]` inside `legacy` (`SAVE_VERSION = 1` safe; automatically backfills from any existing `legacy.runs` entries on `normalize_legacy()`!).
   - Display the completed **Era Badge** on the **Graduation Credits Screen** (`ui/components/cutscene_player.gd`) AND add a crisp **6-Era Conquest Medal Strip** inside `story_screen.gd`'s **Ending Compass (`结局罗盘`)** tab so NG+ players see every financial era they have conquered!

---

### WP `V23-2` — Truly Alive Walking Trading Floor & Direct Overhead P&L Bubbles (`core/floor_director.gd`, `ui/components/pixel_office_banner.gd`)

#### Goal
Upgrade the top pixel trading room from "actors fixed on seats switching emotes" into a **living Kairosoft-grade animated floor** where colleagues walk aisles, visit Desk-04, and pop crisp real-time P&L / reaction bubbles directly above their heads!

#### Concrete Specifications
1. **Deterministic Ambient Aisle Walking & Visits (`SmaFloorDirector` + `SmaPixelOfficeBanner`)**:
   - Pure deterministic visit scheduler `SmaFloorDirector.active_stroll(ctx, clock_sec)` (respects `reducedMotion == true` by keeping actors cleanly seated at home seats!):
     - **Lin Lan Patrol**: Periodically walks smoothly along the floor aisle from her seat to stand beside Lu Yuan's Desk-04, nods / checks monitors for ~3.5s (showing a tiny approval/check emote), then walks back.
     - **Gu Yan Pacing / Boasting**: When Gu Yan is leading (`c.lead`) or on a hot day (`todayPct >= 2.0%`), he periodically steps into the aisle near Desk-04 doing a confident pace + coin glint before returning; when margin-called (`c.margin`), he stays slumped at his desk with dark smoke puffs!
     - **Mr. Wang Arrival / Pacing**: When Mr. Wang is present in the Client Lounge, he strolls gently between elevator/lounge and desk edge (pacing faster with sweat drops during drawdown panic; nodding calmly with teacup when mandate is green!).
     - **Lao Chen Tea Break**: Occasionally walks calmly toward the plant/window with his steaming teacup during volatile market swings.
   - Smooth 2-frame pixel walking cycle (`walk_step = int(elapsed * 5.0) % 2`) with leg/arm pixel shifts, clamped strictly inside the floor aisle bounds so walking sprites NEVER collide with the left wall, LED ticker, or right speech bubble!
   - **Hit-Testing Stays 1:1 Locked**: `_actor_hits` tracks each actor's **current rendered position** so clicking a walking character works seamlessly at every frame!
2. **Direct Overhead Live P&L & Reaction Mini-Bubbles**:
   - In addition to pixel emote pips and the bottom-right dialogue box, render crisp, compact **overhead micro-bubbles** directly above reacting NPCs (non-overlapping, clamped inside banner bounds, never obscuring the LED ticker):
     - **Gu Yan / Chen Xi / Lao Chen live performance tags** when notable (`abs(todayPct) >= 1.5%` or margin-called):
       - e.g., Gu Yan on a rally: gold-bordered `+8.4%!` floating tag; on margin call: red-bordered `追保!` / `CALL!` with animated dark pixel smoke puffs!
       - Chen Xi on alpha streak / bot profit: cyan-bordered `α +2.4%` or `BOT +$X`!
       - Lao Chen on crash day (`idx <= -1.2%`): soft green-bordered `喝茶` / `TEA` with rising pixel steam!
     - **Ambient 2-Beat Micro-Theater Over Heads**: When a 2-beat micro-skit plays on desktop expanded floor (`width >= 1080`), draw a sleek mini speaker indicator arrow / highlight pulse over the speaking actor's head while their portrait + full crisp line renders in the bottom-right speech box so the player's eye instantly connects **WHO on the floor is talking**!
   - Preserve crisp `390×720` mobile grid & compact trade reaction strip with ZERO overlap or clipping.

---

### WP `V23-3` — 7 Character Side-Story PC-98 Pixel CGs + Dialogue CG Stage + Character CG Gallery (`assets/cg/char_*.png`, `data/stories/*.json`, `ui/components/dialogue_panel.gd`, `ui/screens/story_screen.gd`, `core/protagonist.gd`)

#### Goal
Give all **7 colleagues' personal side stories** a genuine **visual-novel climax illustration** — 7 real `320×180` PC-98 pixel-art CG plates matching `assets/cg/*.png` — displayed live inside the story scene when the climax arrives and permanently collectible in the cross-save Gallery!

#### 1. 7 Bespoke `320×180` PC-98 Pixel-Art CG Plates (`assets/cg/`)
All 7 PNGs MUST be `320×180`, `FORMAT_RGB8`, `< 65 KB` each, cohesive PC-98 pixel art with crisp Bayer dithering, ZERO baked-in gibberish text:

| File Path | Side Story ID | Character & Climax Scene Composition |
|---|---|---|
| `assets/cg/char_lin_lan.png` | `lin_lan_partner_talk` | Night trading floor glass window overlooking harbor lights; Lin Lan leaning beside Desk-04 handing Lu Yuan an old bound risk ledger under warm amber desk lamp. |
| `assets/cg/char_gu_yan.png` | `gu_comeback` | Dusk rooftop / stairwell balcony outside Farview Tower; Gu Yan without his tie, holding two cold coffee cans with Lu Yuan looking over the glowing city skyline after his margin-call lesson. |
| `assets/cg/char_chen_xi.png` | `chen_factor_lab` | Midnight quant server corner bathed in cool cyan CRT glow; Chen Xi (glasses reflecting stepped alpha curves) and Lu Yuan debugging strategy chips beside blinking server racks. |
| `assets/cg/char_lao_chen.png` | `lao_chen_crash_tea` | Quiet vintage teahouse booth during rain; Lao Chen calmly pouring golden oolong tea into porcelain cups while a pocket ticker glows red beside an open value notebook. |
| `assets/cg/char_su_he.png` | `su_he_stress_test` | Farview risk-control war room; Su He standing in front of multi-monitor red/teal drawdown stress grids with her clipboard, calm and razor-focused beside Lu Yuan. |
| `assets/cg/char_zhou_heng.png` | `zhou_heng_cycle_notes` | Rainy study table beneath world clocks; Zhou Heng laying out decades-old handwritten macro rate-cycle charts and newspaper clippings under a warm green banker's lamp. |
| `assets/cg/char_wang.png` | `wang_tea_and_ledger` | Sunlit Farview reception lounge; Mr. Wang smiling with quiet relief as he sets the neatly reconciled pension statement beside two steaming teacups and his worn leather briefcase. |

#### 2. Live CG Display Inside `SmaDialoguePanel` (`ui/components/dialogue_panel.gd`)
- Support optional `"cg": "res://assets/cg/char_<id>.png"` (plus optional subtle `"cgEffects"` like `steam`, `rain`, `particles`, `serverLeds`) on climax nodes of the 7 side stories in `data/stories/*.json`:
  - `lin_lan_partner_talk.json` → `res://assets/cg/char_lin_lan.png`
  - `gu_comeback.json` → `res://assets/cg/char_gu_yan.png`
  - `chen_factor_lab.json` → `res://assets/cg/char_chen_xi.png`
  - `lao_chen_crash_tea.json` → `res://assets/cg/char_lao_chen.png`
  - `su_he_stress_test.json` → `res://assets/cg/char_su_he.png`
  - `zhou_heng_cycle_notes.json` → `res://assets/cg/char_zhou_heng.png`
  - `wang_tea_and_ledger.json` → `res://assets/cg/char_wang.png`
- When `current_view()` returns a non-empty `cg` path (`narrative/story_service.gd` passes `"cg": String(node.get("cg", ""))` + `"cgEffects": node.get("cgEffects", {})`):
  - `SmaDialoguePanel` renders a crisp `16:9` nearest-neighbor **PC-98 Pixel CG Frame** (using `SmaPixelCgStage` or a clean pixel-bordered `TextureRect` with `TEXTURE_FILTER_NEAREST` and subtle fade-in, responsive on `1440×900`, `1280×720`, and `390×720` mobile!) directly above the dialogue box so the climax moment hits like a true PC-98 visual novel!
  - Automatically unlocks that character CG in `Game.legacy["unlockedCharacterCgs"]` (persisted cross-save under `SAVE_VERSION = 1`!).

#### 3. Character CG Album in Gallery (`ui/screens/story_screen.gd`)
- Inside `story_screen.gd` → **`电影画廊 / Cinema & CG Gallery`** tab:
  - Keep the existing **8 Main Films (`01..08`)** at top (all 8 distinct posters preserved!).
  - Add a second section right below: **`角色高光画册 / Character Climax CGs (7)`** displaying all 7 character CGs with `112×63` `16:9` nearest-neighbor thumbnails when unlocked (or locked silhouette + unlock hint `"完成 <角色> 个人支线解锁"` when locked), plus a **`查看大图 / View CG`** button opening a crisp fullscreen/modal pixel CG viewer (`SmaCgViewerDialog` or `SmaCutscenePlayer` single-plate preview mode) with character title, caption, and `Esc`/click close!

---

### WP `V23-4` — Ceremony Polish: Stamp Slam Animations, Graded SFX & Chapter Audio Depth (`app/audio.gd`, `ui/screens/quant_screen.gd`, `ui/components/close_recap_dialog.gd`, `ui/components/pixel_fx.gd`)

#### Goal
Give the game's biggest triumph & tension moments unmistakable **arcade/PC-98 tactile punch** (100% respecting `reducedMotion` and audio mute/volume settings!).

#### Concrete Specifications
1. **New Procedural 16-bit SFX & BGM Depth (`app/audio.gd`)**:
   - Add crisp procedural 16-bit SFX keys to `SFX_KEYS`:
     - `"stamp_s"` (triumphant harmonic chime + crisp stamp thud for S-grade quant inspection or Big-Win close report!)
     - `"stamp_a"` (bright rising two-tone stamp for A-grade / steady win)
     - `"stamp_warn"` (low muted thud for C-grade / drawdown close)
     - `"rival_crash"` (dramatic downward FM slide when Gu Yan margin-calls!)
     - `"cg_reveal"` (warm shimmering harp/keys arpeggio when a character climax CG appears!)
   - Add 1 new procedural chiptune BGM track `"pixel_quant"` (cool, crisp midnight synth-arpeggio loop for the Quant Rack / Late-Night Research vibe — plays softly when spending time in `quant`, smoothly fading back on navigation!) while keeping all existing 6 scores untouched.
2. **Tactile Pixel Stamp Slam & Climax Feedback**:
   - **Quant Pre-Flight Grade (`S / A / B / C`)** in `ui/screens/quant_screen.gd`:
     - When clicking `1. 实盘体检试跑`, animate the grade stamp slamming into place (short 0.18s scale overshoot `1.45 -> 1.0` tween when `not reducedMotion`, instant static render when `reducedMotion`), play `"stamp_s"` / `"stamp_a"` / `"stamp_warn"`, and spawn gold pixel stars via `SmaPixelFx` on `S`/`A` grades!
   - **Daily Close Battle Report** in `ui/components/close_recap_dialog.gd`:
     - Render a crisp framed **Daily Grade Seal (`S / A / B / C` or `大胜 / 稳健 / 平盘 / 复盘`)** with matching stamp slam animation & graded SFX on open (guarded cleanly so headless/reducedMotion stays instant & silent!).
   - **Institutional Peak / Milestone Feedback**:
     - When a client mandate settles profitably or Farview Fund hits a new AUM high-water mark, trigger `SmaPixelFx.spawn_honor(...)` + `"award_fanfare"` + living-floor celebration bounce!

---

### WP `V23-5` — Automated Tests, Multi-Resolution Visual Verification & Docs (`v2.3.0`)

#### Automated Unit Tests (`tests/test_v23_eras_walking_and_char_cgs.gd`, registered in `tests/run_tests.gd`)
1. **Full-Arc Era Stories & Medals**:
   - Verify all 5 non-standard presets produce distinct story lines in `ch2_old_fund_rumor`, `ch3_storm_gathering`, `black_friday`, `ch4_aftermath_verdict`, `graduation`, and `epilogue`, while `standard` preserves baseline text!
   - Verify `SmaEndgame.ERA_MEDALS` covers all 6 presets, `normalize_legacy()` migrates completed runs into `unlockedEraMedals` and completed bond stories into `unlockedCharacterCgs`, and round-trips cleanly under `SAVE_VERSION = 1`.
2. **Living Walking Floor & Overhead Bubbles**:
   - Verify `SmaFloorDirector.active_stroll()` returns valid deterministic stroll plans (`lin_lan`, `gu_yan`, `wang`, `lao_chen`) when active and returns empty when `reducedMotion == true`.
   - Verify overhead P&L mini-bubble data resolves cleanly for Gu Yan rally/margin-call, Chen Xi alpha/bot fill, and Lao Chen bear-market tea.
3. **7 Character Side-Story Pixel CGs & Audio**:
   - Update `tests/test_protagonist_and_cutscenes.gd` + new checks to verify ALL **18** PNG plates in `assets/cg/` (`11` cinema + `7` `char_*.png`) are `320×180`, `FORMAT_RGB8`, `< 65 KB` each, total `< 1,200,000` bytes, zero `generated_images/` directory, and every `char_*.png` is referenced by its corresponding side story JSON!
   - Verify all new SFX keys (`stamp_s`, `stamp_a`, `stamp_warn`, `rival_crash`, `cg_reveal`) and BGM (`pixel_quant`) exist in `Audio` (`tests/test_fund_events_and_audio.gd`).
   - 100% `zh_CN` / `en` key & placeholder parity + zero Emoji / forbidden glyphs.

#### Automated Integration & Multi-Resolution Visual Verification (`tests/integration.gd` + `tests/screenshot.gd`)
1. Add `_check_v23_eras_cgs_and_floor(main, failures)` in `tests/integration.gd`:
   - Trigger a character side story (`lin_lan_partner_talk` / `wang_tea_and_ledger`), advance to the `cg` node, verify `SmaDialoguePanel` displays the `TextureRect` / CG stage cleanly within desktop (`1440×900`, `1280×720`) AND mobile (`390×720`) bounds without clipping the dialogue text or continue button!
   - Verify `story_screen.gd` Gallery displays BOTH the 8 main films AND all 7 Character Climax CG cards, clicking an unlocked character CG opens the CG viewer cleanly, and `Endings` tab renders the 6-Era Conquest Medal strip cleanly.
   - Verify `SmaPixelOfficeBanner` renders overhead P&L bubbles & walking actors without breaking hit-testing or overlapping the LED ticker.
2. Extend `tests/screenshot.gd` to capture & visually inspect PNGs across `1440×900`, `1280×720`, `390×720`, `zh_CN`/`en`, `dark`/`light`:
   - `dialogue_char_cg_lin_lan_v23` (Side story climax with `char_lin_lan.png` rendered in `SmaDialoguePanel`)
   - `dialogue_char_cg_wang_v23` (Mr. Wang ledger reconciliation CG in dialogue)
   - `gallery_char_cgs_v23` (Gallery showing both 8 films + 7 Character Climax CGs)
   - `endings_era_medals_v23` (Ending Compass showing 6-Era Conquest Medals)
   - `floor_walking_bubbles_v23` (Living Trading Floor showing strolling actor + overhead P&L mini-bubbles)
   - Plus inspect ALL 7 raw `assets/cg/char_*.png` plates directly to confirm PC-98 quality and zero text gibberish!
3. Update `project.godot`, `export_presets.cfg`, `CHANGELOG.md`, `README.md`, `README.en.md` to `v2.3.0`.

---

## 2. Acceptance Checklist (Must All Be True Before Reporting Done)

- [ ] All 6 career presets have full-arc bilingual narrative presence across opening, Ch.2–Ch.4, Black Friday, Graduation, Epilogue, Credits, and the 6-Era Conquest Medal strip, with `standard` 100% zero-drift.
- [ ] Trading floor actors walk aisles smoothly (respecting `reducedMotion`), stay 1:1 clickable while moving, and show crisp non-overlapping overhead live P&L/reaction mini-bubbles.
- [ ] All 7 character side stories feature bespoke `320×180` PC-98 pixel CGs (`assets/cg/char_*.png`, `< 65 KB` each, zero gibberish, no `generated_images/` left behind), render cleanly inside `SmaDialoguePanel` on desktop & `390×720` mobile, and unlock in the cross-save Character CG Album.
- [ ] Quant S/A/B/C inspection & Daily Close Report feature tactile stamp slam animation and graded 16-bit SFX + `"pixel_quant"` BGM track.
- [ ] Unit tests (`run_tests.gd`), Integration test (`integration.tscn`), and 45-day Autoplay (`autoplay_smoke.tscn`) ALL PASS with zero failures.
- [ ] Rendered screenshots inspected across `1440×900`, `1280×720`, `390×720`, `zh_CN` & `en`, `dark` & `light` — zero clipping, zero overlap, zero missing glyphs.
- [ ] `SAVE_VERSION = 1` preserved, `core/` free of UI dependencies, `git diff --check` clean, all changes kept local (no stage/commit/push).
