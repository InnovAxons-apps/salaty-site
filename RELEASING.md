# Releasing the Salaty desktop apps

Installers are hosted on **GitHub Releases** of this public repo, never committed to git.
Salaty's source code stays in the private `InnovAxons-apps/salaty` repo (`../salaty-app`).

## Download URLs (stable, version-free)

The site's `#download` section links to:

```
https://github.com/InnovAxons-apps/salaty-site/releases/latest/download/<file>
```

| File | Platform |
|---|---|
| `Salaty-Windows-x64-Setup.exe` | Windows 10/11 installer (Inno Setup, per-user, no admin) |
| `Salaty-Windows-x64-Portable.zip` | Windows, no install |
| `Salaty-macOS-Universal.dmg` | macOS 13+, Apple silicon + Intel |
| `Salaty-Linux.deb` | Ubuntu 22.04+ / Debian-based |
| `SHA256SUMS.txt` | SHA-256 of every file above |

`releases/latest/download/` always points at the newest release, so the site never needs
editing for a new version. Android and Wear OS ship through Google Play.

Windows is also in the **Microsoft Store** (product `9PJP5KW1DTQ1`, live since 24 December 2026), and the
site's main Windows button goes there: `https://apps.microsoft.com/detail/9PJP5KW1DTQ1`. Each Windows
release also needs a Store package uploaded in Partner Center, or Store users stay on the old version.

## Cutting a release (vX.Y.Z, semantic versioning)

1. **Pick the version.** Patch (`1.0.1`) for fixes, minor (`1.1.0`) for features, major for breaking changes.
   Bump the version in each app (macOS `VERSION=`, Windows `<Version>` in `Salaty.App.csproj`, Linux `VERSION` in `build_deb.py`).
2. **Build** (in `../salaty-app`):
   - macOS: `cd apps/macos && VERSION=X.Y.Z bash scripts/build_dmg.sh`
   - Windows installer and portable zip: run the **Desktop · Windows build** workflow with `version` X.Y.Z, then
     `gh run download <run-id> --repo InnovAxons-apps/salaty -n Salaty-Windows-Setup -D apps/windows/dist` and the
     same with `-n Salaty-Windows-Portable`. (The zip can also be built in Docker: `VERSION=X.Y.Z bash scripts/build_windows_zip.sh`.)
   - Linux: `cd apps/linux && python3 scripts/build_deb.py`
3. **Write the notes:** `releases/vX.Y.Z.md` (copy the last one).
4. **Dry run:** `scripts/release.sh vX.Y.Z` stages the files under `release/dist/vX.Y.Z/` with the
   stable names and writes + checks `SHA256SUMS.txt`.
5. **Check and push** the site: `python3 scripts/check_site.py`, commit, push `main`.
6. **Publish:** `scripts/release.sh vX.Y.Z --publish` (tags `vX.Y.Z` on `main` and uploads).
   It refuses if a file is missing, the tree is dirty, `main` isn't pushed, or the tag already exists.

Never replace files on an existing release: cut a new patch version instead, so old checksums stay true.

## Moving to Cloudflare R2 later

Upload the same folder (`release/dist/vX.Y.Z/`) to both `salaty/vX.Y.Z/` and `salaty/latest/`
in the bucket, then swap the base URL in the site and the checker in one go:

```bash
grep -rl 'github.com/InnovAxons-apps/salaty-site/releases/latest/download/' --include='*.html' --include='*.py' . \
  | xargs sed -i '' 's#https://github.com/InnovAxons-apps/salaty-site/releases/latest/download/#https://downloads.innovaxons.com/salaty/latest/#g'
python3 scripts/check_site.py
```

## Not code-signed yet

- **Windows SmartScreen** warns "Windows protected your PC" → *More info* → *Run anyway*.
  Fix: an OV/EV code-signing certificate (or Azure Trusted Signing), or ship via the Microsoft Store.
- **macOS Gatekeeper** says it can't check the app → *System Settings → Privacy & Security → Open Anyway*.
  Fix: Apple Developer ID signing + notarization (`notarytool`) and a stapled DMG.
- Both notes are shown on the site under *Install notes and checking your download*.
