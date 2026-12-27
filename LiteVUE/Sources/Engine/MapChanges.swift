import Foundation

/// What is worth reading again after somebody else, usually an AI, changed a map: new, changed and removed units
/// and links, one sentence each. Compares meaning (names, notes, tags, boxes, links), not positions or colours.
public struct MapChanges: Equatable, Sendable {
    public struct Change: Equatable, Sendable {
        public enum Kind: Sendable { case new, changed, removed, marked }
        /// The unit or link in the newer map; nil for what is gone and for the title.
        public let id: UUID?
        public let kind: Kind
        public let sentences: [String]
    }
    /// Units in map order, then links, then what is gone.
    public let list: [Change]
    public var sentences: [String] { list.flatMap(\.sentences) }

    public init(from old: DocumentModel, to new: DocumentModel) {
        func units(_ map: DocumentModel) -> [UUID: MapGraph.Unit] {
            Dictionary(uniqueKeysWithValues: zip(map.nodeOrder.filter { map.nodes[$0] != nil }, MapLanguage.graph(from: map).units))
        }
        let before = units(old), after = units(new)
        func name(_ id: UUID?, _ units: [UUID: MapGraph.Unit]) -> String? { id.flatMap { units[$0] }.map { "“\($0.text)”" } }
        func words(_ link: LinkModel) -> String { link.label.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces) }
        func say(_ link: LinkModel, _ units: [UUID: MapGraph.Unit]) -> String {
            let (from, to) = link.arrowState == .source ? (link.targetNodeID, link.sourceNodeID) : (link.sourceNodeID, link.targetNodeID)
            return "“\(units[from]?.text ?? "?") \(words(link).isEmpty ? "→" : words(link)) \(units[to]?.text ?? "?")”"
        }
        func way(_ link: LinkModel) -> Int { link.arrowState == .both ? 2 : link.arrowState == .none ? 0 : 1 }

        var list: [Change] = []
        if new.title != old.title { list.append(Change(id: nil, kind: .changed, sentences: ["title: “\(new.title)”"])) }
        for id in new.nodeOrder {
            guard let unit = after[id] else { continue }
            guard let was = before[id] else { list.append(Change(id: id, kind: .new, sentences: ["new: “\(unit.text)”"])); continue }
            var said: [String] = []
            if unit.text != was.text { said.append("renamed: “\(was.text)” → “\(unit.text)”") }
            if unit.notes != was.notes {
                let gone = was.notes.isEmpty ? "" : ", before: “\(was.notes.joined(separator: " "))”"
                said.append("note \(unit.notes.isEmpty ? "removed" : "changed"): “\(unit.text)”" + gone)
            }
            if unit.tags != was.tags { said.append("“\(unit.text)” is now \(unit.tags.isEmpty ? "without a tag" : unit.tags.map { "[\($0)]" }.joined(separator: " "))") }
            if new.nodes[id]?.parentID != old.nodes[id]?.parentID { said.append("moved: “\(unit.text)” \(name(new.nodes[id]?.parentID, after).map { "into " + $0 } ?? "out of its box")") }
            if !said.isEmpty { list.append(Change(id: id, kind: .changed, sentences: said)) }
        }
        for link in new.linkOrder.compactMap({ new.links[$0] }) {
            guard let was = old.links[link.id] else { list.append(Change(id: link.id, kind: .new, sentences: ["new link: \(say(link, after))"])); continue }
            // The names are those of the newer map, so a renamed unit does not count as a changed link
            let (then, now) = (say(was, after.merging(before) { a, _ in a }), say(link, after))
            if then != now { list.append(Change(id: link.id, kind: .changed, sentences: ["link changed: \(then) → \(now)"])) }
            else if way(was) != way(link) { list.append(Change(id: link.id, kind: .changed, sentences: ["link now \(["without a direction", "one way", "both ways"][way(link)]): \(now)"])) }
        }
        for id in old.nodeOrder where after[id] == nil { if let unit = before[id] { list.append(Change(id: nil, kind: .removed, sentences: ["removed: “\(unit.text)”"])) } }
        for link in old.linkOrder.compactMap({ old.links[$0] }) where new.links[link.id] == nil { list.append(Change(id: nil, kind: .removed, sentences: ["removed: link \(say(link, before))"])) }
        self.list = list
    }

    /// What the person marked themselves as worth a look, in map order, units first.
    public static func marks(in map: DocumentModel) -> [Change] {
        func name(_ id: UUID) -> String { map.nodes[id]?.label.components(separatedBy: "\n").first.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "# ")) } ?? "?" }
        func change(_ id: UUID, _ what: String, _ mark: String) -> Change {
            let words = mark.trimmingCharacters(in: .whitespacesAndNewlines)
            return Change(id: id, kind: .marked, sentences: ["“\(what)”" + (words.isEmpty ? "" : ": \(words)")])
        }
        return map.nodeOrder.compactMap { id in map.nodes[id]?.mark.map { change(id, name(id), $0) } }
            + map.linkOrder.compactMap { id in map.links[id].flatMap { link in link.mark.map { change(id, "\(name(link.sourceNodeID)) \(link.label.isEmpty ? "→" : link.label.replacingOccurrences(of: "\n", with: " ")) \(name(link.targetNodeID))", $0) } } }
    }
}
