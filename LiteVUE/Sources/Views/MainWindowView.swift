import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// File types the open/save panels offer. Info.plist (build_app.sh) declares the same extensions to Finder.
private enum MapFileTypes {
    static let native: [UTType] = [UTType(filenameExtension: "lvue")].compactMap { $0 }
    static let legacy: [UTType] = [UTType(filenameExtension: "vue")].compactMap { $0 }
    static let openable: [UTType] = native + legacy
}

/// When a file was last written and how large it is: enough to notice a change without reading it.
private struct FileStamp: Equatable {
    let date: Date
    let size: Int
    init?(_ url: URL?) {
        guard let url, let facts = try? FileManager.default.attributesOfItem(atPath: url.path),
              let date = facts[.modificationDate] as? Date, let size = facts[.size] as? Int else { return nil }
        self.date = date
        self.size = size
    }
}

public struct MainWindowView: View {
    @StateObject private var viewModel = CanvasViewModel()
    @State private var isPresenting: Bool = false
    @State private var isFindVisible: Bool = false
    @State private var findQuery: String = ""
    @State private var findResult: Int? = nil
    @FocusState private var isFindFocused: Bool
    @State private var isShowingHelp: Bool = false
    @State private var currentFileURL: URL? {
        didSet { fileStamp = FileStamp(currentFileURL) }
    }
    /// The open file as LiteVUE last read or wrote it, to notice when another program (an AI, a sync) changed it.
    @State private var fileStamp: FileStamp?
    @State private var eventMonitor: Any?
    @State private var keyUpMonitor: Any?
    @State private var scrollMonitor: Any?
    @State private var mouseMonitor: Any?
    @State private var otherMouseMonitor: Any?
    @State private var rightMouseMonitor: Any?
    @State private var toolBeforeSpace: ToolType?
    @State private var enteredFullScreenForPresentation: Bool = false
    @State private var skipAutosaveOnTerminate: Bool = false

    public init() {}

    public var body: some View {
        GeometryReader { geo in
            ZStack {
                HStack(spacing: 0) {
                ZStack {
                    // Main Vector Canvas
                    CanvasView(viewModel: viewModel)
                        .ignoresSafeArea()

                    // Floating Top Toolbar (Compact, space-efficient)
                    VStack {
                        ToolbarView(
                            viewModel: viewModel,
                            onSave: saveDocument,
                            onExport: promptExport,
                            onImportVUE: importVUEFile,
                            onLaunchPresentation: {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    isPresenting = true
                                }
                            },
                            onOpenHelp: {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    isShowingHelp = true
                                }
                            }
                        )
                        .padding(.top, 12)

                        if isFindVisible {
                            findBar
                                .padding(.top, 8)
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }

                        Spacer()
                    }

                    // Floating Bottom Status Pill
                    VStack(spacing: 8) {
                        Spacer()
                        ReviewBar(viewModel: viewModel)
                        bottomStatusPill
                            .padding(.bottom, 14)
                    }

                    // Empty Canvas Onboarding Guide
                    if viewModel.document.nodes.isEmpty {
                        emptyCanvasGuide
                    }
                }

                // Docked Right Inspector Sidebar (Clean edge border and flush fit)
                if viewModel.isInspectorVisible {
                    InspectorView(viewModel: viewModel)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }

            // Fullscreen Presentation Mode Overlay
            if isPresenting {
                PresentationView(viewModel: viewModel) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isPresenting = false
                    }
                }
                .transition(.opacity)
                .zIndex(100)
            }

