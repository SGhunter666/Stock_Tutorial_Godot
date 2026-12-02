## Market-maker quote and depth estimates for the exchange.
class_name SmaExchangeLiquidity
extends RefCounted


## Computes real-world market-maker liquidity stress: during violent crashes,
## gap shocks (>= 3.2%), thin-cap panics, or the chaotic first 15 minutes of an
## earnings release, market makers pull depth and widen bid-ask spreads up to
## 5.5x, punishing blind market orders with realistic slippage.
static func stress(state: Dictionary, cs: Dictionary) -> Dictionary:
	if state.is_empty():
		return {"spreadMult": 1.0, "depthMult": 1.0}
	var company: Dictionary = cs.get("company", {})
	var prev_close := maxf(0.01, float(cs.get("prevClose", cs.get("last", 1.0))))
	var last := maxf(0.01, float(cs.get("last", prev_close)))
	var abs_move := absf(last - prev_close) / prev_close
	var spread_mult := 1.0
	var depth_mult := 1.0
	if abs_move >= 0.032:
		var excess := clampf((abs_move - 0.030) / 0.07, 0.0, 1.5)
		spread_mult += excess * 2.8
		depth_mult *= clampf(1.0 - excess * 0.42, 0.35, 1.0)
	var day := int(state.get("dayIndex", 0))
	var second := int(state.get("second", 0))
	var last_earn: Dictionary = cs.get("lastEarnings", {})
	if not last_earn.is_empty() and int(last_earn.get("day", -999)) == day and second < 900:
		var open_decay := 1.0 - float(second) / 900.0
		spread_mult += 1.5 * open_decay
		depth_mult *= clampf(1.0 - 0.40 * open_decay, 0.40, 1.0)
	if String(company.get("liquidity", "normal")) == "thin" \
			and float(state.get("marketFactor", 0.0)) < -0.0022:
		spread_mult *= 1.55
		depth_mult *= 0.65
	var effect := SmaMarketCatalysts.effect_for(state, String(company.get("ticker", "")))
	spread_mult = clampf(spread_mult * float(effect.get("spreadMult", 1.0)), 1.0, 5.5 if effect.is_empty() else 8.0)
	depth_mult = clampf(depth_mult * float(effect.get("depthMult", 1.0)), 0.32, 1.0)
	return {"spreadMult": spread_mult, "depthMult": depth_mult}


static func refresh(state: Dictionary, ticker: String) -> void:
	var cs: Dictionary = state["companies"][ticker]
	var company: Dictionary = cs["company"]
	var avg_volume := maxf(1.0, float(company["avgVolume"]) * float(cs["splitFactor"]))
	var inventory_ratio := float(cs["inventory"]) / avg_volume
	var inventory_shift := clampf(inventory_ratio * float(company["impact"]) * 0.5, -0.2, 0.2)
	var mid := float(cs["fairValue"]) * (1.0 - inventory_shift)
	var liquidity := stress(state, cs)
	var spread_mult := float(liquidity["spreadMult"])
	var depth_mult := float(liquidity["depthMult"])
	cs["liquidityStress"] = spread_mult
	var half := maxf(0.01, mid * float(company["spread"]) * spread_mult / 20000.0)
	var eff_size := maxf(10.0, roundf(float(cs["mmSize"]) * depth_mult))
	cs["book"].set_market_maker(maxf(0.01, mid - half), mid + half, eff_size)
	var effect := SmaMarketCatalysts.effect_for(state, ticker)
	var ask_multiplier := float(effect.get("askDepthMult", 1.0))
	if ask_multiplier < 1.0:
		for level: Dictionary in cs["book"].mm_asks:
			level["size"] = maxi(1, int(roundf(int(level["size"]) * ask_multiplier)))
