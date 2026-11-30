---
title: "LiteVUE Publication Readiness Audit"
abstract: "What was checked on 2026-11-29, with evidence: defects found, fixes made and verified, and items still open."
date: 2026-11-29
status: "open items remain"
---

# LiteVUE Publication Readiness Audit (2026-11-29)

Method: inspect the built bundle with `lipo`, `otool`, `codesign`, `spctl`, `strings` and `plutil`;
read the build scripts and the app's launch, menu and file code; run the test suite; run the built app
and drive it through its menus (Finder open, insert, undo, Window menu, About).

## Fixed and verified

| # | Finding | Impact | Fix | Evidence |
| :--- | :--- | :--- | :--- | :--- |
| 1 | Binary built for macOS 15 (`minos 15.0`) while Info.plist claimed 14.0 | Would not launch on macOS 14 | `-target <arch>-apple-macos14.0` | `otool -l … \| grep minos` → 14.0; sources type-check for macOS 14 |
| 2 | Apple Silicon only | No Intel Macs | arm64 + x86_64 slices joined with `lipo` | `lipo -archs` → `x86_64 arm64` |
| 3 | Your home-folder path compiled into the app (`/Users/…/USER_GUIDE.md`) | Leaked your name; broken elsewhere | Bundle resource only, falls back to the in-app manual | `strings … \| grep -c /Users/` → 0 |
| 4 | No file types declared; no Finder open handler | Double-clicking a `.lvue` did nothing useful | `CFBundleDocumentTypes`, exported `.lvue` type (JSON), `.vue` as alternate; `application(_:open:)` | Map opened from `open -a … file.lvue`, title shows file |
| 5 | Opening a map kept the old zoom and position | Maps opened cut off | Frame on open, never above 100% | Tests (domain 53); app showed whole map at 68% |
| 6 | New nodes from menu/toolbar used a fixed 1000×700 "center" and covered existing nodes | Hidden content, confusing placement | Live viewport center + nearest free spot | Tests (domain 53); app placed the node in free space |
| 7 | Launch-by-file overwrote the single autosave slot | **Unsaved work from a crash could be lost** | Copied to `Application Support/LiteVUE/Recovered/` with an alert; same-map work recovered in place | Tests (domain 54) |
| 8 | Toolbar "Concept" button squeezed to "C…" at the default window size | Looked broken at first launch | Icon-only when space is short | Screenshot after fix |
| 9 | Toolbar icons announced as "arrow.up.left", "Bin", … to VoiceOver | Not accessible | 18 accessibility labels from the hover titles | Diff in `ToolbarView.swift` |
| 10 | No Window menu (no ⌘M) | Non-standard Mac app | Minimize, Zoom, Bring All to Front; `NSApp.windowsMenu` | Menu listed by the app |
| 11 | About box had hard-coded version and unmeasured claims (120 fps, 0.0% CPU, 24 MB) | Inaccurate public text | Version/copyright read from Info.plist; factual text; non-affiliation line | Code review |
| 12 | Build scripts listed every source file by hand; tests had absolute paths | New files silently left out; tests failed on other machines | Globbing; paths relative to the test file | Tests pass; `swift build` works |
| 13 | Zip contained `__MACOSX` metadata; no checksum | Noise; no integrity check | `xattr -cr`, plain `ditto` zip, `.sha256` | `unzip -l` shows no `__MACOSX` |
| 14 | Missing Info.plist metadata | Finder/App Store info incomplete | Category, copyright, display name | `plutil -p` |

Test suite: **698 passed, 0 failed** (54 domains). Build: no compiler warnings in app code.

## Open (needs your decision or an Apple account)

| # | Item | Why it matters | Where |
| :--- | :--- | :--- | :--- |
| O1 | Ad-hoc signature (`spctl`: rejected) | Every receiver must approve the app once | [SHARING_GUIDE.md §2](SHARING_GUIDE.md#2-public-download-developer-id--notarization) |
| O2 | Placeholder bundle ID `com.antigravity.litevue` | Must be a domain you control before public release | Checklist D1 |
| O3 | Tufts name and icon; no LiteVUE license | Legal clarity for a public release | [LICENSING_AND_BRANDING.md](LICENSING_AND_BRANDING.md) |
| O4 | Git remote is upstream `VUE/VUE` | You cannot publish there | Checklist D4 |
| O5 | One autosave slot for all maps | #7 is a safety net; real fix is per-map autosave | `.ai/ACTIVE_SESSION.md` Phase 34.4 |
| O6 | `.lvue` has a `version` field ("1.0") but no migration step | A future format change needs a defined upgrade path | Design note: requirements/SPECIAL_ARCHIVE_COPIES_ON_SAVE_DESIGN.md |
| O7 | View code (`Views/`, `App/`) has no automated tests | Interaction bugs (#5, #6, #8) were found by hand | Manual smoke test in the checklist |
| O8 | Four files over 1,200 lines (`CanvasViewModel` 2.6 k) | Slower to change, costlier for agents | Split into extensions after the current work is committed |
