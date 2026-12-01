#!/usr/bin/env python3
"""Compress the catalogued historical datasets without changing their bytes."""

import gzip
import json
from pathlib import Path
from tempfile import NamedTemporaryFile


def main() -> None:
    history = Path(__file__).resolve().parents[1] / "data" / "history"
    catalog = json.loads((history / "catalog.json").read_text(encoding="utf-8"))
    for scenario in catalog["scenarios"]:
        source = history / f"{scenario['id']}.json"
        target = source.with_suffix(".json.gz")
        if not source.exists() and target.is_file():
            continue
        payload = source.read_bytes()
        with NamedTemporaryFile(dir=history, suffix=".tmp", delete=False) as output:
            staged = Path(output.name)
        try:
            with staged.open("wb") as output:
                with gzip.GzipFile(filename="", mode="wb", fileobj=output, mtime=0) as archive:
                    archive.write(payload)
            if gzip.decompress(staged.read_bytes()) != payload:
                raise ValueError(f"Gzip verification failed for {source.name}")
            staged.replace(target)
        finally:
            staged.unlink(missing_ok=True)
        source.unlink()
        print(f"{source.name}: {len(payload):,} → {target.stat().st_size:,} bytes")


if __name__ == "__main__":
    main()
