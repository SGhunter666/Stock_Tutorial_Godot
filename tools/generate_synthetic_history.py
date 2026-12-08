#!/usr/bin/env python3
"""Generate original history lab bars from the fictional issuer catalogue and scenario rules."""

import argparse
import json
import math
import random
from datetime import date, timedelta
from pathlib import Path

from compress_history import main as compress_history

ROOT = Path(__file__).resolve().parents[1]
HISTORY = ROOT / "data" / "history"
SOURCE = "Synthetic historical-regime simulation (offline educational dataset)"
BENCHMARK = "SMA-MKT"
VERSION = "synthetic-v1"

# Market log-price anchors. Between anchors, common shocks and the sector
# and issuer factors generate movements independently of external prices.
SCENARIOS = {
    "2008-crisis": (8017, (
        ("2007-07-01", 0.0), ("2007-10-31", 0.05), ("2008-08-19", -0.25),
        ("2008-11-20", -0.66), ("2009-01-07", -0.50), ("2009-03-09", -0.75),
        ("2009-07-01", -0.42),
    ), (("2008-09-15", "2009-03-09", 0.024),)),
    "2015-long": (15205, (
        ("2015-01-01", 0.0), ("2015-08-21", 0.15), ("2016-02-12", 0.04),
        ("2018-09-28", 0.63), ("2018-12-24", 0.37), ("2020-02-19", 0.81),
        ("2020-03-23", 0.40), ("2021-11-19", 1.27), ("2022-12-29", 0.84),
        ("2024-07-17", 1.42), ("2024-08-05", 1.34), ("2026-10-31", 1.78),
    ), (("2020-02-20", "2020-05-11", 0.026), ("2022-03-16", "2022-12-30", 0.016))),
    "2020-covid": (20143, (
        ("2020-01-02", 0.0), ("2020-02-19", 0.10), ("2020-03-23", -0.34),
        ("2020-06-03", 0.01), ("2020-09-02", 0.23), ("2020-10-28", 0.13),
        ("2020-12-31", 0.29),
    ), (("2020-02-20", "2020-04-30", 0.034),)),
    "2022-hikes": (22183, (
        ("2022-01-03", 0.0), ("2022-03-14", -0.14), ("2022-03-29", -0.04),
        ("2022-06-17", -0.28), ("2022-08-15", -0.14), ("2022-10-14", -0.32),
        ("2022-11-30", -0.24), ("2022-12-30", -0.34),
    ), (("2022-03-16", "2022-12-30", 0.016),)),
    "1987-crash": (19871, (
        ("1987-07-01", 0.0), ("1987-08-25", 0.11), ("1987-10-13", 0.02),
        ("1987-10-19", -0.32), ("1987-10-26", -0.36), ("1987-12-04", -0.34),
        ("1988-03-18", -0.18), ("1988-06-30", -0.11),
    ), (("1987-10-14", "1987-11-12", 0.042), ("1987-11-13", "1988-01-15", 0.020))),
    "1997-asia": (19973, (
        ("1997-06-02", 0.0), ("1997-07-15", 0.06), ("1997-10-27", -0.16),
        ("1997-12-19", -0.24), ("1998-04-17", -0.06), ("1998-08-31", -0.38),
        ("1998-10-08", -0.42), ("1998-11-30", -0.14),
    ), (("1997-10-15", "1998-01-20", 0.024), ("1998-08-10", "1998-10-22", 0.031))),
    "2000-dotcom": (20009, (
        ("2000-01-03", 0.0), ("2000-03-10", 0.14), ("2000-05-24", -0.06),
        ("2000-09-01", 0.06), ("2000-12-20", -0.24), ("2001-01-31", -0.13),
        ("2001-04-04", -0.38), ("2001-05-22", -0.23), ("2001-09-21", -0.52),
        ("2001-12-31", -0.35),
    ), (("2000-03-13", "2000-05-30", 0.024), ("2001-02-15", "2001-10-15", 0.023))),
    "2023-banks": (20237, (
        ("2023-01-03", 0.0), ("2023-02-02", 0.09), ("2023-03-13", -0.04),
        ("2023-05-04", 0.02), ("2023-07-31", 0.18), ("2023-10-27", 0.07),
        ("2023-12-29", 0.24),
    ), (("2023-03-08", "2023-05-08", 0.026), ("2023-09-20", "2023-11-01", 0.015))),
}

GROUPS = {
    "technology": "software", "financials": "financials", "utilities": "utilities",
    "energy": "energy", "healthcare": "healthcare", "industrials": "industrials",
    "consumer": "consumer", "realestate": "realestate", "telecom": "communication",
    "materials": "materials", "communication": "communication",
}

