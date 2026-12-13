#!/usr/bin/env bash
# 重新生成内置字体：下载 Google Fonts 可变字体 → 按 GB2312 子集化为 woff2
set -euo pipefail
cd "$(dirname "$0")/.."
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

python3 -m pip install --quiet fonttools brotli

base="https://raw.githubusercontent.com/google/fonts/main"
curl -fsSL -o "Nunito[wght].ttf"        "$base/ofl/nunito/Nunito%5Bwght%5D.ttf"
curl -fsSL -o "OpenSans[wdth,wght].ttf" "$base/ofl/opensans/OpenSans%5Bwdth,wght%5D.ttf"
curl -fsSL -o "Rubik[wght].ttf"         "$base/ofl/rubik/Rubik%5Bwght%5D.ttf"
curl -fsSL -o "NotoSansSC[wght].ttf"    "$base/ofl/notosanssc/NotoSansSC%5Bwght%5D.ttf"
curl -fsSL -o "NotoSerifSC[wght].ttf"   "$base/ofl/notoserifsc/NotoSerifSC%5Bwght%5D.ttf"

python3 - <<'PY'
chars = []
for hi in range(0xB0, 0xF8):
    for lo in range(0xA1, 0xFF):
        try:
            chars.append(bytes([hi, lo]).decode('gb2312'))
        except Exception:
            pass
latin = [chr(c) for c in range(0x20, 0x7F)]
open('chars.txt', 'w').write(''.join(dict.fromkeys(latin + chars)))
PY

OUT="$(cd - >/dev/null && pwd)/Resources/Fonts"
mkdir -p "$OUT"

pyftsubset "Nunito[wght].ttf" --unicodes="U+0000-00FF,U+2010-2027,U+2039-203A" \
  --layout-features="kern,liga" --flavor=woff2 --output-file="$OUT/nunito.woff2"
pyftsubset "OpenSans[wdth,wght].ttf" --unicodes="U+0000-00FF,U+2010-2027" \
  --layout-features="kern,liga" --flavor=woff2 --output-file="$OUT/opensans.woff2"
pyftsubset "Rubik[wght].ttf" --unicodes="U+0000-00FF,U+2010-2027" \
  --layout-features="kern,liga" --flavor=woff2 --output-file="$OUT/rubik.woff2"
pyftsubset "NotoSansSC[wght].ttf" --text-file=chars.txt --unicodes="U+3000-303F,U+FF00-FFEF,U+2010-2027" \
  --layout-features="kern,liga" --flavor=woff2 --output-file="$OUT/notosanssc.woff2"
pyftsubset "NotoSerifSC[wght].ttf" --text-file=chars.txt --unicodes="U+3000-303F,U+FF00-FFEF,U+2010-2027" \
  --layout-features="kern,liga" --flavor=woff2 --output-file="$OUT/notoserifsc.woff2"

ls -lh "$OUT"
