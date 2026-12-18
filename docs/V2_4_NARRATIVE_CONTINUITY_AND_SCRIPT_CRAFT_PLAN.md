# Farview Trading Floor (`v2.4.0`) — Narrative Continuity, Script Craft & Choice-Payoff Overhaul Plan

> **Document Purpose**: Complete, Codex/GPT-executable implementation specification for **`v2.4.0`**.
> **Prerequisite**: Builds cleanly on `v2.3.0` (`b93d791`).
> **Core Goal**: Eliminate **every single narrative continuity bug, CG-vs-text contradiction, fourth-wall/tutorial tone leak, silent-protagonist side story, and unused choice flag** across all 37 story scripts and `triggers.json` — unifying the entire game into one cohesive, emotionally resonant, choice-reactive visual-novel script.

---

## 0. Non-Negotiable Engineering & Quality Gates

1. **Target Version**: Bump `config/version` in `project.godot` (plus `export_presets.cfg`, `CHANGELOG.md`, `README.md`, `README.en.md`) from `v2.3.0` to `v2.4.0`.
2. **Save Backward Compatibility (`SAVE_VERSION = 1`)**:
   - Keep `Game.SAVE_VERSION := 1`.
   - Keep all existing story IDs, trigger event names, choice flag names (`bond_*_path`, `zhou_lesson`, `wang_followup`, `rival_stance`, `client_trust`, `path`, `risk_response`, `earnings_mindset`, `tilt_response`, `bailout_choice`), and `add_fund_client` / `cash_delta` effects intact so existing saves & tests never break!
   - `standard` preset determinism and 45-day autoplay checkpoints MUST remain **100% zero-drift**.
3. **Architecture Boundary**:
   - `core/` MUST remain **100% free of UI / `Node` / `Control` / `SceneTree` dependencies** (`RefCounted` only).
4. **Localization & Font Safety (`tests/test_i18n.gd`)**:
   - **100% key and placeholder parity** between `locales/zh_CN.json` and `locales/en.json`.
   - **STRICTLY FORBIDDEN** in any story JSON, cutscene JSON, or locale JSON: Unicode Emoji, codepoints `> 0xFFFF`, `0xFE0F`, `0x26A0`, `0x26A1`, or any character missing from the bundled GB2312 Fusion Pixel fonts!
   - **Important**: Run full GB2312 font glyph scanning over EVERY modified `data/stories/*.json` file (not just `locales/*.json`) so zero missing glyphs appear in any dialogue box!
5. **Mandatory Verification Before Finishing**:
   - Unit tests: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
   - Integration test: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
   - 45-day autoplay smoke: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
   - Multi-resolution visual screenshot verification (`1440×900`, `1280×720`, `390×720`, `zh_CN` & `en`, `dark` & `light`) covering rewritten CG climax scenes, rewritten side stories, `client_trust`, `rival_margin_call`, and `epilogue` choice payoffs!
   - `git diff --check` clean; keep all changes **local and uncommitted** per `AGENTS.md`.

---

## 1. Exact Narrative Defects Audited & Fixed in `v2.4.0`

Every defect below was verified directly in the current `v2.3.0` repository:

