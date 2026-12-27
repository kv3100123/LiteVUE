---
title: "LiteVUE — Agent & Developer Map"
abstract: "Where things live, what to read, what to skip, how to build and test, and recipes for common changes. Read this first; it is written to keep token use low."
date: 2026-11-29
status: "active"
---

# LiteVUE — Agent & Developer Map

LiteVUE is a native macOS concept-mapping app (Swift, SwiftUI, AppKit, CoreGraphics; no dependencies).
It opens Tufts VUE `.vue` maps and saves its own JSON `.lvue` format. **The product is `LiteVUE/`.**

## 1. Read / skip

| Path | What | Agent rule |
| :--- | :--- | :--- |
| `LiteVUE/Sources/` | The app (≈12 k lines, 25 files) | Read by section (see §4) |
| `LiteVUE/Tests/VerificationSuite.swift` | The model test suite (≈3.5 k lines; with `MapLanguageTests.swift`, `MapUpdateTests.swift`, `LinkLineTests.swift` and `LinkWayTests.swift` 1,270 checks, 74 domains) | Grep for `--- Testing N` / `Test Domain` |
| `LiteVUE/Tests/UIHarness/` | UI harness: real CanvasView + synthetic mouse events + screenshots | Run after any gesture/handle/canvas change |
| `requirements/00_OVERVIEW_AND_INDEX.md` | **Design document**: objective, principles, decisions, direction; index of specs 01–09 | Read it first, then only the one spec for your area |
| `USER_GUIDE.md` | End-user manual (bundled into the app) | Update when behaviour changes |
| `publication/` | Release, signing, sharing, licensing | Read before any release work |
| `.ai/ACTIVE_SESSION.md` | Current mission log: open phases, owner decisions, metrics (≈80 lines) | Read it first |
| `.ai/local-heuristics.md` | Lessons learned | Grep by topic |
| `.ai/cold_archive/` | Finished sessions, the phase log, old plans and audits | **Skip** unless a link points there |
| `VUE2/` | Legacy Tufts VUE Java source and its release/signing scripts (~100 MB) | **Skip.** Only `VUE2/src/tufts/vue/resources/startup.vue` and `nvdemo.vue` (test fixtures) and `VUE2/src/MacOS/VUE.icns` (stand-in icon) are used |
| `.build/`, `LiteVUE/build/`, `dist/`, `.cache/`, `.trash/` | Generated or archived | **Skip** |
| Git history | ≈11 k upstream VUE commits + LiteVUE commits | Use `git log -- LiteVUE` |

## 2. Commands

```bash
./LiteVUE/compile_tests.sh      # build + run tests (~30 s). Must end "0 Failed"
./LiteVUE/Tests/UIHarness/run_ui_harness.sh [label]   # real canvas + mouse events (~9 min) → LiteVUE/build/ui-harness/<label>/report.md + PNGs
./LiteVUE/build_app.sh          # universal .app + zip in dist/ (~2–4 min)
./run_litevue.sh                # open dist/LiteVUE.app (builds if missing)
open LiteVUE/Package.swift      # Xcode: indexing, debugger, breakpoints
```

The scripts compile every `.swift` file under `Sources/`; a new file needs no script edit.
Tests compile everything **except `Views/` and `App/`**, so logic placed there is untested by the suite;
the UI harness compiles `Views/` and drives it with real events (it never launches the app or touches the real autosave).

## 3. Architecture (dependencies point down only)

```
App/main.swift            AppDelegate, menu bar, Finder file-open → posts Notification.Name
Views/                    SwiftUI + AppKit rendering, gestures, keyboard monitor, panels
ViewModels/               CanvasViewModel: all editing state, undo/redo, commands (ObservableObject)
Engine/                   Pure functions over DocumentModel: geometry, containment, layout, export, pathways
Models/                   Codable data (DocumentModel, NodeModel, LinkModel, PathwayModel), .vue importer, notification names
Shared/                   Small cross-layer helpers (Color(hex:))
```

- Menus never call views directly: `App/main.swift` posts a name from `Models/AppNotifications.swift`;
  `Views/MainWindowView.swift` receives it in one of the `*NotificationHandler` modifiers (end of file).
- Document state lives only in `CanvasViewModel.document`; mutate through view-model methods so undo and autosave see it.
- Files: `.lvue` = `DocumentModel` JSON. New fields **must** decode with `decodeIfPresent … ?? default` (old files stay readable).

## 4. Source map (outline any file with `grep -n "// MARK: -" <file>`)