            // In-App Interactive Help Manual Modal Sheet
            if isShowingHelp {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                            isShowingHelp = false
                        }
                    }
                    .transition(.opacity)
                    .zIndex(140)

                HelpManualView {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                        isShowingHelp = false
                    }
                }
                .transition(.scale(scale: 0.95).combined(with: .opacity))
                .zIndex(150)
            }

            // Floating Cursor-Follow Hover Hint Card (Half-Translucent, Multi-line, Smart Edge Flip)
            if let hint = viewModel.activeHoverHint {
                let cardWidth: CGFloat = 175
                let cardHeight: CGFloat = 54
                let margin: CGFloat = 10

                let posX: CGFloat = {
                    let rightPos = viewModel.mouseCursorPosition.x + 14 + cardWidth / 2
                    if rightPos + cardWidth / 2 > geo.size.width - margin {
                        return max(cardWidth / 2 + margin, viewModel.mouseCursorPosition.x - 14 - cardWidth / 2)
                    }
                    return rightPos
                }()

                let posY: CGFloat = {
                    let bottomPos = viewModel.mouseCursorPosition.y + 16 + cardHeight / 2
                    if bottomPos + cardHeight / 2 > geo.size.height - margin {
                        return max(cardHeight / 2 + margin, viewModel.mouseCursorPosition.y - 16 - cardHeight / 2)
                    }
                    return bottomPos
                }()

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(hint.title)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(Color.primary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if let sc = hint.shortcut {
                            Text(sc)
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundColor(Color.blue)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.blue.opacity(0.12)))
                        }
                    }
                    Text(hint.detail)
                        .font(.system(size: 9.5))
                        .foregroundColor(Color.secondary)
                        .lineSpacing(2)
                        .multilineTextAlignment(.leading)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: cardWidth - 16, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Material.ultraThinMaterial.opacity(0.50))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color(NSColor.windowBackgroundColor).opacity(0.10))
                        )
                        .shadow(color: Color.black.opacity(0.08), radius: 6, x: 0, y: 2)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 0.5)
                )
                .position(x: posX, y: posY)
                .allowsHitTesting(false)
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
                .zIndex(200)
            }
        }
        .frame(minWidth: 960, minHeight: 640)
            .onContinuousHover { phase in
                switch phase {
                case .active(let loc):
                    viewModel.notePointerLocation(loc)
                case .ended:
                    viewModel.clearHoverHint()
                }
            }
        }
        .onAppear {
            setupInitialSampleGraph()
            setupKeyboardMonitor()
            AppCloseGuard.confirmCanClose = { confirmDiscardingUnsavedChanges(forClose: true) }
            syncWindowEditedState(viewModel.hasUnsavedChanges)
        }
        .onDisappear {
            AppCloseGuard.confirmCanClose = nil
            if let m = eventMonitor { NSEvent.removeMonitor(m); eventMonitor = nil }
            if let m = keyUpMonitor { NSEvent.removeMonitor(m); keyUpMonitor = nil }
            if let m = scrollMonitor { NSEvent.removeMonitor(m); scrollMonitor = nil }
            if let m = mouseMonitor { NSEvent.removeMonitor(m); mouseMonitor = nil }
            if let m = otherMouseMonitor { NSEvent.removeMonitor(m); otherMouseMonitor = nil }
            if let m = rightMouseMonitor { NSEvent.removeMonitor(m); rightMouseMonitor = nil }
        }
        .onChange(of: viewModel.hasUnsavedChanges) { _, dirty in
            syncWindowEditedState(dirty)
        }
        .modifier(
            MenuNotificationHandler(
                onNew: newDocument,
                onSave: saveDocument,
                onSaveAs: saveDocumentAs,
                onOpen: openDocument,
                onImport: importVUEFile,
                onExportPNG: exportPNG,
                onExportPDF: exportPDF
            )
        )
        .modifier(EditNotificationHandler(viewModel: viewModel))
        .onChange(of: isPresenting) { _, presenting in
            guard let window = NSApp.keyWindow else { return }
            if presenting {
                viewModel.commitEditing()
                viewModel.cancelConnecting()
                viewModel.clearHoverHint()
                if !window.styleMask.contains(.fullScreen) {
                    enteredFullScreenForPresentation = true
                    window.toggleFullScreen(nil)
                }
            } else if enteredFullScreenForPresentation {
                enteredFullScreenForPresentation = false
                if window.styleMask.contains(.fullScreen) {
                    window.toggleFullScreen(nil)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            // Flush debounced autosave unless the user explicitly chose "Don't Save" on close/quit
            if !skipAutosaveOnTerminate {
                viewModel.autosave()
            }
        }
        .modifier(
            ViewNotificationHandler(
                viewModel: viewModel,
                isPresenting: $isPresenting,
                isShowingHelp: $isShowingHelp
            )
        )
        .onReceive(NotificationCenter.default.publisher(for: .liteVUEFind)) { _ in openFind() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in takeOverOutsideChanges() }
        .onReceive(NotificationCenter.default.publisher(for: .liteVUEExportOutline)) { _ in exportOutline() }
        .onReceive(NotificationCenter.default.publisher(for: .liteVUEOpenFileURL)) { _ in openPendingFileFromSystem() }
    }



    // MARK: - Empty Canvas Onboarding Guide

    private var emptyCanvasGuide: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles")
                .font(.system(size: 32))
                .foregroundColor(Color.blue)

            Text("LiteVUE Concept Canvas")
                .font(.system(size: 20, weight: .bold))

            Text("Inspired by Tufts VUE · Native macOS Visual Knowledge Canvas")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(Color.secondary.opacity(0.85))

            Text("Double-click canvas or press N to place a concept node.\nPress L, then drag from one node to another to link them.\nPress Cmd+? anytime for the Quick Manual.")
                .font(.system(size: 13))
                .multilineTextAlignment(.center)
                .foregroundColor(Color.secondary)
                .lineSpacing(4)

            HStack(spacing: 12) {
                Button("+ Create First Concept") {
                    let newID = viewModel.addNodeAtCenter()
                    viewModel.editingNodeID = newID
                }
                .buttonStyle(.borderedProminent)

                Button("Load Sample Framework") {
                    setupInitialSampleGraph(force: true)
                }
                .buttonStyle(.bordered)

                Button("Import .vue Map") {
                    importVUEFile()
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 4)
        }
        .padding(32)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Material.ultraThinMaterial)
                .shadow(color: Color.black.opacity(0.18), radius: 20, x: 0, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.white.opacity(0.15), lineWidth: 0.5)
        )
    }

    // MARK: - Floating Bottom Status Pill

    private var bottomStatusPill: some View {
        HStack(spacing: 10) {
            // Zoom indicator (clickable to reset)
            Button(action: {
                withAnimation(.easeOut(duration: 0.15)) {
                    viewModel.zoomReset()
                }
            }) {
                Text("\(Int(round(viewModel.zoomScale * 100)))%")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(Color.primary.opacity(0.85))
            }
            .buttonStyle(.plain)
            .help("Click to reset zoom to 100% (⌘0)")

            Divider().frame(height: 12)

            // Current tool & active shortcut
            HStack(spacing: 5) {
                Image(systemName: iconForTool(viewModel.activeTool))
                    .font(.system(size: 10, weight: .bold))
                Text(viewModel.activeTool.rawValue)
                    .font(.system(size: 11, weight: .semibold))
                Text(viewModel.activeTool.shortcut)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundColor(Color.blue)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.blue.opacity(0.12)))
            }
            .foregroundColor(Color.blue)

            Divider().frame(height: 12)

            // Contextual status & selection summary
            if !viewModel.selectedNodeIDs.isEmpty {
                let count = viewModel.selectedNodeIDs.count
                if count == 1, let firstID = viewModel.selectedNodeIDs.first, let node = viewModel.document.nodes[firstID] {
                    if node.isContainer {
                        Text("1 container (\(node.childIDs.count) items) • ⇧F Auto-Fit • ⌥-drag Clone • ⌘G Group")
                            .font(.system(size: 10.5))
                            .foregroundColor(Color.secondary)
                    } else {
                        Text("1 concept selected • ⇧F Auto-Fit • ⌥-drag Clone • Enter Edit")
                            .font(.system(size: 10.5))
                            .foregroundColor(Color.secondary)
                    }
                } else {
                    Text("\(count) concepts selected • ⇧F Auto-Fit All • ⌥-drag Clone • ⌘G Group")
                        .font(.system(size: 10.5))
                        .foregroundColor(Color.secondary)
                }
            } else if !viewModel.selectedLinkIDs.isEmpty {
                Text("\(viewModel.selectedLinkIDs.count) link\(viewModel.selectedLinkIDs.count == 1 ? "" : "s") selected • Drag center to curve • ⌫ Delete")
                    .font(.system(size: 10.5))
                    .foregroundColor(Color.secondary)
            } else {
                let nodeCount = viewModel.document.nodes.count
                let linkCount = viewModel.document.links.count
                if nodeCount == 0 {
                    Text("Canvas ready • Press N to create concept • ⌘1 Fit Screen")
                        .font(.system(size: 10.5))
                        .foregroundColor(Color.secondary)
                } else {
                    Text("\(nodeCount) concepts, \(linkCount) links • ⌥-drag Clone • ⇧-drag Marquee • ⌘1 Fit")
                        .font(.system(size: 10.5))
                        .foregroundColor(Color.secondary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(Color(NSColor.windowBackgroundColor).opacity(0.70))
                .background(
                    Capsule()
                        .fill(Material.ultraThinMaterial.opacity(0.60))
                )
                .overlay(
                    Capsule()
                        .stroke(Color.primary.opacity(0.12), lineWidth: 0.5)
                )
                .shadow(color: Color.black.opacity(0.10), radius: 6, x: 0, y: 2)
        )
    }

    private func iconForTool(_ tool: ToolType) -> String {
        switch tool {
        case .select: return "arrow.up.left"
        case .node: return "plus.square"
        case .curvedLink: return "point.topleft.down.to.point.bottomright.curvepath"
        case .text: return "textformat"
        case .pan: return "hand.raised.fill"
        }
    }

    // MARK: - Document Operations

    private func setupInitialSampleGraph(force: Bool = false) {
        if !force {
            // Launched by opening a file from Finder: that file wins over the last-opened one.
            // Unsaved work still in the autosave slot is kept aside first, and same-map work is recovered in place.
            if let url = PendingFileOpen.take() {
                let lastURL = UserDefaults.standard.string(forKey: "LiteVUE_LastOpenedFilePath").map { URL(fileURLWithPath: $0) }
                let kept = viewModel.preserveUnsavedAutosave(beforeOpening: url, lastFileURL: lastURL)
                if openFile(at: url) {
                    if url.pathExtension.lowercased() != "vue",
                       let recovered = viewModel.recoverableAutosave(of: viewModel.document, savedAt: url) {
                        viewModel.document = recovered
                    }
                    if let kept { announceRecoveredWork(at: kept) }
                    return
                }
            }
            if let lastPath = UserDefaults.standard.string(forKey: "LiteVUE_LastOpenedFilePath"),
               FileManager.default.fileExists(atPath: lastPath) {
                let url = URL(fileURLWithPath: lastPath)
                if let data = try? Data(contentsOf: url),
                   let loaded = try? DocumentModel.fromJSONData(data) {
                    viewModel.loadDocument(loaded)
                    // Work left unsaved by a quit or crash stays unsaved, but is not lost
                    if let recovered = viewModel.recoverableAutosave(of: loaded, savedAt: url) {
                        viewModel.document = recovered
                    }
                    currentFileURL = url
                    NSApp.keyWindow?.title = "LiteVUE — \(url.lastPathComponent)"
                    frameAfterLayout()
                    if let before = MapCommand.versionBeforeUpdate(of: url) { viewModel.showChanges(since: before) }
                    return
                }
            }
            if viewModel.loadAutosaveIfPresent() {
                return
            }
        }
        guard force || viewModel.document.nodes.isEmpty else { return }

        // Load the bundled LiteVUE Feature Showcase example map when present
        if let showcaseURL = Bundle.main.url(forResource: "LiteVUE_Showcase", withExtension: "lvue"),
           let data = try? Data(contentsOf: showcaseURL),
           let showcaseDoc = try? DocumentModel.fromJSONData(data) {
            // The showcase is a starting point, not an edit: nothing to undo and nothing to save
            viewModel.loadDocument(showcaseDoc)
            frameAfterLayout()
            return
        }

        let containerID = viewModel.addNode(
            at: CGPoint(x: 350, y: 320),
            label: "Conceptual Framework",
            shape: .roundedRect,
            fillColor: "#1E293B",
            isContainer: true
        )

        let child1ID = viewModel.addNode(
            at: CGPoint(x: 270, y: 320),
            label: "Concept Alpha",
            shape: .roundedRect,
            fillColor: "#3B82F6"
        )

        let child2ID = viewModel.addNode(
            at: CGPoint(x: 430, y: 320),
            label: "Concept Beta",
            shape: .ellipse,
            fillColor: "#10B981"
        )

        ContainmentEngine.dockNode(childID: child1ID, into: containerID, in: &viewModel.document)
        ContainmentEngine.dockNode(childID: child2ID, into: containerID, in: &viewModel.document)

        let link = LinkModel(
            label: "correlates with",
            sourceNodeID: child1ID,
            targetNodeID: child2ID,
            arrowState: .target
        )
        viewModel.document.links[link.id] = link
        viewModel.document.linkOrder.append(link.id)

        // The sample is a starting point, not an edit: nothing to undo and nothing to save
        viewModel.loadDocument(viewModel.document)
    }

    /// Keeps the native macOS unsaved-document dot in sync with `viewModel.hasUnsavedChanges`.
    private func syncWindowEditedState(_ dirty: Bool) {
        DispatchQueue.main.async {
            (NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first)?.isDocumentEdited = dirty
        }
    }

    /// Asks what to do with unsaved work before it is replaced or closed. False means stay on this map.
    private func confirmDiscardingUnsavedChanges(forClose: Bool = false) -> Bool {
        viewModel.commitEditing()
        guard viewModel.hasUnsavedChanges else { return true }

        let alert = NSAlert()
        alert.messageText = "Save changes to this concept map?"
        alert.informativeText = "Your changes will be lost if you don't save them."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Don't Save")

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            saveDocument()
            return !viewModel.hasUnsavedChanges
        case .alertThirdButtonReturn:
            if forClose {
                skipAutosaveOnTerminate = true
                viewModel.clearAutosave()
            }
            return true
        default:
            return false
        }
    }

    private func presentError(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.runModal()
    }

    private func newDocument() {
        guard confirmDiscardingUnsavedChanges() else { return }
        viewModel.loadDocument(DocumentModel(title: "Untitled Concept Map"))
        currentFileURL = nil
        UserDefaults.standard.removeObject(forKey: "LiteVUE_LastOpenedFilePath")
        NSApp.keyWindow?.title = "LiteVUE — Untitled Concept Map"
    }

    private func saveDocument() {
        if let url = currentFileURL {
            if let now = FileStamp(url), now != fileStamp {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "“\(url.lastPathComponent)” was changed by another program"
                alert.informativeText = "Saving now replaces those changes with your version."
                alert.addButton(withTitle: "Cancel")
                alert.addButton(withTitle: "Replace")
                guard alert.runModal() == .alertSecondButtonReturn else { return }
            }
            writeDocument(to: url)
            UserDefaults.standard.set(url.path, forKey: "LiteVUE_LastOpenedFilePath")
        } else {
            saveDocumentAs()
        }
    }

    private func saveDocumentAs() {
        let panel = NSSavePanel()
        panel.title = "Save Concept Map"
        panel.allowedContentTypes = MapFileTypes.native
        let baseName = currentFileURL?.deletingPathExtension().lastPathComponent ?? (viewModel.document.title.isEmpty ? "ConceptMap" : viewModel.document.title)
        panel.nameFieldStringValue = "\(baseName).lvue"
        if panel.runModal() == .OK, let url = panel.url {
            writeDocument(to: url)
            currentFileURL = url
            UserDefaults.standard.set(url.path, forKey: "LiteVUE_LastOpenedFilePath")
            NSApp.keyWindow?.title = "LiteVUE — \(url.lastPathComponent)"
        }
    }

    /// Called when LiteVUE comes to the front: shows what another program changed in the open file meanwhile.
    private func takeOverOutsideChanges() {
        guard let url = currentFileURL, let now = FileStamp(url), now != fileStamp,
              let data = try? Data(contentsOf: url), let newer = try? DocumentModel.fromJSONData(data) else { return }
        fileStamp = now
        guard newer != viewModel.document else { return viewModel.markDocumentSaved() }
        if viewModel.hasUnsavedChanges {
            let alert = NSAlert()
            alert.messageText = "“\(url.lastPathComponent)” was changed by another program"
            alert.informativeText = "You also have changes here that are not saved. If you load the other version, Undo brings yours back."
            alert.addButton(withTitle: "Keep Mine")
            alert.addButton(withTitle: "Load Other Version")
            guard alert.runModal() == .alertSecondButtonReturn else { return }
        }
        viewModel.takeOver(newer)
    }

    private func writeDocument(to url: URL) {
        do {
            let data = try viewModel.document.toJSONData()
            try data.write(to: url, options: .atomic)
            viewModel.markDocumentSaved()
            if url == currentFileURL { fileStamp = FileStamp(url) }
            NSApp.keyWindow?.title = "LiteVUE — \(url.lastPathComponent)"
        } catch {
            presentError("Failed to save map: \(error.localizedDescription)")
        }
    }

    private func openDocument() {
        guard confirmDiscardingUnsavedChanges() else { return }
        let panel = NSOpenPanel()
        panel.title = "Open Concept Map"
        panel.allowedContentTypes = MapFileTypes.openable
        panel.canChooseFiles = true
        panel.canChooseDirectories = false

        if panel.runModal() == .OK, let url = panel.url {
            openFile(at: url)
        }
    }

    /// Opens a native .lvue map or imports a Tufts VUE .vue map. Shared by File ▸ Open and Finder / Dock opens.
    @discardableResult
    private func openFile(at url: URL) -> Bool {
        if url.pathExtension.lowercased() == "vue" {
            return loadLegacyVUE(from: url)
        }
        guard let data = try? Data(contentsOf: url),
              let loaded = try? DocumentModel.fromJSONData(data) else {
            presentError("“\(url.lastPathComponent)” could not be opened as a concept map.")
            return false
        }
        viewModel.loadDocument(loaded)
        currentFileURL = url
        UserDefaults.standard.set(url.path, forKey: "LiteVUE_LastOpenedFilePath")
        NSApp.keyWindow?.title = "LiteVUE — \(url.lastPathComponent)"
        frameAfterLayout()
        // An AI worked on this map while it was closed: show what is new
        if let before = MapCommand.versionBeforeUpdate(of: url) { viewModel.showChanges(since: before) }
        return true
    }

    /// Fits the newly loaded map once the canvas has reported its real size (on the next run-loop turn).
    private func frameAfterLayout() {
        DispatchQueue.main.async { viewModel.frameForOpenedDocument() }
    }

    private func announceRecoveredWork(at url: URL) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "Unsaved work from your last session was kept"
            alert.informativeText = "It was saved as “\(url.lastPathComponent)” so opening this map would not replace it. Open it from File ▸ Open Concept Map… whenever you like."
            alert.addButton(withTitle: "OK")
            alert.addButton(withTitle: "Show in Finder")
            if alert.runModal() == .alertSecondButtonReturn {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }
    }

    /// A file macOS handed over while the window is already showing (see `PendingFileOpen`).
    private func openPendingFileFromSystem() {
        guard let url = PendingFileOpen.take(), confirmDiscardingUnsavedChanges() else { return }
        openFile(at: url)
    }

    @discardableResult
    private func loadLegacyVUE(from url: URL) -> Bool {
        switch LegacyVUEImporter.importVUE(fromFile: url.path) {
        case .success(let importedDoc):
            viewModel.loadDocument(importedDoc)
            currentFileURL = nil
            NSApp.keyWindow?.title = "LiteVUE — \(url.lastPathComponent)"
            frameAfterLayout()
            return true
        case .failure(let err):
            presentError("Failed to import .vue map: \(err.localizedDescription)")
            return false
        }
    }

    private func importVUEFile() {
        guard confirmDiscardingUnsavedChanges() else { return }
        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = MapFileTypes.legacy
        openPanel.allowsOtherFileTypes = true
        openPanel.title = "Select Tufts VUE Concept Map (.vue)"
        openPanel.canChooseFiles = true
        openPanel.canChooseDirectories = false

        if openPanel.runModal() == .OK, let url = openPanel.url {
            loadLegacyVUE(from: url)
        }
    }

    private func promptExport() {
        let alert = NSAlert()
        alert.messageText = "Export Concept Map"
        alert.informativeText = "Select your desired export format:"
        alert.addButton(withTitle: "PNG Image (Retina)")
        alert.addButton(withTitle: "Vector PDF")
        alert.addButton(withTitle: "Cancel")

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            exportPNG()
        } else if response == .alertSecondButtonReturn {
            exportPDF()
        }
    }

    private func exportPNG() {
        let panel = NSSavePanel()
        panel.title = "Export as High-Res PNG"
        let baseName = currentFileURL?.deletingPathExtension().lastPathComponent ?? (viewModel.document.title.isEmpty ? "ConceptMap" : viewModel.document.title)
        panel.nameFieldStringValue = "\(baseName).png"
        if panel.runModal() == .OK, let url = panel.url {
            if let pngData = ExportEngine.renderToPNG(document: viewModel.document, scale: 2.0) {
                try? pngData.write(to: url, options: .atomic)
            }
        }
    }

    /// Find bar (⌘F, after VUE's search): Return selects and frames every match, Esc closes.
    private var findBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            TextField("Find in labels, notes and links", text: $findQuery)
                .textFieldStyle(.plain)
                .frame(width: 240)
                .focused($isFindFocused)
                .onSubmit {
                    findResult = viewModel.find(findQuery)
                }
                .onChange(of: findQuery) { _, _ in findResult = nil }
                .onExitCommand { closeFind() }
            if let findResult {
                Text(findResult == 0 ? "No matches" : "\(findResult) found")
                    .font(.system(size: 11))
                    .foregroundColor(findResult == 0 ? .orange : .secondary)
            }
            Button {
                closeFind()
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(.regularMaterial))
        .overlay(Capsule().stroke(Color.primary.opacity(0.1), lineWidth: 0.5))
        .shadow(color: Color.black.opacity(0.12), radius: 6, y: 2)
    }

    private func openFind() {
        withAnimation(.easeOut(duration: 0.15)) { isFindVisible = true }
        DispatchQueue.main.async { isFindFocused = true }
    }

    private func closeFind() {
        withAnimation(.easeOut(duration: 0.15)) { isFindVisible = false }
        isFindFocused = false
        findResult = nil
    }

    /// Saves the map as an indented Markdown outline (LiteVUE Outline format).
    private func exportOutline() {
        let panel = NSSavePanel()
        panel.title = "Export Outline (Markdown)"
        let baseName = currentFileURL?.deletingPathExtension().lastPathComponent ?? (viewModel.document.title.isEmpty ? "ConceptMap" : viewModel.document.title)
        panel.nameFieldStringValue = "\(baseName).md"
        if panel.runModal() == .OK, let url = panel.url {
            try? ExportEngine.markdownOutline(for: viewModel.document).write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func exportPDF() {
        let panel = NSSavePanel()
        panel.title = "Export as Vector PDF"
        let baseName = currentFileURL?.deletingPathExtension().lastPathComponent ?? (viewModel.document.title.isEmpty ? "ConceptMap" : viewModel.document.title)
        panel.nameFieldStringValue = "\(baseName).pdf"
        if panel.runModal() == .OK, let url = panel.url {
            _ = ExportEngine.renderToPDF(document: viewModel.document, to: url)
        }
    }

    // MARK: - Keyboard Event Monitor Architecture

    private func setupKeyboardMonitor() {
        guard eventMonitor == nil else { return }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { (event: NSEvent) -> NSEvent? in
            // If in presentation or help mode, only allow Escape or pass to overlay
            if isPresenting || isShowingHelp {
                if event.keyCode == 53 { // Escape
                    if isShowingHelp { withAnimation { isShowingHelp = false } }
                    if isPresenting { withAnimation { isPresenting = false } }
                    return nil
                }
                return event
            }

            // If the user is currently editing a node or link inline, allow Escape to cancel, Cmd+Return to commit, and Shift/Option+Return to insert newline.
            // While an IME (e.g. Chinese Pinyin) has uncommitted marked text, pass Return/Escape straight to the IME.
            if viewModel.editingNodeID != nil || viewModel.editingLinkID != nil {
                if (NSApp.keyWindow?.firstResponder as? NSTextInputClient)?.hasMarkedText() == true {
                    return event
                }
                if event.keyCode == 53 { // Escape
                    viewModel.cancelEditing()
                    return nil
                }
                if (event.keyCode == 36 || event.keyCode == 76) && event.modifierFlags.contains(.command) {
                    // Cmd+Return: Commit inline editing
                    viewModel.commitEditing()
                    return nil
                }
                if event.keyCode == 76 && !event.modifierFlags.contains(.shift) {
                    // Keypad Enter: Commit inline editing
                    viewModel.commitEditing()
                    return nil
                }
                if (event.keyCode == 36) && (event.modifierFlags.contains(.shift) || event.modifierFlags.contains(.option)) {
                    // Shift+Return or Option+Return: Start a new line at cursor without committing
                    if let window = NSApp.keyWindow, let textView = window.firstResponder as? NSTextView {
                        textView.insertNewlineIgnoringFieldEditor(nil)
                        return nil
                    }
                }
                return event
            }

            let isCmd = event.modifierFlags.contains(.command)
            let isShift = event.modifierFlags.contains(.shift)
            let isOpt = event.modifierFlags.contains(.option)
            let isCtrl = event.modifierFlags.contains(.control)
            let chars = event.charactersIgnoringModifiers?.lowercased()

            // Check if user is currently focused in a text field, text view, or text input client
            var isTypingInTextInput = false
            if let window = NSApp.keyWindow, let responder = window.firstResponder {
                if responder is NSTextInputClient || responder is NSTextField || responder is NSTextView || responder is NSText {
                    isTypingInTextInput = true
                }
            }

            // If focused in an active text input client:
            if isTypingInTextInput {
                if (NSApp.keyWindow?.firstResponder as? NSTextInputClient)?.hasMarkedText() == true {
                    return event
                }
                // Escape key blurs/resigns focus from text field back to canvas
                if event.keyCode == 53 {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    return nil
                }

                // Shift+Return or Option+Return inside Inspector text fields inserts newline
                if (event.keyCode == 36) && (isShift || isOpt) {
                    if let window = NSApp.keyWindow, let textView = window.firstResponder as? NSTextView {
                        textView.insertNewlineIgnoringFieldEditor(nil)
                        return nil
                    }
                }

                // If user is holding Command, only allow standard text editing (Cut, Copy, Paste, Select All, Undo, Redo, Navigation)
                // All other window-level Command shortcuts (Fit, Layout, Zoom, Group, Duplicate) MUST execute!
                if isCmd {
                    if let c = chars {
                        if c == "a" || c == "c" || c == "v" || c == "x" || c == "z" {
                            return event // standard text editing commands handled by NSTextView
                        }
                    }
                    if event.keyCode == 123 || event.keyCode == 124 || event.keyCode == 125 || event.keyCode == 126 || event.keyCode == 51 {
                        return event // text arrow navigation / delete line
                    }
                } else {
                    // Non-command keystrokes inside text field should be consumed by text editing
                    return event
                }
            }

            if isCmd {
                // ⌥⌘ shortcuts (Arrange, Copy/Paste Style) belong to the menu bar
                if event.modifierFlags.contains(.option) {
                    return event
                }
                // Direct Zoom shortcuts (handles Command + '=', Command + '+', Command + '-', Command + '0', Command + '1', Command + '9')
                if event.keyCode == 24 || event.keyCode == 69 || chars == "=" || chars == "+" {
                    withAnimation(.easeOut(duration: 0.15)) {
                        viewModel.zoomIn()
                    }
                    return nil
                }
                if event.keyCode == 27 || event.keyCode == 78 || chars == "-" || chars == "_" {
                    withAnimation(.easeOut(duration: 0.15)) {
                        viewModel.zoomOut()
                    }
                    return nil
                }
                if event.keyCode == 29 || chars == "0" {
                    withAnimation(.easeOut(duration: 0.15)) {
                        viewModel.zoomReset()
                    }
                    return nil
                }
                if event.keyCode == 18 || event.keyCode == 25 || chars == "1" || chars == "9" {
                    withAnimation(.easeOut(duration: 0.15)) {
                        viewModel.zoomToFit()
                    }
                    return nil
                }

                // macOS Fullscreen Toggle (Control + Command + F)
                if isCtrl {
                    if event.keyCode == 3 || chars == "f" {
                        NSApp.keyWindow?.toggleFullScreen(nil)
                        return nil
                    }
                }

                if isShift {
                    // Shift + Command Shortcuts
                    if event.keyCode == 3 || chars == "f" {
                        viewModel.autoFitSelectedNodes()
                        return nil
                    }
                    if event.keyCode == 37 || event.keyCode == 0 || chars == "l" || chars == "a" {
                        viewModel.autoLayoutSelected()
                        return nil
                    }
                    if event.keyCode == 5 || chars == "g" {
                        viewModel.ungroupSelected()
                        return nil
                    }
                } else {
                    // Standard Command Shortcuts (no shift)
                    if event.keyCode == 8 || chars == "c" {
                        viewModel.copySelected()
                        return nil
                    }
                    if event.keyCode == 7 || chars == "x" {
                        viewModel.cutSelected()
                        return nil
                    }
                    if event.keyCode == 9 || chars == "v" {
                        viewModel.paste()
                        return nil
                    }
                    if event.keyCode == 2 || chars == "d" {
                        viewModel.duplicateSelected()
                        return nil
                    }
                    if event.keyCode == 5 || chars == "g" {
                        viewModel.groupSelectedIntoContainer()
                        return nil
                    }
                    if event.keyCode == 34 || chars == "i" {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                            viewModel.isInspectorVisible.toggle()
                        }
                        return nil
                    }
                    if event.keyCode == 45 || chars == "n" {
                        let newID = viewModel.addNodeAtCenter()
                        viewModel.editingNodeID = newID
                        return nil
                    }
                    if event.keyCode == 35 || chars == "p" {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isPresenting.toggle()
                        }
                        return nil
                    }
                }
            } else {
                // F11 Fullscreen toggle
                if event.keyCode == 103 {
                    NSApp.keyWindow?.toggleFullScreen(nil)
                    return nil
                }
                // Return / Enter key triggers inline editing on selected node or selected link
                if event.keyCode == 36 || event.keyCode == 76 {
                    if let selectedID = viewModel.selectedNodeIDs.first {
                        viewModel.editingNodeID = selectedID
                        return nil
                    } else if let selectedLinkID = viewModel.selectedLinkIDs.first {
                        viewModel.editingLinkID = selectedLinkID
                        return nil
                    }
                }

                // Control-modified shortcuts (Control + F: Fit Text, Control + L / Control + A: Layout)
                if isCtrl {
                    if event.keyCode == 3 || chars == "f" {
                        viewModel.autoFitSelectedNodes()
                        return nil
                    }
                    if event.keyCode == 37 || event.keyCode == 0 || chars == "l" || chars == "a" {
                        viewModel.autoLayoutSelected()
                        return nil
                    }
                    return event
                }

                // Shift-modified shortcuts (without Command or Control)
                if isShift {
                    if event.keyCode == 3 || chars == "f" {
                        viewModel.autoFitSelectedNodes()
                        return nil
                    }
                    if event.keyCode == 37 || event.keyCode == 0 || chars == "l" || chars == "a" {
                        viewModel.autoLayoutSelected()
                        return nil
                    }
                    if event.keyCode == 18 || chars == "1" {
                        withAnimation(.easeOut(duration: 0.15)) {
                            viewModel.zoomToFit()
                        }
                        return nil
                    }
                } else {
                    // Single-key shortcuts (strictly require NO Command, Shift, Control, or Option held)
                    guard !isCmd && !isShift && !isCtrl && !isOpt else {
                        return event
                    }

                    switch chars {
                    case "v":
                        viewModel.activeTool = .select
                        return nil
                    case "n":
                        viewModel.activeTool = .node
                        return nil
                    case "l":
                        viewModel.activeTool = .curvedLink
                        return nil
                    case "t":
                        viewModel.activeTool = .text
                        return nil
                    case "g":
                        viewModel.groupSelectedIntoContainer()
                        return nil
                    case "h":
                        viewModel.activeTool = .pan
                        return nil
                    case "p":
                        viewModel.togglePathwayForSelection()
                        return nil
                    case "m":
                        viewModel.toggleMark()
                        return nil
                    case "f":
                        withAnimation(.easeOut(duration: 0.15)) {
                            viewModel.zoomToFit()
                        }
                        return nil
                    case " ":
                        if !event.isARepeat {
                            if toolBeforeSpace == nil {
                                toolBeforeSpace = viewModel.activeTool
                                viewModel.activeTool = .pan
                                NSCursor.openHand.set()
                            }
                        }
                        return nil
                    case "?":
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            isShowingHelp.toggle()
                        }
                        return nil
                    default:
                        break
                    }
                }

                // Specialized key codes
                switch event.keyCode {
                case 53: // Escape
                    if viewModel.connectingSourceID != nil {
                        viewModel.cancelConnecting()
                        return nil
                    }
                    if !viewModel.selectedNodeIDs.isEmpty || !viewModel.selectedLinkIDs.isEmpty {
                        viewModel.clearSelection()
                        return nil
                    }
                case 51, 117: // Backspace (51), Forward Delete (117)
                    if !viewModel.selectedNodeIDs.isEmpty || !viewModel.selectedLinkIDs.isEmpty {
                        viewModel.deleteSelected()
                        return nil
                    }
                case 123: // Left Arrow
                    let step: CGFloat = isShift ? 10.0 : 2.0
                    viewModel.nudgeSelected(by: CGPoint(x: -step, y: 0))
                    return nil
                case 124: // Right Arrow
                    let step: CGFloat = isShift ? 10.0 : 2.0
                    viewModel.nudgeSelected(by: CGPoint(x: step, y: 0))
                    return nil
                case 125: // Down Arrow
                    let step: CGFloat = isShift ? 10.0 : 2.0
                    viewModel.nudgeSelected(by: CGPoint(x: 0, y: step))
                    return nil
                case 126: // Up Arrow
                    let step: CGFloat = isShift ? 10.0 : 2.0
                    viewModel.nudgeSelected(by: CGPoint(x: 0, y: -step))
                    return nil
                default:
                    break
                }
            }

            return event
        }

        keyUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { (event: NSEvent) -> NSEvent? in
            if event.keyCode == 49 { // Space released
                if let prev = toolBeforeSpace {
                    viewModel.activeTool = prev
                    toolBeforeSpace = nil
                    NSCursor.arrow.set()
                }
                return nil
            }
            return event
        }

        // Add 2-finger trackpad panning and Command+scroll zooming
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { (event: NSEvent) -> NSEvent? in
            if let window = NSApp.keyWindow {
                let loc = event.locationInWindow
                if loc.y > window.frame.height - 70 || (viewModel.isInspectorVisible && loc.x > window.frame.width - 270) {
                    return event
                }
            }

            if event.modifierFlags.contains(.command) {
                let zoomDelta = event.scrollingDeltaY * 0.005
                let anchor: CGPoint? = {
                    if let window = NSApp.keyWindow {
                        let loc = event.locationInWindow
                        let contentHeight = window.contentView?.frame.height ?? window.frame.height
                        return CGPoint(x: loc.x, y: contentHeight - loc.y)
                    }
                    return nil
                }()
                viewModel.setZoomScale(viewModel.zoomScale + zoomDelta, anchorScreenPoint: anchor)
                return nil
            } else if abs(event.scrollingDeltaX) > 0.1 || abs(event.scrollingDeltaY) > 0.1 {
                let multiplier: CGFloat = event.hasPreciseScrollingDeltas ? 1.0 : 18.0
                viewModel.panOffset = CGPoint(
                    x: viewModel.panOffset.x + event.scrollingDeltaX * multiplier,
                    y: viewModel.panOffset.y + event.scrollingDeltaY * multiplier
                )
                return nil
            }
            return event
        }

        // Track latest pointer location without publishing unless a hint card is visible,
        // so cards appear directly at the current cursor with zero stale jump or canvas re-renders.
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged]) { [weak viewModel] (event: NSEvent) -> NSEvent? in
            guard let vm = viewModel else { return event }
            if let window = event.window ?? NSApp.keyWindow {
                let loc = event.locationInWindow
                let contentHeight = window.contentView?.frame.height ?? window.frame.height
                vm.notePointerLocation(CGPoint(x: loc.x, y: contentHeight - loc.y))
            }
            return event
        }

        // Right-clicking a link selects it first: the canvas context menu shows the selected link's actions
        rightMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { [weak viewModel] (event: NSEvent) -> NSEvent? in
            guard let vm = viewModel, let window = event.window, !isPresenting, !isShowingHelp else { return event }
            let contentHeight = window.contentView?.frame.height ?? window.frame.height
            let windowPoint = CGPoint(x: event.locationInWindow.x, y: contentHeight - event.locationInWindow.y)
            guard windowPoint.x < vm.viewportSize.width,
                  case .link(let linkID) = vm.hitTarget(at: vm.screenToCanvas(point: windowPoint)),
                  !vm.selectedLinkIDs.contains(linkID) else { return event }
            vm.selectLink(linkID, exclusive: true)
            return event
        }

        // Add middle-click (mouse button 2) drag panning
        var isMiddleDragging = false
        var middleDragStartOffset: CGPoint = .zero
        var middleDragStartLocation: CGPoint = .zero

        otherMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.otherMouseDown, .otherMouseDragged, .otherMouseUp]) { [weak viewModel] (event: NSEvent) -> NSEvent? in
            guard let vm = viewModel else { return event }
            if event.buttonNumber == 2 {
                switch event.type {
                case .otherMouseDown:
                    isMiddleDragging = true
                    middleDragStartOffset = vm.panOffset
                    middleDragStartLocation = event.locationInWindow
                    NSCursor.closedHand.set()
                    return nil
                case .otherMouseDragged:
                    if isMiddleDragging {
                        let deltaX = event.locationInWindow.x - middleDragStartLocation.x
                        let deltaY = event.locationInWindow.y - middleDragStartLocation.y
                        vm.panOffset = CGPoint(
                            x: middleDragStartOffset.x + deltaX,
                            y: middleDragStartOffset.y - deltaY
                        )
                        return nil
                    }
                case .otherMouseUp:
                    if isMiddleDragging {
                        isMiddleDragging = false
                        NSCursor.arrow.set()
                        return nil
                    }
                default:
                    break
                }
            }
            return event
        }
    }
}

