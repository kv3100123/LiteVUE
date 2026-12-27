import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var window: NSWindow?
    private var closeAlreadyConfirmed = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()

        let contentView = MainWindowView()

        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 1200, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.center()
        window.title = "LiteVUE — Conceptual Visualization"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .visible
        window.toolbarStyle = .unified
        window.collectionBehavior = [.fullScreenPrimary]
        window.delegate = self
        window.contentView = NSHostingView(rootView: contentView)
        window.makeKeyAndOrderFront(nil)
        self.window = window

        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if closeAlreadyConfirmed { return true }
        let allowed = MainActor.assumeIsolated { AppCloseGuard.confirmCanClose?() ?? true }
        if allowed { closeAlreadyConfirmed = true }
        return allowed
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if closeAlreadyConfirmed { return .terminateNow }
        let allowed = MainActor.assumeIsolated { AppCloseGuard.confirmCanClose?() ?? true }
        if allowed { closeAlreadyConfirmed = true }
        return allowed ? .terminateNow : .terminateCancel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    /// Finder double-click, "Open With", or a file dropped on the Dock icon (.lvue / .vue, declared in Info.plist).
    /// At launch this can arrive before the window listens, so the URL waits in `PendingFileOpen`
    /// and whichever side runs first (window onAppear or this notification) takes it.
    func application(_ sender: NSApplication, open urls: [URL]) {
        guard let url = urls.first else { return }
        PendingFileOpen.url = url
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .liteVUEOpenFileURL, object: nil)
        }
    }

    // MARK: - Native macOS Menu Bar Architecture

    private func setupMenuBar() {
        let mainMenu = NSMenu()

        // 1. LiteVUE App Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About LiteVUE", action: #selector(showAbout), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Hide LiteVUE", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = NSMenuItem(title: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit LiteVUE", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // 2. File Menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        let newMapItem = NSMenuItem(title: "New Concept Map", action: #selector(newMapAction), keyEquivalent: "n")
        newMapItem.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(newMapItem)
        fileMenu.addItem(withTitle: "Open Concept Map...", action: #selector(openMapAction), keyEquivalent: "o")
        fileMenu.addItem(withTitle: "Save Concept Map", action: #selector(saveMapAction), keyEquivalent: "s")
        let saveAsItem = NSMenuItem(title: "Save Concept Map As...", action: #selector(saveMapAsAction), keyEquivalent: "s")
        saveAsItem.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(saveAsItem)
        let importItem = NSMenuItem(title: "Import Tufts VUE (.vue)...", action: #selector(importVUEAction), keyEquivalent: "i")
        importItem.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(importItem)
        fileMenu.addItem(withTitle: "Export as PNG Image...", action: #selector(exportPNGAction), keyEquivalent: "e")
        let exportOutline = NSMenuItem(title: "Export Outline (Markdown)…", action: #selector(exportOutlineAction), keyEquivalent: "")
        exportOutline.target = self
        fileMenu.addItem(exportOutline)
        let exportPDF = NSMenuItem(title: "Export as Vector PDF...", action: #selector(exportPDFAction), keyEquivalent: "e")
        exportPDF.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(exportPDF)
        fileMenu.addItem(NSMenuItem.separator())
        fileMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // 3. Insert Menu
        let insertMenuItem = NSMenuItem()
        let insertMenu = NSMenu(title: "Insert")
        let newConceptItem = NSMenuItem(title: "New Concept Node", action: #selector(createNodeAction), keyEquivalent: "n")
        newConceptItem.keyEquivalentModifierMask = [.command]
        insertMenu.addItem(newConceptItem)

        let newContainerItem = NSMenuItem(title: "New Container Group", action: #selector(createContainerAction), keyEquivalent: "c")
        newContainerItem.keyEquivalentModifierMask = [.command, .shift]
        insertMenu.addItem(newContainerItem)
        insertMenuItem.submenu = insertMenu
        mainMenu.addItem(insertMenuItem)

        // 3. Edit Menu
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: #selector(undoAction), keyEquivalent: "z")
        let redoItem = NSMenuItem(title: "Redo", action: #selector(redoAction), keyEquivalent: "z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(cutAction), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(copyAction), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(pasteAction), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Duplicate Selection", action: #selector(duplicateAction), keyEquivalent: "d")
        let deleteMenuItem = NSMenuItem(title: "Delete Selection", action: #selector(deleteAction), keyEquivalent: "\u{7F}")
        deleteMenuItem.target = self
        editMenu.addItem(deleteMenuItem)
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Select All", action: #selector(selectAllAction), keyEquivalent: "a")
        editMenu.addItem(NSMenuItem.separator())
        let autoFitItem = NSMenuItem(title: "Auto-Fit Selected to Content", action: #selector(autoFitContentAction), keyEquivalent: "f")
        autoFitItem.keyEquivalentModifierMask = [.command, .shift]
        autoFitItem.target = self
        editMenu.addItem(autoFitItem)
        let autoLayoutItem = NSMenuItem(title: "Auto-Layout Selected", action: #selector(autoLayoutAction), keyEquivalent: "l")
        autoLayoutItem.keyEquivalentModifierMask = [.command, .shift]
        autoLayoutItem.target = self
        editMenu.addItem(autoLayoutItem)
        for (title, command) in [("Auto-Layout Whole Map", "layoutMap")] {
            let item = NSMenuItem(title: title, action: #selector(commandAction(_:)), keyEquivalent: "")
            item.representedObject = command
            item.target = self
            editMenu.addItem(item)
        }
        let fontUpItem = NSMenuItem(title: "Bigger Font Level", action: #selector(fontLevelUpAction), keyEquivalent: "]")
        fontUpItem.target = self
        editMenu.addItem(fontUpItem)
        let fontDownItem = NSMenuItem(title: "Smaller Font Level", action: #selector(fontLevelDownAction), keyEquivalent: "[")
        fontDownItem.target = self
        editMenu.addItem(fontDownItem)
        editMenu.addItem(NSMenuItem.separator())
        let groupMenuItem = NSMenuItem(title: "Group into Container", action: #selector(groupAction), keyEquivalent: "g")
        groupMenuItem.target = self
        editMenu.addItem(groupMenuItem)
        let ungroupItem = NSMenuItem(title: "Ungroup Container", action: #selector(ungroupAction), keyEquivalent: "g")
        ungroupItem.keyEquivalentModifierMask = [.command, .shift]
        ungroupItem.target = self
        editMenu.addItem(ungroupItem)
        editMenu.addItem(NSMenuItem.separator())
        let editExtras: [(String, String, String, NSEvent.ModifierFlags)] = [
            ("Copy Style", "copyStyle", "c", [.command, .option]),
            ("Paste Style", "pasteStyle", "v", [.command, .option]),
            ("Select All Nodes", "selectAllNodes", "", []),
            ("Select All Links", "selectAllLinks", "", []),
        ]
        for (title, command, key, mods) in editExtras {
            let item = NSMenuItem(title: title, action: #selector(commandAction(_:)), keyEquivalent: key)
            item.keyEquivalentModifierMask = mods
            item.representedObject = command
            item.target = self
            editMenu.addItem(item)
        }
        let findItem = NSMenuItem(title: "Find…", action: #selector(findAction), keyEquivalent: "f")
        findItem.keyEquivalentModifierMask = [.command]
        findItem.target = self
        editMenu.addItem(findItem)
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // AI menu: maps as text, and what an AI changed
        let aiMenuItem = NSMenuItem()
        let aiMenu = NSMenu(title: "AI")
        for (title, command) in [("Copy Map as Text", "copyMapText"), ("Update Map from Text", "updateMapText"), ("Paste Text as Map", "pasteMapText"), ("-", ""),
                                 ("Mark or Unmark Selection (M)", "mark"), ("Step Through Changes and Marks", "review"), ("-", ""), ("Export Guide for AI…", "exportGuide")] {
            if title == "-" { aiMenu.addItem(NSMenuItem.separator()); continue }
            let item = NSMenuItem(title: title, action: #selector(commandAction(_:)), keyEquivalent: "")
            item.representedObject = command
            item.target = self
            aiMenu.addItem(item)
        }
        aiMenuItem.submenu = aiMenu

        // 4. Tools Menu (Single keys handled directly on canvas without stealing text input)
        let toolsMenuItem = NSMenuItem()
        let toolsMenu = NSMenu(title: "Tools")
        let selectTool = NSMenuItem(title: "Select Tool (V)", action: #selector(toolSelectAction), keyEquivalent: "")
        selectTool.target = self
        toolsMenu.addItem(selectTool)

        let nodeTool = NSMenuItem(title: "Node Tool (N)", action: #selector(toolNodeAction), keyEquivalent: "")
        nodeTool.target = self
        toolsMenu.addItem(nodeTool)

        let linkTool = NSMenuItem(title: "Curved Link Tool (L)", action: #selector(toolLinkAction), keyEquivalent: "")
        linkTool.target = self
        toolsMenu.addItem(linkTool)

        let textTool = NSMenuItem(title: "Text Annotation Tool (T)", action: #selector(toolTextAction), keyEquivalent: "")
        textTool.target = self
        toolsMenu.addItem(textTool)

        let nestTool = NSMenuItem(title: "Nest / Container Tool (G)", action: #selector(toolContainerAction), keyEquivalent: "")
        nestTool.target = self
        toolsMenu.addItem(nestTool)

        let panTool = NSMenuItem(title: "Pan Hand Tool (H)", action: #selector(toolPanAction), keyEquivalent: "")
        panTool.target = self
        toolsMenu.addItem(panTool)

        toolsMenuItem.submenu = toolsMenu
        mainMenu.addItem(toolsMenuItem)

        // 5. View Menu
        // Arrange menu (after Tufts VUE's Format > Align / Arrange)
        let arrangeMenuItem = NSMenuItem()
        let arrangeMenu = NSMenu(title: "Arrange")
        func arrow(_ key: Int) -> String { String(Character(UnicodeScalar(key)!)) }
        let arrangeItems: [(String, String, String, NSEvent.ModifierFlags)] = [
            ("Align Left Edges", "alignLeft", arrow(NSLeftArrowFunctionKey), [.command, .option]),
            ("Align Right Edges", "alignRight", arrow(NSRightArrowFunctionKey), [.command, .option]),
            ("Align Top Edges", "alignTop", arrow(NSUpArrowFunctionKey), [.command, .option]),
            ("Align Bottom Edges", "alignBottom", arrow(NSDownArrowFunctionKey), [.command, .option]),
            ("Align Centers in Column", "alignCenterX", "", []),
            ("Align Centers in Row", "alignCenterY", "", []),
            ("-", "", "", []),
            ("Distribute Horizontally", "distributeH", "", []),
            ("Distribute Vertically", "distributeV", "", []),
            ("Make Row", "makeRow", "1", [.command, .option]),
            ("Make Column", "makeColumn", "2", [.command, .option]),
            ("-", "", "", []),
            ("Bring to Front", "bringToFront", "]", [.command, .shift]),
            ("Send to Back", "sendToBack", "[", [.command, .shift]),
        ]
        for (title, command, key, mods) in arrangeItems {
            if title == "-" { arrangeMenu.addItem(NSMenuItem.separator()); continue }
            let item = NSMenuItem(title: title, action: #selector(commandAction(_:)), keyEquivalent: key)
            item.keyEquivalentModifierMask = mods
            item.representedObject = command
            item.target = self
            arrangeMenu.addItem(item)
        }
        arrangeMenuItem.submenu = arrangeMenu
        mainMenu.addItem(arrangeMenuItem)

        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        let collapseAllItem = NSMenuItem(title: "Collapse / Expand All Containers", action: #selector(commandAction(_:)), keyEquivalent: "k")
        collapseAllItem.keyEquivalentModifierMask = [.command]
        collapseAllItem.representedObject = "toggleCollapseAll"
        collapseAllItem.target = self
        viewMenu.addItem(collapseAllItem)
        let presentItem = NSMenuItem(title: "Present Fullscreen Pathways", action: #selector(presentAction), keyEquivalent: "p")
        presentItem.target = self
        viewMenu.addItem(presentItem)
        viewMenu.addItem(NSMenuItem.separator())
        let zoomInItem = NSMenuItem(title: "Zoom In", action: #selector(zoomInAction), keyEquivalent: "=")
        zoomInItem.target = self
        viewMenu.addItem(zoomInItem)
        let zoomInPlus = NSMenuItem(title: "Zoom In", action: #selector(zoomInAction), keyEquivalent: "+")
        zoomInPlus.isAlternate = true
        zoomInPlus.keyEquivalentModifierMask = [.command]
        zoomInPlus.target = self
        viewMenu.addItem(zoomInPlus)
        let zoomOutItem = NSMenuItem(title: "Zoom Out", action: #selector(zoomOutAction), keyEquivalent: "-")
        zoomOutItem.target = self
        viewMenu.addItem(zoomOutItem)
        let zoomResetItem = NSMenuItem(title: "Actual Size (100%)", action: #selector(zoomResetAction), keyEquivalent: "0")
        zoomResetItem.target = self
        viewMenu.addItem(zoomResetItem)
        let zoomFitPrimary = NSMenuItem(title: "Fit to Screen", action: #selector(zoomFitAction), keyEquivalent: "1")
        zoomFitPrimary.keyEquivalentModifierMask = [.command]
        zoomFitPrimary.target = self
        viewMenu.addItem(zoomFitPrimary)
        viewMenu.addItem(NSMenuItem.separator())
        let toggleInspector = NSMenuItem(title: "Toggle Inspector Sidebar", action: #selector(toggleInspectorAction), keyEquivalent: "i")
        toggleInspector.keyEquivalentModifierMask = [.command]
        toggleInspector.target = self
        viewMenu.addItem(toggleInspector)
        viewMenu.addItem(NSMenuItem.separator())
        let fullScreenItem = NSMenuItem(title: "Toggle Full Screen", action: #selector(toggleFullScreenAction), keyEquivalent: "f")
        fullScreenItem.keyEquivalentModifierMask = [.command, .control]
        fullScreenItem.target = self
        viewMenu.addItem(fullScreenItem)
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)
        mainMenu.addItem(aiMenuItem)

        // 6. Window Menu (standard macOS: ⌘M minimize, Zoom, Bring All to Front)
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(NSMenuItem.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        // 7. Help Menu
        let helpMenuItem = NSMenuItem()
        let helpMenu = NSMenu(title: "Help")
        let quickManualItem = NSMenuItem(title: "LiteVUE Quick Manual", action: #selector(showQuickManual), keyEquivalent: "?")
        quickManualItem.keyEquivalentModifierMask = [.command]
        helpMenu.addItem(quickManualItem)
        helpMenu.addItem(withTitle: "Open Complete Offline User Guide", action: #selector(openUserGuide), keyEquivalent: "")
        helpMenuItem.submenu = helpMenu
        mainMenu.addItem(helpMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
        NSApp.helpMenu = helpMenu
    }

    // MARK: - Actions & Notification Relays

    @objc private func newMapAction() {
        NotificationCenter.default.post(name: .liteVUENewMap, object: nil)
    }

    @objc private func openMapAction() {
        NotificationCenter.default.post(name: .liteVUEOpenMap, object: nil)
    }

    @objc private func saveMapAction() {
        NotificationCenter.default.post(name: .liteVUESaveMap, object: nil)
    }

    @objc private func saveMapAsAction() {
        NotificationCenter.default.post(name: .liteVUESaveMapAs, object: nil)
    }

    @objc private func importVUEAction() {
        NotificationCenter.default.post(name: .liteVUEImportVUE, object: nil)
    }

    @objc private func exportPNGAction() {
        NotificationCenter.default.post(name: .liteVUEExportPNG, object: nil)
    }

    @objc private func exportPDFAction() {
        NotificationCenter.default.post(name: .liteVUEExportPDF, object: nil)
    }

    @objc private func undoAction() {
        NotificationCenter.default.post(name: .liteVUEUndo, object: nil)
    }

    @objc private func redoAction() {
        NotificationCenter.default.post(name: .liteVUERedo, object: nil)
    }

    @objc private func cutAction() {
        NotificationCenter.default.post(name: .liteVUECut, object: nil)
    }

    @objc private func copyAction() {
        NotificationCenter.default.post(name: .liteVUECopy, object: nil)
    }

    @objc private func pasteAction() {
        NotificationCenter.default.post(name: .liteVUEPaste, object: nil)
    }

    @objc private func selectAllAction() {
        NotificationCenter.default.post(name: .liteVUESelectAll, object: nil)
    }

    @objc private func duplicateAction() {
        NotificationCenter.default.post(name: .liteVUEDuplicate, object: nil)
    }

    @objc private func groupAction() {
        NotificationCenter.default.post(name: .liteVUEGroup, object: nil)
    }

    @objc private func ungroupAction() {
        NotificationCenter.default.post(name: .liteVUEUngroup, object: nil)
    }

    @objc private func deleteAction() {
        NotificationCenter.default.post(name: .liteVUEDelete, object: nil)
    }

    @objc private func autoFitContentAction() {
        NotificationCenter.default.post(name: .liteVUEAutoFitContent, object: nil)
    }

    @objc private func commandAction(_ sender: NSMenuItem) {
        NotificationCenter.default.post(name: .liteVUECommand, object: sender.representedObject as? String)
    }

    @objc private func findAction() {
        NotificationCenter.default.post(name: .liteVUEFind, object: nil)
    }

    @objc private func exportOutlineAction() {
        NotificationCenter.default.post(name: .liteVUEExportOutline, object: nil)
    }

    @objc private func fontLevelUpAction() {
        NotificationCenter.default.post(name: .liteVUEFontLevelUp, object: nil)
    }

    @objc private func fontLevelDownAction() {
        NotificationCenter.default.post(name: .liteVUEFontLevelDown, object: nil)
    }

    @objc private func autoLayoutAction() {
        NotificationCenter.default.post(name: .liteVUEAutoLayout, object: nil)
    }

    @objc private func toolSelectAction() {
        NotificationCenter.default.post(name: .liteVUESelectTool, object: nil)
    }

    @objc private func toolNodeAction() {
        NotificationCenter.default.post(name: .liteVUENodeTool, object: nil)
    }

    @objc private func toolLinkAction() {
        NotificationCenter.default.post(name: .liteVUELinkTool, object: nil)
    }

    @objc private func toolTextAction() {
        NotificationCenter.default.post(name: .liteVUETextTool, object: nil)
    }

    @objc private func toolContainerAction() {
        NotificationCenter.default.post(name: .liteVUEContainerTool, object: nil)
    }

    @objc private func toolPanAction() {
        NotificationCenter.default.post(name: .liteVUEPanTool, object: nil)
    }

    @objc private func presentAction() {
        NotificationCenter.default.post(name: .liteVUEPresent, object: nil)
    }

    @objc private func zoomInAction() {
        NotificationCenter.default.post(name: .liteVUEZoomIn, object: nil)
    }

    @objc private func zoomOutAction() {
        NotificationCenter.default.post(name: .liteVUEZoomOut, object: nil)
    }

    @objc private func zoomResetAction() {
        NotificationCenter.default.post(name: .liteVUEZoomReset, object: nil)
    }

    @objc private func zoomFitAction() {
        NotificationCenter.default.post(name: .liteVUEZoomFit, object: nil)
    }

    @objc private func showQuickManual() {
        NotificationCenter.default.post(name: .liteVUEOpenManual, object: nil)
    }

    @objc private func openUserGuide() {
        // The guide ships inside the bundle (build_app.sh copies it); a bare binary run falls back to the in-app manual
        if let resURL = Bundle.main.url(forResource: "USER_GUIDE", withExtension: "md"),
           FileManager.default.fileExists(atPath: resURL.path) {
            NSWorkspace.shared.open(resURL)
        } else {
            showQuickManual()
        }
    }

    @objc private func createNodeAction() {
        NotificationCenter.default.post(name: .liteVUECreateNode, object: nil)
    }

    @objc private func createContainerAction() {
        NotificationCenter.default.post(name: .liteVUECreateContainer, object: nil)
    }

    @objc private func toggleInspectorAction() {
        NotificationCenter.default.post(name: .liteVUEToggleInspector, object: nil)
    }

    @objc private func toggleFullScreenAction() {
        window?.toggleFullScreen(nil)
    }

    @objc private func showAbout() {
        // Version and copyright come from Info.plist (set in build_app.sh) so the dialog never drifts from the build
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info["CFBundleVersion"] as? String ?? "0"
        let copyright = info["NSHumanReadableCopyright"] as? String ?? ""
        #if arch(arm64)
        let arch = "Apple Silicon"
        #else
        let arch = "Intel"
        #endif
        let alert = NSAlert()
        alert.messageText = "About LiteVUE"
        alert.informativeText = """
        LiteVUE \(version) (build \(build), \(arch))

        Inspired by Tufts University's Visual Understanding Environment (VUE), rebuilt from scratch in native Swift, SwiftUI, and CoreGraphics for modern macOS. Zero Java runtime and zero telemetry.

        • Curved Bézier links, recursive nested containers, and structured text notes
        • Pathway walkthroughs & fullscreen presentation mode
        • Opens legacy Tufts VUE (.vue) maps and saves clean JSON (.lvue) files
        • Exports to Retina PNG, vector PDF, and Markdown outline
        • 100% offline with automatic crash recovery

        Source & releases: https://github.com/kv3100123/LiteVUE
        LiteVUE is an independent open-source project, not affiliated with or endorsed by Tufts University.
        \(copyright) — Licensed under Apache-2.0.
        """
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Open Quick Manual")
        let resp = alert.runModal()
        if resp == .alertSecondButtonReturn {
            showQuickManual()
        }
    }
}

// `LiteVUE draw map.txt map.png` and friends: used by AIs and scripts, no window (see Engine/MapCommand.swift)
if let result = MapCommand.run(Array(CommandLine.arguments.dropFirst())) {
    print(result.output)
    exit(result.ok ? 0 : 1)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
