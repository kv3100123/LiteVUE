import Foundation

/// The app's command line, so an AI (or a script) can draw a map without opening a window:
///
///     LiteVUE.app/Contents/MacOS/LiteVUE rules                             how to write a map
///     LiteVUE.app/Contents/MacOS/LiteVUE draw map.txt map.png [map.lvue]   text or Mermaid → picture (and map file)
///     LiteVUE.app/Contents/MacOS/LiteVUE text map.lvue                     a map → text
///     LiteVUE.app/Contents/MacOS/LiteVUE update map.lvue changes.txt map.png   changed text → the same map
///
/// It never touches the open map, the autosave or the settings.
public enum MapCommand {
    public static let names = ["rules", "draw", "text", "update"]

    /// Runs `arguments` (without the program name). nil means: not a command, start the app as usual.
    public static func run(_ arguments: [String]) -> (output: String, ok: Bool)? {
        guard let command = arguments.first else { return nil }
        // A mistyped command must not open the app (opening it rewrites the crash-recovery file).
        // Files and the "-Option value" arguments macOS and Xcode pass still start it as usual.
        let isWord = command.range(of: "^[A-Za-z]+$", options: .regularExpression) != nil
        guard isWord, !FileManager.default.fileExists(atPath: command) else { return nil }
        let rest = Array(arguments.dropFirst())
        switch (command, rest.count) {
        case ("rules", 0): return (MapLanguage.ruleCard, true)
        case ("text", 1): return text(rest[0])
        case ("draw", 2), ("draw", 3): return draw(rest[0], to: rest[1], map: rest.count == 3 ? rest[2] : nil)
        case ("update", 2...4): return update(rest)
        default: return ((names.contains(command) ? "" : "Unknown command “\(command)”.\n") + "Usage:\n  rules\n  draw <map.txt or map.lvue> <picture.png> [map.lvue]\n  text <map.lvue>\n  update <map.lvue> <changes.txt> [picture.png] [remove]", false)
        }
    }

    private static func text(_ path: String) -> (String, Bool) {
        guard let data = FileManager.default.contents(atPath: path), let map = try? DocumentModel.fromJSONData(data) else { return ("Cannot read a map from \(path)", false) }
        return (MapLanguage.text(of: map), true)
    }

    private static func draw(_ path: String, to picture: String, map: String?) -> (String, Bool) {
        guard let data = FileManager.default.contents(atPath: path) else { return ("Cannot read \(path)", false) }
        if let map, FileManager.default.fileExists(atPath: map) { return ("\(map) already exists; choose a new name so no map is overwritten", false) }
        if !picture.lowercased().hasSuffix(".png") { return ("The picture must be a .png file", false) }

        let document: DocumentModel, report: [String], isNew: Bool
        if let saved = try? DocumentModel.fromJSONData(data) {
            (document, report, isNew) = (saved, [], false)
        } else if let text = String(data: data, encoding: .utf8) {
            let graph = MapLanguage.read(text)
            guard !graph.units.isEmpty else { return ("No units found in \(path)", false) }
            (document, report) = MapLanguage.document(from: graph)
            isNew = true
        } else { return ("\(path) is not text", false) }

        var out = summary(of: document, picture: picture, report: report)
        do {
            try paint(document, to: picture)
            // The person first sees a large new map with its boxes closed
            var overview = document
            if isNew { LayoutEngine.makeOverview(in: &overview) }
            if overview != document {
                let small = String(picture.dropLast(4)) + "-overview.png"
                try paint(overview, to: small)
                out.insert("Overview, as the person first sees it → \(small)", at: 1)
            }
            if let map {
                try overview.toJSONData().write(to: URL(fileURLWithPath: map), options: .withoutOverwriting)
                out.insert("Map file → \(map)", at: 1)
            }
        } catch { return ("Could not write: \(error.localizedDescription)", false) }
        return (out.joined(separator: "\n"), true)
    }

    /// Changes a map in place. The version before is kept beside it.
    private static func update(_ arguments: [String]) -> (String, Bool) {
        var rest = arguments
        let removes = rest.last == "remove"
        if removes { rest.removeLast() }
        guard rest.count == 2 || (rest.count == 3 && rest[2].lowercased().hasSuffix(".png")) else { return ("Usage:\n  update <map.lvue> <changes.txt> [picture.png] [remove]", false) }
        let file = URL(fileURLWithPath: rest[0])
        guard let data = try? Data(contentsOf: file), let map = try? DocumentModel.fromJSONData(data) else { return ("Cannot read a map from \(rest[0])", false) }
        guard let text = try? String(contentsOfFile: rest[1], encoding: .utf8) else { return ("Cannot read \(rest[1])", false) }
        let update = MapUpdate(map, with: text, removeMissing: removes)
        if update.isUnrelated { return ("The text names nothing that is in this map, so nothing was changed. Use “draw” for a new map.", false) }
        let before = file.deletingPathExtension().appendingPathExtension("before.lvue")
        do {
            if update.document != map {
                try data.write(to: before, options: .atomic)
                try update.document.toJSONData().write(to: file, options: .atomic)
            }
            if rest.count == 3 { try paint(update.document, to: rest[2]) }
        } catch { return ("Could not write: \(error.localizedDescription)", false) }
        var out = update.document == map ? ["Nothing changed."] : ["Changed \(rest[0]); the version before is \(before.lastPathComponent)"] + update.changes.map { "- " + $0 }
        if !update.isWhole { out.append("Everything the text does not mention stays as it was.") } else if !update.missing.isEmpty { out.append("Not in the text, still in the map:"); out += update.missing.prefix(20).map { "- " + $0 } + (update.missing.count > 20 ? ["- … and \(update.missing.count - 20) more"] : []) }
        out += summary(of: update.document, picture: rest.count == 3 ? rest[2] : nil, report: update.report)
        return (out.joined(separator: "\n"), true)
    }

    /// The map as it was before `update` changed it, if nothing has written the file since: `update` writes both at once.
    public static func versionBeforeUpdate(of file: URL) -> DocumentModel? {
        let before = file.deletingPathExtension().appendingPathExtension("before.lvue")
        func written(_ url: URL) -> Date? { (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date }
        guard let then = written(before), let now = written(file), (0..<5).contains(now.timeIntervalSince(then)), let data = try? Data(contentsOf: before) else { return nil }
        return try? DocumentModel.fromJSONData(data)
    }

    /// The bundled guide for AIs with the real place of this program in it: one file that explains everything.
    public static func guide(_ skill: String, program: String) -> String {
        skill.replacingOccurrences(of: "/Applications/LiteVUE.app/Contents/MacOS/LiteVUE", with: program)
    }

    /// Short on purpose: an AI answers everything it is told. Crossing lines are the layout's job, not the writer's.
    private static func summary(of document: DocumentModel, picture: String?, report: [String]) -> [String] {
        let boxes = Set(document.nodes.values.compactMap(\.parentID)).count
        var out = ["\(picture == nil ? "Now" : "Drew") \(document.nodes.count) units, \(document.links.count) links, \(boxes) boxes" + (picture.map { " → \($0)" } ?? "")]
        if !report.isEmpty { out.append("Check these:"); out += report.map { "- " + $0 } }
        return out
    }

    /// Big enough to read, small enough for a vision model to take in whole.
    private static func paint(_ document: DocumentModel, to path: String) throws {
        let bounds = ExportEngine.computeBounds(for: document)
        guard let png = ExportEngine.renderToPNG(document: document, scale: min(2, max(0.5, 2400 / max(bounds.width, bounds.height)))) else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}