| # | Defect | Exact File(s) |
|---|---|---|
| 1 | **CG vs text scene contradiction (swapped indoor/rooftop!)**: `lin_lan_partner_talk.json` is titled《合伙人天台夜谈》and opens on a rooftop, while `char_lin_lan.png` & gallery caption depict an indoor harbor-window desk under a green banker's lamp handing over the 7-year-old ledger; `gu_comeback.json` opens indoors at two lit monitors, while `char_gu_yan.png` & gallery caption depict a sunset rooftop with cold coffee cans! | `data/stories/lin_lan_partner_talk.json`, `data/stories/gu_comeback.json` |
| 2 | **Silent protagonist in 5 of 7 character side stories**: `lin_lan_partner_talk`, `gu_comeback`, `chen_factor_lab`, `lao_chen_crash_tea`, and `su_he_stress_test` have **0 lines from `{playerName}`** — NPCs monologue at thin air and choice prompts read like dry exam rubrics (`"确立远望的长期愿景："`, `"回答老陈的逆向建仓原则："`). | 5 side-story JSONs in `data/stories/` |
| 3 | **False-trigger bug on low-cash presets (`bootstrap` $30k / `iron_fiduciary` $60k / `crisis_gauntlet` $80k)**: `tilt_intervention` checks hardcoded `equity_lte: 96500.0` and `bailout_rescue` checks hardcoded `equity_lte: 58000.0` (and hardcodes `$58,000` & `$100,000` in text!) — profitable players on low-cash presets erroneously trigger loss-tilt intervention on Day 3! | `data/stories/triggers.json`, `data/stories/bailout_rescue.json` |
| 4 | **Timeline / amnesia collisions**: (a) Mr. Wang introduces himself & his frayed passbook from scratch in Ch.3 `client_trust.json` as if Ch.1 `ch1_wang_enters.json` & his completed mandate never happened; (b) `rival_margin_call.json` and `leverage_night.json` both trigger on `rival_gu_margin_called`, playing two separate "Gu Yan blown up" scenes back-to-back without acknowledging each other. | `data/stories/client_trust.json`, `data/stories/triggers.json`, `data/stories/leverage_night.json`, `data/stories/rival_margin_call.json` |
| 5 | **Immersion-breaking meta/tutorial leaks & inconsistent speaker plates**: `graduation.json` still calls Black Friday `"黑色星期五压力测试"` (`"stress test"`); `wang_letter.json` names Mr. Wang **`王先生 · 情景客户`** (`"Scenario Client"`); `bailout_rescue.json` says `"学院不想让你因为一次重创就删档从零开始"`; `leverage_night.json` has Gu Yan yelling `"向学院申请借调备用流动性"`; `diversify.json` says `"顾言的实盘模拟"`; speaker titles drift wildly across files (`老陈 · 交易大厅前辈` / `做市商前辈` / `高股息价值派`; `顾言 · 同届学员` vs `王牌交易员`). | `graduation.json`, `wang_letter.json`, `bailout_rescue.json`, `leverage_night.json`, `diversify.json`, plus speaker standardization across all 37 JSONs |
| 6 | **11 dead-end choice flags (illusion of choice)**: `bond_linlan_path`, `bond_gu_path`, `bond_chen_path`, `bond_laochen_path`, `bond_suhe_path`, `zhou_lesson`, `wang_followup`, `earnings_mindset`, `tilt_response`, `bailout_choice`, and `rival_stance` are set by player choices and never recalled in later story arcs (`black_friday`, `graduation`, `epilogue`) or floor dialogue! | `data/stories/black_friday.json`, `graduation.json`, `graduation_unfunded.json`, `epilogue.json`, `core/floor_director.gd` |
| 7 | **Rushed emotional climaxes & exam-style old choices**: `rival_margin_call.json` (only 3 lines / 85 chars) and `ch3_protagonist_past.json` (only 4 lines / 135 chars — Lu Yuan's core backstory reveal!) end before emotional weight lands; legacy choice labels in `client_trust`, `wang_letter`, `diversify`, `dividend`, `research`, `macro_shock`, `short_mirror`, `options_expiry` read like financial exam multiple-choice answers instead of spoken character decisions. | `rival_margin_call.json`, `ch3_protagonist_past.json`, `ch1_wang_enters.json`, `ch2_old_fund_rumor.json`, `ch3_storm_gathering.json`, `ch4_aftermath_verdict.json`, legacy choice scripts |

---

## 2. Detailed Work Packages (`V24-1` .. `V24-5`)

### WP `V24-1` — Narrative Engine Trigger & Continuity Fixes (`narrative/story_service.gd`, `app/game.gd`, `data/stories/triggers.json`)

#### Goal
Fix all trigger math and continuity hooks cleanly in pure logic while staying 100% backward-compatible with existing tests and `SAVE_VERSION = 1`.

#### Concrete Specifications
1. **Relative Equity Threshold Condition (`equity_pct_lte`)**:
   - In `app/game.gd`: expose `func get_initial_cash() -> float` returning `float(exchange.state["account"].get("initialCash", START_CASH))` (or `START_CASH` if `exchange == null`), AND add `{initialCash}` / `{bailoutLine}` placeholder support in `Game.localize()` (`{bailoutLine}` formats `initialCash * 0.58` cleanly!).
   - In `narrative/story_service.gd` (`evaluate()`):
     - Add `if data.has("equity_pct_lte"):`: compute `base = _host_number("get_initial_cash")` (fallback to `100000.0` if host does not implement `get_initial_cash()`, ensuring existing stub-host tests in `test_narrative.gd` continue passing seamlessly!); return `false` if `_host_number("get_equity") > base * float(data["equity_pct_lte"])`.
   - In `data/stories/triggers.json`:
     - Replace `tilt_intervention`'s `"equity_lte": 96500.0` with `"equity_pct_lte": 0.965`! Now a profitable `$30k` bootstrap player NEVER falsely triggers loss-tilt intervention on Day 3, while a standard `$100k` player still triggers at `<= $96,500`!
     - Replace `bailout_rescue`'s `"equity_lte": 58000.0` with `"equity_pct_lte": 0.58`!
2. **Mandate-History Awareness Condition (`mandate_completed`)**:
   - In `app/game.gd`: expose `func has_completed_mandate() -> bool` (`int(career.get("mandatesCompleted", 0)) > 0` or `String(mandate.get("status", "")) in ["completed", "graduated"]`).
   - In `narrative/story_service.gd`: add `if data.has("mandate_completed"):` checking `host.has_completed_mandate() == bool(data["mandate_completed"])` (safe `false` fallback if absent on minimal test stub).
3. **Deduplicate Gu Yan's Two Margin-Call Scenes (`triggers.json` + `leverage_night.json`)**:
   - Keep `rival_margin_call` as Gu Yan's immediate, visceral **Day-of Blowout** scene triggered on `rival_margin_called` (and tested by `integration.gd:3219`!).
   - Update `leverage_night` trigger #22 so it does NOT collide on the exact same session when `rival_margin_call` just fired (`"not": {"finished_story": "rival_margin_call"}` / defer until `day_gte: 12` or `margin_call` / `u18`), AND give `leverage_night.json` `text_by_flag` awareness when `story_seen: "rival_margin_call"` is true — reframing `leverage_night` as a **late-night margin postmortem & temptation test** ("remember what just happened to Gu Yan — now leverage is knocking on *your* door") rather than repeating Gu Yan blowing up a second time!

---

### WP `V24-2` — Rewrite All 7 Character Side Stories for 100% CG Alignment & Real Two-Way Dialogue (`data/stories/*.json`)

#### Goal
Make ALL **7 character side stories** genuine, intimate, two-way PC-98 visual-novel conversations between Lu Yuan (`{playerName}`) and each colleague — with **100% match to their `assets/cg/char_*.png` illustrations** and natural conversational choices (zero exam-rubric prompts!).

#### Exact Script Alignment & Rewrites
Every one of these 7 stories MUST include **at least 2–3 spoken lines from `{playerName}`** (`"character": "protagonist"`), match its exact `char_*.png` visual setting, preserve its exact `"id"`, `"cg"` node path, and `"set_flag"` choice flag names/values:

1. **`lin_lan_partner_talk.json` (Matches `char_lin_lan.png`)**:
   - **Title**: Fix title from《合伙人天台夜谈》→ **`林岚支线：港灯下的旧账本`** / **`Lin Lan: Ledger by the Harbor Window`** (also update matching `quests.sq_lin_lan` / `story` title keys in `locales/*.json` if referenced!).
   - **Setting**: Late-night trading floor glass window overlooking harbor lights, emerald banker's lamp on Desk-04, Lin Lan handing Lu Yuan the leather-bound seven-year-old risk ledger (`char_lin_lan.png`!).
   - **Two-way dialogue**: Lu Yuan & Lin Lan talk honestly about what that ledger cost seven years ago and what kind of institution they want Farview to become → natural spoken choice (`bond_linlan_path`: `"flagship_titan"` vs `"boutique_steward"`).
2. **`gu_comeback.json` (Matches `char_gu_yan.png`)**:
   - **Title**: **`顾言支线：天台上的冰咖啡`** / **`Gu Yan: Cold Coffee on the Rooftop`**
   - **Setting**: Dusk rooftop balcony outside Farview Tower over the crimson skyline; Gu Yan tie-less and humbled, tossing Lu Yuan a cold coffee can (`char_gu_yan.png`!).
   - **Two-way dialogue**: Gu Yan admits how hollow his full-leverage streak felt; Lu Yuan meets him halfway without lecturing → natural spoken choice (`bond_gu_path`: `"vol_scaled"` vs `"sharpe_duel"`).
3. **`chen_factor_lab.json` (Matches `char_chen_xi.png`)**:
   - **Setting**: Midnight quant server room bathed in cyan CRT glow, Chen Xi holding the green strategy chip PCB beside blinking server racks (`char_chen_xi.png`).
   - **Two-way dialogue**: Lu Yuan asks why a 2.8 Sharpe backtest still makes her uneasy; Chen Xi shows the chip board and asks how Lu Yuan wants to stress-test their shared factor engine → natural spoken choice (`bond_chen_path`: `"oos_friction"` vs `"regime_slice"`).
4. **`lao_chen_crash_tea.json` (Matches `char_lao_chen.png`)**:
   - **Setting**: Rainy vintage teahouse booth, Lao Chen pouring golden tea into blue-and-white porcelain cups beside a glowing red mini-ticker and open value notebook (`char_lao_chen.png`).
   - **Two-way dialogue**: Lu Yuan admits watching red 1-minute bars makes his palms sweat; Lao Chen pours tea and challenges Lu Yuan on how he separates a real discount from a value trap → natural spoken choice (`bond_laochen_path`: `"tranche_coverage"` vs `"margin_of_safety"`).
5. **`su_he_stress_test.json` (Matches `char_su_he.png`)**:
   - **Setting**: Farview risk war room in front of red/cyan drawdown stress grids, Su He holding her metal clipboard shoulder-to-shoulder with Lu Yuan (`char_su_he.png`).
   - **Two-way dialogue**: Lu Yuan examines the real redemption timelines of collapsed funds; Su He asks what single iron rule Lu Yuan wants carved into Farview's desk charter → natural spoken choice (`bond_suhe_path`: `"cash_buffer"` vs `"lp_transparency"`).
6. **`zhou_heng_cycle_notes.json` & `wang_tea_and_ledger.json`**:
   - Already well-aligned with `char_zhou_heng.png` & `char_wang.png` and include `{playerName}` lines — polish 1–2 extra beats so their pacing matches the other 5 side stories (6–7 lines each), and give `wang_tea_and_ledger.json` a warm, meaningful spoken response choice (`"set_flag": "wang_bond_vow"`, values `"open_books"` / `"steady_hand"`) so ALL 7 side stories have interactive player agency!

---

### WP `V24-3` — Purge All Fourth-Wall Leaks, Standardize Speaker Plates & Deepen Core Climaxes (`data/stories/*.json`)

#### Goal
Make every single story sound like it belongs in the same cohesive, gripping 16-bit financial drama — ZERO meta/tutorial slips, unified character plates, natural spoken choices, and expanded emotional payoffs for the biggest story moments!

#### 1. Purge Every Verified Fourth-Wall / System Leak
- **`graduation.json` (`hall`)**: Remove `"黑色星期五压力测试"` / `"Black Friday stress test"` → replace with **"黑色星期五清算风暴"** / **"the Black Friday clearing crisis"**!
- **`wang_letter.json`**: Replace speaker **`王先生 · 情景客户`** / **`Mr. Wang · Scenario Client`** → **`王先生`** / **`Mr. Wang`**! Also fix `wang_letter.json` so if `client_trust == "low"`, his letter sounds authentically cautious/testing rather than cheerfully praising honesty you didn't show (`text_by_flag` on `letter_content`!).
- **`bailout_rescue.json`**:
  - Remove `"学院不想让你因为一次重创就删档从零开始"` and hardcoded `$58,000` / `$100,000`!
  - Rewrite in authentic in-world voice: Su He & Lin Lan explain Farview's **Desk Risk Restructuring Protocol** triggered below `{bailoutLine}` (`58%` of starting equity) and challenge Lu Yuan to climb back to `{initialCash}` without breaking the fourth wall!
- **`leverage_night.json`**: Replace Gu Yan's `"向学院申请借调备用流动性"` / `"emergency academy liquidity"` with authentic trading-floor desperation (**"找老关系拆隔夜过桥资金"** / **"calling an outside broker for overnight bridge margin"**)!
- **`diversify.json`**: Replace `"顾言的实盘模拟"` / `"Gu Yan's simulated book"` with **"顾言的进攻组合"** / **"Gu Yan's momentum book"**!
- **Global Leak Scan**: Audit ALL 37 story JSONs so ZERO occurrences of `"删档"`, `"情景客户"`, `"压力测试"` (referring to Black Friday), `"实盘模拟"`, `"tutorial"`, `"simulated"` remain in in-world dialogue!

#### 2. Standardize All Speaker Nameplates Across All 37 Stories
Establish one canonical nameplate rule across every `data/stories/*.json` (while preserving `speaker_lookup` compatibility in `characters.json`!):
- Use clean, crisp character names consistently (matching `opening.json`, `black_friday.json`, `epilogue.json`):
  - `林岚` / `Lin Lan`
  - `顾言` / `Gu Yan`
  - `苏禾` / `Su He`
  - `老陈` / `Lao Chen`
  - `陈曦` / `Chen Xi`
  - `周衡` / `Zhou Heng`
  - `王先生` / `Mr. Wang`
  - `{playerName}`
  - Scene narration: `远望交易大厅` / `Farview Trading Floor` (or `远望档案室` in epilogue)
- Eliminate drifting suffixes like `顾言 · 同届学员`, `王先生 · 情景客户`, `老陈 · 做市商前辈` vs `高股息价值派` vs `交易大厅前辈`.

#### 3. Fix Continuity & Expand Key Emotional Beats
- **`client_trust.json`**: Add `text_by_flag` on `meeting` and `lin_lan_anchor` using `"mandate_completed": true` — when Mr. Wang already completed his Chapter 1 mandate with you, he greets you warmly as an old friend bringing the rest of his family's pension into your new formal fund (`"上次那五万你帮我们守得稳当。这回我和老伴商量好了，把剩下的养老钱也放进你的基金——还是老规矩，替我写个数，最坏还能剩多少？"`), instead of introducing himself from scratch!
- **Expand `rival_margin_call.json`** (from 3 lines / 85 chars → **6–7 taut, unforgettable lines**): let Gu Yan's shock, Su He's calm emergency intervention, Lu Yuan handing over tissues + remembering his family's old statement, and Gu Yan's quiet vulnerability breathe!
- **Expand `ch3_protagonist_past.json`** (from 4 lines / 135 chars → **7–8 deeply resonant lines** with all 3 `origin_id` variants preserved!): let Lin Lan's recognition of the red seal from 7 years ago, Lu Yuan's personal confession of why he fought his way into Desk 04, and their shared unspoken pact land with true visual-novel weight!
- **Polish `ch1_wang_enters.json`, `ch2_old_fund_rumor.json`, `ch3_storm_gathering.json`, `ch4_aftermath_verdict.json`**: enrich each from 4 terse lines to **5–6 atmospheric lines** with grounded sensory details while keeping pacing snappy and preserving all `v2.3` `preset_id` variants!
- **Naturalize Exam-Style Choices**: Rewrite stiff financial-test choice wording in `client_trust.json`, `wang_letter.json`, `diversify.json`, `dividend.json`, `research.json`, `macro_shock.json`, `short_mirror.json`, and `options_expiry.json` into crisp, natural first-person spoken dialogue choices (keeping exact option indices, `next` targets, and `effects` unchanged!).

---

### WP `V24-4` — Activate All 11 Dead-End Choice Flags (Real Choice Payoffs!) (`data/stories/black_friday.json`, `graduation.json`, `graduation_unfunded.json`, `epilogue.json`, `core/floor_director.gd`, `locales/*.json`)

#### Goal
Ensure **EVERY SINGLE choice flag across the entire game** has a real, visible narrative payoff — ZERO dead-end flags left behind!

#### Concrete Flag-Payoff Map
Wire ALL 11 previously unread flags (plus `wang_bond_vow`) into real callbacks in late-game stories & live floor dialogue:

| Flag Name | Set In | Real Payoff Added In `v2.4.0` |
|---|---|---|
| `bond_linlan_path` (`flagship_titan` / `boutique_steward`) | `lin_lan_partner_talk` | Read in **`graduation.json`** & **`epilogue.json`** (Lin Lan recalls the vision you promised her by the harbor window!) + **`SmaFloorDirector`** Lin Lan floor quote! |
| `bond_gu_path` (`vol_scaled` / `sharpe_duel`) | `gu_comeback` | Read in **`black_friday.json`** (Gu Yan credits your rooftop talk for keeping him alive through the crash!) & **`epilogue.json`** + **`SmaFloorDirector`** Gu Yan floor quote! |
| `bond_chen_path` (`oos_friction` / `regime_slice`) | `chen_factor_lab` | Read in **`epilogue.json`** (Chen Xi cites the exact test rule you picked in the server lab!) + **`SmaFloorDirector`** Chen Xi floor quote! |
| `bond_laochen_path` (`tranche_coverage` / `margin_of_safety`) | `lao_chen_crash_tea` | Read in **`black_friday.json`** or **`graduation.json`** & **`epilogue.json`** + **`SmaFloorDirector`** Lao Chen floor quote! |
| `bond_suhe_path` (`cash_buffer` / `lp_transparency`) | `su_he_stress_test` | Read in **`black_friday.json`** (Su He quotes the charter line you signed with her!) & **`epilogue.json`** + **`SmaFloorDirector`** Su He floor quote! |
| `zhou_lesson` (`buffer` / `cycle`) | `zhou_heng_cycle_notes` | Read in **`graduation.json`** & **`epilogue.json`** (Zhou Heng notes how you applied his 1987–2008 notebook!) + **`SmaFloorDirector`** Zhou Heng floor quote! |
| `wang_followup` (`referred` / `disclosed`) & `wang_bond_vow` | `wang_letter` / `wang_tea_and_ledger` | Read in **`black_friday.json`** & **`epilogue.json`** (Mr. Wang recalls how you handled his letter and trust!) |
| `rival_stance` (`steady` / `selective`) | `rival_mania` | Read in **`gu_comeback.json`** (Gu Yan remembers whether you stayed steady or stayed selective when he was bragging!) & **`SmaFloorDirector`**! |
| `earnings_mindset` (`expectations` / `iv_respect`) | `earnings_paradox` | Read in **`graduation.json`** / **`graduation_unfunded.json`** (Lin Lan references your earnings philosophy during the defense!) |
| `tilt_response` (`halve` / `stabilize`) | `tilt_intervention` | Read in **`graduation.json`** / **`graduation_unfunded.json`** (Su He notes how you handled your toughest drawdown!) |
| `bailout_choice` (`restructure` / `grit`) | `bailout_rescue` | Read in **`epilogue.json`** (a dedicated comeback line honoring climbing out of the abyss!) |

- Add an automated unit test enforcing **ZERO unread `set_flag` choice flags** across all `data/stories/*.json` (every flag set by a story choice MUST be referenced by at least one story condition, trigger, or `SmaFloorDirector` callback)!

---

### WP `V24-5` — Automated Narrative-Lint Gate, Visual Verification & Docs (`v2.4.0`)

#### Automated Unit Tests (`tests/test_narrative_craft_v24.gd`, registered in `tests/run_tests.gd`)
1. **Zero Dead-End Choice Flags**: Parse all `data/stories/*.json` + `triggers.json` + `core/floor_director.gd` and assert that **100%** of `set_flag` choice flags are read somewhere in story/trigger/floor logic!
2. **Zero Fourth-Wall / Meta Leaks**: Scan all 37 story JSONs (`zh_CN` & `en`) to assert zero banned immersion-breaking strings (`"删档"`, `"情景客户"`, `"压力测试"`, `"实盘模拟"`, `"stress test"`, `"simulated book"`, `"academy liquidity"`, `"Scenario Client"`).
3. **Speaker Nameplate Consistency**: Verify every story node speaker matches the canonical roster (no `"情景客户"`, `"同届学员"`, or inconsistent role suffixes).
4. **Protagonist Presence in All 7 Character Side Stories**: Assert all 7 side stories (`lin_lan_partner_talk`, `gu_comeback`, `chen_factor_lab`, `lao_chen_crash_tea`, `su_he_stress_test`, `zhou_heng_cycle_notes`, `wang_tea_and_ledger`) include spoken `{playerName}` lines, valid `cg` plates, and interactive choices.
5. **Relative Equity Trigger Safety (`equity_pct_lte`)**:
   - Assert a profitable `bootstrap` (`$30,000` → `$32,000`) player on Day 3 does **NOT** trigger `tilt_intervention` or `bailout_rescue`!
   - Assert a `bootstrap` player dropping `-4%` (`$28,800`) **DOES** trigger `tilt_intervention`, and dropping `-43%` (`$17,100`) **DOES** trigger `bailout_rescue`!
   - Assert a standard `$100,000` player triggers at the exact existing thresholds (`<= $96,500` and `<= $58,000`).
6. **Continuity & Payoff Assertions**:
   - Verify `client_trust` uses returning-client dialogue when `mandate_completed == true` vs first-time dialogue when `false`.
   - Verify `epilogue` and `black_friday` dynamically surface player side-story flag callbacks (`bond_linlan_path`, `bond_gu_path`, `bond_suhe_path`, `bond_chen_path`, `bond_laochen_path`, `zhou_lesson`, `bailout_choice`, etc.).
   - Verify **100% GB2312 font glyph coverage & zero forbidden codepoints** across ALL 37 `data/stories/*.json` files!

#### Automated Integration & Visual Verification (`tests/integration.gd` + `tests/screenshot.gd`)
1. Update/add integration assertions verifying rewritten `lin_lan_partner_talk`, `gu_comeback`, `client_trust` (with completed mandate), `rival_margin_call`, and `epilogue` with side-story choice callbacks render cleanly on `1440×900`, `1280×720`, and `390×720` (`zh_CN` & `en`, `dark` & `light`).
2. Capture & visually inspect screenshots of the rewritten scenes (`lin_lan_partner_talk` indoor ledger CG + dialogue, `gu_comeback` rooftop coffee CG + dialogue, `ch3_protagonist_past`, `client_trust` returning-client dialogue, `epilogue` choice-callback summary) across desktop & `390×720` mobile in both languages.
3. Update `project.godot`, `export_presets.cfg`, `CHANGELOG.md`, `README.md`, `README.en.md` to `v2.4.0`.

---

## 3. Acceptance Checklist (Must All Be True Before Reporting Done)

- [ ] `lin_lan_partner_talk` (indoor harbor desk + 7-year ledger) and `gu_comeback` (dusk rooftop + cold coffee) match `char_lin_lan.png` and `char_gu_yan.png` 100%, and ALL 7 character side stories feature genuine two-way `{playerName}` dialogue + interactive choices.
- [ ] `tilt_intervention` (`equity_pct_lte: 0.965`) and `bailout_rescue` (`equity_pct_lte: 0.58`) use relative equity ratios — profitable low-cash presets (`$30k/$60k/$80k`) NEVER falsely trigger tilt/bailout.
- [ ] `client_trust` seamlessly recognizes a returning Mr. Wang after Ch.1 mandate completion; `rival_margin_call` and `leverage_night` never feel like duplicate back-to-back blowouts.
- [ ] Zero fourth-wall leaks (`压力测试` / `情景客户` / `删档` / `向学院借钱` / `实盘模拟`), 100% canonical speaker plates across all 37 stories, expanded `rival_margin_call` & `ch3_protagonist_past` climaxes, and natural spoken choices.
- [ ] Zero unused choice flags across all 37 stories — all 11 previously dead flags (+ `wang_bond_vow`) visibly pay off in `black_friday`, `graduation`, `epilogue`, and/or `SmaFloorDirector`.
- [ ] Unit tests (`run_tests.gd`), Integration test (`integration.tscn`), and 45-day Autoplay (`autoplay_smoke.tscn`) ALL PASS with zero failures and zero `standard` drift.
- [ ] Multi-resolution screenshots (`1440×900`, `1280×720`, `390×720`, `zh_CN`/`en`, `dark`/`light`) inspected with zero clipping, zero overlap, zero missing glyphs.
- [ ] `SAVE_VERSION = 1` preserved, `core/` free of UI dependencies, `git diff --check` clean, all changes kept local (no stage/commit/push).