// MARK: - Modular Notification Handlers (Prevents Swift Type-Checker Timeout)

struct MenuNotificationHandler: ViewModifier {
    let onNew: () -> Void
    let onSave: () -> Void
    let onSaveAs: () -> Void
    let onOpen: () -> Void
    let onImport: () -> Void
    let onExportPNG: () -> Void
    let onExportPDF: () -> Void

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .liteVUENewMap)) { _ in onNew() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUESaveMap)) { _ in onSave() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUESaveMapAs)) { _ in onSaveAs() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEOpenMap)) { _ in onOpen() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEImportVUE)) { _ in onImport() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEExportPNG)) { _ in onExportPNG() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEExportPDF)) { _ in onExportPDF() }
    }
}

struct EditNotificationHandler: ViewModifier {
    @ObservedObject var viewModel: CanvasViewModel

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEUndo)) { _ in viewModel.undo() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUERedo)) { _ in viewModel.redo() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUECut)) { _ in viewModel.cutSelected() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUECopy)) { _ in viewModel.copySelected() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEPaste)) { _ in viewModel.paste() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUESelectAll)) { _ in viewModel.selectAll() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEDuplicate)) { _ in viewModel.duplicateSelected() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEGroup)) { _ in viewModel.groupSelectedIntoContainer() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEUngroup)) { _ in viewModel.ungroupSelected() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEDelete)) { _ in viewModel.deleteSelected() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEAutoFitContent)) { _ in viewModel.autoFitSelectedNodes() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEFontLevelUp)) { _ in viewModel.stepFontLevel(by: 1) }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEFontLevelDown)) { _ in viewModel.stepFontLevel(by: -1) }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEAutoLayout)) { _ in viewModel.autoLayoutSelected() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUECommand)) { note in
                runCommand(note.object as? String)
            }
    }

    /// Menu commands inherited from Tufts VUE (Arrange, Copy/Paste Style, bulk selection, collapse all).
    private func runCommand(_ command: String?) {
        switch command {
        case "alignLeft": viewModel.alignSelected(.left)
        case "alignRight": viewModel.alignSelected(.right)
        case "alignTop": viewModel.alignSelected(.top)
        case "alignBottom": viewModel.alignSelected(.bottom)
        case "alignCenterX": viewModel.alignSelected(.centerX)
        case "alignCenterY": viewModel.alignSelected(.centerY)
        case "distributeH": viewModel.distributeSelected(.horizontal)
        case "distributeV": viewModel.distributeSelected(.vertical)
        case "makeRow": viewModel.arrangeSelected(as: .horizontal)
        case "makeColumn": viewModel.arrangeSelected(as: .vertical)
        case "bringToFront": viewModel.reorderSelected(toFront: true)
        case "sendToBack": viewModel.reorderSelected(toFront: false)
        case "copyStyle": viewModel.copyStyle()
        case "pasteStyle": viewModel.pasteStyle()
        case "selectAllNodes": viewModel.selectAllNodes()
        case "selectAllLinks": viewModel.selectAllLinks()
        case "layoutMap":
            viewModel.autoLayoutMap()
            viewModel.zoomToFit()
        case "copyMapText":
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(viewModel.mapText, forType: .string)
            viewModel.tell("Copied. Paste it into any AI chat; it explains itself.")
        case "exportGuide": exportGuide()
        case "mark": viewModel.toggleMark()
        case "pasteMapText": pasteMapText()
        case "updateMapText": updateMapText()
        case "review":
            if viewModel.isReviewing { viewModel.endReview() } else if !viewModel.startReview() { viewModel.tell("Nothing to step through. Select something and press M to mark it.") }
        case "toggleCollapseAll":
            // VUE's ⌘K: collapse everything, or expand everything when all are already collapsed
            let anyOpen = viewModel.document.nodes.values.contains { $0.isContainer && !$0.childIDs.isEmpty && !$0.isCollapsed }
            viewModel.setAllContainersCollapsed(anyOpen)
        default: break
        }
    }

    /// Brings copied text, usually an AI's answer, back into the open map. Asks before anything is removed.
    private func updateMapText() {
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        let update = viewModel.updateMap(with: text)
        let alert = NSAlert()
        func list(_ lines: [String]) -> String { lines.prefix(12).map { "• " + $0 }.joined(separator: "\n") + (lines.count > 12 ? "\n… and \(lines.count - 12) more" : "") }
        if update.isUnrelated || (update.changes.isEmpty && (update.missing.isEmpty || !update.isWhole)) {
            alert.messageText = update.isUnrelated ? "The copied text is not about this map" : "Nothing to change"
            alert.informativeText = update.isUnrelated ? "It names no concept of the open map. Use Paste Text as Map to draw it as a new one." : ""
            alert.runModal()
            return
        }
        // The marks on the canvas show what changed; a dialog appears only when there is something to decide or check
        guard !update.report.isEmpty || (update.isWhole && !update.missing.isEmpty) else { return }
        alert.messageText = update.changes.isEmpty ? "Nothing changed" : "Map updated"
        var parts: [String] = []
        if !update.report.isEmpty { parts.append("Please check:\n" + list(update.report)) }
        if update.isWhole, !update.missing.isEmpty { // someone who sends only changes leaves out nearly everything
            alert.messageText = "The text leaves some things out. Keep them in the map?"
            parts.append(list(update.missing))
            alert.addButton(withTitle: "Keep Them")
            alert.addButton(withTitle: "Remove Them")
        }
        alert.informativeText = parts.joined(separator: "\n\n")
        if alert.runModal() == .alertSecondButtonReturn { viewModel.updateMap(with: text, removeMissing: true) }
    }

    /// Saves one file that teaches any AI to draw and change maps. The person decides where it goes.
    private func exportGuide() {
        guard let program = Bundle.main.executablePath, let url = Bundle.main.url(forResource: "SKILL", withExtension: "md", subdirectory: "litevue-map"),
              let skill = try? String(contentsOf: url, encoding: .utf8) else { return viewModel.tell("The guide is missing from this copy of LiteVUE.") }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "SKILL.md"
        panel.canCreateDirectories = true
        panel.message = "This one file teaches any AI to use LiteVUE. Attach it to a chat, or ask your AI app to add it as a skill."
        guard panel.runModal() == .OK, let file = panel.url else { return }
        do {
            try Data(MapCommand.guide(skill, program: program).utf8).write(to: file, options: .atomic)
            viewModel.tell("Saved. Give the file to an AI and ask it for a map.")
        } catch { viewModel.tell("Could not save the guide: \(error.localizedDescription)") }
    }

    /// Draws copied LiteVUE text or Mermaid, then says what the reader was unsure about.
    private func pasteMapText() {
        let text = NSPasteboard.general.string(forType: .string) ?? ""
        let alert = NSAlert()
        if let report = viewModel.insertMap(fromText: text) {
            viewModel.zoomToFit()
            guard !report.isEmpty else { return }
            alert.messageText = "Map added. Please check:"
            alert.informativeText = report.prefix(12).joined(separator: "\n") + (report.count > 12 ? "\n… and \(report.count - 12) more" : "")
        } else {
            alert.messageText = "Nothing to draw"
            alert.informativeText = "Copy some map text first, for example:\nCustomer -> Cart : adds items to"
        }
        alert.runModal()
    }
}

