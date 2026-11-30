import Foundation

public extension Notification.Name {
    // File Commands
    static let liteVUENewMap = Notification.Name("liteVUE.newMap")
    static let liteVUESaveMap = Notification.Name("liteVUE.saveMap")
    static let liteVUESaveMapAs = Notification.Name("liteVUE.saveMapAs")
    static let liteVUEOpenMap = Notification.Name("liteVUE.openMap")
    static let liteVUEImportVUE = Notification.Name("liteVUE.importVUE")
    static let liteVUEExportPNG = Notification.Name("liteVUE.exportPNG")
    static let liteVUEExportPDF = Notification.Name("liteVUE.exportPDF")

    // Edit Commands
    static let liteVUEUndo = Notification.Name("liteVUE.undo")
    static let liteVUERedo = Notification.Name("liteVUE.redo")
    static let liteVUECut = Notification.Name("liteVUE.cut")
    static let liteVUECopy = Notification.Name("liteVUE.copy")
    static let liteVUEPaste = Notification.Name("liteVUE.paste")
    static let liteVUESelectAll = Notification.Name("liteVUE.selectAll")
    static let liteVUEDuplicate = Notification.Name("liteVUE.duplicate")
    static let liteVUEGroup = Notification.Name("liteVUE.group")
    static let liteVUEUngroup = Notification.Name("liteVUE.ungroup")
    static let liteVUEDelete = Notification.Name("liteVUE.delete")
    static let liteVUEAutoFitContent = Notification.Name("liteVUE.autoFitContent")
    static let liteVUEAutoLayout = Notification.Name("liteVUE.autoLayout")
    /// A VUE-style command from the menu bar; `object` is the command name (see ViewNotificationHandler).
    static let liteVUECommand = Notification.Name("liteVUE.command")
    static let liteVUEFind = Notification.Name("liteVUE.find")
    static let liteVUEExportOutline = Notification.Name("liteVUE.exportOutline")
    static let liteVUEFontLevelUp = Notification.Name("liteVUE.fontLevelUp")
    static let liteVUEFontLevelDown = Notification.Name("liteVUE.fontLevelDown")

    // View & Zoom Commands
    static let liteVUEPresent = Notification.Name("liteVUE.present")
    static let liteVUEZoomIn = Notification.Name("liteVUE.zoomIn")
    static let liteVUEZoomOut = Notification.Name("liteVUE.zoomOut")
    static let liteVUEZoomReset = Notification.Name("liteVUE.zoomReset")
    static let liteVUEZoomFit = Notification.Name("liteVUE.zoomFit")

    // Tools Switching Commands
    static let liteVUESelectTool = Notification.Name("liteVUE.tool.select")
    static let liteVUENodeTool = Notification.Name("liteVUE.tool.node")
    static let liteVUELinkTool = Notification.Name("liteVUE.tool.link")
    static let liteVUETextTool = Notification.Name("liteVUE.tool.text")
    static let liteVUEContainerTool = Notification.Name("liteVUE.tool.container")
    static let liteVUEPanTool = Notification.Name("liteVUE.tool.pan")

    // Direct Creation & Inspector Commands
    static let liteVUECreateNode = Notification.Name("liteVUE.createNode")
    static let liteVUECreateContainer = Notification.Name("liteVUE.createContainer")
    static let liteVUEToggleInspector = Notification.Name("liteVUE.toggleInspector")

    // Help & Manual
    static let liteVUEOpenManual = Notification.Name("liteVUE.openManual")

    // Files handed over by macOS (Finder / Dock); the URL itself waits in `PendingFileOpen`
    static let liteVUEOpenFileURL = Notification.Name("liteVUE.openFileURL")
}

/// One-slot mailbox for a file macOS asked LiteVUE to open. `take()` empties it, so the file opens once
/// whether the window sees it on appear (launch) or through `.liteVUEOpenFileURL` (already running).
public enum PendingFileOpen {
    nonisolated(unsafe) public static var url: URL?

    public static func take() -> URL? {
        defer { url = nil }
        return url
    }
}

/// Bridges AppDelegate window/quit confirmation to the active MainWindowView so closing
/// or quitting with unsaved work prompts to Save / Don't Save / Cancel.
@MainActor
public enum AppCloseGuard {
    public static var confirmCanClose: (() -> Bool)?
}

