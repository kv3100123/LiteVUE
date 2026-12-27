# LiteVUE: User & Operating Guide

LiteVUE is a Mac app for drawing ideas as maps: **concepts**, the **links** between them, and **containers** that hold what belongs together. You can work alone, or let an AI draw and change maps with you.

It needs macOS 14 Sonoma or later, on Apple Silicon or Intel. There is no account, and maps stay on your Mac.

**Contents**

1. [Install and open](#1-install-and-open)
2. [Your first map in five minutes](#2-your-first-map-in-five-minutes)
3. [The window](#3-the-window)
4. [Concepts and text notes](#4-concepts-and-text-notes)
5. [Links](#5-links)
6. [Containers](#6-containers)
7. [Arrange, find and mark](#7-arrange-find-and-mark)
8. [Working with an AI](#8-working-with-an-ai)
9. [Presenting](#9-presenting)
10. [Files: open, save, export](#10-files-open-save-export)
11. [All shortcuts](#11-all-shortcuts)
12. [If something looks wrong](#12-if-something-looks-wrong)

Keys: `⌘` Command, `⇧` Shift, `⌥` Option, `⌃` Control, `⌫` Delete.

---

## 1. Install and open

1. Open the `.dmg` file (or the `.zip`) and drag **LiteVUE** into **Applications**.
2. The first time, macOS may say it cannot verify LiteVUE. Click **Done**, open **System Settings ▸ Privacy & Security**, scroll down and click **Open Anyway** next to LiteVUE. You do this once.

LiteVUE opens with the map you had open last. The very first time it shows an example map; press `⌘P` to walk through it.

To start with an empty map, choose **File ▸ New Concept Map** (`⇧⌘N`).

---

## 2. Your first map in five minutes

1. **Add a concept.** Double-click the empty canvas, type a name and press `Return`.
2. **Add a second one** beside it in the same way.
3. **Link them.** Press `L`, then drag from the first concept to the second. Type how they relate, such as *leads to*, and press `Return`. Press `V` to go back to selecting.
4. **Group them.** Drag around both to select them, then press `⌘G`. They are now inside a container. Give it a name.
5. **Save.** Press `⌘S`.

If something goes wrong, `⌘Z` takes back up to 30 steps.

> **Tip:** read each link as a sentence: *Customer — adds items to — Cart*. If the sentence makes sense, the map will too.

---

## 3. The window

### Toolbar

| Part | What it does |
| :--- | :--- |
| **Concept** | Adds a concept in the middle of the window (`⌘N`) |
| Select, Node, Link, Text, Pan | The five tools: `V` `N` `L` `T` `H` |
| Group, Ungroup, Duplicate, Delete | For what is selected |
| Undo, Redo | `⌘Z`, `⇧⌘Z` |
| − 100% + and Fit | Zoom. Click the number for 100% |
| Save, Export, Import | Import is for Tufts VUE maps |
| **Present** | Shows the map step by step, full screen |
| Inspector, **?** | The panel on the right; the short manual inside the app |

Rest the pointer on a button to see what it does and its shortcut.

### Moving around

* **Move the view**: drag with two fingers, or hold `Space` and drag, or drag with the middle mouse button.
* **Zoom**: pinch, or hold `⌘` and scroll, or `⌘=` and `⌘-`. `⌘0` is 100%.
* **See the whole map**: `⌘1` or `F`.
* Zooming out stops when the smallest text would become invisible, or when the whole map would fill less than a quarter of the screen. LiteVUE says which. The largest zoom is 400%.

### Selecting

* Click a concept, link or container. `⇧`-click or `⌘`-click adds it to the selection or takes it out.
* Drag over the empty canvas to select everything in the frame. Hold `⇧` to start the frame on top of a concept or container.
* `⌘A` selects everything. **Edit ▸ Select All Nodes** and **Select All Links** select one kind only.
* `Esc` or a click on the empty canvas clears the selection.

A selected concept has a blue ring and a glow. Both are stronger where many things are close together. When you select a link, the concepts at its two ends are highlighted too.

### The Inspector (`⌘I`)

The panel on the right shows what you can change for the selection. With nothing selected, it shows a summary of the map and its pathway (see [Presenting](#9-presenting)).

---

## 4. Concepts and text notes

A **concept** is a short name in a shape. A **text note** is a card for longer text.

### Create

| To get | Do this |
| :--- | :--- |
| A concept | Double-click the canvas, or press `N` and click. With `N` you can also drag to draw its size |
| A square concept | `⌥`-double-click the canvas |
| A text note | Press `T` and click, or drag to draw its size |
| A copy | `⌘D`, or `⌥`-drag |

### Write

* Double-click a concept, or select it and press `Return`.
* `Return` finishes. `⇧Return` starts a new line. `Esc` cancels and keeps the old text.
* **In a text note**, start a line with `# ` for a title, `## ` for a heading, `- ` for a bullet or `1. ` for a numbered list. The Inspector has buttons for the same.

Some concepts have small text under their name. It comes from a text map or a Tufts VUE map. To change it, use **AI ▸ Update Map from Text** ([section 8](#8-working-with-an-ai)).

### Change the look

Select a concept and use the Inspector, or right-click it.

* **Shape**: rounded rectangle, ellipse, capsule, diamond, rectangle.
* **Fill colour**: LiteVUE chooses dark or light text so it stays readable.
* **Meaning**: a kind (`start`, `end`, `decision`, `idea`) and a status (`todo`, `doing`, `done`, `blocked`). Shape and colour follow from it. A shape or colour you choose by hand stays.
* **Font level**: XS 10, S 12, M 14, L 17, XL 20 pt, with fine-tuning. `⌘]` is bigger, `⌘[` smaller.
* **Copy a look**: `⌥⌘C` copies the style of one concept, `⌥⌘V` gives it to the selection.

### Change the size

* Drag one of the eight handles. The opposite side stays where it is.
* Choose **Compact**, **Standard** or **Wide**, or type a width and height in the Inspector.
* `⇧F` fits the size to the text.

### Attach a web page or file

Type an address or choose a file under **Link or File** in the Inspector. A blue badge appears on the concept. Click it to open.

---

## 5. Links

### Draw

* Press `L` and drag from one concept to another, or click one and then the other.
* Let go over the empty canvas to create a new, linked concept there.
* To link a concept **to itself**, drag out of it and back onto it.
* Without the Link tool: right-click a concept, choose **Connect Link**, then click the other one.

You can type the words right away. Later, double-click the link or its words. The words follow the text size of the smaller of the two concepts.

### Arrows

Select a link. Click the small dashed circle on it to change the direction: one way, both ways, none, the other way. You can also choose it in the Inspector or by right-clicking, together with colour and thickness.

### Lines find their own way

* A new link goes around concepts and titles. So do the links of a container you open.
* When you put a concept down on a line, the line moves out of the way. One undo brings back both.
* Several links between the same two concepts are drawn side by side. Arrows that end at the same concept keep a small distance.
* If two concepts are too close for the words, the line bows out to the side. Move them apart and it is straight again.
* If no way is free, the line shows through the concept as thin dots, also in exported pictures.

### Bend a line yourself

* Select the link and drag its **round handle**. LiteVUE never changes a line you shaped yourself.
* Double-click the handle to give the line back to LiteVUE.

### Links to the container around a concept

A link between a concept and a container it is in leaves through the nearest edge and comes back from outside, as a loop. Drag its round handle to put it on another side, or choose **Left**, **Below** or **Right** in the Inspector. **Auto** lets LiteVUE choose again.

---

## 6. Containers

A container shows that things belong together. Every concept and text note can become one.

### Put in and take out

* **Put in**: drag a concept onto another one. A **green** glow shows where it will go.
* **Group**: select several and press `⌘G` (or `G`).
* **Take out**: drag it outside its container and let go.
* **Remove the container** but keep what is inside: `⇧⌘G`. Deleting a container also keeps its contents, unless all of them are selected too.
* **Empty container**: `⇧⌘C`.

Up to **4 levels** fit inside a top container. If a drop would go deeper, the target turns **red** and the concept goes back.

### Move and size

* Drag the **coloured title band** to move a container with everything in it.
* Drag a concept inside it to rearrange. The container grows when it needs room.
* A container cannot be made smaller than its contents. `⇧F` fits it closely, `⇧A` arranges what is inside.

### Close and open

* Click `−` in the title to close a container and `+` to open it. When it opens, its neighbours make room.
* `⌘K` closes all containers, or opens all if they are closed.
* Links of a closed container are shown at its edge. Several links to the same place become one line, for example *3 links*.

### Text size inside containers

* What you put in gets one font level smaller than its container, so the levels are easy to tell apart. It gets its old size back when you take it out.
* After that, each text is independent. Changing the font of a container does not change what is inside.

---

## 7. Arrange, find and mark

* **Arrange everything**: **Edit ▸ Auto-Layout Whole Map**. One undo brings back your own arrangement.
* **Line up a selection**: the **Arrange** menu aligns edges and centres, spreads evenly, makes a row or a column, and brings things to the front or back.
* **Small steps**: the arrow keys move the selection by 2 points, with `⇧` by 10.
* **Find** (`⌘F`): searches names, notes and links, selects every match and brings it into view. `Esc` closes it.
* **Mark** (`M`): puts an orange mark on the selection, as a reminder or a question. Add a few words in the Inspector, such as *Is this still true?* Press `M` again to remove it. Marks are saved with the map and are not in exported pictures.
* **AI ▸ Step Through Changes and Marks** goes through all marks one by one.

---

## 8. Working with an AI

A map can also be written as plain text. You and any AI can read and write it, and LiteVUE does the drawing. Everything for this is in the **AI** menu.

### With an AI chat, in a browser or on a phone

**Start a new map**

1. Choose **File ▸ New Concept Map**, then **AI ▸ Copy Map as Text**, and paste it into the chat. The copied text explains the format, so the AI knows how to answer.
2. Say what you want, for example: *Draw how a library lends books.*
3. Copy the answer and choose **AI ▸ Paste Text as Map**.

**Change the map you have**

1. Copy the map as text, paste it into the chat, and ask for the change: *Add what happens when a book is late.*
2. Copy the answer and choose **AI ▸ Update Map from Text**.

Your positions, sizes, colours and words stay. If a complete answer leaves something out, LiteVUE asks before it removes anything. One undo takes the whole update back.

### With an AI app on this Mac

This is for apps that can run programs, such as Claude Code, Codex or Gemini CLI.

1. Choose **AI ▸ Export Guide for AI…** and save the file `SKILL.md` where you like.
2. Attach it to a session, or ask your AI app to add it as a skill, so it knows LiteVUE from then on.
3. Ask, for example: *Draw this project as a LiteVUE map*, or *Add the refund steps to shop.lvue*.

The AI may change a saved map while you have it open. When you come back to LiteVUE, the new version is there with its changes marked. If you have unsaved changes, LiteVUE asks which version to keep. The version before is saved beside the file as `name.before.lvue`.

Export the guide again if you move LiteVUE to another folder.

### See what changed

New and changed concepts get an **orange** frame, and links an orange line. A closed container says how many changes are inside. Use `‹` and `›` in the bar at the bottom to go through them. **Done** hides the marks, and **AI ▸ Step Through Changes and Marks** brings them back.

It works the other way, too: mark something with `M`, and the AI is told about it when you copy the map as text.

### The text itself

You don't need to learn this to work with an AI, but it is a fast way to write a map.

```
Customer [start]
Checkout
Cart
Card valid? [decision]
Why retry? [note]
> About 4% of cards fail the first time

Cart, Card valid?, Why retry? in Checkout
Why retry? near Card valid?

Customer -> Cart : adds items to
Cart -> Card valid? : asks
```

| Line | Means |
| :--- | :--- |
| `Cart` | A concept |
| `Card valid? [decision]` | A concept with a meaning. Also `start`, `end`, `idea`, `note`, `todo`, `doing`, `done`, `blocked` |
| `> text` | A note on the line above |
| `Cart, Receipt in Checkout` | Both are inside the container *Checkout* |
| `Why retry? near Cart` | Where to place it. Also `above`, `below`, `left of`, `right of` |
| `A -> B : wording` | A link. `<->` is both ways, `--` has no direction |
| `Till -> Till : checks` | A link to itself |
| `Estimate #Quote` | *Quote* gets the new name *Estimate* (for updates) |
| `// text` | A comment. It is not kept |

* **AI ▸ Paste Text as Map** also reads **Mermaid** flowcharts. `⌘V` does the same when the copied text is clearly a map.
* A new map with 25 concepts or more opens with its containers closed. Open them one by one with `+`, or all with `⌘K`.
* **Your own looks**: to change how a meaning is drawn, write only the lines that differ into `~/Library/Application Support/LiteVUE/Looks.txt`, for example `done status - #A7F3D0`, and restart LiteVUE.

---

## 9. Presenting

A **pathway** is the order in which you show your map, like slides made from the map itself.

**Prepare**

* Select a concept or container and press `P`. A purple number shows its step. Press `P` again to take it out.
* With nothing selected, the Inspector lists all steps. Move them up or down, remove one, or clear all.
* Select a concept in the pathway to write a **caption** for its step.

**Present** (`⌘P`)

| Key | Does |
| :--- | :--- |
| `Space` `→` `↓` | Next step |
| `←` `↑` | Step back |
| `O` | Shows the whole map |
| `Esc` | Ends |

Each step shows the concept with everything linked to it. Without a pathway, LiteVUE goes through the map in reading order.

---

## 10. Files: open, save, export

### Open

* **File ▸ Open Concept Map…** (`⌘O`), or double-click a `.lvue` file.
* **Tufts VUE maps** (`.vue`): **File ▸ Import Tufts VUE** (`⇧⌘I`). Concepts, positions, shapes, colours, links and web links are taken over. Save the result as a `.lvue` map. The `.vue` file is never changed.

### Save

* `⌘S` saves, `⇧⌘S` saves under a new name. Your file changes only when you save.
* About 1.5 seconds after each change, LiteVUE also keeps a recovery copy. If the Mac or LiteVUE stops before you saved, your work is back when you open LiteVUE again.
* If you open another map while recovered work is waiting, LiteVUE keeps that work as a separate file and tells you where.
* There is one recovery copy for all maps, so **use one LiteVUE at a time**.

### Export

| Format | Good for |
| :--- | :--- |
| **PNG** (`⌘E`) | Chats, documents and web pages. Twice the normal resolution, white background |
| **Vector PDF** (`⇧⌘E`) | Print, papers and slides. Sharp at every size, with selectable text |
| **Outline** (File menu) | The map as an indented Markdown list |

Exports are copies. Keep the `.lvue` file to go on working on the map.

---

## 11. All shortcuts

**Tools** (one key, while you are not typing)

| Key | Does |
| :--- | :--- |
| `V` `N` `L` `T` `H` | Select, Node, Link, Text, Pan |
| `Space` (hold) | Pan, then back to the tool before |
| `G` | Group the selection into a container |
| `P` | Add the selection to the pathway, or take it out |
| `M` | Mark the selection, or remove the mark |
| `F` | Show the whole map |
| `⇧F` / `⇧A` | Fit the size to the contents / arrange the contents of a container |
| `Return` | Edit the text of the selection |
| `Esc` | Cancel, or clear the selection |
| `⌫` | Delete the selection |
| Arrow keys | Move by 2 points, with `⇧` by 10 |

**Mouse**

| Do | Get |
| :--- | :--- |
| Double-click the canvas | New concept (`⌥`: a square one) |
| Double-click a concept or link | Edit its text |
| `⌥`-drag a concept | A copy |
| `⇧`-drag | A selection frame, also on top of a concept |
| `⇧`-click or `⌘`-click | Add to the selection, or take out |
| `⌘`-scroll or pinch | Zoom |
| Right-click | What you can do here |

**Create and edit**

| Keys | Does |
| :--- | :--- |
| `⌘N` / `⇧⌘C` | New concept / new container |
| `⌘Z` / `⇧⌘Z` | Undo / redo |
| `⌘X` `⌘C` `⌘V` | Cut, copy, paste |
| `⌘D` | Duplicate |
| `⌘A` | Select all |
| `⌘G` / `⇧⌘G` | Group / ungroup |
| `⌘]` / `⌘[` | Bigger / smaller font level |
| `⌥⌘C` / `⌥⌘V` | Copy / paste style |
| `⌘F` | Find |
| `⇧⌘F` / `⇧⌘L` | Fit the size to the contents / arrange the contents of a container |

**Arrange**

| Keys | Does |
| :--- | :--- |
| `⌥⌘←` `⌥⌘→` `⌥⌘↑` `⌥⌘↓` | Align left, right, top, bottom edges |
| `⌥⌘1` / `⌥⌘2` | Make a row / a column |
| `⇧⌘]` / `⇧⌘[` | Bring to front / send to back |

**View**

| Keys | Does |
| :--- | :--- |
| `⌘=` / `⌘-` | Zoom in / out |
| `⌘0` / `⌘1` | 100% / whole map |
| `⌘K` | Close or open all containers |
| `⌘I` | Show or hide the Inspector |
| `⌘P` | Present |
| `⌃⌘F` | Full screen |
| `⌘?` | The short manual |

**Files and window**

| Keys | Does |
| :--- | :--- |
| `⇧⌘N` / `⌘O` | New map / open |
| `⌘S` / `⇧⌘S` | Save / save as |
| `⇧⌘I` | Import a Tufts VUE map |
| `⌘E` / `⇧⌘E` | Export PNG / PDF |
| `⌘W` / `⌘M` / `⌘Q` | Close / minimize the window, quit |

---

## 12. If something looks wrong

| What you see | What to do |
| :--- | :--- |
| macOS does not let you open LiteVUE | See [Install and open](#1-install-and-open), step 2. If it says the app *is damaged*, run `xattr -dr com.apple.quarantine /Applications/LiteVUE.app` once in Terminal |
| The canvas looks empty | Press `⌘1` to show the whole map |
| A key such as `N` types a letter | You are still editing a text. Press `Return` or `Esc` first |
| Dragging draws a line instead of moving | The Link tool is on. Press `V` |
| A concept went into another one | Press `⌘Z`, or drag it out again |
| A container turns red and refuses a concept | It would be deeper than 4 levels. Drop it further out |
| A line takes a strange way | Drag its round handle, or double-click the handle to let LiteVUE choose again |
| "Nothing to change" after an update | The copied text says the same as the map. Copy the AI's answer again, then update |
| "The copied text is not about this map" | It names no concept of the open map. Use **AI ▸ Paste Text as Map** to draw it as a new one |

Found a bug or have an idea? Tell us at [github.com/kv3100123/LiteVUE/issues](https://github.com/kv3100123/LiteVUE/issues). Which version you have is in **LiteVUE ▸ About LiteVUE**.