EXTRA_ISSUERS = (
    ("Cinder Wren Silicon", "technology", "semiconductors"),
    ("Four Weirs Foundry", "technology", "semiconductors"),
    ("Vellum Ridge Chips", "technology", "semiconductors"),
    ("Finch Weave Networks", "telecom", "communication"),
    ("Rimebell Interactive", "technology", "software"),
    ("Slate Cask Brewing", "consumer", "consumer"),
    ("Loam Bee Provisions", "consumer", "consumer"),
    ("Moorfield Trials", "healthcare", "biotech"),
    ("Saltwork Biologics", "healthcare", "biotech"),
    ("Linnet Clinical Devices", "healthcare", "healthcare"),
    ("Cairn Fork Utilities", "utilities", "utilities"),
    ("Marsh Lamp Storage", "energy", "energy"),
    ("Rookstone Leasing", "realestate", "realestate"),
    ("Peregrine Freight", "industrials", "industrials"),
    ("Fallow Alloy Works", "materials", "materials"),
)
SECTOR_TILTS = {
    "2008-crisis": {"financials": -0.30, "realestate": -0.16, "consumer": -0.08},
    "2015-long": {"technology": 0.40, "telecom": 0.08, "energy": -0.18, "utilities": 0.12},
    "2020-covid": {"technology": 0.24, "healthcare": 0.12, "energy": -0.46, "realestate": -0.18},
    "2022-hikes": {"technology": -0.22, "realestate": -0.13, "energy": 0.53,
                   "utilities": 0.21, "healthcare": 0.18, "consumer": 0.02},
    "1987-crash": {"financials": -0.22, "technology": -0.16, "industrials": -0.12,
                   "utilities": 0.14, "healthcare": 0.12, "consumer": 0.08},
    "1997-asia": {"financials": -0.34, "realestate": -0.30, "materials": -0.24,
                  "energy": -0.18, "healthcare": 0.16, "utilities": 0.14, "technology": 0.10},
    "2000-dotcom": {"technology": -0.54, "telecom": -0.44, "communication": -0.38,
                    "utilities": 0.24, "healthcare": 0.22, "consumer": 0.18, "energy": 0.16},
    "2023-banks": {"financials": -0.28, "realestate": -0.18, "utilities": -0.08,
                   "technology": 0.44, "communication": 0.34, "consumer": 0.10},
}