struct ViewNotificationHandler: ViewModifier {
    @ObservedObject var viewModel: CanvasViewModel
    @Binding var isPresenting: Bool
    @Binding var isShowingHelp: Bool

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .liteVUESelectTool)) { _ in viewModel.activeTool = .select }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUENodeTool)) { _ in viewModel.activeTool = .node }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUELinkTool)) { _ in viewModel.activeTool = .curvedLink }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUETextTool)) { _ in viewModel.activeTool = .text }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEContainerTool)) { _ in viewModel.groupSelectedIntoContainer() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEPanTool)) { _ in viewModel.activeTool = .pan }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUECreateNode)) { _ in _ = viewModel.addNodeAtCenter() }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUECreateContainer)) { _ in _ = viewModel.addNodeAtCenter(isContainer: true) }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEToggleInspector)) { _ in
                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                    viewModel.isInspectorVisible.toggle()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEPresent)) { _ in withAnimation(.easeInOut(duration: 0.2)) { isPresenting.toggle() } }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEZoomIn)) { _ in withAnimation(.easeOut(duration: 0.15)) { viewModel.zoomIn() } }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEZoomOut)) { _ in withAnimation(.easeOut(duration: 0.15)) { viewModel.zoomOut() } }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEZoomReset)) { _ in withAnimation(.easeOut(duration: 0.15)) { viewModel.zoomReset() } }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEZoomFit)) { _ in withAnimation(.easeOut(duration: 0.15)) { viewModel.zoomToFit() } }
            .onReceive(NotificationCenter.default.publisher(for: .liteVUEOpenManual)) { _ in withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { isShowingHelp = true } }
    }
}


