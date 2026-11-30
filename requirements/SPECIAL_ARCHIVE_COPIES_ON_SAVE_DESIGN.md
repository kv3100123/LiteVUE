---
title: "Special Design: Autosave and Archive Copies on Save"
abstract: "Owner proposal (2026-11-29): on every save also write SVG, PNG and PDF beside the .lvue so content survives a future incompatible format. Analysis, recommendation, and what stays undecided. Design only: no code yet."
date: 2026-11-29
status: "awaiting owner decision"
---

# Autosave and Archive Copies on Save

## 1. The proposal and the real risk behind it

**Proposal.** Each time a map is saved, also write `map.svg`, `map.png` and `map.pdf` next to `map.lvue`, so
that if a future LiteVUE cannot read an old `.lvue`, the content is still there.

**The risk is real but narrow.** `.lvue` is plain JSON (`DocumentModel`, `Models/DocumentModel.swift`), readable in
any text editor, with a `version` field ("1.0"). New fields already load from old files (21 `decodeIfPresent`
defaults). A break would only come from a future change that renames or restructures existing fields without a
migration step. Today there is no migration step and no test that keeps old files opening.

## 2. What each copy actually preserves

| Copy | Keeps | Can LiteVUE reopen it as a map? | Cost on every save |
| :--- | :--- | :--- | :--- |
| `.lvue` (JSON) | Everything | Yes | Already written |
| PDF (exists: `ExportEngine.renderToPDF`) | Vector picture + selectable, searchable text | No | Medium |
| PNG (exists, 2×) | Picture only | No | Highest (raster render), largest file |
| SVG (does not exist yet; new exporter) | Vector picture + text, opens in browsers | No (an importer would be a big job) | Medium + new code to maintain |
| Markdown outline (exists: `ExportEngine.markdownOutline`) | All text, hierarchy, links, notes | Not yet; could be (see SPECIAL_AI_INTERACTION_AND_LVUE_DESIGN.md) | Lowest |

Writing three pictures on every save means four files per map, slower saves on big maps, copies that go stale
when the `.lvue` changes elsewhere, and extra cloud-sync traffic. None of the pictures can bring a map back.

## 3. Recommendation (Proposer → Challenger → Judge: **modify**)

1. **Protect the format itself (do first; this is what prevents the problem).**
   - Bump `DocumentModel.version` whenever the schema changes and add a `migrate(from:)` step in `fromJSONData`.
   - Keep one sample `.lvue` per released version in `LiteVUE/Tests/Fixtures/` and a test that each still opens
     with all nodes, links and text. A future release cannot ship if an old map stops opening.
2. **Archive copies, opt-in.** A setting "Keep archive copies when saving" (off by default). When on, each save
   writes `<name> archive/<name>.pdf` (the picture, archival-grade) and `<name> archive/<name>.md` (all content
   as text). One folder per map keeps Finder tidy. PNG and SVG are left out by default; SVG only if you need
   maps on web pages (it needs a new exporter).
3. **Manual export stays** for one-off PNG/PDF/Markdown (File menu), as today.

## 4. Autosave: what exists and what "autosave" could mean

| Kind | Today | Behaviour |
| :--- | :--- | :--- |
| Crash-recovery autosave | **Yes** | 1.5 s after each change the map is copied to `~/Library/Application Support/LiteVUE/Autosave.lvue`; after a crash or quit without saving, the next launch restores it as unsaved work. Your file is untouched until you press ⌘S. Since 2026-11-29, unsaved work is also kept in `Recovered/` before a Finder-opened map would replace it. |
| Autosave into your file (Pages/Keynote style) | No | Every change goes straight into `map.lvue`; File ▸ Revert To ▸ Browse All Versions brings back older states. Needs macOS's document system (`NSDocument`), which fits the planned multi-window work (Phase 34). |

Suggested: keep crash-recovery autosave now; adopt save-into-file with Versions together with Phase 34
(one window per map, one autosave per map).

## 5. Decisions for the owner (D6)

- [ ] Do step 1 (format versioning + old-file tests)? Recommended: yes.
- [ ] Add the opt-in archive folder (PDF + Markdown)? Include PNG? Include SVG?
- [ ] Move to save-into-file autosave with Versions as part of Phase 34?
