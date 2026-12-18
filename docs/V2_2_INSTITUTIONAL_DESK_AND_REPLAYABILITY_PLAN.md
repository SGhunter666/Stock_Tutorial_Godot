# Farview Trading Floor (`v2.2.0`) — Unified 3-Book Flagship Trade Desk, Crisis Hedge Simulator & Real Origin/Preset Replayability Plan

> **Document Purpose**: Complete, Codex/GPT-executable implementation specification for **`v2.2.0`**.
> **Prerequisite**: Execute and verify `docs/V2_1_LIVING_FLOOR_AND_QUANT_GAMEPLAY_PLAN.md` (`v2.1.0`) first.
> **Core Design Mandate**: Make managing **\$50,000–\$300,000 Client Mandates** and **\$1,000,000+ Farview Institutional Funds** feel **BIGGER, SHARPER, and MORE THRILLING** than early retail trading — never a regression into an alphabetical dropdown — and give every **Protagonist Origin** and **Career Preset** real mechanical rules so chasing all 7 endings across NG+ cycles feels like genuinely distinct trading campaigns.

---

## 0. Non-Negotiable Engineering & Quality Gates

1. **Target Version**: Bump `config/version` in `project.godot` (plus `export_presets.cfg`, `CHANGELOG.md`, `README.md`, `README.en.md`) from `v2.1.0` to `v2.2.0`.
2. **Save Backward Compatibility (`SAVE_VERSION = 1`)**:
   - Keep `Game.SAVE_VERSION := 1`.
   - Old `v1.x` / `v2.0.0` / `v2.1.0` saves MUST load cleanly with zero errors: missing `pendingOrders` on fund/mandate normalize to `[]`, missing `presetId` defaults to `"standard"`, missing `originId` defaults to `"career_switcher"`.
   - **Determinism Guard**: Standard preset (`presetId == "standard"`) with default volatility/rate/crisis multipliers (`1.0` / `0.0`) MUST keep `SmaExchange` and `SmaMacro` math **100% identical** to previous versions so NO existing determinism or balance test breaks!
3. **Architecture Boundary**:
   - `core/` MUST remain **100% free of UI / `Node` / `Control` / `SceneTree` dependencies** (`RefCounted` only).
4. **Localization & Font Safety (`tests/test_i18n.gd`)**:
   - 100% key and placeholder parity between `locales/zh_CN.json` and `locales/en.json`.
   - Strictly NO Emoji, NO codepoints `> 0xFFFF`, NO `0xFE0F`, NO `0x26A0`, 100% GB2312 font glyph coverage.
5. **Mandatory Verification Before Finishing**:
   - Unit tests: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd`
   - Integration test: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/integration.tscn`
   - 45-day autoplay smoke: `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . res://tests/autoplay_smoke.tscn`
   - Multi-resolution visual screenshot check (`1440×900`, `1280×720`, `390×720`, `zh_CN` & `en`, `dark` & `light`).
   - `git diff --check` clean; keep all changes **local and uncommitted** per `AGENTS.md`.

---

## 1. Root Problems Being Solved in `v2.2.0`

| # | Defect Verified in Current Code | Exact Location |
|---|---|---|
| 1 | **Institutional trading regresses to a bare dropdown**: Once the player unlocks Client Mandates or Formal Fund, trading happens via a 100-ticker alphabetical `OptionButton` + `SpinBox` with NO candlestick chart, NO search, NO `% NAV` quick-size buttons (on fund), NO limit/stop orders, and read-only unclickable position rows. | `ui/screens/fund_screen.gd:1014-1088`, `ui/components/mandate_card.gd:194-255` |
| 2 | **Mandates & Funds cannot trade ETFs and lack execution feedback**: `fund_quotes()` only loads individual stocks + `MKT`, excluding all sector/index ETFs; `fund_buy`/`fund_sell` emit no `"fill"` SFX, no pixel FX, and no living-floor reactions. | `app/game.gd:3336-3345, 3469-3498` |
| 3 | **3 Protagonist Origins have zero gameplay mechanics**: `SmaProtagonist.ORIGINS` (`career_switcher`, `finance_grad`, `broker_clerk`) only change dialogue text variants — identical gameplay on Day 1 through Day 45. | `core/protagonist.gd:1-46` |
| 4 | **6 Career Presets are mostly seed-only**: In `CAREER_PRESETS`, `whipsaw` and `high_rates` are mechanically identical to `standard` (only changing the RNG seed string!), and `crisis_gauntlet` / `iron_fiduciary` only tweak starting cash and 0.2–0.5 bps fee without real volatility, interest rate, shock frequency, or fiduciary guardrail mutators. | `app/game.gd:40-47` |

