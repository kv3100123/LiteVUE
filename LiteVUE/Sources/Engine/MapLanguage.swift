import CoreGraphics
import Foundation

/// The map as plain text, for people and AIs. Three kinds of line, in any order:
///
///     Payment [doing]                       a unit
///     Cart, Payment in Checkout             a place: inside one box (or `near`, `above`, `below`, `left of`, `right of`)
///     Payment -> Bank : asks to charge      a link that reads as a sentence
///
/// Where a line sits never changes what it means, so a large map can be cut into `## parts` freely.
/// Names are never guessed: an unknown name becomes a new unit and is reported with a "did you mean".
public struct MapGraph: Equatable, Sendable {
    public struct Unit: Equatable, Sendable {
        public var text: String
        public var name: String?
        public var tags: [String] = []
        public var notes: [String] = []
        public init(text: String, name: String? = nil, tags: [String] = [], notes: [String] = []) {
            self.text = text; self.name = name; self.tags = tags; self.notes = notes
        }
    }
    public struct Link: Equatable, Sendable {
        public var from: Int, to: Int
        public var arrow: LinkArrowState
        public var wording: String
    }
    public var title = ""
    public var units: [Unit] = []
    public var links: [Link] = []
    /// Child → its one box.
    public var place: [Int: Int] = [:]
    public struct Near: Equatable, Sendable { public var anchor: Int; public var side: PlaceHint.Side }
    /// Unit → the unit it should be drawn beside. A wish, not a coordinate.
    public var near: [Int: Near] = [:]
    /// What the writer should know: unknown names, conflicts, units without relations.
    public var report: [String] = []
    /// Only when text is read against a known map: which units the text names on a line of their own, and which it places.
    var declared: Set<Int> = [], placed: Set<Int> = []
    public init() {}
}

public enum MapLanguage {

    /// All an AI needs to be told. The tag list comes from `LookTable`, so a new tag appears here by itself.
    public static var ruleCard: String {
        let tags = (LookTable.current.tags(in: "kind") + LookTable.current.tags(in: "status")).map { "[\($0)]" }.joined(separator: " ")
        return """
        Write the map as plain text. Three kinds of line:
        1. Unit: one short name per line. Every unit stands alone.
           Optional tag at the end: \(tags)
           Optional note on the next line: > text
           [note] makes the unit a text note: its > lines are the text.
        2. Place: A, B in Box        puts units inside another unit. A unit has at most one box.
           Rough position: A near B (or: above, below, left of, right of). Only for notes and units without links;
           linked units are drawn close by themselves.
        3. Link: A -> B : wording    for example  Member -> Library card : holds a
           Never "Member holds a Library card": the arrow and the colon are what makes it a link. Read together, name, wording
           and name form a sentence. Use <-> for both ways, -- for no direction.
        Use each name exactly as you declared it. Units without links or a box are fine.
        A first map fits on one page and answers one question, also when the subject is large or the person asks for everything.
        So decide first what the reader must understand, and draw only the units and links that show it. Detail goes in > notes.
        Then say which box you could draw further; the person asks for what they want to see. Add to the map only when asked.
        Units that belong together go in a box, under a name that says why. A reader sees the boxes closed first, then opens
        one: each of these views should make one point, clear in a few seconds. A box may hold boxes.
        Write the map once. LiteVUE does the layout, and the person can move things.
        Large map: start each part with "## Part name". Put a link in the part of the unit on its left.
        Parts only sort the text and are not drawn; a group the reader should see is a box.
        Do not write coordinates, sizes or colours. "// text" is a comment and is not kept; names and wording should explain themselves.
        """
    }

    // MARK: - Text → graph

    /// Reads LiteVUE text, or a Mermaid flowchart when the text is one.
    public static func read(_ text: String) -> MapGraph {
        let body = unfenced(text)
        return isMermaid(body) ? MermaidReader.read(body) : parse(body)
    }

    /// Reads text that is about an existing map. Its units come first, in the same order, so the text may name them
    /// without declaring them again; nesting it does not mention is taken over.
    static func readChanges(_ text: String, to known: MapGraph) -> MapGraph {
        let body = unfenced(text)
        var reader = Reader(known: known)
        return reader.read(isMermaid(body) ? write(MermaidReader.read(body)) : body)
    }

