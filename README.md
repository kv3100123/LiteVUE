<p align="center">
  <img src="LiteVUE/Resources/AppIcon-512.png" width="128" height="128" alt="LiteVUE App Icon">
</p>

<h1 align="center">LiteVUE</h1>

<p align="center">
  <strong>Fast, native macOS concept mapping &amp; visual knowledge canvas — written in pure Swift.</strong><br>
  <em>Inspired by the classic <a href="https://github.com/VUE/VUE">Tufts VUE (Visual Understanding Environment)</a>, rebuilt from scratch for modern macOS.</em>
</p>

LiteVUE brings classic concept-mapping workflows to Apple Silicon and Intel Macs using pure **Swift, SwiftUI, AppKit, and CoreGraphics** — with **zero Java runtime, zero Electron overhead, and zero telemetry**.

<p align="center">
  <a href="examples/LiteVUE_Showcase.lvue">
    <img src="examples/LiteVUE_Showcase.png" alt="LiteVUE Feature Showcase — concept development, recursive nested containers, long-list note containers, curved multi-lane Bézier links, and cross-boundary connections" width="100%">
  </a><br>
  <em>Rendered directly by LiteVUE's own 2× Retina export engine — open <a href="examples/LiteVUE_Showcase.lvue"><code>examples/LiteVUE_Showcase.lvue</code></a> in LiteVUE (also built in as the starter example map; press <code>⌘P</code> for the guided Feature Tour).</em>
</p>

---

## Highlights

- **Recursive Nested Containers** — Drop any concept node or text note into a container to nest up to 4 levels deep with depth-scaled typography, automatic bounds protection, hairline dividers, and one-click sub-graph collapse (`[-]` / `[+]`).
- **Complex Curved Bézier Links** — Connect nodes freely across container boundaries with smooth cubic Bézier splines, automatic multi-link bundle lanes, golden-ratio label placement, draggable curvature apex handles, and directional arrow cycling.
- **Structured Text Notes & Rich Concept Nodes** — 5 vector node shapes (`Rounded Rect`, `Ellipse`, `Capsule`, `Diamond`, `Rectangle`), ITU-R BT.709 auto-contrasted text colors, 8-handle resizing with pinned edges, and structured note cards with headings & bullet lists.
- **People and AIs on One Map** — A map is also plain text that any AI can write and read. An AI draws a map or changes yours; your layout, colours and words stay, and what changed is marked. No account and no server: a chat needs only copy and paste, and AI apps learn LiteVUE from one exported file.
- **Lines You Can Follow** — Links go around concepts and titles, move aside when you put something on them, and show through where no way is free. A curve you shaped yourself is never changed.
- **Pathways & Fullscreen Presentation** — Sequence key concepts into guided walkthrough pathways and present fullscreen directly from the canvas.
- **Tufts VUE Compatibility & Clean JSON Format** — Opens legacy `.vue` XML maps and saves human-readable `.lvue` JSON files with debounced autosave, crash recovery, and unsaved-changes protection.
- **Publication-Grade Export** — Export crisp 2× Retina PNGs, true vector PDFs, and structured Markdown outlines.
- **100% Offline & Lightweight** — ~5 MB download, no account, no internet connection required.

---

## Draw With an AI

An AI writes plain text; LiteVUE works out the layout. This text gives the picture below:

```
Customer [start]
Checkout
Cart
Card valid? [decision]
Receipt [end]
Why retry? [note]
> About 4% of cards fail the first time

Cart, Card valid?, Why retry? in Checkout
Why retry? near Card valid?

Customer -> Cart : adds items to
Cart -> Card valid? : asks
Card valid? -> Receipt : if yes, sends
Card valid? -> Cart : if no, returns to
```

<p align="center"><img src="examples/map_from_text.png" alt="The map LiteVUE draws from the text above" width="420"></p>

- **In any AI chat:** **AI ▸ Copy Map as Text**, paste it into the chat, and bring the answer back with **AI ▸ Update Map from Text**.
- **In AI apps on your Mac** (Claude Code, Codex, Gemini CLI and others): **AI ▸ Export Guide for AI…** saves one file that teaches them to draw and change maps by themselves.
- What the AI changed is marked in orange, and one undo takes it back. Mermaid flowcharts can be pasted, too.

