---
title: "LiteVUE Release Checklist"
abstract: "Decisions to settle once, then the steps for every release: test, build, sign, notarize, verify, upload."
date: 2026-12-27
status: "active"
---

# LiteVUE Release Checklist

## A. Decide once (before the first public release)

- [x] **D1 Bundle ID**: set to `io.github.kv3100123.litevue` in `LiteVUE/build_app.sh` (`.lvue` type: `io.github.kv3100123.litevue.map`).
- [x] **D2 Name and icon**: kept "LiteVUE" with custom original icon in `LiteVUE/Resources/AppIcon.icns` + non-affiliation notices.
- [x] **D3 License**: added Apache-2.0 `LICENSE` and Tufts VUE attribution `NOTICE` at the repo root.
- [x] **D4 Repository**: standalone public repository `kv3100123/LiteVUE` (clean history, no `VUE2/`).
- [ ] **D5 Apple Developer Program**: optional for beta; needed later for Gatekeeper-free notarized downloads.
- [x] **Copyright holder**: `Peiliang Sun` (defaults to `git config user.name`; override with `LITEVUE_COPYRIGHT_HOLDER`).

## B. Every release

1. [ ] Update `USER_GUIDE.md` and `requirements/` for anything user-visible.
2. [ ] `./LiteVUE/compile_tests.sh` → `0 Failed`.
3. [ ] Pick the version: `LITEVUE_VERSION=x.y.z LITEVUE_BUILD=<n+1>` (build number always increases).
4. [ ] Build:
   - testers: `./LiteVUE/build_app.sh`
   - public: `LITEVUE_SIGN_IDENTITY="Developer ID Application: … (TEAMID)" ./LiteVUE/build_app.sh` then `./publication/scripts/notarize.sh <profile>`
5. [ ] Verify the bundle:
   ```bash
   lipo -archs dist/LiteVUE.app/Contents/MacOS/LiteVUE          # x86_64 arm64
   otool -l dist/LiteVUE.app/Contents/MacOS/LiteVUE | grep minos  # 14.0 (both slices)
   codesign --verify --strict -vv dist/LiteVUE.app
   spctl --assess --type execute -vv dist/LiteVUE.app            # public builds: accepted, Notarized Developer ID
   strings dist/LiteVUE.app/Contents/MacOS/LiteVUE | grep -c /Users/   # 0
   ```
6. [ ] Smoke test on a second Mac (or a new macOS user account): unzip, first open, double-click a `.lvue`,
       import a `.vue`, create/undo/save, export PNG and PDF, Help ▸ Open Complete Offline User Guide.
7. [ ] Write the release notes (what changed, minimum macOS 14).
8. [ ] Update the public repository: clone `kv3100123/LiteVUE`, copy the tracked files over it except `VUE2/`, `.ai/` and
       `maps/` (keep its own `.gitignore`), look through `git diff` for private paths, run the tests in the clone, commit, push.
9. [ ] Tag the release there (`v<version>`) and attach the `.dmg`, `.zip` and both `.sha256` files.
