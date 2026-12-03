#!/usr/bin/env python3
"""Complete Godot's Web export for installability and a cold offline reload."""

from __future__ import annotations

import json
import shutil
import sys
from html import escape
from pathlib import Path


def replace_once(source: str, old: str, new: str) -> str:
    if source.count(old) != 1:
        raise ValueError(f"Web export template changed: expected {old!r}")
    return source.replace(old, new, 1)


def finalize(directory: Path) -> None:
    manifest_path = directory / "index.manifest.json"
    worker_path = directory / "index.service.worker.js"
    html_path = directory / "index.html"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    if manifest["display"] != "standalone" or manifest["orientation"] != "any":
        raise ValueError("PWA must export in standalone mode with unrestricted orientation")

    icon_192 = "index.192x192.png"
    icon_source = Path(__file__).resolve().parents[1] / "assets/icons/pwa_192.png"
    shutil.copyfile(icon_source, directory / icon_192)
    manifest["icons"].append({"src": icon_192, "sizes": "192x192", "type": "image/png"})
    manifest["icons"].sort(key=lambda icon: int(icon["sizes"].split("x", 1)[0]))
    manifest["scope"] = "./"

    worker = worker_path.read_text(encoding="utf-8")
    extra_files = [manifest_path.name, *(icon["src"] for icon in manifest["icons"])]
    worker = replace_once(
        worker,
        "const FULL_CACHE = CACHED_FILES.concat(CACHEABLE_FILES);",
        f"const FULL_CACHE = CACHED_FILES.concat(CACHEABLE_FILES, {json.dumps(extra_files)});",
    )
    worker = replace_once(worker, "cache.addAll(CACHED_FILES)", "cache.addAll(FULL_CACHE)")
    worker = replace_once(
        worker,
        """		const referrer = event.request.referrer || '';
		const base = referrer.slice(0, referrer.lastIndexOf('/') + 1);
		const local = url.startsWith(base) ? url.replace(base, '') : '';
		const isCacheable = FULL_CACHE.some((v) => v === local) || (base === referrer && base.endsWith(CACHED_FILES[0]));""",
        """		const base = self.registration.scope;
		const path = url.split('?')[0];
		const local = path.startsWith(base) ? path.slice(base.length) : '';
		const home = isNavigate && (path === base || path === base + CACHED_FILES[0]);
		const isCacheable = FULL_CACHE.includes(local);""",
    )
    worker = replace_once(
        worker,
        "let cached = await cache.match(event.request);",
        "let cached = await cache.match(home ? CACHED_FILES[0] : event.request);",
    )
    html = html_path.read_text(encoding="utf-8")
    html = replace_once(html, 'href="index.apple-touch-icon.png"', 'href="index.180x180.png"')
    html = replace_once(
        html,
        '<meta name="viewport" content="width=device-width, user-scalable=no, initial-scale=1.0">',
        '<meta name="viewport" content="width=device-width, user-scalable=no, initial-scale=1.0, viewport-fit=cover">',
    )
    locales = Path(__file__).resolve().parents[1] / "locales"
    messages = {
        lang: json.loads((locales / f"{locale}.json").read_text(encoding="utf-8"))["web.loadingFirst"]
        for lang, locale in [("zh-CN", "zh_CN"), ("en", "en")]
    }
    progress = '<progress id="status-progress"></progress>'
    hints = "".join(f'<span lang="{lang}">{escape(message)}</span>' for lang, message in messages.items())
    html = replace_once(
        html, progress, f'{progress}\n\t\t\t<div id="status-loading" role="status">{hints}</div>'
    )
    html = replace_once(
        html,
        "statusOverlay.style.visibility = 'visible';",
        "statusOverlay.style.visibility = 'visible';\n\t\tstatusOverlay.dataset.mode = mode;",
    )
    for required in [*extra_files, "index.html", "index.js", "index.wasm", "index.pck"]:
        if not (directory / required).is_file():
            raise FileNotFoundError(required)
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    html_path.write_text(html, encoding="utf-8")
    worker_path.write_text(worker, encoding="utf-8")


if __name__ == "__main__":
    finalize(Path(sys.argv[1]))
