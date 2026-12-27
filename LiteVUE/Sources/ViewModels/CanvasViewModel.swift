import Foundation
import CoreGraphics
import Combine
import AppKit

public enum ToolType: String, CaseIterable, Identifiable, Sendable {
    case select = "Select"
    case node = "Node"
    case curvedLink = "Link"
    case text = "Text"
    case pan = "Pan"

    public var id: String { rawValue }

    public var shortcut: String {
        switch self {
        case .select: return "V"
        case .node: return "N"
        case .curvedLink: return "L"
        case .text: return "T"
        case .pan: return "H"
        }
    }
}

public struct HoverHint: Equatable, Sendable {
    public var title: String
    public var shortcut: String?
    public var detail: String

    public init(title: String, shortcut: String? = nil, detail: String) {
        self.title = title
        self.shortcut = shortcut
        self.detail = detail
    }
}

/// What a click on the canvas lands on, in the order things are painted.
public enum LinkHitTolerance {
    /// How close to a link's line a click must land, measured on screen.
    public static let screenPoints: CGFloat = 12.0
}

public enum CanvasHitTarget: Equatable, Sendable {
    case node(UUID)
    case link(UUID)
    case none
}

@MainActor
public final class CanvasViewModel: ObservableObject {
    @Published public var document: DocumentModel = DocumentModel() {
        didSet {
            recomputeRenderLayers()
        }
    }
    @Published public var selectedNodeIDs: Set<UUID> = [] {
        didSet { if selectedNodeIDs != oldValue { updateSelectionCrowding() } }
    }
    /// How busy it is around each selected unit (0...1): the strength of its glow. Counted when the selection changes
    /// and when an edit or a move is finished, never while dragging, panning or zooming.
    @Published public private(set) var selectionCrowding: [UUID: CGFloat] = [:]
    @Published public var selectedLinkIDs: Set<UUID> = [] {
        didSet {
            // Live inspector typing keeps trailing spaces; settle the text once the link is left.
            for id in oldValue.subtracting(selectedLinkIDs) {
                guard let label = document.links[id]?.label else { continue }
                let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed != label {
                    document.links[id]?.label = trimmed
                }
            }
            undoCoalescingKey = nil
            updateSelectedLinkEnds()
        }
    }
    /// Units joined by the selected links, shown with a soft highlight (a closed box stands in for what it hides).
    @Published public private(set) var selectedLinkEnds: Set<UUID> = []
    /// What somebody else changed, marked on the canvas until the person is done with it. Never saved.
    @Published public private(set) var review: MapChanges?
    /// True while the bar that steps through changes and marks is shown.
    @Published public private(set) var isReviewing = false
    /// The stop being looked at, an index into `reviewStops`.
    @Published public private(set) var reviewStop: Int?
    /// The map before those changes, so they can be shown again.
    private var reviewBefore: DocumentModel?
    /// A short message above the status bar that goes away by itself.
    @Published public private(set) var notice: String?
    private var noticeTimer: Timer?
    @Published public var activeTool: ToolType = .select
    @Published public var zoomScale: CGFloat = 1.0
    @Published public var panOffset: CGPoint = .zero

    // Cached render layers for 120fps fluid panning & zooming
    public private(set) var cachedExpandedContainers: [NodeModel] = []
    public private(set) var cachedLeafAndCollapsedNodes: [NodeModel] = []
    public private(set) var cachedVisibleLinks: [RenderableLink] = []
    /// Step number of each node on the active pathway, for the canvas badges.
    public private(set) var cachedPathwaySteps: [UUID: Int] = [:]
    /// What the person marked, for the canvas and the bar.
    private var cachedMarks: [MapChanges.Change] = []
    private var cachedNodeCount: Int = 0
    private var cachedLinkCount: Int = 0

    // Interactive hover hint card & cursor position
    @Published public var activeHoverHint: HoverHint? = nil
    @Published public var mouseCursorPosition: CGPoint = .zero
    @Published public var viewportSize: CGSize = CGSize(width: 1200, height: 800)
    private var hoverHintTask: Task<Void, Never>? = nil

    // Interactive connection state
    @Published public var connectingSourceID: UUID?
    @Published public var connectingCurrentPoint: CGPoint?
    @Published public var hoveredTargetNodeID: UUID?
    /// Whether the pointer has been outside the unit a link is being drawn from.
    private var connectingLeftSource = false
    @Published public var hoveredLinkID: UUID?

    // Interactive drag & drop zone state
    @Published public var hoveredContainerID: UUID?
    /// Container under the drag that would exceed the nesting depth limit (drawn red, drop refused).
    @Published public var blockedDropContainerID: UUID?
    /// Node origins when the current drag began, used to put nodes back after a refused drop.
    private var dragStartOrigins: [UUID: CGPoint] = [:]
    /// Last mouse position of the current node drag (canvas space); nil for keyboard nudges.
    /// `endNodeMove` uses it so "did the node leave its box?" follows the mouse, like drop targeting does.
    private var lastDragMousePoint: CGPoint?
    private var isShowingNestingLimitHint = false
    @Published public var primaryDraggedNodeID: UUID?
    @Published public var isDraggingNodes: Bool = false

    /// Set of all node IDs currently being dragged, including selected roots and all their descendants
    public var activeDraggedNodeIDs: Set<UUID> {
        guard isDraggingNodes else { return [] }
        var allIDs = selectedNodeIDs
        for id in selectedNodeIDs {
            allIDs.formUnion(ContainmentEngine.allDescendantIDs(of: id, in: document))
        }
        return allIDs
    }

    @Published public var isInspectorVisible: Bool = true

    // In-place label editing states
    @Published public var editingNodeID: UUID? = nil {
        didSet {
            guard let id = editingNodeID, id != oldValue else { return }
            nodeEditBaselines[id] = document
            cancelledEditIDs.remove(id)
            isCancellingEdit = false
        }
    }
    @Published public var editingLinkID: UUID? = nil {
        didSet {
            guard let id = editingLinkID, id != oldValue else { return }
            // "3 links" is a count, not a text to edit
            if mergedLine(of: id) != nil { editingLinkID = nil; return }
            cancelledEditIDs.remove(id)
            isCancellingEdit = false
        }
    }
    @Published public var isCancellingEdit: Bool = false

    /// Document as it was when each in-place node edit began. Keystrokes update the model live, so
    /// this is what commit needs for its undo step and what Esc restores.
    private var nodeEditBaselines: [UUID: DocumentModel] = [:]
    /// Editors commit from onDisappear whatever ended them, so an Esc has to be remembered here
    /// for the model to ignore the commit that follows it.
    private var cancelledEditIDs: Set<UUID> = []

    // Undo / Redo history stacks (capped to prevent memory leaks)
    private var undoStack: [DocumentModel] = []
    private var redoStack: [DocumentModel] = []
    private let maxHistory = 30
    public var undoHistoryCount: Int { return undoStack.count }
    public private(set) var isInteracting: Bool = false
    private var undoCoalescingKey: String? = nil
    private var cancellables = Set<AnyCancellable>()
    @Published private var savedDocument: DocumentModel = DocumentModel()

    /// True when the map differs from what was last loaded or saved.
    public var hasUnsavedChanges: Bool { document != savedDocument }

    public init(document: DocumentModel = DocumentModel()) {
        self.document = document
        self.savedDocument = document
        recomputeRenderLayers()
        setupAutosavePipeline()
    }

    private func setupAutosavePipeline() {
        $document
            .debounce(for: .milliseconds(1500), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.autosave()
            }
            .store(in: &cancellables)
    }

    // MARK: - Autosave & Crash Recovery Engine

    /// Test harnesses point autosave at a scratch folder so they never touch the owner's recovery slot.
    nonisolated(unsafe) public static var autosaveDirectoryOverride: URL?

    /// ~/Library/Application Support/LiteVUE/Autosave.lvue — the single crash-recovery slot.
    nonisolated public static var autosaveURL: URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let dir = autosaveDirectoryOverride ?? appSupport.appendingPathComponent("LiteVUE", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("Autosave.lvue")
    }

    public func autosave() {
        guard let url = Self.autosaveURL else { return }
        if let data = try? document.toJSONData() {
            try? data.write(to: url, options: .atomic)
        }
    }

    /// Clears the recovery slot after the user explicitly chooses "Don't Save" on close/quit,
    /// so discarded edits do not reappear on the next launch.
    public func clearAutosave() {
        guard let url = Self.autosaveURL else { return }
        try? FileManager.default.removeItem(at: url)
    }

    public func loadAutosaveIfPresent() -> Bool {
        guard let url = Self.autosaveURL, FileManager.default.fileExists(atPath: url.path) else { return false }
        if let data = try? Data(contentsOf: url),
           let loaded = try? DocumentModel.fromJSONData(data) {
            loadDocument(loaded)
            savedDocument = DocumentModel() // recovered work has no file behind it yet
            return true
        }
        return false
    }

