#!/usr/bin/env bash
set -euo pipefail

godot=${1:-godot}
output=${2:-build/releases}
version=$(sed -n 's/^config\/version="\([^"]*\)"$/\1/p' project.godot)
[[ "$version" =~ ^(beta-[0-9]+(\.[0-9]+)*|v[0-9]+(\.[0-9]+)*)$ ]] || {
    echo "Invalid release version in project.godot: $version" >&2
    exit 1
}

mkdir -p "$output"
output=$(cd "$output" && pwd)
case "$output" in
    "$PWD"/*) touch "$output/.gdignore" ;;
esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/win" "$work/web"
prefix="StockMarketAcademy_${version}"

"$godot" --headless --path . --log-file "$work/windows.log" \
    --export-release "Windows Desktop" "$work/win/${prefix}.exe"
test -s "$work/win/${prefix}.exe"
(cd "$work/win" && zip -q -r "$work/${prefix}_windows_x64.zip" .)

"$godot" --headless --path . --log-file "$work/macos.log" \
    --export-release "macOS" "$work/${prefix}_macos_universal.zip"
test -s "$work/${prefix}_macos_universal.zip"

"$godot" --headless --path . --log-file "$work/web.log" \
    --export-release "Web" "$work/web/index.html"
test -s "$work/web/index.html"
test -s "$work/web/index.wasm"
test -s "$work/web/index.pck"
python3 tools/finalize_web_pwa.py "$work/web"
touch "$work/web/.nojekyll"
(cd "$work/web" && zip -q -r "$work/${prefix}_web_html5.zip" .)

mv "$work"/"${prefix}"_*.zip "$output/"
ls -lh "$output"/"${prefix}"_*.zip