---

## Download & Install (macOS 14 Sonoma or later)

Download the latest universal build (**Apple Silicon + Intel**) from **[GitHub Releases](https://github.com/kv3100123/LiteVUE/releases)**:

1. Download **`LiteVUE-<version>-macOS.dmg`** (or `.zip`) and drag **LiteVUE** into **Applications**.
2. **First-open approval (beta builds are ad-hoc signed, not yet Apple-notarized):**
   - Double-click **LiteVUE** → macOS warns it cannot verify the app → click **Done** (*not* "Move to Trash").
   - Open **System Settings ▸ Privacy & Security**, scroll down, and click **Open Anyway** next to LiteVUE.
   - *(Fallback if macOS says the app "is damaged": run `xattr -dr com.apple.quarantine /Applications/LiteVUE.app` once in Terminal.)*
3. Optional integrity check:
   ```bash
   shasum -a 256 -c LiteVUE-<version>-macOS.dmg.sha256
   ```

> **Prefer zero Gatekeeper prompts?** Build locally from source in ~1 minute (no external dependencies):
> ```bash
> git clone https://github.com/kv3100123/LiteVUE.git
> cd LiteVUE
> ./LiteVUE/build_app.sh
> open dist/LiteVUE.app
> ```

---

## Quick Controls

| Action | Shortcut / Gesture |
| :--- | :--- |
| Select / universal edit | `V` · Drag marquee (`⇧+Drag` to force marquee) |
| Create concept node | Double-click canvas or `⌘N` (`N` tool) |
| Connect curved link | `L` tool, drag from source node to target node |
| Create text note | `T` tool |
| Pan / zoom canvas | Space + drag (`H` tool) · Pinch / scroll · `⌘0` reset · `⌘1` fit |
| Nest into container | Drag any node(s) over a container and drop (or `⌘G` to group) |
| Duplicate node(s) | `⌥+Drag` or `⌘D` |
| Font level up / down | `⌘]` / `⌘[` |
| Mark something for you or the AI | `M` |
| Arrange the whole map | **Edit ▸ Auto-Layout Whole Map** |
| In-app Quick Manual | `⌘?` or **Help ▸ LiteVUE Quick Manual** |

See [USER_GUIDE.md](USER_GUIDE.md) for the complete offline manual.

---

## Building & Testing from Source

Requires macOS 14+ and Xcode Command Line Tools (`xcode-select --install`).

```bash
# Run the 1,270 model & geometry verification tests
./LiteVUE/compile_tests.sh

# Build universal .app + .zip + .dmg in dist/
./LiteVUE/build_app.sh

# Run the real-canvas UI interaction harness (screenshots + hit maps)
./LiteVUE/Tests/UIHarness/run_ui_harness.sh
```

You can also open `LiteVUE/Package.swift` directly in Xcode for debugging and indexing.

---

## Privacy

LiteVUE makes **no network requests** and collects **no analytics or telemetry**. It writes only the files you explicitly save and a local crash-recovery file under `~/Library/Application Support/LiteVUE/`.

---

## Inspired by Tufts VUE — Heritage & Attribution

LiteVUE was created out of appreciation for Tufts University's pioneering **[Visual Understanding Environment (VUE)](https://github.com/VUE/VUE)**, whose spatial thinking model (freeform concept nodes, labeled curved links, nested containers, and presentation pathways) remains timeless — even though its legacy Java/Swing desktop runtime feels dated on modern macOS.

- **Carried forward:** Concept nodes, labeled curved relationships, recursive nested containers, 8-handle resizing, pathway walkthroughs, and `.vue` XML map import.
- **Rebuilt natively:** Pure SwiftUI/AppKit/CoreGraphics architecture, smooth canvas panning/zooming, depth-scaled nested typography, structured text notes, clean JSON `.lvue` storage, vector PDF & Markdown outline export, and a small universal binary with no JVM.

- LiteVUE is licensed under the **[Apache License 2.0](LICENSE)** (Copyright © 2026 Peiliang Sun).
- LiteVUE is an independent open-source project and is **not affiliated with or endorsed by Tufts University**.
- Legacy `.vue` sample test fixtures are © Tufts University under the Educational Community License 2.0 (ECL-2.0); see [NOTICE](NOTICE).