---

## 2. Detailed Work Packages

### WP `V22-1` — Institutional Core Upgrade: ETF Support, Working Limit/Stop Orders & Execution Feedback (`core/fund.gd`, `core/mandate.gd`, `app/game.gd`)

#### Goal
Give Client Mandates and Farview Fund first-class trading mechanics in pure `core/` so institutional books support ETFs, working limit/stop orders, and full audio/visual/living-floor feedback.

#### Concrete Specifications
1. **ETF Access for Institutional Books**:
   - Update `Game.fund_quotes()` (`app/game.gd:3336`) to include all listed ETFs from `exchange.state["companies"]` (where `bool(stock.get("isEtf", false))` and not delisted), in addition to stocks and `MKT`.
   - Ensure `SmaFund.buy`/`sell`/`short_sell`/`cover`/`position_rows`/`metrics` handle ETF tickers cleanly (liquidity impact uses generous institutional ETF ADV so broad ETF hedging doesn't suffer artificial small-cap slippage!).
   - Ensure `SmaMandate` allows ETFs on standard/general mandates while strictly respecting rare tender restrictions (`sector_only`, `sector_exclude`, `min_div` — ETFs only pass a rare tender rule when compliant, or standard mandates allow broad ETFs).
2. **Institutional Working Limit & Stop Orders (`pendingOrders`)**:
   - Add `"pendingOrders": []` to both `SmaFund.create_state()` / `normalize_state()` and `SmaMandate.create_state()` / `normalize_state()` (100% `SAVE_VERSION = 1` compatible — missing field defaults to `[]`).
   - Support order types: `"limit"` (`buy`/`sell`/`short`/`cover` on fund; `buy`/`sell` on mandate) and `"stop"` (`sell`/`cover` risk protection, or breakout `buy`).
   - Pure functions:
     - `SmaFund.submit_pending_order(fund, quotes, params, day)` / `cancel_pending_order(fund, order_id)` / `process_pending_orders(fund, quotes, day)`
     - `SmaMandate.submit_pending_order(mandate, quotes, params, day)` / `cancel_pending_order(mandate, order_id)` / `process_pending_orders(mandate, quotes, day)`
   - Enforce all compliance guardrails (min cash, single-position cap, tender rules, available shares, leverage bounds) BOTH on submission AND on execution (auto-cancelling with a clear reason if compliance would be violated when triggered!).
   - Evaluate pending institutional orders cleanly inside `Game` intraday ticks and session close (`_advance_steps` / `step_day`).
3. **Unified Institutional Execution Feedback (`app/game.gd`)**:
   - Add a `book_trade_filled(trade: Dictionary)` signal (or enrich `trade_filled` with `"book": "personal"|"mandate"|"fund"` — **IMPORTANT**: keep `"book": "personal"` default on personal trades and carefully audit every listener of `trade_filled` such as `SmaQuests`, `SmaMindset`, `narrative`, `SmaBotController` so institutional trades don't accidentally corrupt personal-account-only counters like `tradeCount` or manual share counts!).
   - Recommended clean approach: Emit a dedicated `institutional_trade_filled(trade: Dictionary)` signal with `{book, ticker, side, action, qty, price, realized, stopTriggered}` and hook it into:
     - `Audio.play("fill")` (and `"peak_profit"` / `"stop_shield"` on notable institutional closes!)
     - `SmaPixelFx.spawn_trade_fill(trade)` (prefixed clearly with `[专户]` / `[基金]`!)
     - `SmaPixelOfficeBanner` / `SmaFloorDirector` (so Lu Yuan, Su He, and Mr. Wang react live on the pixel floor when you trade institutional money!)

---

### WP `V22-2` — Unified 3-Book Flagship Trade Desk, Clickable Positions & Crisis Hedge Simulator (`ui/screens/trade_screen.gd`, `ui/screens/fund_screen.gd`, `ui/components/mandate_card.gd`, `core/hedge_ops.gd`)

#### Goal
Connect Client Mandates and Farview Fund directly into the flagship `SmaTradeScreen` so mid/late-game institutional trading uses the **full candlestick chart, indicators, drawings, search, order book, live tape, news catalysts, and working limit/stop orders**, plus add an interactive **Pre-Crisis Hedge Simulator** for the fund!

#### 1. 3-Book Switcher in `SmaTradeScreen` (`ui/screens/trade_screen.gd`)
- Add `Game.active_trade_book := "personal"` (`"personal"` | `"mandate"` | `"fund"`, auto-falls back to `"personal"` if the selected book is no longer active or in sandbox mode) + helper `Game.open_trade_for(ticker: String, book: String = "personal")`.
- Top of `SmaTradeScreen` (clean single-row segmented bar on desktop, adaptive wrap on `390×720` mobile):
  - **`个人账户 / Personal`** (always visible; Emerald/Teal accent)
  - **`受托专户 / Mandate`** (visible when `game.is_mandate_active()`; Amber/Gold accent + live remaining days badge)
  - **`远望基金 / Fund`** (visible when `game.is_fund_active()`; Royal Cyan/Blue accent + live AUM badge)
- **Visual Clarity — Zero Accidental Wrong-Book Trades**:
  - The Order Ticket card border & header banner clearly reflect the active book (`正在操作：远望一期基金（可用现金 $420,000）` or `正在操作：王先生受托专户（单票上限 40% · 现金底线 10%）`).
- **Book-Aware Order Ticket Features**:
  - **Quick-Size Pills**:
    - Personal book: retains existing quick-size buttons (`25% / 50% / 100%` etc.).
    - Mandate & Fund books: **`5% NAV` | `10% NAV` | `20% NAV` | `合规上限 / Max Allowed`** (using `SmaMandate.max_buyable_qty` / `SmaFund` cash & weight math so one click sizes institutional blocks accurately!).
  - **Order Types**:
    - Personal book: Market, Limit, Stop, Trailing, OCO (unchanged!).
    - Fund book: Market, Limit, Stop (`buy` / `sell` / `short` / `cover`) + live liquidity impact warning (`SmaFund` slippage estimate) + Working Institutional Orders list with 1-click Cancel!
    - Mandate book: Market, Limit, Stop (`buy` / `sell` long-only) + live Mandate Compliance Bar (shows resulting Position Weight vs Cap and Cash % vs Min Floor BEFORE clicking submit, plus rare tender eligibility check if viewing an ineligible ticker!).
  - **Position Panel on `SmaTradeScreen`**:
    - Shows the **active book's** open position for the selected ticker (with average cost, market value, weight `% NAV`, unrealized PnL, and 1-click `平半仓 50%` / `全部平仓 100%` buttons!).

#### 2. Clickable Institutional Positions & Seamless Jumps (`fund_screen.gd` & `mandate_card.gd`)
- On `SmaFundScreen` (`_render_trading`):
  - Keep existing quick-order controls for backward compatibility (and upgrade its ticker selector to include ETFs + add `% NAV` pills!), AND add a prominent **`前往旗舰交易台看图下单`** primary button (`open_trade_for(_selected_ticker, "fund")`).
  - Make **EVERY position row clickable** (or include a crisp `看图交易` button on each row) so clicking any fund holding immediately navigates to `trade` with `book = "fund"` and that exact ticker loaded on the chart!
- On `SmaMandateCard` (`ui/components/mandate_card.gd`):
  - Add a crisp **`去交易台看图操作`** button (`open_trade_for(cur_tk, "mandate")`) and make every mandate holding row clickable to jump directly to `trade` in `"mandate"` mode!

#### 3. Interactive Fund Crisis Hedge Simulator (`core/hedge_ops.gd` + `ui/screens/fund_screen.gd`)
- Add pure deterministic stress-test calculator `SmaHedgeOps.simulate_fund_shock(fund, quotes, shock_pct, added_mkt_short_weight)`:
  - Computes current fund net equity exposure (beta-weighted using company sector/vol + current `MKT` short & macro hedges).
  - Returns `{unhedgedDropPct, hedgedDropPct, savedDollars, suggestedMktShortShares, suggestedCost, netExposureBeforePct, netExposureAfterPct}` for both **`-10% 常规回调`** and **`-20% 黑色星期五级崩盘`**.
- Render a clean **「组合风控与一键对冲推演 / Crisis Hedge Simulator」** card in `SmaFundScreen` (Risk / Hedge section):
  - Shows side-by-side bar comparison: **当前敞口预估最大回撤 (`-18.6%`) → 加入对冲后预估回撤 (`-6.4%`)**;
  - Slider / preset pills for target hedge ratio (`25% / 50% / 75% 净敞口对冲`);
  - 1-click primary CTA **`一键执行 MKT 空头对冲`** (routes through `Game.fund_short("MKT", shares)` with immediate audio + living-floor Su He reaction!).

---

### WP `V22-3` — Real Protagonist Origin Traits & 6 Engine-Level Career Preset Mutators (`core/protagonist.gd`, `core/presets.gd`, `core/exchange.gd`, `core/macro.gd`, `core/margin.gd`, `core/market_events.gd`, `app/game.gd`, `ui/main.gd`)

#### Goal
Give the **3 Protagonist Origins** and **6 Career Presets** authentic, transparent, balanced mechanical rules so every new run and NG+ cycle feels strategically distinct.

#### 1. Protagonist Origin Mechanical Traits (`core/protagonist.gd`)
Add `SmaProtagonist.origin_traits(origin_id: String) -> Dictionary` (pure, zero UI deps, backward-compatible):

| Origin ID | Title | Signature Trait (Mechanical & Balanced) |
|---|---|---|
| `career_switcher` | **转行自学 / Career Switcher** | **韧性复盘**：Mindset recovery actions (`breath`/`journal`/`walk`) restore `+25%` more composure; trade journal & close-review XP `+20%`; tilt trigger threshold slightly more forgiving (`-15%` loss-streak arousal penalty). |
| `finance_grad` | **金融应届 / Finance Graduate** | **研报洞察**：Research & Macro staff active skill cooldowns `-1` day (min 2); quant pre-flight backtest score clarity + earnings center displays an extra valuation/surprise sensitivity hint; `+15%` academy/quiz XP. |
| `broker_clerk` | **营业部柜员 / Brokerage Clerk** | **盘口老手**：`-20%` stock trading commission (`fee_bps * 0.80`); `+1` starting trust momentum bonus on every new client mandate (`+5` initial trust, capped at 100); order-book depth imbalance readout unlocked immediately from Day 1. |

- Display the origin's concrete mechanical trait badge cleanly in:
  1. New Game / Origin Picker (`ui/main.gd`)
  2. Lu Yuan Desk-04 Card (`SmaFloorActorDialog` from `v2.1`)
  3. Career / Story Profile header (`story_screen.gd`, `career_screen.gd`)

#### 2. Engine-Level Career Preset Mutators (`core/presets.gd` — NEW pure module)
Extract `CAREER_PRESETS` into pure `SmaPresets` (`core/presets.gd`) with explicit, inspectable rule modifiers for ALL 6 presets:

| Preset ID | Start Cash | Fee | Real Engine Mutators | Reward / Appeal |
|---|---|---|---|---|
| `standard` | `\$100,000` | `1.0 bps` | `volMult: 1.0`, `rateOffset: 0.0`, `eventFreqMult: 1.0`, `eventSeverityMult: 1.0`, `drawdownTightenPct: 0.0`, `feeIncomeMult: 1.0`, `xpMult: 1.0` | **100% baseline parity — zero behavior drift on existing tests!** |
| `bootstrap` | `\$30,000` | `1.0 bps` | `feeIncomeMult: 1.25` (`+25%` mandate & fund fee income), `xpMult: 1.20` (`+20%` career XP) | Scrappy rags-to-riches start; tight capital early, faster snowball! |
| `whipsaw` | `\$100,000` | `1.0 bps` | **`volMult: 1.45`** (applied directly to `SmaExchange.intraday_activity().x` and session opening gap amplitude!), `eventSeverityMult: 1.15` | High-voltage swing market; mean-reversion/RSI quant & strict stops shine, sloppy leverage dies fast! |
| `high_rates` | `\$100,000` | `1.0 bps` | **`rateOffset: +3.5`** (added to `SmaMacro.snapshot()` `policyRate` & `realRate`, automatically raising `SmaMargin.live_margin_rate()`, raising high-PE growth valuation headwinds in `SmaExchange`, and granting `+3.5%` annualized idle cash yield bonus!) | High-rate macro era; value, dividends, cash discipline & macro hedges dominate! |
| `crisis_gauntlet` | `\$80,000` | `1.5 bps` | **`eventFreqMult: 1.50`**, **`eventSeverityMult: 1.30`**, **`volMult: 1.20`**, `xpMult: 1.25` | Frequent macro & market shocks; ultimate risk-management gauntlet! |
| `iron_fiduciary` | `\$60,000` | `1.2 bps` | **`drawdownTightenPct: 2.0`** (mandate & fund max drawdown limits tightened by `2%`, floor `>= 4%`), **`feeIncomeMult: 1.35`**, **`trustGainMult: 1.25`**, `walletStart: 1000.0` | Strict fiduciary discipline rewarded with rich client trust & institutional fees! |

#### Clean Engine Wiring (Zero Side Effects on `"standard"`)
- Store active preset config in `exchange.state["presetMutators"]` (normalized on load from `career["presetId"]`, keeping `SAVE_VERSION = 1` intact!).
- `SmaExchange`:
  - Multiply intraday volatility & gap amplitude by `float(mutators.get("volMult", 1.0))` (when `== 1.0`, exact same float path!).
  - Apply `rateOffset` when reading `SmaMacro.snapshot()` (pass optional `rate_offset: float = 0.0` parameter to `SmaMacro.snapshot(day, seed, rate_offset := 0.0)` — default `0.0` guarantees 100% backward compatibility!).
  - Accrue modest positive daily idle cash interest when `rateOffset > 0.0` on unborrowed cash (`SmaMargin` / close step), rewarding cash discipline in `high_rates`!
- `SmaMarketEvents`:
  - Multiply event spawn chance & shock impact cleanly by `eventFreqMult` / `eventSeverityMult` when present (defaults `1.0`).
- `SmaMandate` & `SmaFund`:
  - Apply `drawdownTightenPct`, `feeIncomeMult`, and `trustGainMult` cleanly on mandate sign/settlement and fund fee/trust calculations.
- **UI Visibility**:
  - Show crisp **Rule Mutator Badges** (e.g., `波动 ×1.45` / `利率 +3.5%` / `回撤红线 -2% · 托管费 +35%`) in the New Game / NG+ Preset selector (`ui/main.gd` & `statements_screen.gd` / `endgame` NG+ card) and on the `career` screen header so players always know what rules govern their run!

---

### WP `V22-4` — Automated Tests, Multi-Resolution Visual Acceptance & Docs (`v2.2.0`)

#### Automated Unit Tests (`tests/test_institutional_desk_and_presets_v22.gd`, registered in `tests/run_tests.gd`)
1. **Institutional ETFs & Pending Orders**:
   - `fund_quotes()` includes listed ETFs; `SmaFund` can buy/sell/short/cover ETFs and report them accurately in `position_rows` & `metrics`.
   - `SmaMandate` allows ETFs on general mandates and rejects non-compliant tickers on sector-restricted rare tenders.
   - Working `limit` and `stop` orders on both `SmaFund` and `SmaMandate` trigger accurately when price crosses threshold, respect compliance caps, can be cancelled cleanly, and round-trip cleanly under `SAVE_VERSION = 1`.
2. **Crisis Hedge Simulator**:
   - `SmaHedgeOps.simulate_fund_shock()` computes strictly smaller hedged drawdown than unhedged drawdown on a net-long equity fund and produces valid bounded `suggestedMktShortShares`.
3. **Origin Traits & 6 Preset Mutators**:
   - All 3 origins return distinct valid `origin_traits()` and measurably apply their perks (`broker_clerk` reduces `fee_bps` by 20%; `career_switcher` boosts composure recovery; `finance_grad` trims research/macro cooldown).
   - `"standard"` produces exact baseline mutators (`1.0` / `0.0`).
   - `"whipsaw"` measurably widens simulated price dispersion vs `"standard"` on the same seed.
   - `"high_rates"` raises `SmaMacro.snapshot()` `policyRate` by `+3.5` and increases `SmaMargin.live_margin_rate()`.
   - `"iron_fiduciary"` tightens mandate drawdown cap by `2.0%` and increases mandate fee payout by `35%`.
   - `"crisis_gauntlet"` increases shock severity/frequency cleanly.
   - Save/load restores both `originId` and `presetId` mutators deterministically under `SAVE_VERSION = 1`.

#### Automated Integration & Visual Verification (`tests/integration.gd` + `tests/screenshot.gd`)
1. Add `_check_v22_institutional_desk_and_presets(main, failures)` in `tests/integration.gd`:
   - Activate a mandate and verify the `受托专户` tab appears on `SmaTradeScreen`, `% NAV` quick sizing works, compliance preview updates, submitting a market/limit order succeeds, and clicking a mandate position jumps directly to `trade` in `"mandate"` mode.
   - Activate Formal Fund and verify the `远望基金` tab appears on `SmaTradeScreen`, ETFs can be traded on the fund book, working stop/limit orders appear & cancel cleanly, clicking a fund position jumps directly to `trade` in `"fund"` mode, and Crisis Hedge Simulator computes & executes a hedge cleanly.
   - Verify New Game / Career UI displays Origin Trait and Preset Mutator badges cleanly on `1440×900`, `1280×720`, and `390×720` (`zh_CN` & `en`) with zero clipping.
2. Extend `tests/screenshot.gd` to capture & visually inspect PNGs across `1440×900`, `1280×720`, `390×720`, `zh_CN`/`en`, `dark`/`light`:
   - `trade_fund_book_v22` (Flagship Trade Desk switched to Farview Fund with `% NAV` ticket + ETF chart + working order)
   - `trade_mandate_book_v22` (Flagship Trade Desk switched to Mandate with compliance guardrail meter)
   - `fund_hedge_sim_v22` (Fund Crisis Hedge Simulator card showing Before vs After `-20%` crash drawdown)
   - `new_game_origins_presets_v22` (Origin Trait & Preset Mutator badges)
3. Update `project.godot`, `export_presets.cfg`, `CHANGELOG.md`, `README.md`, `README.en.md` for `v2.2.0`.

---

## 3. Acceptance Checklist (Must All Be True Before Reporting Done)

- [ ] `SmaTradeScreen` cleanly supports switching between `Personal`, `Mandate`, and `Fund` books with clear visual book framing, `% NAV` quick-size pills, live compliance/liquidity warnings, ETF trading, and working limit/stop orders.
- [ ] Every holding row on `SmaFundScreen` and `SmaMandateCard` is clickable and jumps straight to `SmaTradeScreen` with that book & ticker selected.
- [ ] Institutional trade executions trigger `"fill"` SFX, pixel FX, and living-floor character reactions without distorting personal-account counters.
- [ ] Fund Crisis Hedge Simulator renders clear Before/After shock drawdown bars and executes a 1-click hedge cleanly.
- [ ] All 3 Protagonist Origins have real, balanced, visibly documented mechanical traits; all 6 Career Presets apply real deterministic engine mutators while `"standard"` stays 100% regression-free.
- [ ] Unit tests (`run_tests.gd`), Integration test (`integration.tscn`), and 45-day Autoplay (`autoplay_smoke.tscn`) ALL PASS with zero failures.
- [ ] Rendered screenshots inspected across `1440×900`, `1280×720`, `390×720`, `zh_CN` & `en`, `dark` & `light` — zero clipping, zero overlap, zero missing glyphs.
- [ ] `SAVE_VERSION = 1` preserved, `core/` free of UI dependencies, `git diff --check` clean, all changes kept local (no stage/commit/push).
