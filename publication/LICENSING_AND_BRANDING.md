---
title: "LiteVUE Licensing & Branding"
abstract: "What the Tufts VUE license and trademarks mean for LiteVUE, the open decisions on license, name and icon, and what a standalone public repository should contain. Engineering notes, not legal advice."
date: 2026-11-29
status: "decisions open"
---

# LiteVUE Licensing & Branding

> These are engineering observations to help you decide. They are not legal advice; for a commercial
> release, have a lawyer or Tufts University confirm.

## 1. Facts found in this repository

| Fact | Where | Consequence |
| :--- | :--- | :--- |
| Tufts VUE source is **Educational Community License 2.0** (ECL-2.0), © Tufts University | headers of `VUE2/src/**/*.java`, `VUE2/Nullsoft-Installer/license.txt` | ECL-2.0 is based on Apache-2.0: redistribution allowed with notices kept; it grants **no** right to Tufts' names or trademarks |
| The app icon is Tufts' `VUE.icns` | `build_app.sh` copies `VUE2/src/MacOS/VUE.icns` unless `LiteVUE/Resources/AppIcon.icns` exists | A Tufts mark ships inside LiteVUE.app |
| The name "LiteVUE" contains "VUE" | everywhere | Suggests Tufts endorsement; "Vue" also collides with the Vue.js web framework in search results |
| LiteVUE itself has **no LICENSE file** | repo root | Legally, others may not reuse the code (all rights reserved) until you choose a license |
| Tests read a Tufts sample map | `VUE2/src/tufts/vue/resources/startup.vue` | An ECL-2.0 file: keep its notice if you copy it into a new repo |
| `git remote origin` = `https://github.com/VUE/VUE.git` | `git remote -v` | Pushing goes to Tufts' repository (you have no write access); history holds ~11,000 upstream commits |

LiteVUE's Swift code (`LiteVUE/Sources`) is a new implementation that reads the `.vue` file format for
compatibility. Reading a file format is generally fine. If any Swift code was translated line by line from
VUE's Java, treat it as a derivative work and keep ECL-2.0 notices for it.

The About box now says: *"LiteVUE is an independent project, not affiliated with or endorsed by Tufts University."*

## 2. Decisions for you (also in RELEASE_CHECKLIST.md)

**D2 Name and icon.** Options:
- (a) Keep "LiteVUE" and ask Tufts for permission (cleanest if you want the VUE lineage visible).
- (b) Keep "LiteVUE", replace the icon with your own, keep the non-affiliation line. Moderate risk.
- (c) New name and icon, saying "compatible with Tufts VUE maps" in the description. Lowest risk.
To use your own icon: put `AppIcon.icns` in `LiteVUE/Resources/`; `build_app.sh` picks it up automatically.

**D3 License for LiteVUE's own code.**

| License | Good for | Note |
| :--- | :--- | :--- |
| MIT | Simplest, most permissive | Short; no patent clause |
| Apache-2.0 | Permissive with a patent grant | Same family as ECL-2.0; easy to combine with VUE-derived parts |
| ECL-2.0 | Matching upstream exactly | Less known outside education |

Add the chosen text as `LICENSE` at the repo root, plus a `NOTICE` crediting Tufts VUE (ECL-2.0) for the
sample map, icon (if kept) and format.

## 3. Privacy statement (true today)

LiteVUE makes no network requests and collects no data. It writes only the files you save and one
crash-recovery file under `~/Library/Application Support/LiteVUE/` (plus `Recovered/` copies when needed).
It opens a web link only when you click a link you attached to a concept.

## 4. A standalone public repository (D4)

Recommended: a new repository that contains only LiteVUE, so it is small and you own its history.

Include: `LiteVUE/` (Sources, Tests, scripts, Package.swift), `USER_GUIDE.md`, `requirements/`, `publication/`,
`AGENTS.md`, `CLAUDE.md`, `LICENSE`, `NOTICE`, a LiteVUE `README.md`, `.gitignore`.
Leave out: `VUE2/`, which also holds the upstream `vue_releases/` and `signing_code/` (copy only `startup.vue` and
`nvdemo.vue` into `LiteVUE/Tests/Fixtures/` and update the test paths), `dist/`, `.cache/`, `.trash/`, `.build/`.
Decide on `.ai/`: it is your working log (useful to agents, but personal); keep it private if unsure.
