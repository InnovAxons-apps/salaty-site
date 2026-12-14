#!/usr/bin/env bash
# Cut a Salaty desktop release on GitHub Releases (InnovAxons-apps/salaty-site).
#
#   scripts/release.sh vX.Y.Z            # stage + checksum only (safe dry run)
#   scripts/release.sh vX.Y.Z --publish  # also create the GitHub release
#
# It copies the built installers to release/dist/vX.Y.Z/ under stable, version-free
# names (the website links to .../releases/latest/download/<name>), writes
# SHA256SUMS.txt, checks it, and (with --publish) uploads everything with the notes
# in releases/vX.Y.Z.md. Installers are never committed: release/ is gitignored.
#
# Where the built files come from (override any with an env var):
#   SALATY_APP_DIR  ../salaty-app
#   WIN_SETUP       $SALATY_APP_DIR/apps/windows/dist/Salaty-Windows-x64-Setup.exe
#   WIN_ZIP         $SALATY_APP_DIR/apps/windows/dist/Salaty-<ver>-win-x64.zip
#   MAC_DMG         $SALATY_APP_DIR/apps/macos/dist/Salaty-<ver>-macOS-Universal.dmg
#   LINUX_DEB       $SALATY_APP_DIR/apps/linux/dist/salaty_<ver>_all.deb
set -euo pipefail

REPO="InnovAxons-apps/salaty-site"
SITE_DIR="$(cd "$(dirname "$0")/.." && pwd)"

TAG="${1:-}"
MODE="${2:-}"
if [[ ! "$TAG" =~ ^v([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
  echo "Usage: scripts/release.sh vX.Y.Z [--publish]" >&2
  exit 1
fi
VER="${TAG#v}"
if [[ -n "$MODE" && "$MODE" != "--publish" ]]; then
  echo "Unknown option: $MODE (only --publish)" >&2
  exit 1
fi

APP_DIR="${SALATY_APP_DIR:-$SITE_DIR/../salaty-app}"
WIN_SETUP="${WIN_SETUP:-$APP_DIR/apps/windows/dist/Salaty-Windows-x64-Setup.exe}"
WIN_ZIP="${WIN_ZIP:-$APP_DIR/apps/windows/dist/Salaty-$VER-win-x64.zip}"
MAC_DMG="${MAC_DMG:-$APP_DIR/apps/macos/dist/Salaty-$VER-macOS-Universal.dmg}"
LINUX_DEB="${LINUX_DEB:-$APP_DIR/apps/linux/dist/salaty_${VER}_all.deb}"
NOTES="$SITE_DIR/releases/$TAG.md"

# source path -> stable public name (keep in sync with the #download links in */index.html)
SOURCES=("$WIN_SETUP" "$WIN_ZIP" "$MAC_DMG" "$LINUX_DEB")
NAMES=("Salaty-Windows-x64-Setup.exe" "Salaty-Windows-x64-Portable.zip" "Salaty-macOS-Universal.dmg" "Salaty-Linux.deb")

missing=0
for src in "${SOURCES[@]}" "$NOTES"; do
  if [[ ! -s "$src" ]]; then echo "MISSING: $src" >&2; missing=1; fi
done
if [[ $missing -ne 0 ]]; then
  echo "Build the missing files first (see RELEASING.md)." >&2
  exit 1
fi

OUT="$SITE_DIR/release/dist/$TAG"
rm -rf "$OUT"
mkdir -p "$OUT"
for i in "${!SOURCES[@]}"; do
  cp "${SOURCES[$i]}" "$OUT/${NAMES[$i]}"
done

(
  cd "$OUT"
  shasum -a 256 "${NAMES[@]}" > SHA256SUMS.txt
  shasum -a 256 -c SHA256SUMS.txt >/dev/null
)
echo "Staged $OUT:"
(cd "$OUT" && ls -lh | awk 'NR>1 {print "  " $5 "\t" $9}')
echo
cat "$OUT/SHA256SUMS.txt"

if [[ "$MODE" != "--publish" ]]; then
  echo
  echo "Dry run only. To publish: scripts/release.sh $TAG --publish"
  exit 0
fi

# Publish: the tag must point at a pushed, clean main so the release matches the live site.
cd "$SITE_DIR"
if [[ -n "$(git status --porcelain)" ]]; then
  echo "Commit or stash your changes first." >&2; exit 1
fi
if [[ "$(git rev-parse --abbrev-ref HEAD)" != "main" ]]; then
  echo "Run this on main." >&2; exit 1
fi
git fetch -q origin main
if [[ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]]; then
  echo "Push main first (local and origin/main differ)." >&2; exit 1
fi
if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
  echo "Release $TAG already exists. Bump the version instead of replacing files." >&2; exit 1
fi

gh release create "$TAG" \
  --repo "$REPO" \
  --target main \
  --title "Salaty $VER" \
  --notes-file "$NOTES" \
  --latest \
  "$OUT"/*

echo
echo "Published: https://github.com/$REPO/releases/tag/$TAG"
echo "Check one stable link:"
echo "  curl -sIL https://github.com/$REPO/releases/latest/download/SHA256SUMS.txt | grep -i '^HTTP'"