    /// True for text that is certainly a map, so an ordinary paste can draw it instead of making a note.
    public static func isCertainlyMap(_ text: String) -> Bool {
        text.range(of: #"^\s*```(litevue|mermaid)"#, options: .regularExpression) != nil || isMermaid(unfenced(text))
    }

    private static func isMermaid(_ text: String) -> Bool {
        text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !$0.hasPrefix("%%") }?
            .range(of: #"^(flowchart|graph)(\s+(TB|TD|BT|LR|RL))?\s*;?$"#, options: .regularExpression) != nil
    }

    /// The contents of the first ``` block, or the text itself when there is none.
    private static func unfenced(_ text: String) -> String {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        guard let open = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("```") }) else { return lines.joined(separator: "\n") }
        let rest = lines[(open + 1)...]
        let close = rest.firstIndex { $0.trimmingCharacters(in: .whitespaces).hasPrefix("```") } ?? lines.endIndex
        return rest[..<close].joined(separator: "\n")
    }

    static func parse(_ text: String) -> MapGraph {
        var reader = Reader()
        return reader.read(text)
    }

    private struct Reader {
        var graph = MapGraph()
        var byText: [String: Int] = [:], byLower: [String: Int] = [:], byName: [String: Int] = [:]
        /// "Quoted names" are swapped for one private character each, so nothing inside them is read as syntax.
        var quoted: [String] = []
        let table = LookTable.current
        private let known: Int

        init(known map: MapGraph? = nil) {
            known = map?.units.count ?? 0
            for (i, unit) in (map?.units ?? []).enumerated() {
                graph.units.append(.init(text: unit.text, name: unit.name))
                if let name = unit.name { byName[name] = i }
                if byText[unit.text] == nil { byText[unit.text] = i }
                if byLower[unit.text.lowercased()] == nil { byLower[unit.text.lowercased()] = i }
            }
            graph.place = map?.place ?? [:]
        }

        static let arrow = #"\s(<-+>|<=+>|-+>|=+>|<-+|--+|→|↔|←)\s"#

        mutating func read(_ text: String) -> MapGraph {
            var relations: [(Int, String)] = [], open: [(indent: Int, unit: Int)] = [], last: Int?
            for (index, raw) in withArrows(text.components(separatedBy: "\n")).enumerated() {
                let number = index + 1
                let expanded = raw.replacingOccurrences(of: "\t", with: "  ")
                var line = clean(expanded)
                let indent = expanded.prefix { $0 == " " }.count
                if line.isEmpty || line.hasPrefix("//") || line.hasPrefix("%%") { continue }
                if line.hasPrefix("##") { open = []; continue } // a part heading: for the reader, not for the map
                if line.hasPrefix("# ") { graph.title = clean(String(line.dropFirst(2))); continue }
                if line.hasPrefix(">") {
                    if let last { graph.units[last].notes.append(clean(String(line.dropFirst()))) } else { graph.report.append("line \(number): a note needs a unit above it") }
                    continue
                }
                if let bullet = line.range(of: #"^[-*•]\s+"#, options: .regularExpression) { line = String(line[bullet.upperBound...]) }
                line = mask(line)
                if line.range(of: Self.arrow, options: .regularExpression) != nil || Self.placeWords.contains(where: { line.contains($0.word) }) {
                    relations.append((number, line))
                    continue
                }
                while let top = open.last, top.indent >= indent { open.removeLast() }
                let unit = declare(line, number)
                if let box = open.last?.unit { put(unit, in: box, number) }
                open.append((indent, unit)); last = unit
            }
            // Relations wait until every unit is known, so their order in the file never matters.
            // Plain names that merely contain " in " or " near " are settled first: they may be used by links.
            relations.removeAll { number, line in
                guard line.range(of: Self.arrow, options: .regularExpression) == nil, placement(line) == nil else { return false }
                // "Cart in Shop" where only Shop is declared: the unit and its place in one line
                if find(line) == nil, let cut = line.range(of: " in ", options: .backwards), byText[unmask(clean(String(line[cut.upperBound...])))] != nil {
                    for name in names(String(line[..<cut.lowerBound])) { _ = resolve(name, number) }
                    return false
                }
                _ = declare(line, number); return true
            }
            for (number, line) in relations {
                if line.range(of: Self.arrow, options: .regularExpression) == nil, let (children, side, other) = placement(line) {
                    for child in children {
                        let unit = resolve(child, number)
                        if let side { hint(unit, side, of: other, number) } else { put(unit, in: other, number) }
                    }
                } else { link(line, number) }
            }
            // A note belongs with what it explains: without a box of its own it joins its unit's box.
            // (5 of 7 AI models wrote it this way when only shown the rules, 2026-12-25.)
            for unit in graph.units.indices where graph.place[unit] == nil && graph.units[unit].tags.contains("note") {
                if let box = graph.near[unit].flatMap({ graph.place[$0.anchor] }), box != unit { graph.place[unit] = box }
            }
            for (unit, near) in graph.near.sorted(by: { $0.key < $1.key }) where graph.place[unit] != graph.place[near.anchor] {
                guard let box = graph.place[near.anchor] else { continue }
                graph.report.append("“\(graph.units[unit].text)” is outside the box of “\(graph.units[near.anchor].text)”; add “\(graph.units[unit].text) in \(graph.units[box].text)” to draw them side by side")
            }
            for i in graph.units.indices { graph.units[i].tags = table.normalized(graph.units[i].tags) }
            let used = Set(graph.links.flatMap { [$0.from, $0.to] }).union(graph.place.keys).union(graph.place.values).union(graph.near.keys)
            let free = graph.units.indices.filter { !used.contains($0) }.map { graph.units[$0].text }
            if !free.isEmpty, known == 0 { graph.report.append("no links and no box (fine if intended): " + free.joined(separator: ", ")) }
            return graph
        }

        /// Small AI models write some links as plain sentences: "Member holds Library card". When a line without tag and
        /// note starts with one declared name and ends with another, it is read as that link, and reported.
        private mutating func withArrows(_ lines: [String]) -> [String] {
            func isName(_ s: String) -> Bool {
                !s.isEmpty && s.range(of: #"^(#|>|//|%%)|:|\[|""#, options: .regularExpression) == nil && s.range(of: Self.arrow, options: .regularExpression) == nil
            }
            func isPlace(_ s: String) -> Bool { Self.placeWords.contains { s.contains($0.word) } }
            let plain = lines.map { clean($0).replacingOccurrences(of: #"^[-*•]\s+"#, with: "", options: .regularExpression) }
            let declared = Set(plain.map { $0.replacingOccurrences(of: #"(\s\[[a-z]+\]|\s#[A-Za-z][\w-]*)+$"#, with: "", options: .regularExpression) }.filter { isName($0) && !isPlace($0) })
                .union(graph.units.map(\.text))
            var out = lines, read: [String] = []
            for (i, line) in plain.enumerated() where isName(line) && !line.contains(",") {
                let words = line.components(separatedBy: " ")
                guard words.count >= 3, lines.count == i + 1 || !clean(lines[i + 1]).hasPrefix(">"), graph.units.allSatisfy({ $0.text != line }) else { continue }
                if Self.placeWords.contains(where: { word in line.range(of: word.word).map { declared.contains(clean(String(line[..<$0.lowerBound]))) } ?? false }) { continue }
                search: for a in stride(from: words.count - 2, through: 1, by: -1) { for b in (a + 1)..<words.count {
                    let from = words[..<a].joined(separator: " "), to = words[b...].joined(separator: " "), wording = words[a..<b].joined(separator: " ")
                    guard from != to, declared.contains(from), declared.contains(to), !["and", "or", "&", "+", "/", "of", "for"].contains(wording) else { continue }
                    out[i] = "\(from) -> \(to) : \(wording)"
                    read.append("“\(out[i])”")
                    break search
                } }
            }
            if !read.isEmpty { graph.report.append("a link needs an arrow; these sentences were read as links: " + read.joined(separator: ", ")) }
            return out
        }

        func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }

        mutating func mask(_ line: String) -> String {
            var out = line
            while let r = out.range(of: #"(?<![^\s,])"[^"]+"(?![^\s,:])"#, options: .regularExpression), quoted.count < 6000 {
                quoted.append(String(out[r].dropFirst().dropLast()))
                out.replaceSubrange(r, with: String(UnicodeScalar(0xE000 + UInt32(quoted.count - 1))!))
            }
            return out
        }
        func unmask(_ s: String) -> String {
            guard s.unicodeScalars.contains(where: { (0xE000...0xF8FF).contains($0.value) }) else { return s }
            return s.unicodeScalars.map { u in
                let i = Int(u.value) - 0xE000
                return quoted.indices.contains(i) ? quoted[i] : String(u)
            }.joined()
        }

        // MARK: Units

        mutating func declare(_ raw: String, _ number: Int) -> Int {
            var text = clean(raw), tags: [String] = [], name: String?, renamed: Int?
            while true {
                if let r = text.range(of: #"\s\[[^\[\]]+\]$"#, options: .regularExpression) {
                    let word = clean(String(text[r])).dropFirst().dropLast().lowercased()
                    if table.group(of: word) != nil { tags.insert(word, at: 0); text = clean(String(text[..<r.lowerBound])); continue }
                    graph.report.append("line \(number): [\(word)] is not a tag, kept as text")
                } else if known > 0, renamed == nil, let r = text.range(of: " #", options: .backwards),
                          let old = byText[unmask(clean(String(text[r.upperBound...]))).trimmingCharacters(in: ["\""])], old < known,
                          byName[String(text[r.upperBound...])] == nil { // "New name #Old name"
                    renamed = old; text = clean(String(text[..<r.lowerBound])); continue
                } else if name == nil, let r = text.range(of: #"\s#[A-Za-z][\w-]*$"#, options: .regularExpression) {
                    name = String(clean(String(text[r])).dropFirst()); text = clean(String(text[..<r.lowerBound])); continue
                }
                break
            }
            text = unmask(text)
            for group in ["kind", "status"] {
                let same = tags.filter { table.group(of: $0) == group }
                if same.count > 1 { graph.report.append("line \(number): “\(text)” has \(same.map { "[\($0)]" }.joined(separator: " ")), kept [\(same.last!)]") }
            }
            if let old = renamed ?? name.flatMap({ byName[$0] }) ?? (name == nil ? byText[text] : nil) {
                // Declared again (often in another part): the same unit, with anything new added to it
                graph.units[old].tags += tags
                graph.declared.insert(old)
                if old < known, renamed != nil || name != nil, graph.units[old].text != text { // so does "New name #short"
                    if byText[text] == nil { byText[text] = old; byLower[text.lowercased()] = old }
                    graph.units[old].text = text
                }
                if graph.units[old].text != text { graph.report.append("line \(number): #\(name!) is already “\(graph.units[old].text)”") }
                return old
            }
            graph.units.append(.init(text: text, name: name, tags: tags))
            let unit = graph.units.count - 1
            graph.declared.insert(unit)
            if let name { byName[name] = unit }
            if byText[text] == nil { byText[text] = unit } else { graph.report.append("line \(number): two units are called “\(text)”; link to them by #name") }
            if byLower[text.lowercased()] == nil { byLower[text.lowercased()] = unit }
            return unit
        }

        func find(_ raw: String) -> Int? {
            let s = unmask(clean(raw))
            if s.hasPrefix("#"), let unit = byName[String(s.dropFirst())] { return unit }
            return byText[s] ?? byLower[s.lowercased()]
        }

        mutating func resolve(_ raw: String, _ number: Int) -> Int {
            if let unit = find(raw) { return unit }
            let name = unmask(clean(raw))
            var hint = ""
            if name.count >= 4, let near = graph.units.map(\.text).filter({ abs($0.count - name.count) <= 3 })
                .map({ ($0, distance($0.lowercased(), name.lowercased())) }).min(by: { $0.1 < $1.1 }), near.1 <= max(1, name.count / 5) {
                hint = "; did you mean “\(near.0)”?"
            }
            graph.report.append("line \(number): “\(name)” was not declared, added as a new unit\(hint)")
            return declare(raw, number)
        }

        func distance(_ a: String, _ b: String) -> Int {
            let a = Array(a), b = Array(b)
            var row = Array(0...b.count)
            for i in a.indices {
                var next = [i + 1]
                for j in b.indices { next.append(min(row[j + 1] + 1, next[j] + 1, row[j] + (a[i] == b[j] ? 0 : 1))) }
                row = next
            }
            return row[b.count]
        }

        /// A comma list in which known names may hold commas themselves ("Books, Films, music and games"): longest first.
        func names(_ s: String) -> [String] {
            var rest = s.components(separatedBy: ",")[...], names: [String] = []
            while !rest.isEmpty {
                let take = (1...rest.count).last { find(rest.prefix($0).joined(separator: ",")) != nil } ?? 1
                names.append(clean(rest.prefix(take).joined(separator: ",")))
                rest = rest.dropFirst(take)
            }
            return names.filter { !$0.isEmpty }
        }

        // MARK: Places

        /// `in` nests; the others are rough positions beside another unit.
        static let placeWords: [(word: String, side: PlaceHint.Side?)] = [
            (" in ", nil), (" near ", .near), (" next to ", .near), (" beside ", .near),
            (" above ", .above), (" below ", .below), (" left of ", .left), (" right of ", .right),
        ]

        /// "A, B in Box" is a place only when Box is a known unit and so is at least one of the others.
        func placement(_ line: String) -> ([String], PlaceHint.Side?, Int)? {
            if find(line) != nil { return nil }
            for (word, side) in Self.placeWords where line.contains(word) {
                let parts = line.components(separatedBy: word)
                for cut in stride(from: parts.count - 1, to: 0, by: -1) {
                    guard let other = find(parts[cut...].joined(separator: word)) else { continue }
                    let units = names(parts[..<cut].joined(separator: word))
                    if units.contains(where: { find($0) != nil }) { return (units, side, other) }
                }
            }
            return nil
        }

        mutating func hint(_ unit: Int, _ side: PlaceHint.Side, of anchor: Int, _ number: Int) {
            var next: Int? = anchor
            while let n = next {
                if n == unit { graph.report.append("line \(number): “\(graph.units[unit].text)” cannot be placed beside itself, ignored"); return }
                next = graph.near[n]?.anchor
            }
            graph.near[unit] = .init(anchor: anchor, side: side)
        }

        mutating func put(_ unit: Int, in box: Int, _ number: Int) {
            var above: Int? = box
            while let a = above {
                if a == unit { graph.report.append("line \(number): “\(graph.units[unit].text)” cannot be inside itself, ignored"); return }
                above = graph.place[a]
            }
            if let old = graph.place[unit], old != box, unit >= known || graph.placed.contains(unit) {
                graph.report.append("line \(number): “\(graph.units[unit].text)” moved from “\(graph.units[old].text)” to “\(graph.units[box].text)” (one box only)")
            }
            graph.place[unit] = box
            graph.placed.insert(unit)
        }

        // MARK: Links

        /// `A, B -> C : wording`, also chained `A -> B -> C`. The first ": " after the first arrow starts the wording,
        /// unless it is part of a declared name.
        mutating func link(_ line: String, _ number: Int) {
            var ends: [[Int]] = [], arrows: [LinkArrowState] = [], wording = "", rest = " " + line + " "
            while let r = rest.range(of: Self.arrow, options: .regularExpression) {
                if !arrows.isEmpty, let colon = colon(in: rest), colon.lowerBound < r.lowerBound { break }
                let sign = clean(String(rest[r]))
                let left = sign.hasPrefix("<") || sign == "←", right = sign.hasSuffix(">") || sign == "→"
                arrows.append(sign == "↔" || (left && right) ? .both : right ? .target : left ? .source : .none)
                let list = names(clean(String(rest[..<r.lowerBound])))
                ends.append(list.map { resolve($0, number) })
                rest = " " + rest[r.upperBound...]
            }
            if let colon = colon(in: rest) { wording = unmask(clean(String(rest[colon.upperBound...]))); rest = String(rest[..<colon.lowerBound]) }
            let list = names(clean(rest))
            ends.append(list.map { resolve($0, number) })
            if ends.contains(where: \.isEmpty) { graph.report.append("line \(number): a link needs a unit on both sides, ignored"); return }
            for (k, arrow) in arrows.enumerated() {
                for a in ends[k] { for b in ends[k + 1] {
                    if a == b && ends[k].count + ends[k + 1].count > 2 { graph.report.append("line \(number): “\(graph.units[a].text)” is linked to itself, ignored"); continue }
                    graph.links.append(.init(from: a, to: b, arrow: arrow, wording: wording))
                } }
            }
        }

        func colon(in text: String) -> Range<String.Index>? {
            if find(text) != nil { return nil }
            var from = text.startIndex, first: Range<String.Index>?
            while let r = text.range(of: #"\s*:\s+|\s:"#, options: .regularExpression, range: from..<text.endIndex) {
                if first == nil { first = r }
                if find(String(text[..<r.lowerBound])) != nil { return r }
                from = r.upperBound
            }
            return first
        }
    }

    // MARK: - Graph → text

    /// Large maps are cut into parts: one per top-level box, links with the unit on their left, the rest last.
    static let partsFrom = 25

    /// Always the same text for the same map: units, then places, then links, one fact per line.
    public static func write(_ graph: MapGraph) -> String {
        func quoted(_ s: String) -> String {
            let risky = s.range(of: #"\s(in|near|next to|beside|above|below|left of|right of)\s|\s(<?[-=]+>?|→|↔|←)\s|^([-*•]\s|//|%%|>|#|```)|,|:\s|\s:|\s\[[^\]]+\]$|\s#[A-Za-z][\w-]*$"#, options: .regularExpression) != nil
            return risky && !s.contains("\"") ? "\"\(s)\"" : s
        }
        func reference(_ i: Int) -> String { graph.units[i].name.map { "#" + $0 } ?? quoted(graph.units[i].text) }
        func top(_ i: Int) -> Int { var i = i; while let box = graph.place[i] { i = box }; return i }
        func section(_ members: [Int]) -> String {
            let inside = Set(members)
            var blocks: [String] = []
            blocks.append(members.map { i in
                let unit = graph.units[i]
                let line = ([quoted(unit.text)] + (unit.name.map { ["#" + $0] } ?? []) + unit.tags.map { "[\($0)]" }).joined(separator: " ")
                return ([line] + unit.notes.map { "> " + $0 }).joined(separator: "\n")
            }.joined(separator: "\n"))
            let boxes = Dictionary(grouping: graph.units.indices.filter { graph.place[$0].map(inside.contains) ?? false }) { graph.place[$0]! }
            blocks.append(members.compactMap { box in boxes[box].map { $0.map(reference).joined(separator: ", ") + " in " + reference(box) } }.joined(separator: "\n"))
            let words: [PlaceHint.Side: String] = [.near: "near", .above: "above", .below: "below", .left: "left of", .right: "right of"]
            blocks.append(members.compactMap { i in graph.near[i].map { "\(reference(i)) \(words[$0.side]!) \(reference($0.anchor))" } }.joined(separator: "\n"))
            blocks.append(graph.links.filter { inside.contains($0.from) }.map { link in
                let sign = [LinkArrowState.none: "--", .target: "->", .source: "<-", .both: "<->"][link.arrow]!
                return "\(reference(link.from)) \(sign) \(reference(link.to))" + (link.wording.isEmpty ? "" : " : " + link.wording)
            }.joined(separator: "\n"))
            return blocks.filter { !$0.isEmpty }.joined(separator: "\n\n")
        }

        let title = graph.title.isEmpty ? "" : "# \(graph.title)\n\n"
        let boxes = graph.units.indices.filter { i in graph.place[i] == nil && graph.place.values.contains(i) }
        guard graph.units.count >= partsFrom, boxes.count > 1 else { return title + section(Array(graph.units.indices)) + "\n" }
        let members = Dictionary(grouping: graph.units.indices, by: top)
        var parts = boxes.map { "## \(graph.units[$0].text)\n\n" + section(members[$0]!) }
        let free = graph.units.indices.filter { !boxes.contains(top($0)) }
        if !free.isEmpty { parts.append("## On the canvas\n\n" + section(Array(free))) }
        return title + parts.joined(separator: "\n\n") + "\n"
    }

    /// The text of a map for an AI to read. What the text cannot carry follows as comments, because people give
    /// meaning to it: colours chosen by hand, web links, the order of a presentation, their marks.
    public static func text(of document: DocumentModel) -> String {
        let graph = graph(from: document), ids = document.nodeOrder.filter { document.nodes[$0] != nil }
        var asides: [String] = [], colours: [(String, [String])] = []
        for (i, id) in ids.enumerated() {
            guard let node = document.nodes[id] else { continue }
            let name = graph.units[i].name.map { "#" + $0 } ?? graph.units[i].text
            var plain = node
            plain.hasOwnLook = false
            LookTable.current.restyle(&plain)
            if !node.isTextNote, node.fillColorHex.uppercased() != plain.fillColorHex.uppercased() {
                if let k = colours.firstIndex(where: { $0.0 == node.fillColorHex.uppercased() }) { colours[k].1.append(name) } else { colours.append((node.fillColorHex.uppercased(), [name])) }
            }
            if let resource = node.resource, !resource.isEmpty { asides.append("Link of “\(name)”: \(resource)") }
        }
        asides += colours.map { "Colour \($0.0) chosen by hand: " + $0.1.joined(separator: ", ") }
        for pathway in document.pathways where !pathway.entries.isEmpty {
            let steps = pathway.entries.compactMap { entry in ids.firstIndex(of: entry.nodeID).map { graph.units[$0].text } }
            asides.append("Presentation “\(pathway.title)”: " + steps.joined(separator: " → "))
        }
        asides += MapChanges.marks(in: document).flatMap(\.sentences).map { "Marked by the person: " + $0 }
        guard !asides.isEmpty else { return write(graph) }
        return write(graph) + "\n" + (["Also in the map, not part of the text:"] + asides).map { "// " + $0.replacingOccurrences(of: "\n", with: " ") }.joined(separator: "\n") + "\n"
    }

    // MARK: - Graph ↔ document

    /// A new, laid-out map. Nesting deeper than LiteVUE allows is flattened and reported.
    public static func document(from source: MapGraph) -> (document: DocumentModel, report: [String]) {
        var graph = source
        graph.report += LookTable.current.problems.map { "Looks.txt, " + $0 }
        func depth(_ i: Int) -> Int { var d = 0, i = i; while let box = graph.place[i] { d += 1; i = box }; return d }
        for i in graph.units.indices {
            while depth(i) > FontLevel.maxNestingDepth, let box = graph.place[i], let above = graph.place[box] {
                graph.report.append("“\(graph.units[i].text)” is nested too deep, moved up into “\(graph.units[above].text)”")
                graph.place[i] = above
            }
        }
        var document = DocumentModel(title: graph.title.isEmpty ? "Untitled Concept Map" : graph.title)
        let ids = graph.units.map { _ in UUID() }, boxes = Set(graph.place.values)
        for (i, unit) in graph.units.enumerated() {
            let node = node(for: unit, id: ids[i], parent: graph.place[i].map { ids[$0] }, isBox: boxes.contains(i),
                            near: graph.near[i].map { PlaceHint(anchorID: ids[$0.anchor], side: $0.side) })
            document.nodes[node.id] = node
            document.nodeOrder.append(node.id)
        }
        for i in graph.units.indices { if let box = graph.place[i] { document.nodes[ids[box]]?.childIDs.append(ids[i]) } }
        for (i, id) in ids.enumerated() where graph.place[i] == nil && boxes.contains(i) { ContainmentEngine.applyNestingFonts(rootID: id, in: &document) }
        for id in ids {
            guard let node = document.nodes[id], !node.isContainer else { continue }
            let size = LayoutEngine.fittingSize(for: node)
            document.nodes[id]?.width = size.width
            document.nodes[id]?.height = size.height
        }
        for link in graph.links {
            let model = LinkModel(label: link.wording, sourceNodeID: ids[link.from], targetNodeID: ids[link.to], arrowState: link.arrow)
            document.links[model.id] = model
            document.linkOrder.append(model.id)
        }
        LayoutEngine.layoutMap(in: &document)
        return (document, graph.report)
    }

    /// One unit as LiteVUE stores it, not sized or placed yet.
    static func node(for unit: MapGraph.Unit, id: UUID = UUID(), parent: UUID? = nil, isBox: Bool = false, near: PlaceHint? = nil) -> NodeModel {
        let isNote = unit.tags.contains("note"), words = words(of: unit, asNote: isNote)
        var node = NodeModel(id: id, label: words.label, notes: words.notes, x: 0, y: 0, strokeWidth: 1.75, parentID: parent, isContainer: isBox)
        node.shortName = unit.name
        node.placeHint = near
        if isNote {
            node.isTextNote = true
            node.shape = .rectangle
            node.fontSize = 11
            node.strokeWidth = 0.75
            node.fillColorHex = LookTable.current.noteFill
            node.strokeColorHex = "#475569"
            node.textColorHex = LookTable.isLight(node.fillColorHex) ? "#713F12" : "#FEF08A"
        }
        node.tags = LookTable.current.normalized(unit.tags).filter { $0 != "note" }
        LookTable.current.restyle(&node)
        return node
    }

    /// Label and note text. A text note keeps everything in its label, whose first line is the title.
    static func words(of unit: MapGraph.Unit, asNote: Bool) -> (label: String, notes: String) {
        guard asNote else { return (unit.text, unit.notes.joined(separator: "\n")) }
        return ((["# " + unit.text] + unit.notes.map { $0.hasPrefix("- ") ? "• " + $0.dropFirst(2) : $0 }).joined(separator: "\n"), "")
    }

    /// The meaning of a map, without its positions. Units that share a label get a short name so links stay clear.
    public static func graph(from document: DocumentModel) -> MapGraph {
        var graph = MapGraph()
        graph.title = document.title.replacingOccurrences(of: "\n", with: " ")
        let ids = document.nodeOrder.filter { document.nodes[$0] != nil }
        let index = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })
        var taken = Set(ids.compactMap { document.nodes[$0]?.shortName }), seen = Set<String>(), counter = 1
        for id in ids {
            guard let node = document.nodes[id] else { continue }
            var lines = node.label.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            var notes = node.notes.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            var tags = node.tags
            if node.isTextNote, !lines.isEmpty { // a note's first line names it, the rest is what it says
                notes = lines.dropFirst().map { $0.replacingOccurrences(of: #"^•\s*"#, with: "- ", options: .regularExpression) } + notes
                lines = [lines[0].replacingOccurrences(of: #"^(#+|•)\s*"#, with: "", options: .regularExpression)]
                tags.append("note")
            }
            let text = lines.isEmpty ? "Untitled" : lines.joined(separator: " ")
            var name = node.shortName
            if !seen.insert(text).inserted, name == nil {
                repeat { counter += 1 } while taken.contains("u\(counter)")
                name = "u\(counter)"; taken.insert(name!)
            }
            graph.units.append(.init(text: text, name: name, tags: LookTable.current.normalized(tags), notes: notes))
        }
        for (i, id) in ids.enumerated() { if let box = document.nodes[id]?.parentID.flatMap({ index[$0] }) { graph.place[i] = box } }
        for (i, id) in ids.enumerated() {
            if let hint = document.nodes[id]?.placeHint, let anchor = index[hint.anchorID] { graph.near[i] = .init(anchor: anchor, side: hint.side) }
        }
        for link in document.linkOrder.compactMap({ document.links[$0] }) {
            guard let a = index[link.sourceNodeID], let b = index[link.targetNodeID] else { continue }
            let wording = link.label.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            graph.links.append(.init(from: a, to: b, arrow: link.arrowState, wording: wording))
        }
        return graph
    }
}

/// The part of Mermaid's flowchart that says something about meaning; styling is skipped and reported.
enum MermaidReader {
    static func read(_ text: String) -> MapGraph {
        var graph = MapGraph(), ids: [String: Int] = [:], open: [Int] = [], skipped = 0
        func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
        func label(_ s: String) -> String {
            clean(s.replacingOccurrences(of: #"<br\s*/?>"#, with: " ", options: .regularExpression)).trimmingCharacters(in: CharacterSet(charactersIn: "\"`"))
        }
        func unit(_ raw: String) -> Int? {
            let s = clean(raw).replacingOccurrences(of: #":::[\w-]+$"#, with: "", options: .regularExpression)
            guard let r = s.range(of: #"^[^\s\[\](){}<>|]+"#, options: .regularExpression) else { return nil }
            let id = String(s[r]), body = clean(String(s[r.upperBound...]))
            var tags: [String] = []
            if body.hasPrefix("{") && !body.hasPrefix("{{") { tags = ["decision"] }
            let text = label(body.trimmingCharacters(in: CharacterSet(charactersIn: "[](){}>/\\ ")))
            if let known = ids[id] {
                if !text.isEmpty { graph.units[known].text = text; graph.units[known].tags = tags }
                return known
            }
            graph.units.append(.init(text: text.isEmpty ? id : text, tags: tags))
            ids[id] = graph.units.count - 1
            if let box = open.last { graph.place[graph.units.count - 1] = box }
            return graph.units.count - 1
        }
        let arrow = #"\s*(<?(?:-->|---|-\.->|-\.-|==>|===|--[xo]))\s*(\|[^|]*\|)?\s*"#
        for (index, raw) in text.components(separatedBy: "\n").enumerated() {
            var line = clean(raw)
            while line.hasSuffix(";") { line.removeLast() }
            if line.isEmpty || line.hasPrefix("%%") || line.range(of: #"^(flowchart|graph|direction)\b"#, options: .regularExpression) != nil { continue }
            if line.range(of: #"^(classDef|class|style|linkStyle|click)\s"#, options: .regularExpression) != nil { skipped += 1; continue }
            if line == "end" { _ = open.popLast(); continue }
            if line.hasPrefix("subgraph") {
                let rest = clean(String(line.dropFirst("subgraph".count)))
                // `subgraph id[Title]`, or `subgraph Some title` where the title is also the id
                let hasID = rest.range(of: #"^[\w-]+\s*\["#, options: .regularExpression) != nil
                if hasID { if let box = unit(rest) { open.append(box) } } else {
                    let title = label(rest)
                    graph.units.append(.init(text: title.isEmpty ? "Group \(index + 1)" : title))
                    let box = graph.units.count - 1
                    ids[title] = box
                    if let above = open.last { graph.place[box] = above }
                    open.append(box)
                }
                continue
            }
            // `A -- words --> B` is the same as `A -->|words| B`
            line = line.replacingOccurrences(of: #"\s(?:--|==)\s+([^|]+?)\s+(-->|---|==>)"#, with: " $2|$1|", options: .regularExpression)
            line = line.replacingOccurrences(of: #"\s-\.\s+([^|]+?)\s+\.->"#, with: " -.->|$1|", options: .regularExpression)
            var previous: [Int] = [], state = LinkArrowState.target, wording = ""
            while true {
                let r = line.range(of: arrow, options: .regularExpression)
                let side = String(r.map { line[..<$0.lowerBound] } ?? line[...])
                let current = side.components(separatedBy: " & ").compactMap(unit)
                if current.isEmpty { graph.report.append("line \(index + 1): not understood, skipped"); break }
                for a in previous { for b in current where a != b || previous.count + current.count == 2 { graph.links.append(.init(from: a, to: b, arrow: state, wording: wording)) } }
                guard let r else { break }
                let sign = String(line[r]), pipes = sign.components(separatedBy: "|")
                state = pipes[0].contains("<") ? .both : pipes[0].contains(">") ? .target : .none
                wording = pipes.count > 1 ? label(pipes[1]) : ""
                previous = current
                line = String(line[r.upperBound...])
            }
        }
        // Mermaid tells units apart by id, LiteVUE by name: keep the id only where two names are equal
        for (_, same) in Dictionary(grouping: graph.units.indices, by: { graph.units[$0].text }) where same.count > 1 {
            for (id, unit) in ids where same.contains(unit) && id.range(of: #"^[A-Za-z][\w-]*$"#, options: .regularExpression) != nil { graph.units[unit].name = id }
        }
        if skipped > 0 { graph.report.append("\(skipped) Mermaid styling line(s) skipped: LiteVUE draws looks from meaning") }
        return graph
    }
}