| File | Lines | Holds |
| :--- | ---: | :--- |
| `ViewModels/CanvasViewModel.swift` | 2592 | Autosave · lifecycle · undo history · viewport math · node ops · ordering, hit-testing, selection, move, text/font, resize, auto-fit/layout (the 1.1 k-line section) · links · containment · pathways · keyboard selection · clipboard · VUE commands · zoom |
| `Views/InspectorView.swift` | 1334 | Node / multi-node / link inspectors, pathway authoring, map overview, native NSTextView editors |
| `Views/MainWindowView.swift` | ≈1400 | Window layout, onboarding, status pill, document open/save/export, keyboard monitor, notification handlers |
| `Views/NodeView.swift` | 1211 | Node rendering, text-note body, in-place label editor, 8 resize handles, shadows, drag modifier |
| `Views/CanvasView.swift` | 827 | Canvas composition, node layer, gestures, grid |
| `Engine/ContainmentEngine.swift` | 767 | Dock/undock, container auto-fit, min content bounds, font levels |
| `Engine/GeometryMath.swift` | ≈800 | Vectors, cubic Bézier, shape ray-casting, link geometry, loops, link bundles, resize math |
| `Engine/ExportEngine.swift` | 642 | PNG, vector PDF, Markdown outline |
| `Engine/MapLanguage.swift` | ≈620 | Maps as text: rule card, reader, writer, Mermaid reader (spec 09) |
| `Engine/LayoutEngine.swift` | ≈730 | Auto-layout of nested maps, link routing, free places for loops, `quality(of:)` |
| `Engine/LookTable.swift` | ≈115 | Meaning → shape and colour: **the only place to add a tag or change its look** |
| `Engine/MapUpdate.swift` | ≈320 | Changed text back into an existing map, keeping the person's work |
| `Engine/MapChanges.swift` | ≈85 | What is new, changed or gone between two versions of a map, and what the person marked, one sentence each |
| `Engine/Readability.swift` | ≈60 | How much one opened box asks a reader to keep in mind (used by the overview); how busy it is around a selected unit |
| `Views/SelectionGlowView.swift` | ≈75 | Glow of the selected units, on a layer under the links |
| `Engine/MapCommand.swift` | ≈125 | `LiteVUE rules / draw / text / update` without a window; the exported guide |
| `Views/ReviewView.swift` | ≈100 | Marks for what an AI changed and what the person marked, the bar to step through them, short messages |
| `Engine/LinkRouter.swift` | ≈330 | The way of a line around units, titles and words; settling after a move |
| `Engine/LinkSpacing.swift` | ≈125 | Arrows at one unit keep a distance |
| `Engine/HiddenLines.swift`, `Views/HiddenLineView.swift` | ≈100, 35 | Where units lie over a line: the same curve shows through |
| `Engine/VisibleLinks.swift` | ≈70 | Which links are drawn when boxes are closed, merged as "N links" |
| `App/main.swift` | ≈505 | AppDelegate, full menu bar, About, Finder open |
| `Views/ToolbarView.swift` | 454 | Toolbar and hover hints |
| `Models/LegacyVUEImporter.swift` | 427 | `.vue` XML → DocumentModel |
| `Views/LinkView.swift` | 407 | Link rendering, label editor, arrow heads |
| `Models/DocumentModel.swift` | 380 | Data model + Codable + layout constants |
| `Views/HelpManualView.swift` | 256 | In-app quick manual |
| `Views/PresentationView.swift` | 234 | Full-screen pathway presentation |
| `Engine/ArrangeEngine.swift`, `Engine/PathwayEngine.swift` | 162, 153 | Align/distribute; pathway navigation |

Token tips: grep for the function name, then read only that line range. Do not read `VUE2/` to learn
the `.vue` format; `LegacyVUEImporter.swift` already encodes it.

## 5. Recipes

**Add a menu command** — (1) name in `Models/AppNotifications.swift`; (2) menu item + `@objc` relay in
`App/main.swift`; (3) `.onReceive` in the matching handler at the end of `Views/MainWindowView.swift`;
(4) logic as a `CanvasViewModel` method (testable); (5) list it in `Views/HelpManualView.swift` and `USER_GUIDE.md`.

**Add a node/link property** — field + `CodingKeys` + `decodeIfPresent` default in `Models/DocumentModel.swift`;
view-model setter that records undo; Inspector control; render in `NodeView`/`LinkView`; PDF/PNG in `ExportEngine`;
a round-trip test (encode → decode → equal) in the suite.

**Change the map language** — edit the rule card and reader in `Engine/MapLanguage.swift`, copy the card into
`Resources/litevue-map/SKILL.md` (a test compares them), then add a case in `Tests/MapLanguageTests.swift`.

**Add a test domain** — append a `print("\n--- Testing N: …")` block in `VerificationSuite.main()` using `assertTest(cond, "message")`.

**Change release metadata** (version, bundle ID, icon) — top of `LiteVUE/build_app.sh`; see `publication/RELEASE_CHECKLIST.md`.

## 6. Done means

1. `./LiteVUE/compile_tests.sh` ends with `0 Failed`.
2. `./LiteVUE/build_app.sh` succeeds (it compiles Views/ and App/, which the tests do not).
3. User-visible change → `USER_GUIDE.md` + the relevant `requirements/0N_*.md` updated.
4. No absolute `/Users/...` paths in code or docs; use paths relative to the repo.
5. Never delete files: move them to `.trash/` (git-ignored).
