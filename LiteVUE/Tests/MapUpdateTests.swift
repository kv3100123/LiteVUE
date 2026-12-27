import CoreGraphics
import Foundation

/// Domains 64–67: closed boxes and link highlights, bringing changed text back into a map, overview and reading,
/// showing what changed.
@MainActor
func runMapUpdateTests(_ check: (Bool, String) -> Void) {
    func draw(_ text: String) -> DocumentModel { MapLanguage.document(from: MapLanguage.read(text)).document }
    func unit(_ d: DocumentModel, _ label: String) -> NodeModel { d.nodes.values.first { $0.label == label || $0.label.hasPrefix("# " + label + "\n") }! }
    func has(_ lines: [String], _ words: String) -> Bool { lines.contains { $0.contains(words) } }
    func solid(_ d: DocumentModel) -> Bool {
        let q = LayoutEngine.quality(of: d)
        return q.overlappingUnits == 0 && q.unitsOutsideTheirBox == 0 && ContainmentEngine.validateTree(in: d).isValid
    }
    let shop = "# Shop\nCustomer [start]\nCheckout\nCart\nPay\n> By card\nStock\nCart, Pay in Checkout\nCustomer -> Cart : fills\nCart -> Pay : leads to\nPay -> Stock : lowers\nCustomer -> Pay : confirms"

    // MARK: 64
    print("\n--- Testing 64: Closed Boxes, Merged Links & Link Highlight ---")
    do {
        let vm = CanvasViewModel(document: draw(shop))
        let box = unit(vm.document, "Checkout"), customer = unit(vm.document, "Customer"), cart = unit(vm.document, "Cart"), pay = unit(vm.document, "Pay")
        let fills = vm.document.links.values.first { $0.label == "fills" }!
        vm.selectLink(fills.id)
        check(vm.selectedLinkEnds == [customer.id, cart.id] && vm.selectedNodeIDs.isEmpty, "Selecting a link highlights the units at both ends, without selecting them")
        vm.clearSelection()
        check(vm.selectedLinkEnds.isEmpty, "The highlight goes when the link is left")

        let open = vm.document
        vm.toggleContainerCollapse(id: box.id)
        let closed = vm.document.nodes[box.id]!
        check(closed.effectiveRect.width < 180 && closed.width == box.width, "A closed box is as wide as its title and remembers its open width")
        let line = vm.cachedVisibleLinks.first { $0.isMerged }
        check(vm.cachedVisibleLinks.count == 2 && line?.link.label == "2 links" && line?.link.arrowState == .target, "Two links into a closed box are shown as one")
        vm.selectLink(line!.id)
        check(vm.selectedLinkIDs.count == 2 && vm.selectedLinkEnds == [customer.id, box.id], "Selecting the merged line selects both links and highlights the closed box")
        vm.editingLinkID = line!.id
        check(vm.editingLinkID == nil && vm.document.links[fills.id]!.label == "fills", "The words “2 links” cannot be edited into a link")
        check(vm.hitTestLink(at: vm.displayedGeometry(of: fills)!.labelPoint) == line!.id, "The merged line can be clicked where it is drawn")
        vm.toggleContainerCollapse(id: box.id)
        check(vm.document == open, "Closing and opening a box leaves the map exactly as it was")

        var both = draw("Box\nA\nB\nC\nA, B in Box\nC -> A : x\nB -> C : y")
        both.nodes[unit(both, "Box").id]!.isCollapsed = true
        check(ContainmentEngine.visibleLinks(in: both).map(\.link.arrowState) == [.both], "Links running both ways are merged into a two-way line")

        // Opening makes room
        vm.toggleContainerCollapse(id: box.id)
        let stock = unit(vm.document, "Stock").id, bar = vm.document.nodes[box.id]!.effectiveRect
        vm.document.nodes[stock]!.x = bar.minX + 5
        vm.document.nodes[stock]!.y = bar.maxY + 20
        vm.document.nodes[customer.id]!.x = bar.maxX + 20
        vm.document.nodes[customer.id]!.y = bar.minY
        vm.toggleContainerCollapse(id: box.id)
        let opened = vm.document.nodes[box.id]!.rect
        check(solid(vm.document) && vm.document.nodes[stock]!.y > opened.maxY && vm.document.nodes[customer.id]!.x > opened.maxX && vm.document.nodes[box.id]!.x == bar.minX,
              "Opening a box pushes what is below and right of it aside; the box itself stays")

        var random = SeededRandom(seed: 7), clean = true
        for _ in 0..<40 {
            var d = DocumentModel(title: "r")
            var g = MapGraph()
            for i in 0..<Int.random(in: 8...30, using: &random) {
                g.units.append(.init(text: "U\(i)"))
                if i > 4, Bool.random(using: &random) { g.place[i] = Int.random(in: 0..<5, using: &random) }
                if i > 0 { g.links.append(.init(from: Int.random(in: 0..<i, using: &random), to: i, arrow: .target, wording: "w")) }
            }
            d = MapLanguage.document(from: g).document
            for id in d.nodeOrder where d.nodes[id]!.isContainer && !d.nodes[id]!.childIDs.isEmpty { d.nodes[id]!.isCollapsed = true }
            LayoutEngine.layoutMap(in: &d)
            let v = CanvasViewModel(document: d)
            v.setAllContainersCollapsed(false)
            if !solid(v.document) { clean = false }
        }
        check(clean, "40 random maps laid out closed, then opened box by box: nothing overlaps")
    }

    // MARK: 65
    print("\n--- Testing 65: Text Back Into an Existing Map ---")
    do {
        // A map the person has worked on: moved, coloured, reshaped
        var mine = draw(shop)
        for (i, id) in mine.nodeOrder.enumerated() where mine.nodes[id]!.parentID == nil { ContainmentEngine.translateHierarchy(rootID: id, delta: CGPoint(x: i * 260, y: i * 37), in: &mine) }
        mine.nodes[unit(mine, "Stock").id]!.fillColorHex = "#FF8800"
        mine.nodes[unit(mine, "Stock").id]!.hasOwnLook = true
        let text = MapLanguage.text(of: mine)

        let same = MapUpdate(mine, with: text)
        check(same.document == mine && same.changes.isEmpty && same.missing.isEmpty, "The map's own text changes nothing at all")
        check(text.contains("// Colour #FF8800 chosen by hand: Stock"), "The text tells an AI about colours chosen by hand")

        // Only the changes, using names that are already in the map
        let add = MapUpdate(mine, with: "Refund\n> Within 14 days\nRefund in Checkout\nPay -> Refund : can end in\nCustomer -> Stock : asks about")
        let kept = mine.nodes.keys.filter { $0 != unit(mine, "Checkout").id && mine.nodes[$0]!.parentID != nil || $0 == unit(mine, "Customer").id }
        check(add.report.isEmpty && add.document.nodes.count == 6 && add.document.links.count == 6, "A few lines are enough: known names need not be declared again")
        check(kept.allSatisfy { add.document.nodes[$0] == mine.nodes[$0] }, "Units that were there keep place, size and look")
        check(solid(add.document) && unit(add.document, "Refund").parentID == unit(mine, "Checkout").id && unit(add.document, "Refund").center.distance(to: unit(add.document, "Pay").center) < 260, "The new unit gets free room in its box, near the unit it is linked to")
        check(add.changes.count == 3, "Every change is listed")

        // An AI forgets things: nothing disappears silently
        let short = text.components(separatedBy: "\n").filter { !$0.contains("Stock") && !$0.hasPrefix("> ") }.joined(separator: "\n")
        let forgot = MapUpdate(mine, with: short)
        check(forgot.document == mine && has(forgot.missing, "“Stock”") && has(forgot.missing, "Pay lowers Stock") && has(forgot.missing, "note of “Pay”"), "What the text leaves out stays and is named")
        let removed = MapUpdate(mine, with: short, removeMissing: true)
        check(removed.document.nodes.count == 4 && removed.document.links.count == 3 && unit(removed.document, "Pay").notes.isEmpty && has(removed.changes, "removed: “Stock”"), "It is removed only when asked for")

        let named = MapUpdate(mine, with: text.replacingOccurrences(of: "Pay", with: "Payment"))
        check(named.document.nodes.count == 5 && named.document.nodes[unit(mine, "Pay").id]!.label == "Payment" && named.changes == ["renamed: “Pay” → “Payment”"], "A new name for the same unit is a rename (\(named.changes))")
        let boxed = MapUpdate(mine, with: text.replacingOccurrences(of: "Checkout", with: "Till"))
        check(boxed.document.nodes[unit(mine, "Checkout").id]!.label == "Till" && boxed.changes.count == 1, "So is a new name for a box")
        let reworded = MapUpdate(mine, with: text.replacingOccurrences(of: "leads to", with: "is paid at"))
        check(reworded.document.links.count == 4 && reworded.changes.count == 1 && Set(reworded.document.links.keys) == Set(mine.links.keys), "New wording changes the link instead of adding one")
        check(MapUpdate(mine, with: "Cart <- Customer : fills").document == mine, "“A <- B” is the same link as “B -> A”")
        check(unit(MapUpdate(mine, with: "Stock [blocked]").document, "Stock").fillColorHex == "#FF8800" && unit(MapUpdate(mine, with: "Stock [blocked]").document, "Stock").tags == ["blocked"], "A tag from the text does not replace a colour chosen by hand")

        let out = MapUpdate(mine, with: "Shelf\nStock in Shelf\nCart in Shelf")
        check(solid(out.document) && unit(out.document, "Shelf").childIDs.count == 2 && unit(out.document, "Checkout").childIDs.count == 1 && has(out.changes, "moved: “Cart” into “Shelf”"), "Existing units can be grouped into a new box")
        let second = MapUpdate(mine, with: "Customer -> Cart : empties")
        check(second.document.links.count == 5 && has(second.changes, "new link: “Customer empties Cart”"), "A second relation sent alone never replaces the first")
        check(MapUpdate(mine, with: "Customer -> Cart").document == mine, "Naming a link without its words does not erase them")
        var bare = mine
        for id in bare.linkOrder where bare.links[id]!.label == "fills" { bare.links[id]!.label = "" }
        check(MapUpdate(bare, with: "Customer -> Cart : fills").document.links.count == 4, "Words for a link that had none go to that link")
        for (line, from) in [("Till #Checkout", "Checkout"), ("Storage room #Stock", "Stock")] {
            let to = String(line.prefix { $0 != "#" }).trimmingCharacters(in: .whitespaces)
            let one = MapUpdate(mine, with: line + "\nCustomer -> \(to) : visits")
            check(one.document.nodes[unit(mine, from).id]!.label == to && one.document.nodes.count == 5 && one.document.links.count == 5 && one.report.isEmpty, "“\(line)” renames, and the new name can be used at once")
        }
        check(MapUpdate(draw("Price ok? [decision]\nB\nPrice ok? -> B : x"), with: "Too dear? #Price ok?").changes == ["renamed: “Price ok?” → “Too dear?”"], "Names of several words can be renamed too")
        let part = MapUpdate(mine, with: "Stock [done]\nRefund\nPay -> Refund : can end in", removeMissing: true)
        check(!part.isWhole && part.document.nodes.count == 6 && part.document.links.count == 5 && has(part.report, "nothing was removed") && same.isWhole && forgot.isWhole, "A text with only the changes never removes anything, even when asked")
        let noted = MapUpdate(mine, with: "Pay\n> By card. Cash is fine too, but only up to the amount that fits in the small drawer")
        check(has(noted.changes, "before: “By card”"), "A replaced note shows what it said before")
        check(MapUpdate(mine, with: "Customer -> Cart : fills the").document.links.count == 4, "The same words with another article are the same link")
        var tight = mine
        let stockID = unit(tight, "Stock").id, nextID = unit(tight, "Customer").id
        (tight.nodes[nextID]!.x, tight.nodes[nextID]!.y) = (tight.nodes[stockID]!.rect.maxX + 12, tight.nodes[stockID]!.y)
        let grown = MapUpdate(tight, with: "Stock\n> A much longer note that makes this unit a good deal wider than it was before, and higher as well")
        check(grown.document.nodes[stockID]!.width > tight.nodes[stockID]!.width && !grown.document.nodes[stockID]!.rect.intersects(grown.document.nodes[nextID]!.rect), "A unit that grows with its words pushes its neighbour aside")
        check(MapLanguage.read("Shelf\nBooks\nFilms, music and games\nMaps\nBooks, Films, music and games, Maps in Shelf").units.count == 4, "Names with commas are recognised inside a list")
        let long = MapUpdate(mine, with: "Warranty\n> Three months, counted from the day of pick up, and only for the parts we replaced\nPay -> Warranty : starts the")
        let warranty = unit(long.document, "Warranty"), needed = LayoutEngine.fittingSize(for: warranty)
        check(warranty.width >= needed.width && warranty.height >= needed.height && solid(long.document), "A new unit is large enough for its note")
        let idea = draw("Old bikes [idea]\nB\nOld bikes -> B : go to")
        let filled = unit(MapUpdate(idea, with: "Buy\nSell\nBuy, Sell in Old bikes").document, "Old bikes")
        check(filled.isContainer && filled.shape == .roundedRect && filled.tags == ["idea"], "An idea that becomes a box looks like a box")
        let circle = MapUpdate(mine, with: "Checkout in Cart")
        check(circle.document == mine && has(circle.report, "inside itself"), "A box cannot be put inside itself")
        let twins = draw("A #one\nA #two\nB\nA #one -> B : x".replacingOccurrences(of: "A #one ->", with: "#one ->"))
        check(MapUpdate(twins, with: MapLanguage.text(of: twins)).document == twins, "Units that share a name stay apart by their short names")
        check(MapUpdate(twins, with: "Apple #two").document.nodes.values.contains { $0.label == "Apple" && $0.shortName == "two" }, "A short name allows a certain rename")
        check(MapUpdate(mine, with: "Dog\nCat\nDog -> Cat : chases").isUnrelated, "Text about something else is recognised")

        // Random maps, moved about by hand, with random additions
        var random = SeededRandom(seed: 11), stable = true, clean = true, exact = true, repeats = true
        for _ in 0..<40 {
            var g = MapGraph()
            let n = Int.random(in: 4...26, using: &random)
            for i in 0..<n {
                g.units.append(.init(text: "U\(i)", tags: i % 5 == 0 ? ["decision"] : i % 7 == 0 ? ["note"] : [], notes: i % 4 == 0 ? ["n\(i)"] : []))
                if i > 3, Int.random(in: 0..<3, using: &random) == 0 { g.place[i] = Int.random(in: 0..<4, using: &random) }
                if i > 0 { g.links.append(.init(from: Int.random(in: 0..<i, using: &random), to: i, arrow: LinkArrowState(rawValue: Int.random(in: 0...3, using: &random))!, wording: Bool.random(using: &random) ? "w\(i)" : "")) }
            }
            let d = MapLanguage.document(from: g).document
            if MapUpdate(d, with: MapLanguage.text(of: d)).document != d { exact = false }
            var more = "New 1\nNew 2\nNew 3\nNew 2 in New 3\nU0 -> New 1 : a\nNew 1 -> New 2 : b\n"
            if Bool.random(using: &random) { more += "New 1 in U1\n" }
            let one = MapUpdate(d, with: more).document
            if !solid(one) { clean = false; print("    ", LayoutEngine.quality(of: one)) }
            for id in d.nodeOrder where one.nodes[id]!.rect.size != d.nodes[id]!.rect.size && !one.nodes[id]!.isContainer { stable = false }
            let two = MapUpdate(d, with: more).document
            if Set(one.nodes.values.map { "\($0.label) \($0.rect)" }) != Set(two.nodes.values.map { "\($0.label) \($0.rect)" }) { repeats = false }
        }
        check(exact, "40 random maps: their own text leaves them untouched")
        check(clean && stable, "40 random maps with added units: nothing overlaps, everything is inside its box, old units keep their size")
        check(repeats, "The same change gives the same map")

        // In the app
        let vm = CanvasViewModel(document: mine)
        let update = vm.updateMap(with: "Refund\nPay -> Refund : can end in")
        check(vm.reviewMarks.map(\.title) == ["New", "New"] && vm.selectedNodeIDs.isEmpty && update.changes.count == 2, "The app marks what changed")
        vm.undo()
        check(vm.document == mine && vm.review == nil, "One undo takes the whole update back, and the marks")
        vm.takeOver(add.document)
        check(vm.document == add.document && !vm.hasUnsavedChanges, "A version written by another program is taken over as saved")
        vm.undo()
        check(vm.document == mine && vm.hasUnsavedChanges, "Undo brings the own version back")
    }

    // MARK: 66
    print("\n--- Testing 66: Overview, Crowding Advice & the Update Command ---")
    do {
        func large(_ boxes: Int, _ each: Int) -> String {
            (0..<boxes).map { b in "Area \(b)\n" + (0..<each).map { "Step \(b).\($0)\nStep \(b).\($0) in Area \(b)\n" + ($0 > 0 ? "Step \(b).\($0 - 1) -> Step \(b).\($0) : then\n" : "") }.joined() + (b > 0 ? "Step \(b - 1).0 -> Step \(b).0 : starts\nStep \(b - 1).1 -> Step \(b).1 : feeds\n" : "") }.joined()
        }
        var d = draw(large(5, 6))
        LayoutEngine.makeOverview(in: &d)
        let shown = d.nodeOrder.filter { !ContainmentEngine.isHidden(nodeID: $0, in: d) }, q = LayoutEngine.quality(of: d)
        check(shown.count == 5 && ContainmentEngine.visibleLinks(in: d).count == 4 && q.linksThroughBoxes == 0 && q.labelClashes == 0, "A large new map opens as five closed boxes with one line between neighbours")
        let vm = CanvasViewModel(document: d)
        vm.setAllContainersCollapsed(false)
        check(solid(vm.document) && vm.document.nodes.values.allSatisfy { !$0.isCollapsed }, "All boxes can be opened again without overlap")
        var small = draw(shop)
        LayoutEngine.makeOverview(in: &small)
        check(small.nodes.values.allSatisfy { !$0.isCollapsed }, "A small map stays open")

        let chain = "Box\n" + (0..<12).map { "U\($0)\n" }.joined() + (0..<12).map { "U\($0)" }.joined(separator: ", ") + " in Box\n", steps = (1..<12).map { "U\($0 - 1) -> U\($0) : then\n" }.joined()
        let web = (0..<12).flatMap { i in (0..<i).map { "U\($0) -> U\(i) : x\n" } }.joined()
        let (easy, hard) = (draw(chain + steps), draw(chain + web))
        check(Readability.load(of: unit(easy, "Box").id, in: easy) == 12 && Readability.load(of: unit(hard, "Box").id, in: hard) == 12 + 55, "Twelve steps in a row are easy to read, twelve units all tied together are not")
        // A box that holds full boxes opens as one view of closed boxes
        var deep = draw("Outer\nOther\nOther -> Outer : uses\n" + large(4, 6) + "Area 0, Area 1, Area 2, Area 3 in Outer\nX\nX in Other")
        LayoutEngine.makeOverview(in: &deep)
        let nested = CanvasViewModel(document: deep)
        nested.toggleContainerCollapse(id: unit(deep, "Outer").id)
        let seen = nested.document.nodeOrder.filter { !ContainmentEngine.isHidden(nodeID: $0, in: nested.document) }
        check(seen.count == 6 && solid(nested.document), "Opening a full box shows the boxes in it, still closed")
        nested.setAllContainersCollapsed(false)
        check(solid(nested.document), "Then they open one by one without overlap")

        var talk = draw(shop)
        talk.nodes[unit(talk, "Stock").id]!.resource = "https://example.org"
        talk.pathways = [PathwayModel(title: "Talk", entries: [unit(talk, "Cart"), unit(talk, "Pay")].map { PathwayEntry(nodeID: $0.id) })]
        let text = MapLanguage.text(of: talk)
        check(text.contains("// Link of “Stock”: https://example.org") && text.contains("// Presentation “Talk”: Cart → Pay"), "Links and the presentation order are told as comments")
        check(MapLanguage.read(text).units.count == 5, "The comments do not become units")

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("litevue-update-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        func path(_ name: String) -> String { dir.appendingPathComponent(name).path }
        try! shop.write(toFile: path("m.txt"), atomically: true, encoding: .utf8)
        _ = MapCommand.run(["draw", path("m.txt"), path("m.png"), path("m.lvue")])
        let original = FileManager.default.contents(atPath: path("m.lvue"))!
        try! "Refund\nPay -> Refund : can end in".write(toFile: path("c.txt"), atomically: true, encoding: .utf8)
        let done = MapCommand.run(["update", path("m.lvue"), path("c.txt"), path("u.png")])
        let after = try! DocumentModel.fromJSONData(FileManager.default.contents(atPath: path("m.lvue"))!)
        check(done?.ok == true && after.nodes.count == 6 && done!.output.contains("new: “Refund”") && FileManager.default.fileExists(atPath: path("u.png")), "update changes the map file and says what it did")
        check(FileManager.default.contents(atPath: path("m.before.lvue")) == original, "The version before is kept beside it")
        try! "Dog".write(toFile: path("c.txt"), atomically: true, encoding: .utf8)
        let saved = FileManager.default.contents(atPath: path("m.lvue"))
        check(MapCommand.run(["update", path("m.lvue"), path("c.txt")])?.ok == false && FileManager.default.contents(atPath: path("m.lvue")) == saved, "Text about something else leaves the file alone")
        try! large(5, 6).write(toFile: path("l.txt"), atomically: true, encoding: .utf8)
        let big = MapCommand.run(["draw", path("l.txt"), path("l.png"), path("l.lvue")])
        check(big?.ok == true && FileManager.default.fileExists(atPath: path("l-overview.png")), "A large map also gives a picture of its overview")
    }

    // MARK: 67
    print("\n--- Testing 67: What Changed, Marks, Zoom Limit & Guide for AI ---")
    do {
        let mine = draw(shop)
        let vm = CanvasViewModel(document: mine)
        vm.viewportSize = CGSize(width: 1000, height: 700)
        vm.updateMap(with: "Stock [blocked]\n> Only 3 left\nTill #Checkout\nRefund\nRefund in Till\nPay -> Refund : can end in")
        let list = vm.review?.list ?? []
        check(list.count == 4 && list.first { $0.id == unit(mine, "Stock").id }?.sentences.count == 2, "One stop per unit or link, with everything that changed about it")
        check(list == MapChanges(from: mine, to: vm.document).list && MapChanges(from: mine, to: mine).list.isEmpty, "The marks are the difference between the two maps")
        vm.stepReview(by: 1)
        let first = vm.reviewMarks.first { $0.stops.contains(0) }!.rect, middle = vm.canvasToScreen(point: CGPoint(x: first.midX, y: first.midY))
        check(vm.reviewStop == 0 && abs(middle.x - 500) < 1 && abs(middle.y - 350) < 1, "Stepping brings the change to the middle of the window")
        vm.stepReview(by: -1)
        check(vm.reviewStop == 3, "Stepping back from the first goes to the last")
        let changed = vm.document
        vm.document.nodes[unit(vm.document, "Till").id]!.isCollapsed = true
        check(vm.reviewMarks.count == 2 && vm.reviewMarks.contains { $0.title == "Changed, 2 inside" }, "A closed box shows that there are changes inside (\(vm.reviewMarks.map(\.title)))")
        vm.document = changed
        vm.endReview()
        check(vm.review == nil && vm.reviewMarks.isEmpty && vm.document == changed, "Done removes the marks and nothing else")
        check(vm.startReview() && vm.review?.list.count == 4, "They can be shown again")
        vm.loadDocument(mine)
        check(vm.review == nil && !vm.startReview() && !vm.isReviewing, "Another map starts without marks")
        var moved = mine
        moved.nodes[unit(mine, "Stock").id]!.x += 400
        vm.takeOver(moved)
        check(vm.review == nil && vm.notice != nil, "Moved units alone are not worth reading, but are mentioned")
        var gone = mine
        for id in gone.linkOrder where gone.links[id]!.label == "fills" { gone.links[id] = nil }
        gone.linkOrder.removeAll { gone.links[$0] == nil }
        check(MapChanges(from: mine, to: gone).sentences == ["removed: link “Customer fills Cart”"], "What is gone is said, too")
        var turned = mine
        for id in turned.linkOrder where turned.links[id]!.label == "fills" { turned.links[id]!.arrowState = .both }
        check(MapChanges(from: mine, to: turned).sentences == ["link now both ways: “Customer fills Cart”"], "So is a new direction")

        // Zoom
        let small = CanvasViewModel(document: draw("A"))
        small.viewportSize = CGSize(width: 1200, height: 800)
        small.zoomOut()
        check(small.zoomScale == 1 && small.notice == "Smallest zoom, 100%. The whole map fits and fills a quarter of the screen or less.", "The smallest zoom says so, and why")
        small.setZoomScale(9)
        check(small.zoomScale == 4 && small.notice == "Largest zoom: 400%.", "So does the largest")
        let wide = CanvasViewModel(document: mine)
        wide.viewportSize = CGSize(width: 500, height: 400)
        wide.zoomToFit()
        let fitted = wide.zoomScale
        wide.zoomOut()
        check(wide.zoomScale <= fitted, "Zooming out after Fit to Screen never zooms in")

        // The limit is whichever comes first: a quarter of the screen, or invisible text
        let sheet = CanvasViewModel()
        sheet.viewportSize = CGSize(width: 1200, height: 800)
        _ = sheet.addNode(at: CGPoint(x: 0, y: 0), label: "A", width: 100, height: 50)
        let far = sheet.addNode(at: CGPoint(x: 1500, y: 950), label: "B", width: 100, height: 50)
        let map = sheet.contentBoundingBox()!, limit = sheet.minimumZoomScale()
        check(abs(map.width * map.height * limit * limit / (1200 * 800) - 0.25) < 0.001 && sheet.zoomOutLimitReason.contains("quarter"), "A map with readable text stops at a quarter of the screen (\(limit))")
        sheet.document.nodes[far]!.fontSize = 6
        check(sheet.minimumZoomScale() == 0.5 && sheet.zoomOutLimitReason.contains("invisible"), "Small text stops it earlier, where it would become invisible")
        sheet.document.nodes[far]!.x = 6000
        sheet.zoomToFit()
        check(sheet.zoomScale < 0.25 && sheet.canvasToScreen(point: CGPoint(x: 6100, y: 500)).x <= 1200, "Fit to Screen still shows a whole large map")
        let fit = sheet.zoomScale
        sheet.zoomOut()
        check(sheet.zoomScale == fit && sheet.notice?.contains("invisible") == true, "From there it does not go further, and says why")
        sheet.zoomIn()
        check(sheet.zoomScale > fit, "Zooming in from there works")

        // Marks a person sets
        let own = CanvasViewModel(document: mine)
        own.toggleMark()
        check(own.document == mine && own.notice != nil, "With nothing selected, marking says what to do")
        own.selectNode(unit(mine, "Stock").id, exclusive: true)
        own.toggleMark()
        for typed in ["I", "Is", "Is this true?"] { own.setMark(id: unit(mine, "Stock").id, to: typed) }
        check(own.reviewMarks.map(\.title) == ["Is this true?"] && !own.isReviewing, "A person's mark shows its words, without opening the bar")
        let line = own.document.linkOrder.first { own.document.links[$0]!.label == "fills" }!
        own.selectLink(line, exclusive: true)
        own.toggleMark()
        check(own.startReview() && own.reviewStops.map(\.sentences) == [["“Stock”: Is this true?"], ["“Customer fills Cart”"]], "Marks can be stepped through (\(own.reviewStops.map(\.sentences)))")
        let told = own.mapText
        check(told.contains("// Marked by the person: “Stock”: Is this true?") && told.contains("// Marked by the person: “Customer fills Cart”"), "An AI is told what the person marked")
        check(try! DocumentModel.fromJSONData(own.document.toJSONData()) == own.document, "Marks are saved with the map")
        own.updateMap(with: "Stock\n> New words")
        check(own.reviewStops.map(\.kind) == [.changed, .marked, .marked] && own.reviewMarks.contains { $0.title == "Changed, Is this true?" }, "Marks stay when an AI changes the map")
        own.endReview()
        check(own.reviewMarks.count == 2 && own.review == nil, "Done removes the marks for changes, not the person's")
        own.selectNode(unit(mine, "Stock").id, exclusive: true)
        own.toggleMark()
        check(own.document.nodes[unit(mine, "Stock").id]!.mark == nil && own.reviewMarks.count == 1, "Marking again removes the mark")
        own.undo(); own.undo(); own.undo(); own.undo()
        check(own.document.nodes[unit(mine, "Stock").id]!.mark == "", "Typing the words was one undo step")
        own.undo()
        check(own.document == mine && own.reviewMarks.isEmpty, "Undo removes the mark")

        // Text that explains itself
        let copied = vm.mapText
        check(copied.contains("// 3. Link: A -> B : wording") && MapUpdate(vm.document, with: copied).document == vm.document, "Copied text carries the rules, and changes nothing when it comes back")
        check(MapLanguage.read(CanvasViewModel().mapText).units.isEmpty, "An empty map copies the rules alone")

        let bare = MapLanguage.read("Members\nReading room\nMembers use the Reading room\nFood\nWaste\nFood and Waste [idea]")
        check(has(bare.report, "read as links: “Members -> Reading room : use the”") && bare.units.count == 5 && bare.links.count == 1, "A link written as a plain sentence is read as a link, and reported")
        let both = MapLanguage.read("Food\nWaste\nFood and Waste\nBin in Waste\nCare in Food\nBin\nCare\nCare in Waste sorting\n> x\nCollection\nCatalogue\nCollection is listed in Catalogue")
        check(both.units.map(\.text).contains("Food and Waste") && both.links.count == 1 && both.place.count == 2, "“Food and Waste” stays a unit, and a place stays a place (\(both.links.count) \(both.place))")

        // Files and AI apps
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("litevue-agents-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("m.lvue"), text = dir.appendingPathComponent("c.txt")
        try! mine.toJSONData().write(to: file)
        try! "Refund\nPay -> Refund : can end in".write(to: text, atomically: true, encoding: .utf8)
        check(MapCommand.versionBeforeUpdate(of: file) == nil, "A map no AI changed has no version before")
        _ = MapCommand.run(["update", file.path, text.path])
        let before = MapCommand.versionBeforeUpdate(of: file), now = try! DocumentModel.fromJSONData(Data(contentsOf: file))
        check(before == mine && MapChanges(from: before!, to: now).list.count == 2, "A map changed while it was closed can show what is new")
        try! FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: file.path)
        check(MapCommand.versionBeforeUpdate(of: file) == nil, "Not once the person has saved it")
        let skill = "`APP` is `/Applications/LiteVUE.app/Contents/MacOS/LiteVUE`."
        check(MapCommand.guide(skill, program: "/x/LiteVUE") == "`APP` is `/x/LiteVUE`.", "The exported guide names the real place of the program")
    }
}
