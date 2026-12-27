import CoreGraphics
import Foundation

/// Test domains 59–63: meaning → look, the text language, Mermaid, automatic layout, and the in-app actions on them.
@MainActor
func runMapLanguageTests(_ check: (Bool, String) -> Void) {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let read = MapLanguage.read
    func names(_ g: MapGraph) -> [String] { g.units.map(\.text) }
    func says(_ g: MapGraph, _ words: String) -> Bool { g.report.contains { $0.contains(words) } }
    func unit(_ d: DocumentModel, _ label: String) -> NodeModel { d.nodes.values.first { $0.label == label || $0.label.hasPrefix("# " + label) }! }

    // MARK: 59
    print("\n--- Testing 59: Title Band & Meaning → Look Table ---")
    do {
        for font in [6, 10, 14, 20] as [CGFloat] {
            let box = NodeModel(label: "Title", width: 300, height: 200, fontSize: font, isContainer: true)
            let band = ContainmentEngine.headerBandHeight(for: box)
            check(band == ContainmentEngine.effectiveHeaderHeight(for: box), "\(Int(font)) pt title: drawn band and layout header agree (\(band) pt)")
            check(band >= font * 1.2 && band <= max(22, font * 1.25 + 9), "\(Int(font)) pt title: band is the title plus a small margin")
        }
        check(ContainmentEngine.headerBandHeight(for: NodeModel(label: "Title", width: 300, height: 200, isContainer: true)) <= 26, "A 14 pt title band is at most 26 pt (it was 35)")

        let table = LookTable(LookTable.standard)
        check(table.problems.isEmpty, "The built-in look table reads without problems")
        check(table.tags(in: "kind") == ["start", "end", "decision", "idea", "note"] && table.tags(in: "status") == ["todo", "doing", "done", "blocked"], "Tags: 5 kinds, 4 statuses")
        let own = LookTable("done status - #00AA00\nrisk status - #FFAA00\nbroken line", over: table)
        check(own.group(of: "risk") == "status" && own.tags(in: "status").count == 5, "One line adds a tag")
        check(own.problems.count == 1 && own.looks.count == table.looks.count + 1, "A broken line is reported and changes nothing else")

        LookTable.current = table
        var map = MapLanguage.document(from: read("Ship [done]\nAsk [decision] [todo]")).document
        check(unit(map, "Ship").tags == ["done"] && unit(map, "Ship").fillColorHex == "#BBF7D0", "Meaning is stored, look follows")
        check(unit(map, "Ask").shape == .diamond && unit(map, "Ask").fillColorHex == "#E2E8F0", "Kind sets the shape, status the colour")
        var painted = unit(map, "Ask"); painted.fillColorHex = "#123456"; painted.hasOwnLook = true; map.nodes[painted.id] = painted
        let saved = try! map.toJSONData()
        LookTable.current = own
        let reopened = try! DocumentModel.fromJSONData(saved)
        check(unit(reopened, "Ship").fillColorHex == "#00AA00", "A changed table recolours an old map when it opens")
        check(unit(reopened, "Ask").fillColorHex == "#123456", "A unit coloured by hand keeps its colour")
        LookTable.current = table
        check(try! DocumentModel.fromJSONData(saved) == map, "Tags, own look and short names survive save and open")

        let vm = CanvasViewModel(document: MapLanguage.document(from: read("A unit with a longer name")).document)
        let id = vm.document.nodeOrder[0]
        vm.setTag(id: id, group: "kind", to: "decision"); vm.setTag(id: id, group: "status", to: "done")
        check(vm.document.nodes[id]!.tags == ["decision", "done"] && vm.document.nodes[id]!.shape == .diamond, "setTag keeps the other group")
        vm.setTag(id: id, group: "kind", to: nil)
        check(vm.document.nodes[id]!.tags == ["done"] && vm.document.nodes[id]!.shape == .roundedRect && vm.document.nodes[id]!.fillColorHex == "#BBF7D0", "Removing the kind keeps the status")
        vm.updateNodeColor(id: id, fillColorHex: "#3B82F6")
        check(vm.document.nodes[id]!.hasOwnLook && vm.document.nodes[id]!.tags == ["done"], "Recolouring by hand keeps the meaning")
        vm.undo(); vm.undo(); vm.undo(); vm.undo()
        check(vm.document.nodes[id]!.tags.isEmpty, "Each tag change is one undo step")
    }

    // MARK: 60
    print("\n--- Testing 60: Map Text, Three Kinds of Line ---")
    do {
        var g = read("Idea")
        check(names(g) == ["Idea"] && says(g, "no links and no box"), "An orphan is valid and mentioned")
        g = read("A -> B -> C")
        check(names(g) == ["A", "B", "C"] && g.links.count == 2, "Links alone make a map")
        g = read("Step 1 -> Step 2 -> Step 3")
        check(g.units.count == 3, "Similar names are never merged")
        g = read("Payment\nBank\nPaymnt -> Bank")
        check(g.units.count == 3 && says(g, "did you mean “Payment”"), "A typo is asked about, not guessed")
        g = read("A\nB\nC\nA -> B, C : feeds")
        check(g.links.count == 2 && g.links.allSatisfy { $0.wording == "feeds" }, "One line can link to several units")
        g = read("Terms, fees\nBank\nTerms, fees -> Bank")
        check(g.units.count == 2 && g.links.count == 1, "A comma inside a declared name is part of the name")
        g = read("Step 1: plan\nStep 2: do\nStep 1: plan -> Step 2: do : leads to")
        check(g.units.count == 2 && g.links.first?.wording == "leads to", "A colon inside a declared name is part of the name")
        g = read("A\nB\nA -> B : see https://x.io/a -> then c")
        check(g.links.count == 1 && g.links[0].wording == "see https://x.io/a -> then c", "Wording may hold a web address and an arrow")
        g = read("A\nB\nA <-> B\nA -- B\nA <- B\nA --> B\nA → B")
        check(g.links.map(\.arrow) == [.both, .none, .source, .target, .target], "All arrow forms")
        g = read("Box\nA\nB\nA, B in Box\nA -> B")
        check(g.place == [1: 0, 2: 0] && g.links.count == 1, "Place and link are independent")
        check(read("Box\n  A\n    A1\n  B").place == read("Box\nA\nA1\nB\nA, B in Box\nA1 in A").place, "Indentation reads the same as “in”")
        g = read("Sign in page\nUser logs in\nHouse near lake\nSign in page -> User logs in")
        check(g.units.count == 3 && g.place.isEmpty && g.near.isEmpty && g.links.count == 1, "Names that contain “in” or “near” stay names")
        g = read("Shop\nCatalog in Shop\nPage in Catalog\nBank\nPage -> Bank : asks")
        check(g.units.map(\.text) == ["Shop", "Bank", "Catalog", "Page"] && g.place == [2: 0, 3: 2] && says(g, "“Catalog” was not declared"), "“Catalog in Shop” with only Shop declared adds Catalog inside it, and says so")
        g = read("A\nB\nA in B\nB in A")
        check(g.place == [0: 1] && says(g, "cannot be inside itself"), "Nesting stays a tree")
        g = read("A\nB\nC\nA in B\nA in C")
        check(g.place == [0: 2] && says(g, "one box only"), "Two boxes: the last wins and is reported")
        g = read("A [todo] [done]\nB [green]\nC [Decision]")
        check(g.units.map(\.tags) == [["done"], [], ["decision"]] && names(g)[1] == "B [green]" && says(g, "[green] is not a tag"), "Tags: one per group, unknown words stay text")
        g = read("// a comment\nA\n%% another\nB // not a comment\nA -> B // not a comment : x")
        check(names(g) == ["A", "B // not a comment"], "Comments are whole lines only")
        g = read("Start #one\nStart #two\nBank\n#one -> Bank\n#two -> Bank")
        check(g.units.count == 3 && Set(g.links.map(\.from)) == [0, 1], "Two units may share a label if they have short names")
        g = read("\"A -> B in C\"\nD\n\"A -> B in C\" -> D : is")
        check(names(g) == ["A -> B in C", "D"] && g.links.count == 1, "Quotes protect a name that looks like syntax")
        g = read("Here is the map:\n```litevue\n用户\n订单\n用户 -> 订单 : 提交\n```\nHope it helps!")
        check(names(g) == ["用户", "订单"] && g.links[0].wording == "提交", "Only the fenced block is read; any language works")
        g = read("# Shop\n- A\n- B [done]\n- A -> B")
        check(g.title == "Shop" && names(g) == ["A", "B"] && g.links.count == 1, "Markdown title and bullets")

        g = read("Pay\nWhy? [note]\n> - 4% fail\n> Retry once\nWhy? near Pay\nBox\nPay in Box\nLog\nLog left of Pay\nPay above Log")
        check(g.near[1] == .init(anchor: 0, side: .near) && g.near[3] == .init(anchor: 0, side: .left), "Rough positions are read")
        check(g.near[0] == nil && says(g, "beside itself"), "Positions cannot run in a circle")
        check(g.place[1] == g.place[0] && g.place[1] != nil, "A note joins the box of the unit it is near")
        check(says(g, "“Log” is outside the box of “Pay”") && g.place[3] == nil, "Any other unit stays outside, and that is mentioned")
        let note = MapLanguage.document(from: g).document.nodes.values.first { $0.isTextNote }
        check(note?.label == "# Why?\n• 4% fail\nRetry once", "[note] becomes a LiteVUE text note")

        // Where a line sits never changes the meaning
        let lines = ["Cart", "Payment", "Bank", "Checkout", "Tip [note]", "Cart, Payment in Checkout", "Tip near Bank", "Cart -> Payment : leads to", "Payment -> Bank : asks", "Bank -> Cart"]
        func facts(_ g: MapGraph) -> Set<String> {
            var f = Set(g.units.map { "u \($0.text) \($0.tags)" })
            for (a, b) in g.place { f.insert("p \(g.units[a].text) \(g.units[b].text)") }
            for (a, n) in g.near { f.insert("n \(g.units[a].text) \(n.side) \(g.units[n.anchor].text)") }
            for l in g.links { f.insert("l \(g.units[l.from].text) \(g.units[l.to].text) \(l.wording) \(l.arrow)") }
            return f
        }
        var random = SeededRandom(seed: 7), same = true
        for _ in 0..<60 {
            var shuffled = lines.shuffled(using: &random)
            shuffled.insert("## Part", at: Int.random(in: 0...shuffled.count, using: &random))
            if facts(read(shuffled.joined(separator: "\n"))) != facts(read(lines.joined(separator: "\n"))) { same = false }
        }
        check(same, "60 shuffled orders with a part heading give the same map")
    }

    // MARK: 61
    print("\n--- Testing 61: Text ↔ Saved Map, Large Maps in Parts ---")
    do {
        func throughFile(_ g: MapGraph) -> MapGraph {
            let data = try! MapLanguage.document(from: g).document.toJSONData()
            return MapLanguage.graph(from: try! DocumentModel.fromJSONData(data))
        }
        func same(_ a: MapGraph, _ b: MapGraph) -> Bool { a.title == b.title && a.units == b.units && a.links == b.links && a.place == b.place && a.near == b.near }
        let shop = read("# Shop\nCustomer [start]\nCheckout\nCart\nCard valid? [decision] [done]\nWhy [note]\n> - Reason one\n> Reason two\nPay #pay\n> Shown in the unit\nCart, Card valid?, Why in Checkout\nWhy right of Cart\nCustomer -> Cart : adds items to\nCart <-> #pay\nCard valid? -- Cart : if no, returns to")
        check(same(shop, throughFile(shop)), "Text → saved .lvue → text keeps units, tags, notes, places, positions and links")
        let text = MapLanguage.write(shop)
        check(same(shop, read(text)) && MapLanguage.write(read(text)) == text, "The written text reads back the same, and is stable")
        check(text.contains("Cart, Card valid?, Why in Checkout") && !text.contains("\n  "), "Nesting is written as “in”, never as indentation")

        let tricky = ["Sign in page", "Terms, fees", "Step 1: plan", "A -> B", "> quote", "# hash", "- dash", "// slash", "Array [done]", "Go #now", "near miss", "X in Y"]
        var odd = MapGraph()
        odd.units = tricky.map { .init(text: $0) }
        for i in 1..<tricky.count { odd.links.append(.init(from: i - 1, to: i, arrow: .target, wording: "then")); if i > 6 { odd.place[i] = 0 } }
        let back = read(MapLanguage.write(odd))
        check(back.units == odd.units && back.links == odd.links && back.place == odd.place, "Names that look like syntax survive (\(names(back).count) of \(tricky.count))")

        let showcase = try! DocumentModel.fromJSONData(Data(contentsOf: root.appendingPathComponent("examples/LiteVUE_Showcase.lvue")))
        let sg = MapLanguage.graph(from: showcase), again = read(MapLanguage.write(sg))
        check(again.units == sg.units && again.links == sg.links && again.place == sg.place, "The shipped showcase map survives as text")

        var twins = DocumentModel(title: "Twins")
        for i in 0..<3 { let n = NodeModel(label: "Start", x: CGFloat(i) * 200); twins.nodes[n.id] = n; twins.nodeOrder.append(n.id) }
        let l = LinkModel(sourceNodeID: twins.nodeOrder[2], targetNodeID: twins.nodeOrder[0]); twins.links[l.id] = l; twins.linkOrder = [l.id]
        let tg = read(MapLanguage.write(MapLanguage.graph(from: twins)))
        check(tg.units.count == 3 && tg.links.first?.from == 2 && tg.links.first?.to == 0, "Units drawn with the same label get short names")

        // A large map: each part can be read on its own
        var big = MapGraph()
        for b in 0..<5 {
            big.units.append(.init(text: "Service \(b)")); let box = big.units.count - 1
            for k in 0..<8 { big.units.append(.init(text: "Part \(b).\(k)")); big.place[big.units.count - 1] = box; if k > 0 { big.links.append(.init(from: box + k, to: box + k + 1, arrow: .target, wording: "feeds")) } }
        }
        for b in 1..<5 { big.links.append(.init(from: (b - 1) * 9 + 8, to: b * 9 + 1, arrow: .target, wording: "calls")) }
        big.units.append(.init(text: "Outside"))
        let bigText = MapLanguage.write(big)
        let sections = bigText.components(separatedBy: "\n## ")
        check(bigText.components(separatedBy: "## ").count == 7, "45 units in 5 boxes are written as 5 parts and the free units")
        check(sections.dropFirst().allSatisfy { part in
            let own = Set(part.components(separatedBy: "\n"))
            return part.components(separatedBy: "\n").filter { $0.contains(" -> ") }.allSatisfy { own.contains($0.components(separatedBy: " -> ")[0]) }
        }, "Every link sits in the part of the unit on its left")
        let bigBack = read(bigText)
        check(Set(names(bigBack)) == Set(names(big)) && bigBack.links.count == big.links.count && bigBack.place.count == big.place.count, "Reading the parts gives the whole map")

        var deep = "L0"; for i in 1...7 { deep += "\n" + String(repeating: "  ", count: i) + "L\(i)" }
        let d = MapLanguage.document(from: read(deep))
        check(ContainmentEngine.validateTree(in: d.document).isValid && d.document.nodes.keys.allSatisfy { ContainmentEngine.nestingDepth(of: $0, in: d.document) <= FontLevel.maxNestingDepth }
              && d.report.contains { $0.contains("too deep") }, "Nesting beyond the limit is flattened and reported")
    }

    // MARK: 62
    print("\n--- Testing 62: Mermaid ---")
    do {
        let g = read("""
        flowchart LR
          customer([Customer]) -->|adds items to| cart[Cart]
          subgraph checkout[Checkout]
            cart -- leads to --> valid{Card valid?}
            pay["Pay (card)"]
          end
          subgraph Back office
            a[Start] & b[Start] --> bank[(Bank)]
          end
          valid -.->|no| pay ==> bank
          bank <--> customer
          classDef x fill:#f00;
          class cart x
        """)
        let map = names(g)
        check(Set(map) == ["Customer", "Cart", "Checkout", "Card valid?", "Pay (card)", "Back office", "Start", "Bank"], "Units and subgraphs: \(map)")
        check(g.links.count == 7 && g.links[0].wording == "adds items to" && g.links[1].wording == "leads to", "Both label styles, chains and “&” (\(g.links.count) links)")
        check(g.units.first { $0.text == "Card valid?" }?.tags == ["decision"], "A {diamond} is a decision")
        check(g.links.last?.arrow == .both && g.place.count == 5, "Two-way arrows and nesting (\(g.place.count) placed)")
        check(g.units.filter { $0.text == "Start" }.compactMap(\.name).sorted() == ["a", "b"], "Equal labels keep their Mermaid ids as short names")
        check(says(g, "styling line"), "Skipped styling is reported")
        check(MapLanguage.isCertainlyMap("graph TD\nA-->B") && !MapLanguage.isCertainlyMap("graph theory is fun\nA -> B") && !MapLanguage.isCertainlyMap("Buy milk -> today"), "Only certain maps are drawn by an ordinary paste")
        check(read("graph TD;\nA-->B;\nA-->C;").links.count == 2, "Compact Mermaid with semicolons")
    }

    // MARK: 63
    print("\n--- Testing 63: Automatic Layout ---")
    do {
        func good(_ d: DocumentModel) -> Bool {
            let q = LayoutEngine.quality(of: d)
            return q.overlappingUnits == 0 && q.unitsOutsideTheirBox == 0 && ContainmentEngine.validateTree(in: d).isValid
        }
        var random = SeededRandom(seed: 42), solid = true, repeats = true, through = 0, links = 0, clashes = 0, worst: CGFloat = 1, slowest = 0.0
        for round in 0..<60 {
            let n = Int.random(in: 2...45, using: &random)
            var g = MapGraph()
            for i in 0..<n {
                g.units.append(.init(text: "Unit \(i) " + String(repeating: "word ", count: Int.random(in: 0...4, using: &random)), tags: i % 9 == 0 ? ["decision"] : i % 11 == 0 ? ["note"] : []))
                if i > 3, Int.random(in: 0..<3, using: &random) == 0 { g.place[i] = Int.random(in: 0..<min(i, 6), using: &random) }
                if i > 5, Int.random(in: 0..<8, using: &random) == 0 { g.near[i] = .init(anchor: Int.random(in: 0..<i, using: &random), side: PlaceHint.Side.allCases.randomElement(using: &random)!) }
            }
            for _ in 0..<(n * 5 / 4) {
                let a = Int.random(in: 0..<n, using: &random), b = Int.random(in: 0..<n, using: &random)
                if a != b { g.links.append(.init(from: a, to: b, arrow: .target, wording: Bool.random(using: &random) ? "relates to" : "")) }
            }
            let start = Date()
            let one = MapLanguage.document(from: g).document
            slowest = max(slowest, Date().timeIntervalSince(start))
            if !good(one) { solid = false; print("    round \(round): \(LayoutEngine.quality(of: one))") }
            let two = MapLanguage.document(from: g).document
            if one.nodeOrder.map({ one.nodes[$0]!.rect }) != two.nodeOrder.map({ two.nodes[$0]!.rect }) { repeats = false }
            let q = LayoutEngine.quality(of: one)
            through += q.linksThroughBoxes; clashes += q.labelClashes; links += g.links.count
            worst = max(worst, max(q.size.width / max(q.size.height, 1), q.size.height / max(q.size.width, 1)))
        }
        check(solid, "60 random maps: no overlapping units, every unit inside its box")
        check(repeats, "The same map is always drawn the same way")
        print("    random maps (deliberately tangled): \(links) links, \(through) unit crossings, \(clashes) label touches, longest side ratio \(String(format: "%.1f", worst)), slowest \(Int(slowest * 1000)) ms")

        // Maps shaped like real ones
        func realistic(_ boxes: Int, _ each: Int) -> MapGraph {
            var g = MapGraph()
            for b in 0..<boxes {
                g.units.append(.init(text: "Service \(b)")); let box = g.units.count - 1
                for k in 0..<each { g.units.append(.init(text: "Step \(b).\(k)")); g.place[box + 1 + k] = box; if k > 0 { g.links.append(.init(from: box + k, to: box + 1 + k, arrow: .target, wording: k % 2 == 0 ? "feeds" : "")) } }
                if b > 0 { g.links.append(.init(from: (b - 1) / 2 * (each + 1), to: box, arrow: .target, wording: "calls")) }
            }
            return g
        }
        for (boxes, each) in [(3, 4), (8, 6), (25, 11)] {
            let g = realistic(boxes, each), start = Date(), d = MapLanguage.document(from: g).document, time = Date().timeIntervalSince(start)
            let q = LayoutEngine.quality(of: d)
            check(good(d) && q.linksThroughBoxes * 100 <= g.links.count, "\(g.units.count) units, \(g.links.count) links: clean, under 1% of links cross a unit (\(q.linksThroughBoxes) crossings, \(q.labelClashes) label touches, \(Int(q.size.width))×\(Int(q.size.height)), \(Int(time * 1000)) ms)")
            check(time < 3, "\(g.units.count) units are laid out in under 3 s")
        }
        let hub = read("Hub\n" + (1...40).map { "Hub -> Leaf \($0)" }.joined(separator: "\n"))
        let hq = LayoutEngine.quality(of: MapLanguage.document(from: hub).document)
        check(hq.overlappingUnits == 0 && max(hq.size.width, hq.size.height) / min(hq.size.width, hq.size.height) < 4, "A unit linked to 40 others is not drawn as one long strip (\(Int(hq.size.width))×\(Int(hq.size.height)))")

        for (word, test) in [("above", { $0.maxY <= $1.minY }), ("below", { $0.minY >= $1.maxY }), ("left of", { $0.maxX <= $1.minX }), ("right of", { $0.minX >= $1.maxX })] as [(String, (CGRect, CGRect) -> Bool)] {
            let d = MapLanguage.document(from: read("A\nB\nC\nN [note]\n> text\nA -> B -> C\nN \(word) B")).document
            let n = unit(d, "N").rect, b = unit(d, "B").rect
            check(test(n, b) && hypot(n.midX - b.midX, n.midY - b.midY) < 170, "“\(word)” puts the note there, close by")
        }
        let near = MapLanguage.document(from: read("A\nB\nC\nN [note]\n> text\nA -> B -> C\nN near B")).document
        let spots = ["A", "B", "C"].map { unit(near, $0).center.distance(to: unit(near, "N").center) }
        let closest = spots.firstIndex(of: spots.min()!) == 1 ? "B" : "?"
        check(closest == "B", "“near” keeps a note closest to its unit")
        // Placing linked units by hand must leave room for the words between them (AI test, 2026-12-25)
        for side in ["below", "above", "left of", "right of", "near"] {
            let placed = MapLanguage.document(from: read("A\nB\nB \(side) A\nA -> B : passes damaged books to")).document
            check(LayoutEngine.quality(of: placed).labelClashes == 0, "“B \(side) A” on linked units leaves room for the link's words")
        }

        // In the app
        let vm = CanvasViewModel()
        let first = vm.addNode(at: CGPoint(x: 300, y: 300), label: "Mine"), before = vm.document
        let report = vm.insertMap(fromText: "Box\nA\nB\nA, B in Box\nA -> B : feeds\nN\nN near A")
        check(report != nil && vm.document.nodes.count == 5 && vm.document.nodes[first] == before.nodes[first], "Text is added beside existing work, which does not move")
        check(LayoutEngine.quality(of: vm.document).overlappingUnits == 0 && vm.selectedNodeIDs.count == 4, "The added map lands on free space, selected")
        vm.undo()
        check(vm.document == before && vm.insertMap(fromText: "  \n") == nil, "One undo removes it; empty text does nothing")
        vm.redo(); vm.selectedNodeIDs = []
        vm.autoLayoutSelected()
        let box = unit(vm.document, "Box")
        for id in box.childIDs { vm.document.nodes[id]!.x += CGFloat.random(in: 0...40, using: &random) }
        let corner = CGPoint(x: box.x, y: box.y)
        vm.autoLayoutContainer(id: box.id)
        check(good(vm.document) && abs(unit(vm.document, "Box").x - corner.x) < 0.5 && abs(unit(vm.document, "Box").y - corner.y) < 0.5, "Laying out a linked box keeps the box where it is")
        let hand = vm.document.linkOrder[0]
        vm.updateLinkCurvature(id: hand, offset: 77)
        vm.autoLayoutMap()
        check(good(vm.document) && vm.document.links[hand]!.curvatureOffset == 77, "Whole-map layout leaves a hand-shaped curve alone")
        check(vm.mapText.contains("A -> B : feeds"), "The open map can be copied as text")

        // The command line used by AIs
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("litevue-test-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let input = dir.appendingPathComponent("m.txt").path, png = dir.appendingPathComponent("m.png").path, lvue = dir.appendingPathComponent("m.lvue").path
        try! "A\nB\nA -> B : feeds\nCc -> A".write(toFile: input, atomically: true, encoding: .utf8)
        let drawn = MapCommand.run(["draw", input, png, lvue])
        check(drawn?.ok == true && FileManager.default.fileExists(atPath: png) && drawn!.output.contains("“Cc” was not declared"), "draw writes a picture and says what to check")
        check(MapCommand.run(["draw", input, png, lvue])?.ok == false, "draw never overwrites an existing map")
        check(MapCommand.run(["text", lvue])?.output.contains("A -> B : feeds") == true, "text reads the map file back")
        check(MapCommand.run([]) == nil && MapCommand.run(["-psn_0_1"]) == nil && MapCommand.run(["/tmp/x.lvue"]) == nil, "Normal launches are not commands")
        check(MapCommand.run(["bogus"])?.ok == false && MapCommand.run(["help"])?.output.contains("Usage") == true, "A mistyped command prints help and never opens the app")
        let skill = (try? String(contentsOf: root.appendingPathComponent("LiteVUE/Resources/litevue-map/SKILL.md"), encoding: .utf8)) ?? ""
        check(skill.contains(MapLanguage.ruleCard), "The AI skill file holds exactly the current rules")
    }
}

/// Repeatable randomness, so a failing layout can be reproduced.
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