    /// The autosaved copy of `document`, if it holds work newer than `fileURL` (an unsaved session
    /// that ended in a quit or crash).
    public func recoverableAutosave(of document: DocumentModel, savedAt fileURL: URL) -> DocumentModel? {
        guard let autosaveURL = Self.autosaveURL,
              let autosaveDate = (try? autosaveURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
              let fileDate = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
              autosaveDate > fileDate,
              let data = try? Data(contentsOf: autosaveURL),
              let autosaved = try? DocumentModel.fromJSONData(data),
              autosaved.id == document.id,
              autosaved != document else { return nil }
        return autosaved
    }

    /// There is one autosave slot, and opening a map overwrites it. When LiteVUE is launched by opening a file
    /// from Finder, the slot may still hold unsaved work from the last session (a crash, or an untitled map).
    /// This copies it to `Recovered/<title> <date>.lvue` next to the autosave and returns that URL; nil when
    /// there is nothing to keep (no autosave, the same map as `incoming`, or identical to `lastFileURL`).
    public func preserveUnsavedAutosave(beforeOpening incoming: URL, lastFileURL: URL?,
                                        autosaveURL: URL? = CanvasViewModel.autosaveURL) -> URL? {
        func map(at url: URL) -> DocumentModel? {
            (try? Data(contentsOf: url)).flatMap { try? DocumentModel.fromJSONData($0) }
        }
        guard let slot = autosaveURL, let autosaved = map(at: slot) else { return nil }
        if let opening = map(at: incoming), opening.id == autosaved.id { return nil } // recovered in place instead
        if let last = lastFileURL, let saved = map(at: last), saved == autosaved { return nil } // nothing unsaved

        let dir = slot.deletingLastPathComponent().appendingPathComponent("Recovered", isDirectory: true)
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let rawTitle = autosaved.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (rawTitle.isEmpty ? "Untitled" : rawTitle)
            .components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        let dest = dir.appendingPathComponent("\(title) \(stamp.string(from: Date())).lvue")
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: slot, to: dest)
            return dest
        } catch {
            return nil
        }
    }

    // MARK: - Document Lifecycle

    /// Replaces the open map. History is cleared because undo must never reach across documents:
    /// it would swap the previous map in under the current file URL, ready to be saved over it.
    public func loadDocument(_ newDocument: DocumentModel) {
        undoStack.removeAll()
        redoStack.removeAll()
        undoCoalescingKey = nil
        isInteracting = false
        nodeEditBaselines.removeAll()
        cancelledEditIDs.removeAll()
        document = newDocument
        savedDocument = document // compare against the normalized map, not the raw file
        endReview()
        reviewBefore = nil
        clearSelection()
        cancelConnecting()
        hoveredContainerID = nil
    }

    public func markDocumentSaved() {
        savedDocument = document
    }

    // MARK: - History & Transaction Management

    public func beginInteraction() {
        guard !isInteracting else { return }
        isInteracting = true
        pushUndoState(document)
    }

    public func commitInteraction() {
        let wasInteracting = isInteracting
        isInteracting = false
        if wasInteracting {
            // A press that changed nothing must not cost the user an undo step
            if undoStack.last == document {
                undoStack.removeLast()
            } else {
                settleLinks() // while `document` still counts as one step with the move
            }
            recomputeRenderLayers()
        }
    }

    /// Lines that the last step left behind a unit or over a title find a new way (part of that undo step).
    private func settleLinks() {
        guard let before = undoStack.last else { return }
        var settled = document
        LinkRouter.settle(since: before, in: &settled)
        if settled != document { document = settled }
    }

    /// The same for certain links: new ones, or with new words.
    private func settleLinks(_ ids: Set<UUID>) {
        var settled = document
        LinkRouter.settle(ids, in: &settled)
        if settled != document { document = settled }
    }

    public func snapshot() {
        pushUndoState(document)
    }

    private func pushUndoState(_ state: DocumentModel) {
        undoCoalescingKey = nil
        undoStack.append(state)
        if undoStack.count > maxHistory {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    /// One undo step for a run of edits sharing `key`, such as typing in the inspector.
    private func coalescedSnapshot(key: String) {
        guard undoCoalescingKey != key else { return }
        snapshot()
        undoCoalescingKey = key
    }

    public func undo() {
        guard let prev = undoStack.popLast() else { return }
        undoCoalescingKey = nil
        redoStack.append(document)
        document = prev
        if review != nil, prev == reviewBefore { endReview() }
        selectedNodeIDs.removeAll()
        selectedLinkIDs.removeAll()
        editingNodeID = nil
        editingLinkID = nil
        cancelConnecting()
        hoveredContainerID = nil
    }

    public func redo() {
        guard let next = redoStack.popLast() else { return }
        undoCoalescingKey = nil
        undoStack.append(document)
        document = next
        selectedNodeIDs.removeAll()
        selectedLinkIDs.removeAll()
        editingNodeID = nil
        editingLinkID = nil
        cancelConnecting()
        hoveredContainerID = nil
    }

    // MARK: - Viewport & Coordinate Space Mapping (Top-Leading Anchored)

    public func screenToCanvas(point: CGPoint) -> CGPoint {
        CGPoint(
            x: (point.x - panOffset.x) / zoomScale,
            y: (point.y - panOffset.y) / zoomScale
        )
    }

    public func canvasToScreen(point: CGPoint) -> CGPoint {
        CGPoint(
            x: point.x * zoomScale + panOffset.x,
            y: point.y * zoomScale + panOffset.y
        )
    }

    public func viewportCenter(in size: CGSize) -> CGPoint {
        screenToCanvas(point: CGPoint(x: size.width / 2.0, y: size.height / 2.0))
    }

    public func isLightColor(_ hex: String) -> Bool { // same rule as LookTable.isLight
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard clean.count >= 6, let int = UInt64(clean.prefix(6), radix: 16) else { return false }
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return luminance > 0.55
    }

    @discardableResult
    /// Adds a node at the visible canvas center, nudged to the nearest free spot so it never covers existing nodes.
    /// `size` defaults to the live `viewportSize` that CanvasView keeps current.
    public func addNodeAtCenter(in size: CGSize? = nil, isContainer: Bool = false) -> UUID {
        let w: CGFloat = isContainer ? 280 : 115
        let h: CGFloat = isContainer ? 180 : 44
        let center = freeSpot(near: viewportCenter(in: size ?? viewportSize), width: w, height: h)
        return addNode(
            at: center,
            label: isContainer ? "Container Group" : "New Concept",
            shape: .roundedRect,
            fillColor: isContainer ? LookTable.current.boxFill : LookTable.current.unitFill,
            isContainer: isContainer
        )
    }

    /// Center point nearest `center` (24 pt grid, up to 480 pt away) where a `width`×`height` node keeps a 12 pt gap
    /// from every visible node. Returns `center` itself when it is already free or no free spot is in reach.
    public func freeSpot(near center: CGPoint, width: CGFloat, height: CGFloat) -> CGPoint {
        let gap: CGFloat = 12
        let obstacles = document.nodes.values
            .filter { !isNodeHidden($0.id) }
            .map { CGRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height).insetBy(dx: -gap, dy: -gap) }
        func isFree(_ p: CGPoint) -> Bool {
            let rect = CGRect(x: p.x - width / 2, y: p.y - height / 2, width: width, height: height)
            return !obstacles.contains { $0.intersects(rect) }
        }
        if isFree(center) { return center }

        let step: CGFloat = 24
        let reach = 20
        var candidates: [CGPoint] = []
        for dy in -reach...reach {
            for dx in -reach...reach where dx != 0 || dy != 0 {
                candidates.append(CGPoint(x: center.x + CGFloat(dx) * step, y: center.y + CGFloat(dy) * step))
            }
        }
        // Nearest first; ties prefer right, then below, so placement is deterministic
        candidates.sort { a, b in
            let da = hypot(a.x - center.x, a.y - center.y), db = hypot(b.x - center.x, b.y - center.y)
            if da != db { return da < db }
            if a.x != b.x { return a.x > b.x }
            return a.y > b.y
        }
        return candidates.first(where: isFree) ?? center
    }

    // MARK: - Node Operations

    public func addNode(
        at position: CGPoint,
        label: String = "Concept",
        shape: NodeShapeType = .roundedRect,
        fillColor: String = LookTable.current.unitFill,
        width: CGFloat? = nil,
        height: CGFloat? = nil,
        isContainer: Bool = false,
        isTextNote: Bool = false,
        fontSize: CGFloat? = nil,
        strokeWidth: CGFloat? = nil,
        recordUndo: Bool = true
    ) -> UUID {
        if recordUndo {
            snapshot()
        }
        let w: CGFloat = width ?? (isContainer ? 280 : (isTextNote ? 160 : 115))
        let h: CGFloat = height ?? (isContainer ? 180 : (isTextNote ? 50 : 44))
        let defaultFontSize: CGFloat = fontSize ?? (isTextNote ? 11.0 : 14.0)
        let isLight = isLightColor(fillColor)
        let node = NodeModel(
            label: label,
            x: position.x - w / 2.0,
            y: position.y - h / 2.0,
            width: w,
            height: h,
            shape: shape,
            fillColorHex: fillColor,
            strokeColorHex: isLight ? "#475569" : "#1D4ED8",
            textColorHex: isLight ? (isTextNote ? "#713F12" : "#1E293B") : (isTextNote ? "#FEF08A" : "#FFFFFF"),
            strokeWidth: strokeWidth ?? (isContainer ? 1.5 : (isTextNote ? 0.75 : 1.75)),
            fontSize: defaultFontSize,
            isContainer: isContainer,
            isTextNote: isTextNote
        )
        document.nodes[node.id] = node
        if !document.nodeOrder.contains(node.id) {
            document.nodeOrder.append(node.id)
        }
        selectNode(node.id, exclusive: true)
        return node.id
    }

    public func addSquare(
        at position: CGPoint,
        label: String = "Concept",
        side: CGFloat = 80.0,
        fillColor: String = LookTable.current.unitFill
    ) -> UUID {
        return addNode(
            at: position,
            label: label,
            shape: .rectangle,
            fillColor: fillColor,
            width: side,
            height: side
        )
    }

    public func addSquareAtCenter(in size: CGSize = CGSize(width: 1000, height: 700), side: CGFloat = 80.0) -> UUID {
        let center = viewportCenter(in: size)
        return addSquare(at: center, side: side)
    }

    public func addTextbox(
        at position: CGPoint,
        text: String = "Note",
        width: CGFloat? = nil,
        height: CGFloat? = nil,
        recordUndo: Bool = true
    ) -> UUID {
        return addNode(
            at: position,
            label: text,
            shape: .rectangle,
            fillColor: LookTable.current.noteFill,
            width: width ?? 160,
            // A note created with text already in it starts tall enough to show all of it
            height: height ?? max(50, GeometryMath.textNoteContentHeight(for: text, fontSize: 11.0, width: width ?? 160)),
            isContainer: false,
            isTextNote: true,
            fontSize: 11.0,
            strokeWidth: 0.75,
            recordUndo: recordUndo
        )
    }

    public func setNodeIsContainer(id: UUID, isContainer: Bool) {
        guard var node = document.nodes[id] else { return }
        snapshot()
        node.isContainer = isContainer
        if !isContainer {
            node.isCollapsed = false // a plain node has no expand control, so its children would stay hidden
        }
        document.nodes[id] = node
    }

    public func setHoverHint(title: String, shortcut: String? = nil, detail: String, delay: Double = 0.5, owner: String? = nil) {
        hoverHintTask?.cancel()
        let hint = HoverHint(title: title, shortcut: shortcut, detail: detail)
        hoverHintOwner = owner ?? title
        // Once a hint card is showing, moving to a neighbouring control swaps it at once (standard tooltip
        // behaviour) instead of leaving the old text up for the delay.
        if delay <= 0 || activeHoverHint != nil {
            publishHoverHint(hint)
            return
        }
        hoverHintTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                if !Task.isCancelled {
                    self?.publishHoverHint(hint)
                }
            } catch {
                // Task cancelled
            }
        }
    }

    /// Clears the hint card. With `owner`, only that control's hint is cleared: when the pointer moves
    /// between adjacent controls, SwiftUI may deliver the new control's hover-in before the old one's
    /// hover-out, and an unconditional clear would wipe the hint that was just requested.
    public func clearHoverHint(owner: String? = nil) {
        if let owner, owner != hoverHintOwner { return }
        hoverHintTask?.cancel()
        hoverHintTask = nil
        hoverHintOwner = nil
        self.activeHoverHint = nil
    }

    /// The control whose hint is pending or showing (see `clearHoverHint(owner:)`).
    public private(set) var hoverHintOwner: String?

    /// Latest pointer position in the hint card's coordinate space, recorded on every move without
    /// publishing (so the canvas does not re-render). A card that appears after its delay starts here
    /// instead of where the previous card was last shown.
    public var latestPointerLocation: CGPoint = .zero

    /// Records the pointer; the published position follows it only while a hint card is visible.
    public func notePointerLocation(_ point: CGPoint) {
        latestPointerLocation = point
        if activeHoverHint != nil, mouseCursorPosition != point {
            mouseCursorPosition = point
        }
    }

    private func publishHoverHint(_ hint: HoverHint) {
        if mouseCursorPosition != latestPointerLocation {
            mouseCursorPosition = latestPointerLocation
        }
        if activeHoverHint != hint {
            activeHoverHint = hint
        }
    }

    public func selectNode(_ id: UUID, exclusive: Bool = true) {
        if exclusive {
            selectedNodeIDs = [id]
            selectedLinkIDs.removeAll()
            if editingNodeID != id {
                editingNodeID = nil
            }
        } else {
            if selectedNodeIDs.contains(id) {
                selectedNodeIDs.remove(id)
            } else {
                selectedNodeIDs.insert(id)
            }
        }
    }

    /// The "3 links" line that stands for this link while a box is closed, if there is one.
    private func mergedLine(of id: UUID) -> RenderableLink? {
        cachedVisibleLinks.first { $0.isMerged && $0.ids.contains(id) }
    }

    private func updateSelectionCrowding() {
        let crowding = Readability.crowding(around: selectedNodeIDs, units: cachedLeafAndCollapsedNodes, lines: cachedVisibleLinks, in: document)
        if crowding != selectionCrowding { selectionCrowding = crowding }
    }

    private func updateSelectedLinkEnds() {
        let ends = selectedLinkIDs.isEmpty ? [] : Set(cachedVisibleLinks.filter { !selectedLinkIDs.isDisjoint(with: $0.ids) }.flatMap { [$0.sourceID, $0.targetID] })
        if ends != selectedLinkEnds { selectedLinkEnds = ends }
    }

    /// Selects a link; a merged line selects every link it stands for.
    public func selectLink(_ id: UUID, exclusive: Bool = true) {
        let ids = Set(mergedLine(of: id)?.ids ?? [id])
        if exclusive {
            selectedLinkIDs = ids
            selectedNodeIDs.removeAll()
            editingNodeID = nil
            if editingLinkID != id {
                editingLinkID = nil
            }
        } else {
            if selectedLinkIDs.contains(id) {
                selectedLinkIDs.subtract(ids)
            } else {
                selectedLinkIDs.formUnion(ids)
            }
        }
    }

    // MARK: - Deterministic Ordering, Visibility & Hit-Testing

    public func isNodeHidden(_ id: UUID) -> Bool {
        ContainmentEngine.isHidden(nodeID: id, in: document)
    }

    public func visibleAncestor(for id: UUID) -> UUID {
        ContainmentEngine.visibleAncestor(for: id, in: document)
    }

    /// Deterministic rendering order: roots first in nodeOrder, then children depth-first
    public func renderOrder() -> [NodeModel] {
        var result: [NodeModel] = []
        var visited = Set<UUID>()

        func appendHierarchy(for nodeID: UUID) {
            guard !visited.contains(nodeID), let node = document.nodes[nodeID] else { return }
            visited.insert(nodeID)
            result.append(node)
            for childID in node.childIDs {
                appendHierarchy(for: childID)
            }
        }

        // Roots first (nodes with nil parent or dangling parent)
        for nodeID in document.nodeOrder {
            guard let node = document.nodes[nodeID] else { continue }
            if node.parentID == nil || document.nodes[node.parentID!] == nil {
                appendHierarchy(for: nodeID)
            }
        }

        // Resilient fallback for any node in dictionary not yet in nodeOrder
        for nodeID in document.nodes.keys {
            if !visited.contains(nodeID) {
                appendHierarchy(for: nodeID)
            }
        }

        return result
    }

    /// Recomputes cached rendering layers (expanded containers, links with resolved ancestors, leaf nodes)
    /// Guarantees O(1) retrieval during 120fps pan, zoom, and drag gestures.
    public func recomputeRenderLayers() {
        // Nodes or links added mid-drag (Option-drag clones) need the full rebuild below
        let structureChanged = document.nodes.count != cachedNodeCount || document.links.count != cachedLinkCount
        if isInteracting && !structureChanged {
            // Fast path for 120fps active dragging: only refresh values of cached items without tree traversals
            var changed: Set<UUID> = []
            func refresh(_ nodes: inout [NodeModel]) {
                for i in nodes.indices {
                    guard let updated = document.nodes[nodes[i].id], updated != nodes[i] else { continue }
                    changed.insert(updated.id)
                    nodes[i] = updated
                }
            }
            refresh(&cachedExpandedContainers)
            refresh(&cachedLeafAndCollapsedNodes)
            // Lines that changed, or whose unit did, arrive somewhere else at both of their units
            var touched: Set<UUID> = []
            var lines = cachedVisibleLinks
            for i in lines.indices {
                let line = lines[i].refreshed(from: document)
                if line.link != lines[i].link || changed.contains(line.sourceID) || changed.contains(line.targetID) {
                    touched.formUnion([line.sourceID, line.targetID])
                }
                lines[i] = line
            }
            if !touched.isEmpty { lines = LinkSpacing.keepingDistance(lines, at: touched, in: document) }
            touched.formUnion(changed)
            if !touched.isEmpty { lines = HiddenLines.marking(lines, under: cachedLeafAndCollapsedNodes, changed: touched, in: document) }
            cachedVisibleLinks = lines
            return
        }

        let nodesToRender = renderOrder().filter { !isNodeHidden($0.id) }
        cachedExpandedContainers = nodesToRender.filter { $0.isContainer && !$0.isCollapsed }
        cachedLeafAndCollapsedNodes = nodesToRender.filter { !$0.isContainer || $0.isCollapsed }

        cachedVisibleLinks = HiddenLines.marking(ContainmentEngine.visibleLinks(in: document), under: cachedLeafAndCollapsedNodes, in: document)
        updateSelectedLinkEnds()
        updateSelectionCrowding()
        cachedNodeCount = document.nodes.count
        cachedLinkCount = document.links.count

        var steps: [UUID: Int] = [:]
        for (index, entry) in (activePathway?.entries ?? []).enumerated() {
            steps[entry.nodeID] = index + 1
        }
        cachedPathwaySteps = steps
        cachedMarks = MapChanges.marks(in: document)
    }

    /// Fast hit-test to determine if a point starts on a draggable node surface (leaf node, collapsed container, or container header)
    public func isDraggableNode(at point: CGPoint) -> Bool {
        for node in cachedLeafAndCollapsedNodes.reversed() {
            if GeometryMath.contains(point: point, in: node) {
                return true
            }
        }
        for container in cachedExpandedContainers.reversed() {
            let headerH = ContainmentEngine.headerBandHeight(for: container)
            let headerRect = CGRect(x: container.x, y: container.y, width: container.width, height: headerH)
            if headerRect.contains(point) {
                return true
            }
        }
        return false
    }

    /// Topmost node hit-testing in reverse render order with shape accuracy
    public func topmostNode(
        at point: CGPoint,
        excluding: Set<UUID> = [],
        visibleOnly: Bool = true
    ) -> UUID? {
        if !cachedLeafAndCollapsedNodes.isEmpty || !cachedExpandedContainers.isEmpty {
            for node in cachedLeafAndCollapsedNodes.reversed() {
                if excluding.contains(node.id) { continue }
                if visibleOnly && isNodeHidden(node.id) { continue }
                if GeometryMath.contains(point: point, in: node) {
                    return node.id
                }
            }
            for node in cachedExpandedContainers.reversed() {
                if excluding.contains(node.id) { continue }
                if visibleOnly && isNodeHidden(node.id) { continue }
                if GeometryMath.contains(point: point, in: node) {
                    return node.id
                }
            }
            return nil
        }

        let order = renderOrder().reversed()
        for node in order {
            if excluding.contains(node.id) { continue }
            if visibleOnly && isNodeHidden(node.id) { continue }
            if GeometryMath.contains(point: point, in: node) {
                return node.id
            }
        }
        return nil
    }

    /// Geometry of a link as currently displayed, routed to visible ancestors of hidden endpoints.
    /// Nil when the link is not on screen (fully inside a collapsed container).
    public func displayedGeometry(of link: LinkModel) -> LinkGeometry? {
        // As it is drawn: merged with others, and a loop where LiteVUE laid it
        let shown = cachedVisibleLinks.first { $0.ids.contains(link.id) }, line = shown?.link, ends = shown?.ends ?? LinkEnds()
        var link = mergedLine(of: link.id)?.link ?? link
        link.loop = link.loop ?? line?.loop
        let srcID = visibleAncestor(for: link.sourceNodeID)
        let tgtID = visibleAncestor(for: link.targetNodeID)
        guard srcID != tgtID || (link.sourceNodeID == link.targetNodeID && srcID == link.sourceNodeID),
              let source = document.nodes[srcID],
              let target = document.nodes[tgtID] else { return nil }
        return LinkGeometry(link: link, source: source, target: target, ends: ends)
    }

    /// Evaluates if a canvas point hits any link line, label, or apex handle in reverse linkOrder.
    /// The default tolerance is a constant distance on screen at every zoom level.
    public func hitTestLink(at canvasPoint: CGPoint, threshold: CGFloat? = nil) -> UUID? {
        let tolerance = threshold ?? (LinkHitTolerance.screenPoints / max(zoomScale, 0.05))
        var closestLinkID: UUID?
        var minDistance: CGFloat = tolerance

        for item in cachedVisibleLinks.reversed() {
            guard let source = document.nodes[item.sourceID], let target = document.nodes[item.targetID] else { continue }
            let link = item.link, geometry = LinkGeometry(item, source: source, target: target)

            // 1. Check distance to label pill / button (360° rotationally-invariant Golden Ratio position)
            // The "+ Label" pill is drawn for a hovered link too, so its rect must count while hovered;
            // otherwise moving the pointer from the line onto the pill drops the hover and the pill flickers away.
            let isSelected = selectedLinkIDs.contains(link.id)
            let showsLabelPill = !link.label.isEmpty || isSelected || hoveredLinkID == link.id
            if showsLabelPill {
                let displayLabel = link.label.isEmpty ? "+ Label" : link.label
                let labelRect = geometry.labelRect(for: displayLabel)
                let margin = max(tolerance / 2.0, 8.0)
                if labelRect.insetBy(dx: -margin, dy: -margin).contains(canvasPoint) {
                    // Links are walked topmost first; an exact label hit cannot be beaten
                    return link.id
                }
            }

            // 2. Check distance to apex curvature handle if selected
            if isSelected {
                let displayLabel = link.label.isEmpty ? "+ Label" : link.label
                let apexDist = canvasPoint.distance(to: geometry.curvatureHandlePoint(displayLabel: displayLabel))
                if apexDist < minDistance {
                    minDistance = apexDist
                    closestLinkID = link.id
                }
            }

            // 3. Exact convex-hull AABB reject before 30-sample Bézier distance (cuts hover CPU by >90%)
            let b = geometry.bezier
            let minX = min(min(b.p0.x, b.p1.x), min(b.p2.x, b.p3.x)) - minDistance
            let maxX = max(max(b.p0.x, b.p1.x), max(b.p2.x, b.p3.x)) + minDistance
            let minY = min(min(b.p0.y, b.p1.y), min(b.p2.y, b.p3.y)) - minDistance
            let maxY = max(max(b.p0.y, b.p1.y), max(b.p2.y, b.p3.y)) + minDistance
            guard canvasPoint.x >= minX && canvasPoint.x <= maxX &&
                  canvasPoint.y >= minY && canvasPoint.y <= maxY else { continue }

            // 4. Check curve distance (strictly find closest within tolerance)
            let dist = b.distance(to: canvasPoint)
            if dist < minDistance {
                minDistance = dist
                closestLinkID = link.id
            }
        }
        return closestLinkID
    }

    /// Resolves a click in paint order. Leaf nodes and collapsed containers are drawn above links,
    /// so they win outright; links beat the expanded containers drawn beneath them. The words of a selected link lie on top.
    public func hitTarget(at canvasPoint: CGPoint) -> CanvasHitTarget {
        for item in cachedVisibleLinks.reversed() where selectedLinkIDs.contains(item.id) {
            guard let geometry = displayedGeometry(of: item.link) else { continue }
            if geometry.labelRect(for: item.link.label.isEmpty ? "+ Label" : item.link.label).contains(canvasPoint) { return .link(item.id) }
        }
        for node in cachedLeafAndCollapsedNodes.reversed() where GeometryMath.contains(point: canvasPoint, in: node) {
            return .node(node.id)
        }
        if let linkID = hitTestLink(at: canvasPoint) {
            return .link(linkID)
        }
        if let nodeID = topmostNode(at: canvasPoint) {
            return .node(nodeID)
        }
        return .none
    }

    /// Tracks the link under the pointer so it can highlight before it is clicked.
    public func updateLinkHover(at canvasPoint: CGPoint?) {
        var hitID: UUID? = nil
        if let canvasPoint, activeTool == .select, !isInteracting, case .link(let id) = hitTarget(at: canvasPoint) {
            hitID = id
        }
        if hoveredLinkID != hitID {
            hoveredLinkID = hitID
        }
    }

    /// True when a press lands on a resize, curvature or arrow handle. Each handle runs its own
    /// gesture, so the canvas must not also treat that press as a click or the start of a marquee.
    public func isControlHandle(at canvasPoint: CGPoint) -> Bool {
        for id in selectedLinkIDs {
            guard let link = document.links[id], let geometry = displayedGeometry(of: link) else { continue }
            let displayLabel = link.label.isEmpty ? "+ Label" : link.label
            // Handles keep their size on screen
            if canvasPoint.distance(to: geometry.curvatureHandlePoint(displayLabel: displayLabel)) * zoomScale <= 13.0 ||
               canvasPoint.distance(to: geometry.arrowCyclerPoint) * zoomScale <= 16.0 {
                return true
            }
        }
        return resizeHandle(at: canvasPoint) != nil
    }

    // MARK: - Click vs Drag

    /// Last time any pointer drag (node move, resize handle, marquee, pan) moved. Not published: read only by gestures.
    public var lastPointerDragTime: TimeInterval = 0

    public func notePointerDrag(now: TimeInterval = Date().timeIntervalSinceReferenceDate) {
        lastPointerDragTime = now
    }

    /// SwiftUI's two-tap gestures count any two presses within the double-click time, including drags
    /// and presses far apart. A real double-click is two clicks in place: no drag in the last 0.35 s
    /// (so two quick moves or resizes never open the editor or make a node), and when the system click
    /// count is known (it checks the distance between presses) it must be 2 or more.
    public func acceptsDoubleClick(clickCount: Int?, now: TimeInterval = Date().timeIntervalSinceReferenceDate) -> Bool {
        guard now - lastPointerDragTime > 0.35 else { return false }
        if let clickCount, clickCount < 2 { return false }
        return true
    }

    /// Selected, visible, expanded nodes, which show resize handles, in drawing order (the last is on top).
    public var resizeHandleNodeIDs: [UUID] {
        selectedNodeIDs
            .filter { id in document.nodes[id].map { !$0.isCollapsed } ?? false && !isNodeHidden(id) }
            .sorted { $0.uuidString < $1.uuidString }
    }

    /// The resize handle of a selected node under `canvasPoint`, if any. A handle covers a square of
    /// ±`LayoutConstants.resizeHandleHitRadius` screen points around its center at every zoom, the same
    /// square the handle view answers to, so press, hover cursor and canvas click logic always agree.
    /// Where handles overlap, the topmost drawn one wins, as in the view.
    public func resizeHandle(at canvasPoint: CGPoint) -> (nodeID: UUID, handle: ResizeHandlePosition)? {
        let r = LayoutConstants.resizeHandleHitRadius / max(zoomScale, 0.01)
        for id in resizeHandleNodeIDs.reversed() {
            guard let node = document.nodes[id] else { continue }
            for handle in ResizeHandlePosition.drawOrder.reversed() {
                let local = handle.point(in: CGSize(width: node.width, height: node.height))
                if abs(canvasPoint.x - (node.x + local.x)) <= r && abs(canvasPoint.y - (node.y + local.y)) <= r {
                    return (id, handle)
                }
            }
        }
        return nil
    }

    public func clearSelection() {
        selectedNodeIDs.removeAll()
        selectedLinkIDs.removeAll()
        editingNodeID = nil
        editingLinkID = nil
    }

    public func selectNodesInRect(_ rect: CGRect, exclusive: Bool = true) {
        if exclusive {
            selectedNodeIDs.removeAll()
            selectedLinkIDs.removeAll()
            editingNodeID = nil
            editingLinkID = nil
        }
        for (id, node) in document.nodes {
            if isNodeHidden(id) { continue }
            // Strict Enclosure Invariant: only nodes fully contained within selection frame are selected
            if rect.contains(node.effectiveRect) {
                selectedNodeIDs.insert(id)
            }
        }
        for (id, link) in document.links {
            let srcID = visibleAncestor(for: link.sourceNodeID)
            let tgtID = visibleAncestor(for: link.targetNodeID)
            guard displayedGeometry(of: link) != nil else { continue }
            if let src = document.nodes[srcID],
               let tgt = document.nodes[tgtID] {
                // Link is selected only if both connected endpoint nodes are fully contained within selection frame
                if rect.contains(src.effectiveRect) && rect.contains(tgt.effectiveRect) {
                    selectedLinkIDs.insert(id)
                }
            }
        }
    }

    /// Selected nodes with no selected ancestor. Moving or regrouping anything else as well
    /// would act on a subtree twice, because a node carries its whole hierarchy with it.
    private var selectionRoots: Set<UUID> {
        selectedNodeIDs.filter { id in
            guard document.nodes[id] != nil else { return false }
            var current = document.nodes[id]?.parentID
            var visited = Set<UUID>()
            while let parentID = current, visited.insert(parentID).inserted {
                if selectedNodeIDs.contains(parentID) { return false }
                current = document.nodes[parentID]?.parentID
            }
            return true
        }
    }

    // Cache initial node positions for 1:1 jitter-free mouse tracking
    public func getSelectedNodePositions() -> [UUID: CGPoint] {
        var positions: [UUID: CGPoint] = [:]
        for id in selectedNodeIDs {
            if let node = document.nodes[id] {
                positions[id] = CGPoint(x: node.x, y: node.y)
            }
        }
        return positions
    }

    public func containmentDepth(of nodeID: UUID) -> Int {
        var depth = 0
        var current = document.nodes[nodeID]?.parentID
        var visited = Set<UUID>()
        while let parentID = current, let parent = document.nodes[parentID], !visited.contains(parentID) {
            visited.insert(parentID)
            depth += 1
            current = parent.parentID
        }
        return depth
    }

    /// Finds the optimal drop target container for a dragged node rect and/or mouse cursor location.
    /// Mouse cursor containment has strict priority over bounding box overlap.
    /// Deepest/innermost containers in the tree hierarchy have strict priority, enabling infinite recursive nesting.
    /// Universal Nesting: ordinary nodes and text notes can also be drop targets (Tufts VUE).
    public func findDropTargetContainer(
        at mousePoint: CGPoint? = nil,
        for nodeRect: CGRect,
        excluding: Set<UUID> = [],
        margin: CGFloat = 8.0
    ) -> UUID? {
        let center = CGPoint(x: nodeRect.midX, y: nodeRect.midY)
        let nodeArea = max(1.0, nodeRect.width * nodeRect.height)

        var bestID: UUID? = nil
        var bestTier = -1 // 2 = mouse inside candidate, 1 = rect center inside, 0 = 20% area overlap
        var bestDepth = -1
        var bestScore = 0
        var bestArea: CGFloat = .greatestFiniteMagnitude

        for (_, candidate) in document.nodes {
            if excluding.contains(candidate.id) { continue }
            if isNodeHidden(candidate.id) { continue }
            if candidate.isCollapsed { continue }

            let cRect = candidate.effectiveRect
            let expandedCRect = cRect.insetBy(dx: -margin, dy: -margin)

            var tier = -1
            var score = 0

            if let pt = mousePoint {
                if expandedCRect.contains(pt) {
                    tier = 2
                    score = cRect.contains(pt) ? 110 : 100
                }
            } else {
                // If mousePoint is absent (e.g. programmatic tests / keyboard nudge), use geometric bounds
                if cRect.contains(center) {
                    tier = 1
                    score = 50
                } else {
                    let inter = cRect.intersection(nodeRect)
                    if !inter.isNull && inter.width > 0 && inter.height > 0 {
                        let interArea = inter.width * inter.height
                        if interArea >= (nodeArea * 0.20) {
                            tier = 0
                            score = 10
                        }
                    }
                }
            }

            guard tier >= 0 else { continue }

            let depth = containmentDepth(of: candidate.id)
            let area = cRect.width * cRect.height

            if tier > bestTier {
                // Higher tier strictly wins (mouse cursor containment always beats loose bounding box overlap)
                bestID = candidate.id
                bestTier = tier
                bestDepth = depth
                bestScore = score
                bestArea = area
            } else if tier == bestTier {
                if depth > bestDepth {
                    // Deeper container strictly beats shallower container (innermost wins: text note inside container beats container!)
                    bestID = candidate.id
                    bestDepth = depth
                    bestScore = score
                    bestArea = area
                } else if depth == bestDepth {
                    if score > bestScore {
                        bestID = candidate.id
                        bestScore = score
                        bestArea = area
                    } else if score == bestScore {
                        // Smaller bounding area (more specific node) wins
                        if area < bestArea {
                            bestID = candidate.id
                            bestArea = area
                        }
                    }
                }
            }
        }

        return bestID
    }

    public func setNodePositions(
        initialPositions: [UUID: CGPoint],
        delta: CGPoint,
        mouseCanvasPoint: CGPoint? = nil
    ) {
        guard !selectedNodeIDs.isEmpty else { return }
        if dragStartOrigins.isEmpty {
            dragStartOrigins = initialPositions
        }

        for rootID in selectionRoots {
            guard let initial = initialPositions[rootID],
                  let current = document.nodes[rootID] else { continue }
            let targetX = initial.x + delta.x
            let targetY = initial.y + delta.y
            let stepDelta = CGPoint(x: targetX - current.x, y: targetY - current.y)
            ContainmentEngine.translateHierarchy(rootID: rootID, delta: stepDelta, in: &document)
        }

        lastDragMousePoint = mouseCanvasPoint
        updateDropTarget(dragDropTarget(mouse: mouseCanvasPoint))
    }

    /// The box the current drag would drop into, or nil for "stay where it is / top level".
    /// - A dragged node's own parent is never offered: dropping there is not a move, and offering it
    ///   re-docked nodes into the box they were being dragged out of (Phase 26).
    /// - While the drag point is still inside that parent, nothing containing the parent (grandparent and
    ///   up) is offered either: the node is only being repositioned inside its box. Without this, the
    ///   innermost-wins rule picked the grandparent and moved the node one level up (Phase 38, B2).
    /// The drag point is the mouse when known, else the primary node's center (keyboard nudges).
    private func dragDropTarget(mouse: CGPoint?) -> UUID? {
        guard let primaryID = primaryDraggedNodeID ?? selectedNodeIDs.first,
              let primaryNode = document.nodes[primaryID] else { return nil }
        let dragPoint = mouse ?? primaryNode.center
        var excluded = selectedNodeIDs.union(ContainmentEngine.allDescendantIDs(of: primaryID, in: document))
        for id in selectedNodeIDs {
            guard let parentID = document.nodes[id]?.parentID, let parent = document.nodes[parentID] else { continue }
            excluded.insert(parentID)
            if parent.effectiveRect.contains(dragPoint) {
                var ancestor = parent.parentID
                var visited = Set<UUID>()
                while let a = ancestor, visited.insert(a).inserted {
                    excluded.insert(a)
                    ancestor = document.nodes[a]?.parentID
                }
            }
        }
        return findDropTargetContainer(at: mouse, for: primaryNode.effectiveRect, excluding: excluded)
    }

    /// Accepts a drop target only when the dragged subtrees fit under it within the nesting depth limit.
    private func updateDropTarget(_ hitID: UUID?) {
        var accepted = hitID
        var blocked: UUID? = nil
        if let hitID, !ContainmentEngine.canNest(Array(selectionRoots), into: hitID, in: document) {
            accepted = nil
            blocked = hitID
        }
        if hoveredContainerID != accepted { hoveredContainerID = accepted }
        if blockedDropContainerID != blocked {
            blockedDropContainerID = blocked
            if blocked != nil {
                isShowingNestingLimitHint = true
                setHoverHint(
                    title: "Nesting limit reached",
                    detail: "Up to \(FontLevel.maxNestingDepth) levels can sit inside a top-level box. Drop elsewhere, or move fewer levels.",
                    delay: 0
                )
            } else if isShowingNestingLimitHint {
                isShowingNestingLimitHint = false
                clearHoverHint()
            }
        }
    }

    public func moveSelectedNodes(delta: CGPoint) {
        guard !selectedNodeIDs.isEmpty else { return }

        for rootID in selectionRoots {
            ContainmentEngine.translateHierarchy(rootID: rootID, delta: delta, in: &document)
        }

        lastDragMousePoint = nil
        updateDropTarget(dragDropTarget(mouse: nil))
    }

    public enum TextBlockFormatType {
        case title      // Heading 1 (# ): 14pt, bold
        case heading    // Heading 2 (## ): 12pt, semibold
        case body       // Body: 11pt, regular
        case bulletList // • 
        case numberList // 1. 
    }

    /// Calculates the required vertical height to accommodate auto-wrapped multiline text
    /// at the node's current fixed width without expanding width horizontally.
    public func calculateWrappedTextHeight(for node: NodeModel, label: String) -> CGFloat {
        guard !label.isEmpty else {
            return node.isTextNote ? 50.0 : 44.0
        }

        let isTextNote = (node.isTextNote && node.shape == .rectangle)
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]

        if isTextNote {
            return GeometryMath.textNoteContentHeight(for: label, fontSize: node.fontSize, width: node.width)
        } else {
            // Concept Node (bold, centered text, shape-aware padding)
            let cleanConceptText = label.components(separatedBy: "\n")
                .map { $0.strippedFormattingPrefix }
                .joined(separator: "\n")

            let hPad: CGFloat = (node.shape == .capsule || node.shape == .ellipse) ? 14.0 : (node.shape == .diamond ? node.width * 0.16 : 8.0)
            let availableWidth = max(30.0, node.width - hPad * 2.0)

            let pStyle = NSMutableParagraphStyle()
            pStyle.alignment = .center
            pStyle.lineBreakMode = .byWordWrapping

            let font = NSFont.systemFont(ofSize: CGFloat(node.fontSize), weight: .bold)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .paragraphStyle: pStyle
            ]
            let attrStr = NSAttributedString(string: cleanConceptText, attributes: attrs)
            let rect = attrStr.boundingRect(
                with: CGSize(width: availableWidth, height: .greatestFiniteMagnitude),
                options: options
            )

            var neededHeight = ceil(rect.height) + 14.0
            if !node.notes.isEmpty {
                let notesFont = NSFont.systemFont(ofSize: 10, weight: .regular)
                let notesAttrs: [NSAttributedString.Key: Any] = [
                    .font: notesFont,
                    .paragraphStyle: pStyle
                ]
                let notesStr = NSAttributedString(string: node.notes, attributes: notesAttrs)
                let notesRect = notesStr.boundingRect(
                    with: CGSize(width: availableWidth, height: .greatestFiniteMagnitude),
                    options: options
                )
                neededHeight += ceil(notesRect.height) + 4.0
            }
            return max(44.0, ceil(neededHeight))
        }
    }

    public func updateNodeLabelLive(id: UUID, newLabel: String) {
        guard var node = document.nodes[id] else { return }
        node.label = newLabel

        // Keep width strictly intact when typing! Expand height ("length") automatically as text auto-wraps.
        if !node.isContainer {
            let neededHeight = calculateWrappedTextHeight(for: node, label: newLabel)
            if neededHeight > node.height {
                node.height = neededHeight
                if let pID = node.parentID {
                    ContainmentEngine.refitContainerBounds(containerID: pID, in: &document)
                }
            }
        } else if node.isTextNote && node.shape == .rectangle {
            document.nodes[id] = node
            let minBounds = ContainmentEngine.minimumContentBounds(for: id, in: document)
            if node.height < minBounds.minHeight {
                node.height = minBounds.minHeight
            }
            for childID in node.childIDs {
                ContainmentEngine.ensureDomainEnclosure(childID: childID, in: &document)
            }
        }
        document.nodes[id] = node
    }

    public func applyTextFormat(id: UUID, format: TextBlockFormatType, targetLineIndex: Int? = nil) {
        // Markdown formatting is strictly reserved for text notes (textblocks)
        guard var node = document.nodes[id], node.isTextNote && node.shape == .rectangle else { return }
        snapshot()
        var lines = node.label.components(separatedBy: "\n")
        guard !lines.isEmpty else { return }

        let targetIdx = min(max(0, targetLineIndex ?? 0), lines.count - 1)
        let raw = lines[targetIdx].strippedFormattingPrefix

        switch format {
        case .title:
            lines[targetIdx] = "# " + raw
        case .heading:
            lines[targetIdx] = "## " + raw
        case .body:
            if targetLineIndex != nil {
                lines[targetIdx] = raw
            } else {
                lines = lines.map { $0.strippedFormattingPrefix }
            }
        case .bulletList:
            if targetLineIndex != nil {
                lines[targetIdx] = lines[targetIdx].hasPrefix("• ") ? raw : "• " + raw
            } else {
                lines = lines.map { "• " + $0.strippedFormattingPrefix }
            }
        case .numberList:
            if targetLineIndex != nil {
                if lines[targetIdx].range(of: #"^\d+\.\s+"#, options: .regularExpression) != nil {
                    lines[targetIdx] = raw
                } else {
                    var nextNum = 1
                    if targetIdx > 0 {
                        let prevLine = lines[targetIdx - 1]
                        if let match = prevLine.range(of: #"^(\d+)\.\s+"#, options: .regularExpression) {
                            let numStr = prevLine[match].replacingOccurrences(of: #"\.\s+"#, with: "", options: .regularExpression)
                            nextNum = (Int(numStr) ?? 0) + 1
                        }
                    }
                    lines[targetIdx] = "\(nextNum). " + raw
                }
            } else {
                var counter = 1
                lines = lines.map {
                    let res = "\(counter). " + $0.strippedFormattingPrefix
                    counter += 1
                    return res
                }
            }
        }

        node.label = lines.joined(separator: "\n")
        document.nodes[id] = node
    }

    public func updateNodeLabel(id: UUID, newLabel: String) {
        // Only this node's edit ends here: its editor also commits on disappear, which can run
        // after the user has already opened another editor.
        defer {
            if editingNodeID == id {
                editingNodeID = nil
            }
        }
        if cancelledEditIDs.remove(id) != nil {
            return
        }
        let baseline = nodeEditBaselines.removeValue(forKey: id)
        guard var node = document.nodes[id] else { return }
        // Fallback to default name if string is empty or whitespace-only, but preserve trailing newlines for multiline editing
        let trimmed = newLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalLabel = trimmed.isEmpty ? (node.isTextNote ? "Note" : "Concept") : newLabel
        var processedLabel = finalLabel
        if !node.isTextNote || node.shape != .rectangle {
            // Concept nodes must not have markdown headings
            processedLabel = processedLabel.components(separatedBy: "\n")
                .map { $0.strippedFormattingPrefix }
                .joined(separator: "\n")
        }

        if let baseline {
            if baseline.nodes[id]?.label != processedLabel {
                pushUndoState(baseline)
            }
        } else if node.label != processedLabel {
            snapshot()
        }

        if node.label != processedLabel {
            node.label = processedLabel

            // Keep width strictly intact when typing! Expand height ("length") automatically as text auto-wraps.
            if !node.isContainer {
                let neededHeight = calculateWrappedTextHeight(for: node, label: processedLabel)
                if neededHeight > node.height {
                    node.height = neededHeight
                    if let pID = node.parentID {
                        ContainmentEngine.refitContainerBounds(containerID: pID, in: &document)
                    }
                }
            } else if node.isTextNote && node.shape == .rectangle {
                document.nodes[id] = node
                let minBounds = ContainmentEngine.minimumContentBounds(for: id, in: document)
                if node.height < minBounds.minHeight {
                    node.height = minBounds.minHeight
                }
                for childID in node.childIDs {
                    ContainmentEngine.ensureDomainEnclosure(childID: childID, in: &document)
                }
            }

            document.nodes[id] = node
            if node.isContainer && !node.childIDs.isEmpty {
                // A longer title widens the header so it does not wrap next to the badge and button
                ContainmentEngine.refitContainerBounds(containerID: id, in: &document)
            }
        }
    }

    /// Inspector typing: applied live, recorded as one undo step for the run of keystrokes.
    public func updateNodeLabelFromInspector(id: UUID, newLabel: String) {
        guard let node = document.nodes[id], node.label != newLabel else { return }
        coalescedSnapshot(key: "nodeLabel-\(id)")
        updateNodeLabelLive(id: id, newLabel: newLabel)
    }

    public func updateNodeShape(id: UUID, shape: NodeShapeType) {
        guard var node = document.nodes[id] else { return }
        snapshot()
        node.shape = shape
        node.hasOwnLook = !node.tags.isEmpty
        if shape != .rectangle {
            node.isTextNote = false
        }
        document.nodes[id] = node
    }

    public func updateNodeColor(id: UUID, fillColorHex: String) {
        guard var node = document.nodes[id] else { return }
        snapshot()
        node.fillColorHex = fillColorHex
        node.hasOwnLook = !node.tags.isEmpty
        let isLight = isLightColor(fillColorHex)
        node.textColorHex = isLight ? "#1E293B" : "#FFFFFF"
        node.strokeColorHex = isLight ? "#475569" : "#1D4ED8"
        document.nodes[id] = node
    }

    public func updateNodeFontSize(id: UUID, fontSize: CGFloat) {
        guard var node = document.nodes[id] else { return }
        if !isInteracting {
            snapshot()
        }
        let size = min(max(fontSize, FontLevel.minimumSize), 28.0)
        node.chosenFontSize = size
        let old = node.fontSize
        node.fontSize = size
        document.nodes[id] = node
        ContainmentEngine.settleGeometry(afterFontChanges: [id: (old, size)], in: &document)
    }

    /// Sets the chosen font level (1 XS ... 5 XL) for the given nodes, or the selection.
    public func setFontLevel(_ level: Int, for ids: Set<UUID>? = nil) {
        let targets = (ids ?? selectedNodeIDs).filter { document.nodes[$0] != nil }
        guard !targets.isEmpty else { return }
        let size = FontLevel.defaultSize(for: level)
        guard targets.contains(where: { document.nodes[$0]!.fontSize != size }) else { return }
        snapshot()
        setOwnFonts(Dictionary(uniqueKeysWithValues: targets.map { ($0, size) }))
    }

    /// Sets fonts on exactly these nodes; no other node's font changes.
    private func setOwnFonts(_ sizes: [UUID: CGFloat]) {
        var changes: [UUID: (old: CGFloat, new: CGFloat)] = [:]
        for (id, size) in sizes {
            guard let old = document.nodes[id]?.fontSize else { continue }
            document.nodes[id]?.chosenFontSize = size
            document.nodes[id]?.fontSize = size
            changes[id] = (old, size)
        }
        ContainmentEngine.settleGeometry(afterFontChanges: changes, in: &document)
    }

    /// Moves each selected node's chosen font one level up or down.
    public func stepFontLevel(by delta: Int) {
        let targets = selectedNodeIDs.filter { document.nodes[$0] != nil }
        guard !targets.isEmpty else { return }
        var updates: [UUID: CGFloat] = [:]
        for id in targets {
            let current = document.nodes[id]!.fontSize
            let level = min(max(FontLevel.level(for: current) + delta, FontLevel.pickable.lowerBound), FontLevel.pickable.upperBound)
            let size = FontLevel.defaultSize(for: level)
            if size != current { updates[id] = size }
        }
        guard !updates.isEmpty else { return }
        snapshot()
        setOwnFonts(updates)
    }

    /// Why a nested node shows smaller than its own choice (nil when it does not).
    public func fontLevelExplanation(for id: UUID) -> String? {
        guard let node = document.nodes[id] else { return nil }
        let chosen = ContainmentEngine.chosenFontSize(of: node)
        guard node.fontSize < chosen else { return nil }
        return "Shown at \(Int(node.fontSize)) pt because it is nested; drag it out to get its own \(Int(chosen)) pt back."
    }

    public func updateNodeRect(id: UUID, rect: CGRect) {
        guard var node = document.nodes[id] else { return }
        node.x = rect.origin.x
        node.y = rect.origin.y
        node.width = max(rect.size.width, LayoutConstants.minNodeWidth)
        node.height = max(rect.size.height, LayoutConstants.minNodeHeight)

        // A box shrinks only to its children: clamp each edge on its own, so the edge being dragged
        // stops at the contents and the opposite edges stay exactly where they were
        if node.isContainer && !node.childIDs.isEmpty && !node.isCollapsed {
            var minX: CGFloat = .greatestFiniteMagnitude
            var minY: CGFloat = .greatestFiniteMagnitude
            var maxX: CGFloat = -.greatestFiniteMagnitude
            var maxY: CGFloat = -.greatestFiniteMagnitude
            for childID in node.childIDs {
                if let child = document.nodes[childID] {
                    minX = min(minX, child.x)
                    minY = min(minY, child.y)
                    maxX = max(maxX, child.x + child.width)
                    maxY = max(maxY, child.y + child.height)
                }
            }
            if minX < maxX && minY < maxY {
                let pad = LayoutConstants.containerPadding
                let header = ContainmentEngine.effectiveHeaderHeight(for: node)
                let left = min(node.x, minX - pad)
                let top = min(node.y, minY - pad - header)
                let right = max(node.x + node.width, maxX + pad)
                let bottom = max(node.y + node.height, maxY + pad)
                node.x = left
                node.y = top
                node.width = right - left
                node.height = bottom - top
            }
        }

        document.nodes[id] = node

        // If child of container, refit parent
        if let parentID = node.parentID {
            ContainmentEngine.refitContainerBounds(containerID: parentID, in: &document)
        }
    }

    public func updateNodeDimensions(id: UUID, width: CGFloat, height: CGFloat) {
        guard var node = document.nodes[id] else { return }
        snapshot()

        var targetW = max(width, LayoutConstants.minNodeWidth)
        var targetH = max(height, LayoutConstants.minNodeHeight)

        if node.isContainer || !node.childIDs.isEmpty {
            let (minW, minH) = ContainmentEngine.minimumContentBounds(for: id, in: document)
            targetW = max(targetW, minW)
            targetH = max(targetH, minH)

            // Ensure container top-left encloses existing children
            if !node.childIDs.isEmpty {
                var minX: CGFloat = .greatestFiniteMagnitude
                var minY: CGFloat = .greatestFiniteMagnitude
                for cID in node.childIDs {
                    if let child = document.nodes[cID] {
                        minX = min(minX, child.x)
                        minY = min(minY, child.y)
                    }
                }
                let actualHeaderH = ContainmentEngine.effectiveHeaderHeight(for: node)
                let pad = LayoutConstants.containerPadding
                if node.x > minX - pad {
                    node.x = minX - pad
                }
                if node.y > minY - pad - actualHeaderH {
                    node.y = minY - pad - actualHeaderH
                }
            }
        }

        node.width = targetW
        node.height = targetH
        document.nodes[id] = node

        // If child of container, refit parent
        if let parentID = node.parentID {
            ContainmentEngine.refitContainerBounds(containerID: parentID, in: &document)
        }
    }

    /// Auto-fits all currently selected nodes to their content (or specified nodes).
    /// For concepts/notes: auto-sizes width and height to match text lines with neat padding.
    /// For containers: tight-fits bounding box to enclose children and header.
    /// Preserves hierarchical integrity and runs in 1 single undo transaction.
    public func autoFitSelectedNodes(nodeIDs: Set<UUID>? = nil, recordUndo: Bool = true) {
        let targetIDs = nodeIDs ?? selectedNodeIDs
        guard !targetIDs.isEmpty else { return }
        if recordUndo {
            snapshot()
        }

        // Sort selected nodes depth-first (children first, containers last)
        let sortedIDs = targetIDs.sorted { containmentDepth(of: $0) > containmentDepth(of: $1) }

        var modifiedParentIDs = Set<UUID>()

        for nodeID in sortedIDs {
            guard var node = document.nodes[nodeID] else { continue }
            if node.isContainer {
                ContainmentEngine.tightFitContainerBounds(containerID: nodeID, in: &document)
            } else if node.isTextNote && node.shape == .rectangle {
                // Text note blocks: keep column width (do NOT expand horizontally), auto-fit vertical length to wrapped content
                let neededH = calculateWrappedTextHeight(for: node, label: node.label)
                node.height = max(50.0, neededH)
                document.nodes[nodeID] = node

                if let pID = node.parentID {
                    modifiedParentIDs.insert(pID)
                }
            } else {
                // Concept nodes: snug fit around text without adding excessive horizontal space
                let cleanLines = node.label.components(separatedBy: "\n").map { $0.strippedFormattingPrefix }
                let font = NSFont.systemFont(ofSize: CGFloat(node.fontSize), weight: .bold)
                var maxLineWidth: CGFloat = 0.0
                for line in cleanLines {
                    let str = NSAttributedString(string: line, attributes: [.font: font])
                    maxLineWidth = max(maxLineWidth, ceil(str.size().width))
                }
                let fitWidth = max(LayoutConstants.minNodeWidth, maxLineWidth + 16.0)
                node.width = fitWidth
                let fitHeight = max(44.0, CGFloat(cleanLines.count) * (node.fontSize * 1.35) + 16.0)
                node.height = fitHeight
                document.nodes[nodeID] = node

                if let pID = node.parentID {
                    modifiedParentIDs.insert(pID)
                }
            }
        }

        // For any modified child whose parent was not already tight-fitted, refit parent bounds
        for parentID in modifiedParentIDs {
            ContainmentEngine.refitContainerBounds(containerID: parentID, in: &document)
        }
    }

    public func autoFitNodeToLabel(id: UUID) {
        autoFitSelectedNodes(nodeIDs: [id])
    }

    /// Automatically organizes all selected containers without moving uncontained canvas concepts.
    /// For containers: organizes internal children into a balanced multi-column grid and tight-fits bounds.
    /// Standalone uncontained nodes remain strictly in place.
    /// Runs in 1 single undo transaction.
    public func autoLayoutSelected(nodeIDs: Set<UUID>? = nil) {
        let targetIDs = nodeIDs ?? selectedNodeIDs
        guard !targetIDs.isEmpty else { return }

        var containersToLayout = Set<UUID>()

        for nodeID in targetIDs {
            guard let node = document.nodes[nodeID] else { continue }
            if node.isContainer {
                containersToLayout.insert(nodeID)
            } else if let parentID = node.parentID, document.nodes[parentID]?.isContainer == true {
                containersToLayout.insert(parentID)
            }
        }

        guard !containersToLayout.isEmpty else { return }
        snapshot()

        // Boxes whose contents are linked are drawn in link order; the grid below is for unlinked contents
        let linked = containersToLayout.filter { LayoutEngine.hasLinks(inside: $0, in: document) }
        for id in linked.sorted(by: { containmentDepth(of: $0) > containmentDepth(of: $1) }) {
            LayoutEngine.layoutContainer(id, in: &document)
        }
        containersToLayout.subtract(linked)
        guard !containersToLayout.isEmpty else { return }

        // Multiple iterations to reach physical layout convergence across nested hierarchies (bounded at 5 to prevent infinite loops)
        let maxIterations = 5
        let epsilon: CGFloat = 0.5

        for _ in 0..<maxIterations {
            var previousGeometry: [UUID: CGRect] = [:]
            for (id, node) in document.nodes {
                previousGeometry[id] = CGRect(x: node.x, y: node.y, width: node.width, height: node.height)
            }

            // 1. Layout all identified containers (deepest first so nested containers settle before outer ones)
            let sortedContainers = containersToLayout.sorted { containmentDepth(of: $0) > containmentDepth(of: $1) }
            for contID in sortedContainers {
                ContainmentEngine.autoLayoutContainerChildren(containerID: contID, in: &document)
            }

            // Check convergence across all nodes
            var hasChanged = false
            for (id, node) in document.nodes {
                if let prev = previousGeometry[id] {
                    if abs(prev.origin.x - node.x) > epsilon ||
                       abs(prev.origin.y - node.y) > epsilon ||
                       abs(prev.size.width - node.width) > epsilon ||
                       abs(prev.size.height - node.height) > epsilon {
                        hasChanged = true
                        break
                    }
                }
            }

            if !hasChanged {
                break // Converged cleanly to physical equilibrium
            }
        }
    }

    public func autoLayoutContainer(id: UUID) {
        autoLayoutSelected(nodeIDs: [id])
    }

    /// Lays out the whole map again, following its links and boxes. One undo step.
    public func autoLayoutMap() {
        guard !document.nodes.isEmpty else { return }
        snapshot()
        LayoutEngine.layoutMap(in: &document)
    }

    // MARK: - Map as Text (for AIs, notes and Mermaid)

    /// Draws text (LiteVUE text or a Mermaid flowchart) below what is already on the canvas, as one undo step,
    /// and selects it. Returns what the reader reported, or nil when the text holds no units.
    @discardableResult
    public func insertMap(fromText text: String) -> [String]? {
        let graph = MapLanguage.read(text)
        guard !graph.units.isEmpty else { return nil }
        var (map, report) = MapLanguage.document(from: graph)
        LayoutEngine.makeOverview(in: &map)
        snapshot()
        let old = document.nodes.values.filter { $0.parentID == nil }.map(\.effectiveRect)
        let new = map.nodes.values.filter { $0.parentID == nil }.map(\.effectiveRect)
        let left = new.map(\.minX).min() ?? 0, top = new.map(\.minY).min() ?? 0
        let delta = old.isEmpty ? CGPoint(x: 100 - left, y: 100 - top)
            : CGPoint(x: old.map(\.minX).min()! - left, y: old.map(\.maxY).max()! + 60 - top)
        var updated = document
        if old.isEmpty, !graph.title.isEmpty { updated.title = graph.title }
        for id in map.nodeOrder {
            guard var node = map.nodes[id] else { continue }
            node.x += delta.x
            node.y += delta.y
            updated.nodes[id] = node
            updated.nodeOrder.append(id)
        }
        for id in map.linkOrder { updated.links[id] = map.links[id]; updated.linkOrder.append(id) }
        document = updated
        selectedNodeIDs = Set(map.nodeOrder.filter { !isNodeHidden($0) })
        selectedLinkIDs.removeAll()
        return report
    }

    /// The whole map as LiteVUE text, ready to paste into a chat with an AI. The rules follow as comments, so an AI
    /// that has never heard of LiteVUE can answer in a form that can be brought back.
    public var mapText: String {
        let map = document.nodes.isEmpty ? "" : MapLanguage.text(of: document) + "\n"
        return map + (["This is \(document.nodes.isEmpty ? "how to write " : "")a LiteVUE map. How to answer:",
                       "Say in a sentence what you understood. Then give map text in one code block, without comments.",
                       "To change this map, write only the lines that are new or different, with the names exactly as above.",
                       "To rename a unit: New name #Old name", ""] + MapLanguage.ruleCard.components(separatedBy: "\n")).map { ("// " + $0).trimmingCharacters(in: .whitespaces) }.joined(separator: "\n") + "\n"
    }

    /// Brings changed text back into this map as one undo step and marks what changed (see `MapUpdate`).
    /// Nothing is applied when the text is about another map.
    @discardableResult
    public func updateMap(with text: String, removeMissing: Bool = false) -> MapUpdate {
        let update = MapUpdate(document, with: text, removeMissing: removeMissing)
        guard !update.isUnrelated, update.document != document else { return update }
        show(update.document)
        return update
    }

    /// Takes over a version of this map that another program wrote. Undo brings the version before back.
    public func takeOver(_ newer: DocumentModel) {
        show(newer)
        markDocumentSaved()
        if review == nil { tell("Updated from the file. Only positions or looks changed.") }
    }

    private func show(_ map: DocumentModel) {
        let before = document
        cancelEditing()
        snapshot()
        document = map
        clearSelection()
        showChanges(since: before)
    }

    // MARK: - What Changed

    /// Marks what is new or different since `before`. False when nothing worth reading is.
    @discardableResult
    public func showChanges(since before: DocumentModel) -> Bool {
        let changes = MapChanges(from: before, to: document)
        reviewStop = nil
        review = changes.list.isEmpty ? nil : changes
        reviewBefore = before
        isReviewing = review != nil
        return isReviewing
    }

    /// Shows the last changes again, and the person's own marks. False when there is neither.
    @discardableResult
    public func startReview() -> Bool {
        if let before = reviewBefore { showChanges(since: before) }
        isReviewing = !reviewStops.isEmpty
        return isReviewing
    }

    /// Closes the bar. Marks for changes go away with it; the person's own stay in the map.
    public func endReview() {
        review = nil
        reviewStop = nil
        isReviewing = false
    }

    /// Everything to step through: what changed, then what the person marked.
    public var reviewStops: [MapChanges.Change] { (review?.list ?? []) + cachedMarks }

    /// Marks the selection as worth a look, or removes the marks when everything selected has one.
    public func toggleMark() {
        let nodes = selectedNodeIDs.filter { document.nodes[$0] != nil }, links = selectedLinkIDs.filter { document.links[$0] != nil }
        guard !nodes.isEmpty || !links.isEmpty else { return tell("Select what you want to mark first.") }
        let unmark = nodes.allSatisfy { document.nodes[$0]?.mark != nil } && links.allSatisfy { document.links[$0]?.mark != nil }
        snapshot()
        var map = document
        for id in nodes where unmark || map.nodes[id]?.mark == nil { map.nodes[id]?.mark = unmark ? nil : "" }
        for id in links where unmark || map.links[id]?.mark == nil { map.links[id]?.mark = unmark ? nil : "" }
        document = map
    }

    /// Sets the words of one mark while they are typed (one undo step), or removes it with nil.
    public func setMark(id: UUID, to words: String?) {
        let old = document.nodes[id].map(\.mark) ?? document.links[id].map(\.mark) ?? nil
        guard old != words else { return }
        if old == nil || words == nil { snapshot() } else { coalescedSnapshot(key: "mark-\(id)") }
        if document.nodes[id] != nil { document.nodes[id]?.mark = words } else { document.links[id]?.mark = words }
    }

    /// Goes to the next or previous stop and brings it to the middle of the window.
    public func stepReview(by step: Int) {
        let count = reviewStops.count
        guard count > 0 else { return }
        let stop = reviewStop.map { ($0 + step + count) % count } ?? (step > 0 ? 0 : count - 1)
        reviewStop = stop
        guard let rect = reviewMarks.first(where: { $0.stops.contains(stop) })?.rect else { return }
        zoomScale = min(1.5, max(0.8, zoomScale)) // near enough to read
        panOffset = CGPoint(x: viewportSize.width / 2 - rect.midX * zoomScale, y: viewportSize.height / 2 - rect.midY * zoomScale)
    }

    /// One mark on the canvas. A closed box, or a merged line, stands in for the changes it hides.
    public struct ReviewMark: Identifiable {
        public let id: UUID
        public let isLink: Bool
        public let rect: CGRect
        public let title: String
        public let stops: [Int]
    }

    public var reviewMarks: [ReviewMark] {
        let list = reviewStops
        guard !list.isEmpty else { return [] }
        var units: [UUID: [Int]] = [:], lines: [UUID: [Int]] = [:], own: Set<UUID> = []
        for (stop, change) in list.enumerated() {
            guard let id = change.id else { continue }
            if document.nodes[id] != nil {
                let shown = ContainmentEngine.visibleAncestor(for: id, in: document)
                units[shown, default: []].append(stop)
                if shown == id { own.insert(id) }
            } else if let line = cachedVisibleLinks.first(where: { $0.ids.contains(id) }) {
                lines[line.id, default: []].append(stop)
                if !line.isMerged { own.insert(line.id) }
            } else if let link = document.links[id] { // both ends in the same closed box
                units[ContainmentEngine.visibleAncestor(for: link.sourceNodeID, in: document), default: []].append(stop)
            }
        }
        func title(_ id: UUID, _ stops: [Int]) -> String {
            let mine = own.contains(id) ? stops.filter { list[$0].id == id } : [], hidden = stops.count - mine.count
            let words = mine.map { stop -> String in
                switch list[stop].kind {
                case .new: return "New"
                case .marked:
                    let said = (document.nodes[id]?.mark ?? document.links[id]?.mark ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    return said.isEmpty ? "Marked" : said.count > 32 ? said.prefix(30) + "…" : said
                default: return "Changed"
                }
            }
            return (words + (hidden > 0 ? ["\(hidden) inside"] : [])).joined(separator: ", ")
        }
        return document.nodeOrder.compactMap { id in
            guard let stops = units[id], let node = document.nodes[id] else { return nil }
            return ReviewMark(id: id, isLink: false, rect: node.effectiveRect, title: title(id, stops), stops: stops)
        } + cachedVisibleLinks.compactMap { line in
            guard let stops = lines[line.id], let geometry = displayedGeometry(of: line.link) else { return nil }
            return ReviewMark(id: line.id, isLink: true, rect: CGRect(x: geometry.labelPoint.x, y: geometry.labelPoint.y, width: 0, height: 0), title: title(line.id, stops), stops: stops)
        }
    }

    /// Shows a short message for a few seconds.
    public func tell(_ message: String) {
        if notice != message { notice = message }
        noticeTimer?.invalidate()
        noticeTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.notice = nil }
        }
    }

    /// Says what a unit is: one tag of `group` ("kind" or "status"), or nil for none. Its look follows from `LookTable`.
    public func setTag(id: UUID, group: String, to tag: String?) {
        guard var node = document.nodes[id] else { return }
        let table = LookTable.current
        let tags = table.normalized(node.tags.filter { table.group(of: $0) != group } + (tag.map { [$0] } ?? []))
        guard tags != node.tags else { return }
        snapshot()
        node.tags = tags
        table.restyle(&node)
        if !node.isContainer && !node.isTextNote { // a diamond needs more room than a box for the same words
            let size = LayoutEngine.fittingSize(for: node), center = node.center
            if size.width > node.width || size.height > node.height {
                node.width = max(node.width, size.width)
                node.height = max(node.height, size.height)
                node.x = center.x - node.width / 2
                node.y = center.y - node.height / 2
            }
        }
        document.nodes[id] = node
        if let parent = node.parentID { ContainmentEngine.refitContainerBounds(containerID: parent, in: &document) }
    }

    public func cancelEditing() {
        isCancellingEdit = true
        if let id = editingNodeID {
            cancelledEditIDs.insert(id)
            // Keystrokes reached the model live, so Esc has to put the pre-edit state back
            if let baseline = nodeEditBaselines.removeValue(forKey: id), baseline != document {
                document = baseline
            }
        }
        if let id = editingLinkID {
            cancelledEditIDs.insert(id)
        }
        editingNodeID = nil
        editingLinkID = nil
    }

    public func commitEditing() {
        isCancellingEdit = false
        editingNodeID = nil
        editingLinkID = nil
    }

    public func endNodeMove() {
        let movedIDs = selectedNodeIDs.union(selectionRoots)
        var parentsBefore: [UUID: UUID?] = [:]
        var fontsBefore: [UUID: CGFloat] = [:]
        for id in movedIDs {
            guard let node = document.nodes[id] else { continue }
            parentsBefore[id] = node.parentID
            fontsBefore[id] = node.fontSize
        }
        // Where the user let go: the mouse for mouse drags, else each node's own center
        let releasePoint = lastDragMousePoint
        defer {
            dragStartOrigins = [:]
            lastDragMousePoint = nil
            if blockedDropContainerID != nil { blockedDropContainerID = nil }
            if isShowingNestingLimitHint {
                isShowingNestingLimitHint = false
                clearHoverHint()
            }
        }

        if blockedDropContainerID != nil {
            // Refused drop: put the dragged nodes back where the drag started.
            for rootID in selectionRoots {
                guard let start = dragStartOrigins[rootID], let node = document.nodes[rootID] else { continue }
                ContainmentEngine.translateHierarchy(
                    rootID: rootID,
                    delta: CGPoint(x: start.x - node.x, y: start.y - node.y),
                    in: &document
                )
            }
            hoveredContainerID = nil
            isDraggingNodes = false
            primaryDraggedNodeID = nil
            if !isInteracting {
                snapshot()
            }
            return
        }

        if let targetContainerID = hoveredContainerID {
            var oldParentIDs = Set<UUID>()
            for nodeID in selectionRoots {
                if let oldParentID = document.nodes[nodeID]?.parentID, oldParentID != targetContainerID {
                    oldParentIDs.insert(oldParentID)
                }
                if nodeID != targetContainerID {
                    ContainmentEngine.dockNode(childID: nodeID, into: targetContainerID, in: &document)
                }
            }
            for oldParentID in oldParentIDs {
                ContainmentEngine.refitContainerBounds(containerID: oldParentID, in: &document)
            }
            hoveredContainerID = nil
        } else {
            // Check which selected nodes moved outside their parent containers
            var nodesToUndock: [UUID] = []
            var affectedParentIDs = Set<UUID>()

            for nodeID in selectedNodeIDs {
                guard let node = document.nodes[nodeID], let parentID = node.parentID else { continue }
                if let parent = document.nodes[parentID] {
                    // Same rule as drop targeting: the mouse decides; a node whose edge overhangs
                    // its box while the mouse is still inside stays in the box (the box grows)
                    if !parent.effectiveRect.contains(releasePoint ?? node.center) {
                        nodesToUndock.append(nodeID)
                        affectedParentIDs.insert(parentID)
                    }
                }
            }

            // 1. Undock all nodes that crossed outside their parent container
            for nodeID in nodesToUndock {
                guard let node = document.nodes[nodeID], let parentID = node.parentID else { continue }
                if let parent = document.nodes[parentID] {
                    ContainmentEngine.undockNode(childID: nodeID, in: &document)
                    if let grandParentID = parent.parentID,
                       let grandParent = document.nodes[grandParentID],
                       grandParent.effectiveRect.contains(releasePoint ?? node.center) {
                        ContainmentEngine.dockNode(childID: nodeID, into: grandParentID, in: &document)
                    }
                }
            }

            // 2. For selected nodes that remained inside their parent container, ensure domain enclosure
            for nodeID in selectedNodeIDs {
                guard !nodesToUndock.contains(nodeID) else { continue }
                guard let node = document.nodes[nodeID], let parentID = node.parentID else { continue }
                ContainmentEngine.ensureDomainEnclosure(childID: nodeID, in: &document)
                affectedParentIDs.insert(parentID)
            }

            // 3. Refit container bounds ONLY ONCE per affected parent AFTER all undocking is complete
            for parentID in affectedParentIDs {
                ContainmentEngine.refitContainerBounds(containerID: parentID, in: &document)
            }
        }
        scaleBoxesAfterNesting(movedIDs: movedIDs, parentsBefore: parentsBefore, fontsBefore: fontsBefore)
        isDraggingNodes = false
        primaryDraggedNodeID = nil
        if !isInteracting {
            snapshot()
        }
    }

    // MARK: - Link Operations (Tufts VUE Ergonomics)

    public func startConnecting(from nodeID: UUID, startPoint: CGPoint) {
        connectingSourceID = nodeID
        connectingLeftSource = false
        connectingCurrentPoint = startPoint
        hoveredTargetNodeID = nil
    }

    public func updateConnecting(to point: CGPoint) {
        connectingCurrentPoint = point
        if let source = connectingSourceID.flatMap({ document.nodes[$0] }), !source.effectiveRect.insetBy(dx: -8, dy: -8).contains(point) {
            connectingLeftSource = true
        }
        hoveredTargetNodeID = connectionTarget(at: point)
    }

    /// The unit a link being drawn would end at. The unit it comes from counts once the pointer has left it, so a link
    /// to itself is drawn by going out and back.
    public func connectionTarget(at point: CGPoint) -> UUID? {
        guard let sourceID = connectingSourceID else { return nil }
        return topmostNode(at: point, excluding: connectingLeftSource ? [] : [sourceID])
    }

    public func finishConnecting(to targetNodeID: UUID) {
        guard let sourceID = connectingSourceID, sourceID != targetNodeID || connectingLeftSource,
              document.nodes[sourceID] != nil, document.nodes[targetNodeID] != nil else {
            cancelConnecting()
            return
        }
        snapshot()

        let link = LinkModel(
            label: "",
            sourceNodeID: sourceID,
            targetNodeID: targetNodeID,
            curvatureOffset: 0.0,
            arrowState: .target
        )
        document.links[link.id] = link
        if !document.linkOrder.contains(link.id) {
            document.linkOrder.append(link.id)
        }

        // Auto-rebalance all links in this pair's edge bundle into distinct non-overlapping lanes
        GeometryMath.rebalanceLinkBundle(nodeAID: sourceID, nodeBID: targetNodeID, in: &document)
        settleLinks(Set(document.links.values.filter { Set([$0.sourceNodeID, $0.targetNodeID]) == [sourceID, targetNodeID] }.map(\.id)))

        selectLink(link.id, exclusive: true)
        editingLinkID = link.id
        cancelConnecting()
    }

    public func finishConnectingToNewNode(at canvasPoint: CGPoint) {
        guard let sourceID = connectingSourceID else {
            cancelConnecting()
            return
        }
        snapshot()
        let newNodeID = addNode(at: canvasPoint, label: "Concept", recordUndo: false)
        let link = LinkModel(
            label: "",
            sourceNodeID: sourceID,
            targetNodeID: newNodeID,
            curvatureOffset: 0.0,
            arrowState: .target
        )
        document.links[link.id] = link
        if !document.linkOrder.contains(link.id) {
            document.linkOrder.append(link.id)
        }
        selectNode(newNodeID, exclusive: true)
        editingNodeID = newNodeID
        cancelConnecting()
    }

    public func updateLinkLabel(id: UUID, newLabel: String) {
        // Only this link's edit ends here: its editor also commits on disappear, which can run
        // after the user has already opened another editor.
        defer {
            if editingLinkID == id {
                editingLinkID = nil
            }
        }
        if cancelledEditIDs.remove(id) != nil {
            return
        }
        guard var link = document.links[id] else { return }
        let trimmed = newLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        if link.label != trimmed {
            snapshot()
            link.label = trimmed
            document.links[id] = link
            settleLinks([id])
        }
    }

    /// Inspector typing: keeps spaces as typed (trimming here would eat the space between words)
    /// and records one undo step for the run of keystrokes.
    public func updateLinkLabelFromInspector(id: UUID, newLabel: String) {
        guard var link = document.links[id], link.label != newLabel else { return }
        coalescedSnapshot(key: "linkLabel-\(id)")
        link.label = newLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : newLabel
        document.links[id] = link
    }

    /// Sets curvature with no undo step of its own: for use inside begin/commitInteraction.
    /// A straightened link returns to automatic lane routing; any other value is a hand-shaped curve.
    public func updateLinkCurvature(id: UUID, offset: CGFloat) {
        guard var link = document.links[id] else { return }
        link.curvatureOffset = offset
        link.controlPoint1 = nil
        link.controlPoint2 = nil
        link.isCurvatureManual = abs(offset) > 0.01 || link.way != nil
        document.links[id] = link
    }

    /// Lays the turn of a loop at this point: any edge except the one with the title, any distance.
    /// No undo step of its own: for use inside begin/commitInteraction.
    public func moveLinkLoop(id: UUID, turningAt point: CGPoint) {
        guard var link = document.links[id],
              let source = document.nodes[visibleAncestor(for: link.sourceNodeID)],
              let target = document.nodes[visibleAncestor(for: link.targetNodeID)],
              let loop = LinkGeometry.loop(turningAt: point, source: source, target: target) else { return }
        link.loop = loop
        document.links[id] = link
    }

    /// Puts a loop on one side, as a single undoable action; nil leaves the place to LiteVUE again.
    public func setLinkLoopSide(id: UUID, _ side: LoopSide?) {
        guard let link = document.links[id], link.loop?.side != side else { return }
        snapshot()
        document.links[id]?.loop = side.map { LinkLoop(side: $0) }
    }

    /// One-shot "Straighten", as a single undoable action.
    public func straightenLink(id: UUID) {
        guard let link = document.links[id] else { return }
        if displayedGeometry(of: link)?.isLoop == true { return setLinkLoopSide(id: id, nil) }
        guard link.curvatureOffset != 0.0 || link.way != nil || !link.usesAutomaticCurvature else { return }
        snapshot()
        document.links[id]?.way = nil
        updateLinkCurvature(id: id, offset: 0.0)
    }

    public func cycleArrowState(for linkID: UUID) {
        guard var link = document.links[linkID] else { return }
        snapshot()
        switch link.arrowState {
        case .target: link.arrowState = .both
        case .both: link.arrowState = .none
        case .none: link.arrowState = .source
        case .source: link.arrowState = .target
        }
        document.links[linkID] = link
    }

    public func updateLinkColor(id: UUID, strokeColorHex: String) {
        guard var link = document.links[id] else { return }
        snapshot()
        link.strokeColorHex = strokeColorHex
        document.links[id] = link
    }

    public func updateLinkWidth(id: UUID, strokeWidth: CGFloat) {
        guard var link = document.links[id] else { return }
        if !isInteracting {
            snapshot()
        }
        link.strokeWidth = strokeWidth
        document.links[id] = link
    }

    public func updateLinkArrowState(id: UUID, arrowState: LinkArrowState) {
        guard var link = document.links[id] else { return }
        snapshot()
        link.arrowState = arrowState
        document.links[id] = link
    }

    public func cancelConnecting() {
        connectingSourceID = nil
        connectingCurrentPoint = nil
        hoveredTargetNodeID = nil
    }

    // MARK: - Hierarchical Nesting & Containment

    /// After a drop changes where nodes are nested, scale each re-nested subtree by its font change
    /// (VUE-style: nested boxes get smaller with their text). Boxes stay freely resizable afterwards.
    private func scaleBoxesAfterNesting(movedIDs: Set<UUID>, parentsBefore: [UUID: UUID?], fontsBefore: [UUID: CGFloat]) {
        let renested = movedIDs.filter { id in
            guard let node = document.nodes[id], let before = parentsBefore[id] else { return false }
            return node.parentID != before
        }
        for id in renested {
            // An ancestor that was also re-nested scales this subtree already.
            if renested.contains(where: { $0 != id && ContainmentEngine.isAncestor(potentialAncestorID: $0, of: id, in: document) }) {
                continue
            }
            guard let before = fontsBefore[id], before > 0, let node = document.nodes[id] else { continue }
            let factor = node.fontSize / before
            guard abs(factor - 1) > 0.001 else { continue }
            ContainmentEngine.scaleHierarchy(rootID: id, factor: factor, in: &document)
            ContainmentEngine.reseatHierarchy(rootID: id, in: &document)
            if let parentID = document.nodes[id]?.parentID {
                ContainmentEngine.ensureDomainEnclosure(childID: id, in: &document)
                ContainmentEngine.refitContainerBounds(containerID: parentID, in: &document)
            }
        }
    }

    public func groupSelectedIntoContainer() {
        guard !selectedNodeIDs.isEmpty else { return }
        let heights = ContainmentEngine.subtreeHeights(in: document)
        if selectionRoots.contains(where: { 1 + (heights[$0] ?? 0) > FontLevel.maxNestingDepth }) {
            setHoverHint(
                title: "Nesting limit reached",
                detail: "Grouping would put more than \(FontLevel.maxNestingDepth) levels inside one box.",
                delay: 0
            )
            return
        }
        snapshot()

        var minX: CGFloat = .greatestFiniteMagnitude
        var minY: CGFloat = .greatestFiniteMagnitude
        var maxX: CGFloat = -.greatestFiniteMagnitude
        var maxY: CGFloat = -.greatestFiniteMagnitude

        // Descendants of a selected node stay inside it rather than being flattened into the group
        let groupedIDs = selectionRoots
        for id in groupedIDs {
            guard let n = document.nodes[id] else { continue }
            minX = min(minX, n.x)
            minY = min(minY, n.y)
            maxX = max(maxX, n.x + n.width)
            maxY = max(maxY, n.y + n.height)
        }

        let pad = LayoutConstants.containerPadding
        let header = LayoutConstants.containerHeaderHeight
        let container = NodeModel(
            label: "Container Group",
            x: minX - pad,
            y: minY - pad - header,
            width: (maxX - minX) + pad * 2.0,
            height: (maxY - minY) + pad * 2.0 + header,
            shape: .roundedRect,
            fillColorHex: LookTable.current.boxFill,
            strokeColorHex: "#475569",
            isContainer: true
        )
        document.nodes[container.id] = container
        if !document.nodeOrder.contains(container.id) {
            document.nodeOrder.append(container.id)
        }

        for id in groupedIDs {
            ContainmentEngine.dockNode(childID: id, into: container.id, in: &document)
        }

        selectNode(container.id, exclusive: true)
    }

    public func toggleContainerCollapse(id: UUID) {
        guard document.nodes[id]?.isContainer == true else { return }
        snapshot()
        ContainmentEngine.toggleCollapse(containerID: id, in: &document)

        // Keyboard actions apply to the selection, so nothing out of sight may stay in it
        selectedNodeIDs = selectedNodeIDs.filter { !isNodeHidden($0) }
        selectedLinkIDs = selectedLinkIDs.filter { id in
            document.links[id].map { displayedGeometry(of: $0) != nil } ?? false
        }
    }

    public func deleteSelected() {
        guard editingNodeID == nil && editingLinkID == nil else { return }
        guard !selectedNodeIDs.isEmpty || !selectedLinkIDs.isEmpty else { return }
        snapshot()

        var affectedPairs = Set<String>()
        for linkID in selectedLinkIDs {
            if let link = document.links[linkID] {
                let p1 = min(link.sourceNodeID.uuidString, link.targetNodeID.uuidString)
                let p2 = max(link.sourceNodeID.uuidString, link.targetNodeID.uuidString)
                affectedPairs.insert("\(p1)|\(p2)")
            }
            document.links.removeValue(forKey: linkID)
            document.linkOrder.removeAll { $0 == linkID }
        }
        for pairStr in affectedPairs {
            let parts = pairStr.split(separator: "|")
            if parts.count == 2, let u1 = UUID(uuidString: String(parts[0])), let u2 = UUID(uuidString: String(parts[1])) {
                GeometryMath.rebalanceLinkBundle(nodeAID: u1, nodeBID: u2, in: &document)
            }
        }

        // User directive: when a container is deleted, children move out unless all children are selected
        var effectiveNodesToDelete = selectedNodeIDs
        for nodeID in selectedNodeIDs {
            if let node = document.nodes[nodeID], node.isContainer {
                let allChildrenSelected = !node.childIDs.isEmpty && node.childIDs.allSatisfy { selectedNodeIDs.contains($0) }
                if allChildrenSelected {
                    // Delete container AND all children
                    effectiveNodesToDelete.formUnion(node.childIDs)
                } else {
                    // Children move out: undock each child to container's parent or canvas root
                    for childID in node.childIDs {
                        ContainmentEngine.undockNode(childID: childID, in: &document)
                        if let grandParentID = node.parentID {
                            ContainmentEngine.dockNode(childID: childID, into: grandParentID, in: &document)
                        }
                    }
                }
            }
        }

        for nodeID in effectiveNodesToDelete {
            // Delete associated links
            let associatedLinks = document.links.filter { $0.value.sourceNodeID == nodeID || $0.value.targetNodeID == nodeID }
            for (lID, _) in associatedLinks {
                document.links.removeValue(forKey: lID)
                document.linkOrder.removeAll { $0 == lID }
            }
            // Undock if child of any remaining container
            ContainmentEngine.undockNode(childID: nodeID, in: &document)
            document.nodes.removeValue(forKey: nodeID)
            document.nodeOrder.removeAll { $0 == nodeID }
        }
        pruneDanglingPathwayEntries()

        if let sourceID = connectingSourceID, document.nodes[sourceID] == nil {
            cancelConnecting()
        }
        clearSelection()
        // A map that became small must not be left tiny in a corner
        if zoomScale < quarterScreenZoom() {
            setZoomScale(quarterScreenZoom())
        }
    }

    // MARK: - Pathway Authoring

    public var activePathway: PathwayModel? {
        PathwayEngine.activePathway(in: document)
    }

    private var activePathwayIndex: Int? {
        guard let id = activePathway?.id else { return nil }
        return document.pathways.firstIndex { $0.id == id }
    }

    /// Adds nodes to the end of the active pathway, creating it on first use. A node holds one
    /// place in a pathway, so its step number stays unambiguous; nodes already on it are skipped.
    public func addToPathway(nodeIDs: [UUID]) {
        let existing = Set(activePathway?.entries.map(\.nodeID) ?? [])
        let newIDs = nodeIDs.filter { document.nodes[$0] != nil && !existing.contains($0) }
        guard !newIDs.isEmpty else { return }
        snapshot()

        if document.pathways.isEmpty {
            let pathway = PathwayModel()
            document.pathways.append(pathway)
            document.activePathwayID = pathway.id
        }
        guard let index = activePathwayIndex else { return }
        document.pathways[index].entries.append(contentsOf: newIDs.map { PathwayEntry(nodeID: $0) })
    }

    public func removeFromPathway(nodeID: UUID) {
        guard let index = activePathwayIndex,
              document.pathways[index].entries.contains(where: { $0.nodeID == nodeID }) else { return }
        snapshot()
        document.pathways[index].entries.removeAll { $0.nodeID == nodeID }
    }

    /// Adds the selection in reading order, or removes it if every selected node is already on.
    public func togglePathwayForSelection() {
        guard !selectedNodeIDs.isEmpty else { return }
        let onPathway = Set(activePathway?.entries.map(\.nodeID) ?? [])
        if selectedNodeIDs.isSubset(of: onPathway) {
            guard let index = activePathwayIndex else { return }
            snapshot()
            document.pathways[index].entries.removeAll { selectedNodeIDs.contains($0.nodeID) }
            return
        }
        let readingOrder = selectedNodeIDs.compactMap { document.nodes[$0] }.sorted { a, b in
            if abs(a.y - b.y) > 20 { return a.y < b.y }
            return a.x < b.x
        }
        addToPathway(nodeIDs: readingOrder.map(\.id))
    }

    /// Moves a step earlier (negative) or later (positive), stopping at either end.
    public func movePathwayEntry(id: UUID, by delta: Int) {
        guard let index = activePathwayIndex,
              let from = document.pathways[index].entries.firstIndex(where: { $0.id == id }) else { return }
        let to = max(0, min(document.pathways[index].entries.count - 1, from + delta))
        guard to != from else { return }
        snapshot()
        let entry = document.pathways[index].entries.remove(at: from)
        document.pathways[index].entries.insert(entry, at: to)
    }

    /// Speaker text for a step. Typing is recorded as one undo step.
    public func updatePathwayNotes(entryID: UUID, notes: String) {
        guard let index = activePathwayIndex,
              let entryIndex = document.pathways[index].entries.firstIndex(where: { $0.id == entryID }),
              document.pathways[index].entries[entryIndex].notes != notes else { return }
        coalescedSnapshot(key: "pathwayNotes-\(entryID)")
        document.pathways[index].entries[entryIndex].notes = notes
    }

    public func setActivePathway(id: UUID) {
        guard document.activePathwayID != id, document.pathways.contains(where: { $0.id == id }) else { return }
        snapshot()
        document.activePathwayID = id
    }

    public func clearActivePathway() {
        guard let index = activePathwayIndex, !document.pathways[index].entries.isEmpty else { return }
        snapshot()
        document.pathways[index].entries.removeAll()
    }

    private func pruneDanglingPathwayEntries() {
        for index in document.pathways.indices {
            document.pathways[index].entries.removeAll { document.nodes[$0.nodeID] == nil }
        }
    }

    // MARK: - Advanced Selection & Keyboard Operations

    public func selectAll() {
        selectedNodeIDs = Set(document.nodes.filter { !isNodeHidden($0.key) }.keys)
        selectedLinkIDs = Set(document.links.filter { link in
            displayedGeometry(of: link.value) != nil
        }.keys)
    }

    @discardableResult
    public func duplicateSelected(offset: CGFloat = 25.0, addCopySuffix: Bool = true, recordUndo: Bool = true) -> Set<UUID> {
        guard !selectedNodeIDs.isEmpty else { return [] }
        if recordUndo {
            snapshot()
        }

        var allNodesToClone = selectedNodeIDs
        for id in selectedNodeIDs {
            allNodesToClone.formUnion(ContainmentEngine.allDescendantIDs(of: id, in: document))
        }

        var oldToNewMap: [UUID: UUID] = [:]
        var newlyCreatedIDs: Set<UUID> = []

        // Clone in document order so overlapping copies keep the stacking of their originals
        var orderedIDsToClone = document.nodeOrder.filter { allNodesToClone.contains($0) }
        orderedIDsToClone.append(contentsOf: allNodesToClone.subtracting(orderedIDsToClone))
        for oldID in orderedIDsToClone {
            guard let original = document.nodes[oldID] else { continue }
            var clone = original
            clone.id = UUID()
            clone.x += offset
            clone.y += offset
            if selectedNodeIDs.contains(oldID) && addCopySuffix {
                clone.label = original.label + " (Copy)"
            }
            clone.childIDs = []
            clone.parentID = nil
            clone.placeHint = nil
            clone.shortName = nil
            document.nodes[clone.id] = clone
            document.nodeOrder.append(clone.id)
            oldToNewMap[oldID] = clone.id
            if selectedNodeIDs.contains(oldID) {
                newlyCreatedIDs.insert(clone.id)
            }
        }

        // Reconnect tree hierarchy among clones
        for oldID in orderedIDsToClone {
            guard let original = document.nodes[oldID], let newID = oldToNewMap[oldID] else { continue }
            if let oldParentID = original.parentID {
                if let newParentID = oldToNewMap[oldParentID] {
                    // Parent was also cloned
                    document.nodes[newID]?.parentID = newParentID
                    document.nodes[newParentID]?.childIDs.append(newID)
                } else if let _ = document.nodes[oldParentID] {
                    // Parent was not cloned, dock clone into existing parent
                    document.nodes[newID]?.parentID = oldParentID
                    document.nodes[oldParentID]?.childIDs.append(newID)
                    ContainmentEngine.refitContainerBounds(containerID: oldParentID, in: &document)
                }
            }
        }

        // Clone links where both endpoints were cloned
        var orderedLinkIDs = document.linkOrder
        orderedLinkIDs.append(contentsOf: Set(document.links.keys).subtracting(orderedLinkIDs))
        for linkID in orderedLinkIDs {
            guard let link = document.links[linkID] else { continue }
            if let newSrc = oldToNewMap[link.sourceNodeID],
               let newDst = oldToNewMap[link.targetNodeID] {
                var newLink = link
                newLink.id = UUID()
                newLink.sourceNodeID = newSrc
                newLink.targetNodeID = newDst
                document.links[newLink.id] = newLink
                document.linkOrder.append(newLink.id)
            }
        }

        selectedNodeIDs = newlyCreatedIDs
        selectedLinkIDs.removeAll()
        return newlyCreatedIDs
    }

    // MARK: - Clipboard Cut / Copy / Paste (Full Style & Attribute Fidelity)

    public private(set) var nodeClipboard: (nodes: [NodeModel], links: [LinkModel])?
    private var nodeClipboardChangeCount: Int = -1

    /// The internal clipboard, unless something newer has been copied in another app since.
    private var currentNodeClipboard: (nodes: [NodeModel], links: [LinkModel])? {
        guard let clipboard = nodeClipboard,
              !clipboard.nodes.isEmpty,
              NSPasteboard.general.changeCount == nodeClipboardChangeCount else { return nil }
        return clipboard
    }

    public var hasClipboardContent: Bool {
        if currentNodeClipboard != nil {
            return true
        }
        if let pbText = NSPasteboard.general.string(forType: .string), !pbText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        return false
    }

    public func copySelected() {
        guard !selectedNodeIDs.isEmpty else { return }
        var allNodesToCopy = selectedNodeIDs
        for id in selectedNodeIDs {
            allNodesToCopy.formUnion(ContainmentEngine.allDescendantIDs(of: id, in: document))
        }

        let copiedNodes = allNodesToCopy.compactMap { document.nodes[$0] }
        let copiedLinks = document.links.values.filter { link in
            allNodesToCopy.contains(link.sourceNodeID) && allNodesToCopy.contains(link.targetNodeID)
        }

        nodeClipboard = (nodes: copiedNodes, links: Array(copiedLinks))

        // Write plain text representation to system pasteboard for external apps
        let pb = NSPasteboard.general
        pb.clearContents()
        let text = copiedNodes.map(\.label).joined(separator: "\n\n")
        pb.setString(text, forType: .string)
        nodeClipboardChangeCount = pb.changeCount
    }

    public func cutSelected() {
        guard !selectedNodeIDs.isEmpty else { return }
        copySelected()
        deleteSelected()
    }

    @discardableResult
    public func paste(targetPosition: CGPoint? = nil) -> Set<UUID> {
        if let clipboard = currentNodeClipboard {
            snapshot()
            let offset: CGFloat = 25.0
            var oldToNewMap: [UUID: UUID] = [:]
            var newlyCreatedIDs: Set<UUID> = []

            let delta: CGPoint
            if let target = targetPosition {
                let minX = clipboard.nodes.map(\.x).min() ?? 0
                let minY = clipboard.nodes.map(\.y).min() ?? 0
                let maxX = clipboard.nodes.map { $0.x + $0.width }.max() ?? 0
                let maxY = clipboard.nodes.map { $0.y + $0.height }.max() ?? 0
                let center = CGPoint(x: (minX + maxX) / 2.0, y: (minY + maxY) / 2.0)
                delta = target - center
            } else {
                delta = CGPoint(x: offset, y: offset)
            }

            for original in clipboard.nodes {
                var clone = original
                clone.id = UUID()
                clone.x += delta.x
                clone.y += delta.y
                clone.childIDs = []
                clone.parentID = nil
                clone.placeHint = nil // it pointed at the original's neighbour
                clone.shortName = nil // short names are unique
                document.nodes[clone.id] = clone
                document.nodeOrder.append(clone.id)
                oldToNewMap[original.id] = clone.id
                newlyCreatedIDs.insert(clone.id)
            }

            // Reconnect tree hierarchy among clones
            for original in clipboard.nodes {
                guard let newID = oldToNewMap[original.id] else { continue }
                if let oldParentID = original.parentID, let newParentID = oldToNewMap[oldParentID] {
                    document.nodes[newID]?.parentID = newParentID
                    document.nodes[newParentID]?.childIDs.append(newID)
                }
            }

            // Clone internal links
            for link in clipboard.links {
                if let newSrc = oldToNewMap[link.sourceNodeID],
                   let newDst = oldToNewMap[link.targetNodeID] {
                    var newLink = link
                    newLink.id = UUID()
                    newLink.sourceNodeID = newSrc
                    newLink.targetNodeID = newDst
                    document.links[newLink.id] = newLink
                    document.linkOrder.append(newLink.id)
                }
            }

            selectedNodeIDs = newlyCreatedIDs
            selectedLinkIDs.removeAll()
            return newlyCreatedIDs
        } else if let pbText = NSPasteboard.general.string(forType: .string), MapLanguage.isCertainlyMap(pbText), insertMap(fromText: pbText) != nil {
            return selectedNodeIDs
        } else if let pbText = NSPasteboard.general.string(forType: .string), !pbText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            snapshot()
            let pos = targetPosition ?? viewportCenter(in: viewportSize)
            let newID = addTextbox(at: pos, text: pbText.trimmingCharacters(in: .whitespacesAndNewlines), recordUndo: false)
            selectNode(newID, exclusive: true)
            return [newID]
        }
        return []
    }

    public func ungroupSelected() {
        guard !selectedNodeIDs.isEmpty else { return }
        snapshot()

        var containersToUngroup: [UUID] = []
        for id in selectedNodeIDs {
            if let node = document.nodes[id], node.isContainer {
                containersToUngroup.append(id)
            }
        }

        for containerID in containersToUngroup {
            guard let container = document.nodes[containerID] else { continue }
            let grandParentID = container.parentID
            for childID in container.childIDs {
                ContainmentEngine.undockNode(childID: childID, in: &document)
                if let grandParentID {
                    ContainmentEngine.dockNode(childID: childID, into: grandParentID, in: &document)
                }
            }
            ContainmentEngine.undockNode(childID: containerID, in: &document)

            let attachedLinkIDs = document.links.values
                .filter { $0.sourceNodeID == containerID || $0.targetNodeID == containerID }
                .map(\.id)
            for linkID in attachedLinkIDs {
                document.links.removeValue(forKey: linkID)
                document.linkOrder.removeAll { $0 == linkID }
                selectedLinkIDs.remove(linkID)
            }

            document.nodes.removeValue(forKey: containerID)
            document.nodeOrder.removeAll { $0 == containerID }
            selectedNodeIDs.remove(containerID)
            selectedNodeIDs.formUnion(container.childIDs)
        }
        pruneDanglingPathwayEntries()
    }

    public func nudgeSelected(by delta: CGPoint) {
        guard !selectedNodeIDs.isEmpty else { return }
        snapshot()
        for id in selectionRoots {
            ContainmentEngine.translateHierarchy(rootID: id, delta: delta, in: &document)
        }
        settleLinks()
    }

    // MARK: - VUE Commands: Arrange, Style, Find, Bulk Selection, Resources

    /// Line up the selected nodes on a shared edge or center (VUE: Align …).
    public func alignSelected(_ alignment: ArrangeEngine.Alignment) {
        guard ArrangeEngine.roots(of: selectedNodeIDs, in: document).count >= 2 else { return }
        snapshot()
        ArrangeEngine.align(selectedNodeIDs, alignment, in: &document)
        settleLinks()
    }

    /// Equal gaps between 3 or more selected nodes (VUE: Distribute Horizontally / Vertically).
    public func distributeSelected(_ axis: ArrangeEngine.Axis) {
        guard ArrangeEngine.roots(of: selectedNodeIDs, in: document).count >= 3 else { return }
        snapshot()
        ArrangeEngine.distribute(selectedNodeIDs, along: axis, in: &document)
        settleLinks()
    }

    /// Lay the selected nodes out in a row or a column (VUE: Make Row / Make Column).
    public func arrangeSelected(as axis: ArrangeEngine.Axis) {
        guard ArrangeEngine.roots(of: selectedNodeIDs, in: document).count >= 2 else { return }
        snapshot()
        ArrangeEngine.arrange(selectedNodeIDs, as: axis, in: &document)
        settleLinks()
    }

    /// Draw the selection above (front) or below (back) its siblings (VUE: Bring to Front / Send to Back).
    public func reorderSelected(toFront: Bool) {
        guard !selectedNodeIDs.isEmpty else { return }
        var updated = document
        ArrangeEngine.reorder(selectedNodeIDs, toFront: toFront, in: &updated)
        guard updated != document else { return }
        snapshot()
        document = updated
    }

    /// The look of a node, copied with Copy Style and applied with Paste Style (VUE: CopyStyle / PasteStyle).
    public struct NodeStyle: Equatable, Sendable {
        public var shape: NodeShapeType
        public var fillColorHex: String
        public var strokeColorHex: String
        public var textColorHex: String
        public var strokeWidth: CGFloat
        public var fontSize: CGFloat
    }
    @Published public private(set) var styleClipboard: NodeStyle?

    public func copyStyle() {
        guard let id = selectedNodeIDs.first(where: { document.nodes[$0] != nil }), let node = document.nodes[id] else { return }
        styleClipboard = NodeStyle(
            shape: node.shape, fillColorHex: node.fillColorHex, strokeColorHex: node.strokeColorHex,
            textColorHex: node.textColorHex, strokeWidth: node.strokeWidth, fontSize: node.fontSize
        )
    }

    /// Applies the copied look to every selected node. A text note keeps its note shape.
    public func pasteStyle() {
        guard let style = styleClipboard else { return }
        let targets = selectedNodeIDs.filter { document.nodes[$0] != nil }
        guard !targets.isEmpty else { return }
        snapshot()
        var fonts: [UUID: CGFloat] = [:]
        for id in targets {
            guard var node = document.nodes[id] else { continue }
            if !(node.isTextNote && node.shape == .rectangle) && !node.isContainer {
                node.shape = style.shape
            }
            node.fillColorHex = style.fillColorHex
            node.strokeColorHex = style.strokeColorHex
            node.textColorHex = style.textColorHex
            node.strokeWidth = style.strokeWidth
            node.hasOwnLook = !node.tags.isEmpty
            document.nodes[id] = node
            fonts[id] = style.fontSize
        }
        setOwnFonts(fonts)
    }

    /// Nodes whose label, notes or attached link contain `query` (case and accent insensitive).
    public func nodesMatching(_ query: String) -> [UUID] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return renderOrder().filter { node in
            node.label.range(of: q, options: options) != nil
                || node.notes.range(of: q, options: options) != nil
                || (node.resource?.range(of: q, options: options) != nil)
        }.map(\.id)
    }

    /// Find (VUE: Search): selects every match (a match inside a collapsed container selects that
    /// container) and frames them. Returns the number of matching nodes.
    @discardableResult
    public func find(_ query: String) -> Int {
        let matches = nodesMatching(query)
        guard !matches.isEmpty else { return 0 }
        let shown = Set(matches.map { ContainmentEngine.visibleAncestor(for: $0, in: document) })
        selectedLinkIDs = []
        selectedNodeIDs = shown
        if let frame = ArrangeEngine.bounds(of: Array(shown), in: document) {
            zoomToRect(frame)
        }
        return matches.count
    }

    /// Collapse or expand every container at once (VUE: Collapse All, ⌘K).
    public func setAllContainersCollapsed(_ collapsed: Bool) {
        // Outer boxes first and always in the same order: opening makes room, so the order matters
        let ids = document.nodeOrder.filter { id in document.nodes[id].map { $0.isContainer && !$0.childIDs.isEmpty && $0.isCollapsed != collapsed } ?? false }
            .sorted { ContainmentEngine.nestingDepth(of: $0, in: document) < ContainmentEngine.nestingDepth(of: $1, in: document) }
        guard !ids.isEmpty else { return }
        snapshot()
        for id in ids {
            ContainmentEngine.toggleCollapse(containerID: id, in: &document)
        }
        selectedNodeIDs = selectedNodeIDs.filter { !isNodeHidden($0) }
        selectedLinkIDs = selectedLinkIDs.filter { id in
            document.links[id].map { displayedGeometry(of: $0) != nil } ?? false
        }
    }

    /// Select every visible node, or every visible link (VUE: Select All Nodes / Select All Links).
    public func selectAllNodes() {
        selectedLinkIDs = []
        selectedNodeIDs = Set(document.nodes.keys.filter { !isNodeHidden($0) })
    }

    public func selectAllLinks() {
        selectedNodeIDs = []
        selectedLinkIDs = Set(document.links.values.filter { displayedGeometry(of: $0) != nil }.map(\.id))
    }

    /// Attach a web link or file to a node (VUE: Add URL / Add File). Empty text removes it.
    /// `coalesce` merges a run of keystrokes from the Inspector field into one undo step.
    public func setNodeResource(id: UUID, resource: String?, coalesce: Bool = false) {
        guard document.nodes[id] != nil else { return }
        let cleaned = resource?.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = (cleaned?.isEmpty ?? true) ? nil : cleaned
        guard document.nodes[id]?.resource != value else { return }
        if coalesce {
            coalescedSnapshot(key: "resource-\(id)")
        } else {
            snapshot()
        }
        document.nodes[id]?.resource = value
    }

    /// Opens the node's attached link or file with the system. Returns false when there is nothing usable.
    @discardableResult
    public func openResource(id: UUID) -> Bool {
        guard let url = document.nodes[id]?.resourceURL else { return false }
        if url.isFileURL && !FileManager.default.fileExists(atPath: url.path) { return false }
        return NSWorkspace.shared.open(url)
    }

    /// Frames a canvas rectangle in the viewport, never zooming in past 150 %.
    public func zoomToRect(_ rect: CGRect, viewportSize: CGSize? = nil) {
        let vp = viewportSize ?? self.viewportSize
        let pad: CGFloat = 80
        let fit = min(vp.width / max(100, rect.width + pad * 2), vp.height / max(100, rect.height + pad * 2))
        let scale = max(0.05, min(1.5, fit))
        zoomScale = scale
        panOffset = CGPoint(x: vp.width / 2 - rect.midX * scale, y: vp.height / 2 - rect.midY * scale)
    }

    // MARK: - Zoom & Viewport Helpers

    public func contentBoundingBox() -> CGRect? {
        guard !document.nodes.isEmpty else { return nil }
        var minX: CGFloat = .greatestFiniteMagnitude
        var minY: CGFloat = .greatestFiniteMagnitude
        var maxX: CGFloat = -.greatestFiniteMagnitude
        var maxY: CGFloat = -.greatestFiniteMagnitude

        var hasVisibleNodes = false
        for (id, node) in document.nodes {
            if ContainmentEngine.isHidden(nodeID: id, in: document) {
                continue
            }
            hasVisibleNodes = true
            let rect = node.effectiveRect
            minX = min(minX, rect.minX)
            minY = min(minY, rect.minY)
            maxX = max(maxX, rect.maxX)
            maxY = max(maxY, rect.maxY)
        }

        guard hasVisibleNodes, minX < maxX, minY < maxY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Text drawn smaller than this on the screen cannot be seen as text any more.
    static let smallestVisibleText: CGFloat = 3

    /// How far one can zoom out. It stops at whichever comes first:
    /// 1. the smallest text on the map would become invisible, or
    /// 2. the whole map would cover less than a quarter of the screen.
    /// 100 % is always reachable, and Fit to Screen always shows the whole map, however small its text gets.
    public func minimumZoomScale(viewportSize: CGSize? = nil) -> CGFloat {
        max(quarterScreenZoom(viewportSize: viewportSize), invisibleTextZoom)
    }

    /// Where the whole map covers a quarter of the screen. Part of a stretched map would still be outside the window
    /// there, so it may shrink until all of it fits, with the margin of Fit to Screen.
    private func quarterScreenZoom(viewportSize: CGSize? = nil) -> CGFloat {
        guard let bounds = contentBoundingBox() else { return 1 }
        let screen = viewportSize ?? self.viewportSize, w = max(300, screen.width), h = max(200, screen.height)
        let mapW = max(50, bounds.width), mapH = max(40, bounds.height)
        let quarter = sqrt(0.25 * w * h / (mapW * mapH)), whole = min(w / (mapW + 160), h / (mapH + 160))
        return max(0.05, min(1, quarter, whole))
    }

    private var invisibleTextZoom: CGFloat {
        var smallest: CGFloat = cachedVisibleLinks.contains { !$0.link.label.isEmpty } ? 11 : .greatestFiniteMagnitude
        for node in cachedExpandedContainers + cachedLeafAndCollapsedNodes {
            smallest = min(smallest, node.fontSize)
            if !node.isContainer, !node.isTextNote, !node.notes.isEmpty { smallest = min(smallest, 10) }
        }
        return min(1, Self.smallestVisibleText / smallest)
    }

    /// Why zooming out stops here, in one sentence.
    public var zoomOutLimitReason: String {
        if document.nodes.isEmpty { return "Nothing to zoom out from yet." }
        return invisibleTextZoom > quarterScreenZoom() ? "Any smaller, and the smallest text is invisible. ⌘1 shows the whole map." : "The whole map fits and fills a quarter of the screen or less."
    }

    public func setZoomScale(_ targetScale: CGFloat, anchorScreenPoint: CGPoint? = nil) {
        let oldScale = zoomScale
        // Fit to Screen may have gone a little below the limit; zooming out from there must not zoom in
        let minScale = min(minimumZoomScale(), oldScale)
        let clampedScale = max(minScale, min(4.0, targetScale))
        if targetScale < minScale - 0.001 {
            tell((document.nodes.isEmpty ? "" : "Smallest zoom, \(Int(round(minScale * 100)))%. ") + zoomOutLimitReason)
        } else if targetScale > 4.001 {
            tell("Largest zoom: 400%.")
        }
        guard clampedScale != oldScale else { return }

        let anchor = anchorScreenPoint ?? CGPoint(x: viewportSize.width / 2.0, y: viewportSize.height / 2.0)
        let canvasPoint = CGPoint(
            x: (anchor.x - panOffset.x) / oldScale,
            y: (anchor.y - panOffset.y) / oldScale
        )

        zoomScale = clampedScale
        panOffset = CGPoint(
            x: anchor.x - canvasPoint.x * clampedScale,
            y: anchor.y - canvasPoint.y * clampedScale
        )
    }

    public var canZoomOut: Bool {
        return zoomScale > minimumZoomScale() + 0.01
    }

    public func zoomIn(anchorScreenPoint: CGPoint? = nil) {
        setZoomScale(zoomScale + 0.15, anchorScreenPoint: anchorScreenPoint)
    }

    public func zoomOut(anchorScreenPoint: CGPoint? = nil) {
        setZoomScale(zoomScale - 0.15, anchorScreenPoint: anchorScreenPoint)
    }

    public func zoomReset() {
        zoomScale = 1.0
        panOffset = .zero
    }

    /// Frames a freshly opened map: everything visible and centered, but never magnified above 100%
    /// (a small map stays at its natural size instead of being blown up).
    public func frameForOpenedDocument(viewportSize: CGSize? = nil) {
        let vp = viewportSize ?? self.viewportSize
        zoomToFit(viewportSize: vp)
        if zoomScale > 1.0, let bounds = contentBoundingBox() {
            zoomScale = 1.0
            panOffset = CGPoint(x: vp.width / 2 - bounds.midX, y: vp.height / 2 - bounds.midY)
        }
    }

    public func zoomToFit(viewportSize: CGSize? = nil) {
        let vp = viewportSize ?? self.viewportSize
        guard !document.nodes.isEmpty else {
            zoomReset()
            return
        }
        guard let bounds = contentBoundingBox() else {
            zoomReset()
            return
        }

        let pad: CGFloat = 80.0
        let mapW = bounds.width + pad * 2
        let mapH = bounds.height + pad * 2

        let scaleX = vp.width / max(100, mapW)
        let scaleY = vp.height / max(100, mapH)
        let fitScale = min(scaleX, scaleY)
        // Zoom to fit guarantees all nodes are cleanly enveloped within viewport
        let targetScale = max(0.05, min(2.0, fitScale))

        let mapCenterX = bounds.midX
        let mapCenterY = bounds.midY

        zoomScale = targetScale
        panOffset = CGPoint(
            x: vp.width / 2.0 - mapCenterX * targetScale,
            y: vp.height / 2.0 - mapCenterY * targetScale
        )
    }
}

