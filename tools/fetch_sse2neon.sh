#!/usr/bin/env bash
# Fetch sse2neon (pinned, sha256-checked) into third_party/sse2neon/ for ARM64 builds of the native solver tools.
# sse2neon (https://github.com/DLTcollab/sse2neon, MIT) implements the SSE intrinsics with NEON. It is only
# needed when an ARM64 build compiles SSE code; x86 builds never use it.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VER=v1.8.0
SHA256=07723c9f9457dd4316f1fde3dd4eb6f31dd67d9955f6c21f4e609ac1698be48a
DEST="$ROOT/third_party/sse2neon/sse2neon.h"
sha() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
if [ -f "$DEST" ] && [ "$(sha "$DEST")" = "$SHA256" ]; then echo "sse2neon $VER already in place"; exit 0; fi
mkdir -p "$(dirname "$DEST")"
tmp="$(mktemp)"; trap 'rm -f "$tmp"' EXIT
curl -fsSL -o "$tmp" "https://raw.githubusercontent.com/DLTcollab/sse2neon/$VER/sse2neon.h"
got="$(sha "$tmp")"
[ "$got" = "$SHA256" ] || { echo "sse2neon $VER: sha256 mismatch ($got)" >&2; exit 1; }
mv "$tmp" "$DEST"; trap - EXIT
echo "sse2neon $VER -> third_party/sse2neon/sse2neon.h"