def sessions(start: str, end: str, count: int, events: list[dict]) -> list[date]:
    beginning, finish = date.fromisoformat(start), date.fromisoformat(end)
    days = [beginning + timedelta(days=i) for i in range((finish - beginning).days + 1)]
    candidates = [day for day in days if day.weekday() < 5
                  and (day.month, day.day) not in {(1, 1), (7, 4), (12, 25)}]
    # Spread fictional market closures across the session calendar while keeping
    # weekdays with a scheduled scenario event and the first and final sessions.
    protected = {date.fromisoformat(e["date"]) for e in events}
    removable = [day for day in candidates[1:-1] if day not in protected]
    removals = len(candidates) - count
    if not 0 <= removals <= len(removable):
        raise ValueError(f"Cannot fit {count} sessions between {start} and {end}")
    dropped = {removable[(2 * i + 1) * len(removable) // (2 * removals)]
               for i in range(removals)}
    return [day for day in candidates if day not in dropped]


def market_path(days: list[date], anchors: tuple, stress: tuple,
                events: list[dict], rng: random.Random) -> list[tuple]:
    points = [(date.fromisoformat(day), level) for day, level in anchors]
    stress = [(date.fromisoformat(start), date.fromisoformat(end), vol)
              for start, end, vol in stress]
    tones = {date.fromisoformat(e["date"]): e["tone"] for e in events}
    path = []
    segment, noise, last_noise, last_trend = 0, 0.0, 0.0, points[0][1]
    volatility = 0.006
    for day in days:
        while segment + 1 < len(points) - 1 and day > points[segment + 1][0]:
            segment += 1
        left, right = points[segment], points[segment + 1]
        weight = min(1.0, max(0.0, (day - left[0]).days / (right[0] - left[0]).days))
        trend = left[1] + (right[1] - left[1]) * weight
        scheduled = max((v for start, end, v in stress if start <= day <= end), default=0.007)
        shock = {"down": -0.022, "up": 0.016}.get(tones.get(day, ""), 0.0)
        if day.weekday() == 0:
            shock += sum({"down": -0.018, "up": 0.014}.get(tones.get(day - timedelta(days=lag), ""), 0)
                         for lag in (1, 2))
        volatility = 0.72 * volatility + 0.28 * scheduled
        noise = 0.88 * noise + rng.gauss(0.0, volatility) + shock
        path.append((trend - last_trend + noise - last_noise, volatility + abs(shock) * 0.5))
        last_noise, last_trend = noise, trend
    return path


def build_bars(dates: list[str], market: list[tuple], factor: list[float],
               tilt: float, rng: random.Random, index: int, benchmark: bool) -> list[list]:
    price = 100.0 if benchmark else 19.0 + (index * 23 % 92) + rng.random() * 12.0
    volume_base = 4_800_000 if benchmark else rng.randint(700_000, 4_800_000)
    beta = 1.0 if benchmark else rng.uniform(0.6, 1.55)
    variation = 0.0 if benchmark else rng.uniform(-0.16, 0.22)
    bars = []
    signal = previous_signal = 0.0
    for day, ((move, vol), industry) in enumerate(zip(market, factor)):
        idiosyncratic = 0.0 if benchmark else rng.gauss(0.0, vol * 0.54)
        signal = 0.94 * signal + idiosyncratic
        change = beta * move + industry + signal - previous_signal + (tilt + variation) / len(dates)
        previous_signal = signal
        opening = max(1.0, price * math.exp(rng.gauss(0.0, vol * 0.28)))
        close = max(1.0, price * math.exp(change))
        high = max(opening, close) * math.exp(abs(rng.gauss(0, vol * 0.54)))
        low = min(opening, close) * math.exp(-abs(rng.gauss(0, vol * 0.54)))
        volume = round(volume_base * (0.70 + rng.random() * 0.52 + 12 * abs(change)
                                      + 28 * vol) / 10_000) * 10_000
        bars.append([dates[day], round(opening, 2), round(high, 2), round(low, 2),
                     round(close, 2), volume])
        price = close
    return bars


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate synthetic history datasets.")
    parser.add_argument("--only", nargs="*", help="Regenerate only the specified scenario IDs.")
    args = parser.parse_args()
    selected = set(args.only) if args.only else None

    catalog_path = HISTORY / "catalog.json"
    catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
    companies = json.loads((ROOT / "data" / "companies.json").read_text(encoding="utf-8"))
    issuers = [(c["name"], c["sector"], GROUPS[c["sector"]]) for c in companies["companies"]]
    issuers.extend(EXTRA_ISSUERS)
    for scenario in catalog["scenarios"]:
        scenario_id = scenario["id"]
        if selected is not None and scenario_id not in selected:
            continue
        seed, anchors, stress = SCENARIOS[scenario_id]
        rng = random.Random(seed)
        days = sessions(scenario["start"], scenario["end"], scenario["barCount"], scenario["events"])
        dates = [day.isoformat() for day in days]
        market = market_path(days, anchors, stress, scenario["events"], rng)
        factors = {
            sector: [rng.gauss(0, vol * 0.36) for _, vol in market]
            for sector in sorted({issuer[1] for issuer in issuers})
        }
        # Sample across industries, preserving F001 as a familiar teaching
        # example in every regime and the same IDs across all four scenarios.
        order = [0]
        for sector in factors:
            if sector != issuers[0][1]:
                order.append(next(i for i, row in enumerate(issuers) if row[1] == sector))
        order.extend(rng.sample([i for i in range(len(issuers)) if i not in order],
                                len(issuers) - len(order)))
        rows = []
        for i in order[:scenario["tickerCount"]]:
            name, sector, group = issuers[i]
            bars = build_bars(dates, market, factors[sector],
                              SECTOR_TILTS[scenario_id].get(sector, 0.0),
                              random.Random(seed * 131 + i), i, False)
            rows.append(dict(symbol=f"F{i + 1:03d}", name=name, sector=sector, pack=group,
                             benchmark=False, bars=bars))
        bench_bars = build_bars(dates, market, [0.0] * len(days), 0.0, rng, 0, True)
        rows.append(dict(symbol=BENCHMARK, name="Academy Broad Market", sector="index",
                         benchmark=True, pack="", bars=bench_bars))
        scenario.update(source=SOURCE, adjusted=False, benchmark=BENCHMARK, dataVersion=VERSION)
        dataset = {key: scenario[key] for key in ("id", "source", "adjusted", "currency",
                                                  "benchmark", "start", "end", "dataVersion")}
        dataset["tickers"] = rows
        (HISTORY / scenario["fileName"]).write_text(
            json.dumps(dataset, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    catalog_path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    compress_history()


if __name__ == "__main__":
    main()
