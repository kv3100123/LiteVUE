---
title: "LiteVUE 2.0.0-beta.1 Release Notes"
abstract: "What is new since 1.0.0-beta.2, for the GitHub release page: maps as text for people and AIs, automatic layout, links that find their own way, marks, and a new manual."
date: 2026-12-27
status: "active"
---

# LiteVUE 2.0.0-beta.1

**People and AIs can now work on the same map.**

## New

- **Draw with an AI.** A map is also plain text. Copy it into any AI chat, bring the answer back, and your layout, colours and words stay. Changes are marked in orange, and one undo takes them back. See the new **AI** menu.
- **One file teaches AI apps LiteVUE** (Claude Code, Codex, Gemini CLI and others): **AI ▸ Export Guide for AI…**
- **Paste Mermaid flowcharts** as maps.
- **Auto-Layout Whole Map** arranges concepts, containers and links.
- **Links find their own way** around concepts and titles, move aside when you put something on them, and show through where no way is free. A curve you shaped yourself is never changed.
- **Loops**: link a concept to itself, or to the container it is in.
- **Marks** (`M`): point at something, with a few words, for yourself or for the AI.
- **Meaning**: give a concept a kind (decision, idea …) or a status (to do, done …), and its look follows.
- **Containers make room** when you open them. Large maps drawn from text start as an overview.
- **A new manual**, short in the app (`⌘?`) and complete in the Help menu.

## Fixed

- `⇧⌘N` starts a new map, as the menu says. It added a container before.
- Handles of a selected link can be reached also where a concept covers them.
- LiteVUE notices when another program changed the open file, and never overwrites it silently.

## Good to know

- macOS 14 or later, Apple Silicon and Intel. The app is not notarized by Apple yet, so the first start needs **Open Anyway** (see the README).
- Very densely linked maps can still have crossing lines.
- The small text under a concept can be changed only through **Update Map from Text**.
