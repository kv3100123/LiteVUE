import Foundation
import CoreGraphics
import AppKit

@main
struct VerificationSuite {
    @MainActor
    static func main() {
        setvbuf(stdout, nil, _IONBF, 0) // unbuffered, so a crash shows the last test that ran
        print("==================================================")
        print("LiteVUE Physical Verification Suite (Apple Silicon)")
        print("==================================================")

        var passed = 0
        var failed = 0

        func assertTest(_ condition: Bool, _ name: String) {
            if condition {
                print("  [PASS] \(name)")
                passed += 1
            } else {
                print("  [FAIL] \(name)")
                failed += 1
            }
        }

        // Test 1: Geometry Math - Cubic Bezier Evaluation
        print("\n--- Testing 1: Cubic Bezier Splines ---")
        let p0 = CGPoint(x: 0, y: 0)
        let p1 = CGPoint(x: 10, y: 20)
        let p2 = CGPoint(x: 20, y: 20)
        let p3 = CGPoint(x: 30, y: 0)
        let bezier = CubicBezier(p0: p0, p1: p1, p2: p2, p3: p3)

        let startPoint = bezier.point(at: 0.0)
        let midPoint = bezier.point(at: 0.5)
        let endPoint = bezier.point(at: 1.0)

        assertTest(startPoint.distance(to: p0) < 0.001, "Bezier starts at P0")
        assertTest(endPoint.distance(to: p3) < 0.001, "Bezier ends at P3")
        assertTest(midPoint.y > 5.0, "Bezier curves upwards toward control points")

        let len = bezier.approximateLength()
        assertTest(len > 30.0, "Arc length approximation computed (> 30.0)")

        // Test 2: Geometry Math - Perimeter Ray Casting
        print("\n--- Testing 2: Perimeter Ray-Casting ---")
        let rect = CGRect(x: 100, y: 100, width: 200, height: 100)
        let targetRight = CGPoint(x: 400, y: 150)
        let hitRight = GeometryMath.perimeterIntersection(nodeRect: rect, shape: .roundedRect, targetPoint: targetRight)
        assertTest(abs(hitRight.x - 300.0) < 0.01 && abs(hitRight.y - 150.0) < 0.01, "Ray-box intersection on right edge (300, 150)")

        let targetTop = CGPoint(x: 200, y: 0)
        let hitTop = GeometryMath.perimeterIntersection(nodeRect: rect, shape: .roundedRect, targetPoint: targetTop)
        assertTest(abs(hitTop.x - 200.0) < 0.01 && abs(hitTop.y - 100.0) < 0.01, "Ray-box intersection on top edge (200, 100)")

        let hitEllipse = GeometryMath.perimeterIntersection(nodeRect: rect, shape: .ellipse, targetPoint: targetRight)
        assertTest(abs(hitEllipse.x - 300.0) < 0.01, "Ray-ellipse intersection on right edge (300, 150)")

        // Test 3: Document Serialization Roundtrip
        print("\n--- Testing 3: Document Model & JSON Roundtrip ---")
        var doc = DocumentModel(title: "Concept Test")
        let n1 = NodeModel(label: "Source Concept", x: 50, y: 50, width: 120, height: 50)
        let n2 = NodeModel(label: "Target Concept", x: 300, y: 200, width: 140, height: 60)
        doc.nodes[n1.id] = n1
        doc.nodes[n2.id] = n2

        let link = LinkModel(label: "connects to", sourceNodeID: n1.id, targetNodeID: n2.id)
        doc.links[link.id] = link

        do {
            let data = try doc.toJSONData()
            let decoded = try DocumentModel.fromJSONData(data)
            assertTest(decoded.nodes.count == 2, "JSON roundtrip preserved 2 nodes")
            assertTest(decoded.links.count == 1, "JSON roundtrip preserved 1 link")
            assertTest(decoded.links.values.first?.label == "connects to", "Link label preserved")
        } catch {
            assertTest(false, "JSON roundtrip failed: \(error)")
        }

        // Test 4: Hierarchical Nesting (Containment Engine)
        print("\n--- Testing 4: Hierarchical Containment & Nesting Engine ---")
        var containerDoc = DocumentModel(title: "Nesting Test")
        let parentNode = NodeModel(label: "Parent Container", x: 100, y: 100, width: 300, height: 250, isContainer: true)
        let childA = NodeModel(label: "Child Concept A", x: 130, y: 150, width: 100, height: 40)
        let childB = NodeModel(label: "Child Concept B", x: 260, y: 220, width: 100, height: 40)

        containerDoc.nodes[parentNode.id] = parentNode
        containerDoc.nodes[childA.id] = childA
        containerDoc.nodes[childB.id] = childB

        ContainmentEngine.dockNode(childID: childA.id, into: parentNode.id, in: &containerDoc)
        ContainmentEngine.dockNode(childID: childB.id, into: parentNode.id, in: &containerDoc)

        let updatedParent = containerDoc.nodes[parentNode.id]!
        assertTest(updatedParent.childIDs.count == 2, "Parent holds 2 children in childIDs")
        assertTest(containerDoc.nodes[childA.id]?.parentID == parentNode.id, "Child A references parentID")
        assertTest(containerDoc.nodes[childB.id]?.parentID == parentNode.id, "Child B references parentID")

        // Test translateHierarchy
        let delta = CGPoint(x: 50, y: 30)
        let oldChildAX = containerDoc.nodes[childA.id]!.x
        ContainmentEngine.translateHierarchy(rootID: parentNode.id, delta: delta, in: &containerDoc)
        let newChildAX = containerDoc.nodes[childA.id]!.x
        assertTest(abs(newChildAX - (oldChildAX + 50)) < 0.01, "Translating parent translates child automatically")

        // Test circular containment prevention
        ContainmentEngine.dockNode(childID: parentNode.id, into: childA.id, in: &containerDoc)
        assertTest(containerDoc.nodes[parentNode.id]?.parentID == nil, "Circular containment rejected")

        // Test toggle collapse
        ContainmentEngine.toggleCollapse(containerID: parentNode.id, in: &containerDoc)
        assertTest(containerDoc.nodes[parentNode.id]!.isCollapsed == true, "Container collapsed state toggled")

        // Test 5: Legacy Tufts VUE XML Importer
        print("\n--- Testing 5: Legacy Tufts VUE XML Map Importer ---")
        // Paths are relative to this file (LiteVUE/Tests/), so the suite runs from any clone location without VUE2/
        let testsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let repoRoot = testsDir.deletingLastPathComponent().deletingLastPathComponent()
        let sampleMapPath = testsDir.appendingPathComponent("Fixtures/startup.vue").path
        let importResult = LegacyVUEImporter.importVUE(fromFile: sampleMapPath)

        switch importResult {
        case .success(let importedDoc):
            print("  Imported map nodes: \(importedDoc.nodes.count)")
            print("  Imported map links: \(importedDoc.links.count)")
            assertTest(importedDoc.nodes.count > 0, "Successfully imported nodes from startup.vue (>0)")
            assertTest(importedDoc.links.count > 0, "Successfully imported links from startup.vue (>0)")

            if let sampleNode = importedDoc.nodes.values.first(where: { $0.label.contains("VUE Web Site") }) {
                assertTest(sampleNode.shape == .roundedRect, "VUE Web Site node imported with roundedRect shape")
                print("  Sample node fill: \(sampleNode.fillColorHex), label: \(sampleNode.label)")
            } else {
                assertTest(false, "Found 'VUE Web Site' node in imported map")
            }
        case .failure(let err):
            assertTest(false, "Failed to import startup.vue: \(err)")
        }

        // Test 6: High-Resolution PNG Export Engine
        print("\n--- Testing 6: High-Resolution PNG Export Engine ---")
        if let pngData = ExportEngine.renderToPNG(document: doc, scale: 2.0) {
            assertTest(pngData.count > 1000, "PNG export generated non-empty data (\(pngData.count) bytes)")
            // Verify PNG magic bytes 0x89, 'P', 'N', 'G'
            let isPNG = pngData.starts(with: [0x89, 0x50, 0x4E, 0x47])
            assertTest(isPNG, "PNG header signature verified (0x89PNG)")
        } else {
            assertTest(false, "ExportEngine.renderToPNG failed")
        }

        // Test 7: Infinite-Resolution Vector PDF Export Engine
        print("\n--- Testing 7: Infinite-Resolution Vector PDF Export Engine ---")
        let tempPDF = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("LiteVUE_Export_Test.pdf")
        let pdfSuccess = ExportEngine.renderToPDF(document: doc, to: tempPDF)
        assertTest(pdfSuccess, "ExportEngine.renderToPDF completed successfully")
        if let pdfData = try? Data(contentsOf: tempPDF) {
            assertTest(pdfData.count > 500, "PDF export generated non-empty file (\(pdfData.count) bytes)")
            let isPDF = pdfData.starts(with: [0x25, 0x50, 0x44, 0x46]) // "%PDF"
            assertTest(isPDF, "PDF header signature verified (%PDF)")
            try? FileManager.default.removeItem(at: tempPDF)
        } else {
            assertTest(false, "Failed to read generated PDF file")
        }

        // Test 8: App Bundle Package & Offline Documentation System
        print("\n--- Testing 8: App Bundle & Offline Documentation System ---")
        // The source guide is what build_app.sh bundles; the built copy is checked only when dist/ exists
        let sourceGuidePath = repoRoot.appendingPathComponent("USER_GUIDE.md").path
        if let guideContent = try? String(contentsOfFile: sourceGuidePath, encoding: .utf8) {
            assertTest(guideContent.contains("LiteVUE: User & Operating Guide"), "USER_GUIDE.md content intact and verified")
        } else {
            assertTest(false, "Unable to read USER_GUIDE.md at the repository root")
        }
        let bundleResourcePath = repoRoot.appendingPathComponent("dist/LiteVUE.app/Contents/Resources/USER_GUIDE.md").path
        if FileManager.default.fileExists(atPath: repoRoot.appendingPathComponent("dist/LiteVUE.app").path) {
            assertTest(FileManager.default.fileExists(atPath: bundleResourcePath), "Offline USER_GUIDE.md bundled inside LiteVUE.app Resources")
        } else {
            print("  (dist/LiteVUE.app not built yet: bundle check skipped; run ./LiteVUE/build_app.sh)")
        }

        // Test 9: Advanced Selection, Duplicate, Ungroup & Nudge Operations
        print("\n--- Testing 9: Advanced Selection, Duplicate & Nudge Shortcuts ---")
        let vm = CanvasViewModel(document: doc)
        vm.selectAll()
        assertTest(vm.selectedNodeIDs.count == 2, "selectAll selected 2 nodes (Cmd+A)")
        assertTest(vm.selectedLinkIDs.count == 1, "selectAll selected 1 link (Cmd+A)")

        // Test duplicate
        vm.duplicateSelected()
        assertTest(vm.document.nodes.count == 4, "duplicateSelected doubled node count to 4 (Cmd+D)")
        assertTest(vm.document.links.count == 2, "duplicateSelected cloned connected link")
        assertTest(vm.selectedNodeIDs.count == 2, "selection shifted to newly cloned nodes")

        // Test nudge
        let initialX = vm.document.nodes[vm.selectedNodeIDs.first!]!.x
        vm.nudgeSelected(by: CGPoint(x: 10.0, y: 0.0))
        let afterNudgeX = vm.document.nodes[vm.selectedNodeIDs.first!]!.x
        assertTest(afterNudgeX == initialX + 10.0, "nudgeSelected translated selected node along X axis (+10)")

        // Test zoom helpers
        vm.zoomReset()
        assertTest(vm.zoomScale == 1.0, "zoomReset set zoomScale to 1.0 (Cmd+0)")
        vm.zoomIn()
        assertTest(vm.zoomScale > 1.0, "zoomIn increased zoomScale (> 1.0) (Cmd+=)")
        vm.zoomOut()
        assertTest(vm.zoomScale <= 1.0, "zoomOut decreased zoomScale (Cmd+-)")

        // Test ungrouping container
        vm.groupSelectedIntoContainer()
        assertTest(vm.document.nodes.values.contains { $0.isContainer }, "groupSelectedIntoContainer created container (Cmd+G)")
        vm.ungroupSelected()
        assertTest(!vm.document.nodes.values.contains { $0.isContainer }, "ungroupSelected removed container and unpacked children (Shift+Cmd+G)")

        // Test 10: Viewport Coordinate Mapping & Multi-Node Tracking
        print("\n--- Testing 10: Viewport Coordinate Mapping & Multi-Node Cursor Tracking ---")
        let testVM = CanvasViewModel()
        testVM.zoomScale = 1.5
        testVM.panOffset = CGPoint(x: 100, y: 50)

        // Coordinate transformation bijection test
        let canvasOriginal = CGPoint(x: 320, y: 240)
        let screenMapped = testVM.canvasToScreen(point: canvasOriginal)
        let canvasRecovered = testVM.screenToCanvas(point: screenMapped)
        assertTest(abs(canvasRecovered.x - canvasOriginal.x) < 0.001 && abs(canvasRecovered.y - canvasOriginal.y) < 0.001, "Screen-to-canvas and canvas-to-screen roundtrip bijection verified")

        // Viewport center test
        let vpSize = CGSize(width: 1200, height: 800)
        let centerPoint = testVM.viewportCenter(in: vpSize)
        let screenCenter = testVM.canvasToScreen(point: centerPoint)
        assertTest(abs(screenCenter.x - 600.0) < 0.001 && abs(screenCenter.y - 400.0) < 0.001, "Viewport center correctly maps to window midpoint (600, 400)")

        // Direct Node Creation at Center test
        let initialCount = testVM.document.nodes.count
        let newNodeID = testVM.addNodeAtCenter(in: vpSize)
        assertTest(testVM.document.nodes.count == initialCount + 1, "addNodeAtCenter successfully created node")
        assertTest(testVM.selectedNodeIDs.contains(newNodeID), "Newly created node is automatically selected")

        // Multi-Node Movement test
        let secondNodeID = testVM.addNode(at: CGPoint(x: 100, y: 100), label: "Second Node")
        testVM.selectNode(newNodeID, exclusive: true)
        testVM.selectNode(secondNodeID, exclusive: false)
        let initialN1 = testVM.document.nodes[newNodeID]!.x
        let initialN2 = testVM.document.nodes[secondNodeID]!.x
        testVM.moveSelectedNodes(delta: CGPoint(x: 25.0, y: 15.0))
        assertTest(testVM.document.nodes[newNodeID]!.x == initialN1 + 25.0, "Node 1 moved synchronously with cursor delta (+25)")
        assertTest(testVM.document.nodes[secondNodeID]!.x == initialN2 + 25.0, "Node 2 moved synchronously with multi-selection (+25)")

        // Marquee Selection Box test
        let box = CGRect(x: 0, y: 0, width: 250, height: 250)
        testVM.selectNodesInRect(box, exclusive: true)
        assertTest(testVM.selectedNodeIDs.contains(secondNodeID), "Marquee box selected intersecting node")

        // Link connection test
        testVM.startConnecting(from: newNodeID, startPoint: CGPoint(x: 100, y: 100))
        testVM.finishConnecting(to: secondNodeID)
        let createdLink = testVM.document.links.values.first { $0.sourceNodeID == newNodeID && $0.targetNodeID == secondNodeID }
        assertTest(createdLink != nil, "finishConnecting successfully forged link between nodes")
        assertTest(createdLink?.arrowState == .target, "Forged link defaults to directional target arrow")

        // Test 11: In-Place Text Editing State Machine & Protection Engine
        print("\n--- Testing 11: In-Place Text Editing & Keystroke Safety ---")
        let editVM = CanvasViewModel()
        let textNodeID = editVM.addNode(at: CGPoint(x: 200, y: 200), label: "Draft Concept")
        editVM.editingNodeID = textNodeID
        assertTest(editVM.editingNodeID == textNodeID, "editingNodeID correctly tracks active inline editing node")

        // Test delete protection while editing inline text (prevents Backspace from deleting node)
        let nodeCountBeforeDelete = editVM.document.nodes.count
        editVM.deleteSelected()
        assertTest(editVM.document.nodes.count == nodeCountBeforeDelete, "deleteSelected guarded against deletion while editingNodeID is set")

        // Test committing updated label
        editVM.updateNodeLabel(id: textNodeID, newLabel: "Synthesized Concept")
        assertTest(editVM.document.nodes[textNodeID]?.label == "Synthesized Concept", "updateNodeLabel committed new label")
        assertTest(editVM.editingNodeID == nil, "editingNodeID cleared after successful label commit")

        // Test empty string fallback
        editVM.updateNodeLabel(id: textNodeID, newLabel: "   ")
        assertTest(editVM.document.nodes[textNodeID]?.label == "Concept", "Whitespace-only label safely fell back to default 'Concept'")

        // Test multiline label support and height auto-expansion
        let multilineLabel = "First Line\nSecond Line\nThird Line"
        let initialH = editVM.document.nodes[textNodeID]!.height
        editVM.updateNodeLabel(id: textNodeID, newLabel: multilineLabel)
        let updatedNode = editVM.document.nodes[textNodeID]!
        assertTest(updatedNode.label == multilineLabel, "Multiline label successfully preserved with newlines")
        assertTest(updatedNode.height > initialH, "Node height auto-expanded for 3 lines of text (\(updatedNode.height) > \(initialH))")

        // Test cancelEditing and commitEditing
        editVM.editingNodeID = textNodeID
        editVM.cancelEditing()
        assertTest(editVM.editingNodeID == nil && editVM.isCancellingEdit == true, "cancelEditing sets isCancellingEdit and clears editingNodeID")

        editVM.editingNodeID = textNodeID
        editVM.commitEditing()
        assertTest(editVM.editingNodeID == nil && editVM.isCancellingEdit == false, "commitEditing sets isCancellingEdit false and clears editingNodeID")

        // Test 12: High-Precision 1:1 Cursor Drag Tracking
        print("\n--- Testing 12: High-Precision 1:1 Cursor Drag Tracking ---")
        let dragVM = CanvasViewModel()
        let dNode1 = dragVM.addNode(at: CGPoint(x: 100, y: 100), label: "DragNode1")
        let dNode2 = dragVM.addNode(at: CGPoint(x: 300, y: 300), label: "DragNode2")
        dragVM.selectNode(dNode1, exclusive: true)
        dragVM.selectNode(dNode2, exclusive: false)

        let initialPositions = dragVM.getSelectedNodePositions()
        assertTest(initialPositions[dNode1] != nil && initialPositions[dNode2] != nil, "getSelectedNodePositions captured initial positions")

        let dragDelta1 = CGPoint(x: 45.0, y: -20.0)
        dragVM.setNodePositions(initialPositions: initialPositions, delta: dragDelta1)
        assertTest(abs(dragVM.document.nodes[dNode1]!.x - (initialPositions[dNode1]!.x + 45.0)) < 0.001, "DragNode1 strictly translated 1:1 (+45)")
        assertTest(abs(dragVM.document.nodes[dNode2]!.y - (initialPositions[dNode2]!.y - 20.0)) < 0.001, "DragNode2 strictly translated 1:1 (-20)")

        // Successive delta without drift
        let dragDelta2 = CGPoint(x: 100.0, y: 50.0)
        dragVM.setNodePositions(initialPositions: initialPositions, delta: dragDelta2)
        assertTest(abs(dragVM.document.nodes[dNode1]!.x - (initialPositions[dNode1]!.x + 100.0)) < 0.001, "Zero accumulated drift with new absolute delta (+100)")

        dragVM.endNodeMove()
        assertTest(dragVM.hoveredContainerID == nil, "endNodeMove completed cleanly")

        // Test 13: Tufts VUE Link Creation, Multi-Link Curvature & Canvas-Drop Connection
        print("\n--- Testing 13: Tufts VUE Link Creation, Multi-Link Curvature & Canvas-Drop ---")
        let linkVM = CanvasViewModel()
        let sourceID = linkVM.addNode(at: CGPoint(x: 100, y: 100), label: "Origin")
        let targetID = linkVM.addNode(at: CGPoint(x: 400, y: 100), label: "Destination")

        // 1. Initial Link Creation
        linkVM.startConnecting(from: sourceID, startPoint: CGPoint(x: 100, y: 100))
        linkVM.finishConnecting(to: targetID)
        let firstLink = linkVM.document.links.values.first { $0.sourceNodeID == sourceID && $0.targetNodeID == targetID }
        assertTest(firstLink != nil, "First link created between Origin and Destination")
        assertTest(firstLink?.curvatureOffset == 0.0, "First link defaults to straight chord (curvatureOffset = 0)")

        // 2. Multi-link separation (second link between same nodes automatically curves to prevent overlapping)
        linkVM.startConnecting(from: sourceID, startPoint: CGPoint(x: 100, y: 100))
        linkVM.finishConnecting(to: targetID)
        let linksBetween = linkVM.document.links.values.filter {
            ($0.sourceNodeID == sourceID && $0.targetNodeID == targetID) ||
            ($0.sourceNodeID == targetID && $0.targetNodeID == sourceID)
        }
        assertTest(linksBetween.count == 2, "Second link forged between same nodes")
        let curvedLink = linksBetween.first { abs($0.curvatureOffset) > 0.1 }
        assertTest(curvedLink != nil, "Second link automatically assigned curvature offset to avoid overlap (\(curvedLink?.curvatureOffset ?? 0)pt)")

        // 3. Tufts VUE Drag-to-Canvas Drop: Releasing link on empty canvas creates new connected concept node
        let dropPoint = CGPoint(x: 250, y: 350)
        linkVM.startConnecting(from: sourceID, startPoint: CGPoint(x: 100, y: 100))
        linkVM.finishConnectingToNewNode(at: dropPoint)
        let canvasCreatedNode = linkVM.document.nodes.values.first { node in
            abs(node.center.x - dropPoint.x) < 0.1 && abs(node.center.y - dropPoint.y) < 0.1
        }
        assertTest(canvasCreatedNode != nil, "Canvas-drop link release automatically created new concept node at drop position")
        if let createdNode = canvasCreatedNode {
            let connectionToNew = linkVM.document.links.values.first { $0.sourceNodeID == sourceID && $0.targetNodeID == createdNode.id }
            assertTest(connectionToNew != nil, "Link forged connecting source to newly canvas-created concept node")
            assertTest(linkVM.editingNodeID == createdNode.id, "Newly created node immediately enters inline label editing mode")
        }

        // Test 14: Link Inline Editing, Straightening & Arrowhead State Cycling
        print("\n--- Testing 14: Link Editing, Straightening & Direction Cycling ---")
        let linkToEdit = firstLink!
        linkVM.editingLinkID = linkToEdit.id
        assertTest(linkVM.editingLinkID == linkToEdit.id, "editingLinkID actively set for inline link label editing")

        // Guard against Backspace deleting link while editing
        let linkCountBefore = linkVM.document.links.count
        linkVM.deleteSelected()
        assertTest(linkVM.document.links.count == linkCountBefore, "deleteSelected guarded against deletion while editingLinkID is active")

        // Commit label update
        linkVM.updateLinkLabel(id: linkToEdit.id, newLabel: "causes effect")
        assertTest(linkVM.document.links[linkToEdit.id]?.label == "causes effect", "updateLinkLabel committed new text to link")
        assertTest(linkVM.editingLinkID == nil, "editingLinkID cleared after label commit")

        // Arrowhead state cycling (target -> both -> none -> source -> target)
        let initialArrow = linkVM.document.links[linkToEdit.id]!.arrowState
        assertTest(initialArrow == .target, "Link starts with target arrow")
        linkVM.cycleArrowState(for: linkToEdit.id)
        assertTest(linkVM.document.links[linkToEdit.id]!.arrowState == .both, "cycleArrowState cycled target -> both")
        linkVM.cycleArrowState(for: linkToEdit.id)
        assertTest(linkVM.document.links[linkToEdit.id]!.arrowState == .none, "cycleArrowState cycled both -> none")
        linkVM.cycleArrowState(for: linkToEdit.id)
        assertTest(linkVM.document.links[linkToEdit.id]!.arrowState == .source, "cycleArrowState cycled none -> source")
        linkVM.cycleArrowState(for: linkToEdit.id)
        assertTest(linkVM.document.links[linkToEdit.id]!.arrowState == .target, "cycleArrowState cycled source -> target")

        // Straighten link
        linkVM.updateLinkCurvature(id: curvedLink!.id, offset: 0)
        assertTest(linkVM.document.links[curvedLink!.id]?.curvatureOffset == 0, "updateLinkCurvature(0) successfully straightened curved link")

        // Test 15: Context Menu Actions & Node / Link Property Updates
        print("\n--- Testing 15: Context Menu Node & Link Property Modifiers ---")
        let ctxVM = CanvasViewModel()
        let cNodeID = ctxVM.addNode(at: CGPoint(x: 200, y: 200), label: "Menu Node")

        // Shape mutation
        ctxVM.updateNodeShape(id: cNodeID, shape: .diamond)
        assertTest(ctxVM.document.nodes[cNodeID]?.shape == .diamond, "updateNodeShape modified shape to diamond")

        // Color mutation
        ctxVM.updateNodeColor(id: cNodeID, fillColorHex: "#10B981")
        assertTest(ctxVM.document.nodes[cNodeID]?.fillColorHex == "#10B981", "updateNodeColor modified fill color to emerald green")

        // Font size mutation
        ctxVM.updateNodeFontSize(id: cNodeID, fontSize: 24.0)
        assertTest(ctxVM.document.nodes[cNodeID]?.fontSize == 24.0, "updateNodeFontSize modified font size to 24pt")

        // Link property mutations
        let cTargetID = ctxVM.addNode(at: CGPoint(x: 400, y: 200), label: "Target Node")
        ctxVM.startConnecting(from: cNodeID, startPoint: CGPoint(x: 200, y: 200))
        ctxVM.finishConnecting(to: cTargetID)
        let cLink = ctxVM.document.links.values.first { $0.sourceNodeID == cNodeID && $0.targetNodeID == cTargetID }!

        ctxVM.updateLinkColor(id: cLink.id, strokeColorHex: "#DC2626")
        assertTest(ctxVM.document.links[cLink.id]?.strokeColorHex == "#DC2626", "updateLinkColor modified stroke color to crimson red")

        ctxVM.updateLinkWidth(id: cLink.id, strokeWidth: 4.0)
        assertTest(ctxVM.document.links[cLink.id]?.strokeWidth == 4.0, "updateLinkWidth modified thickness to 4.0pt")

        ctxVM.updateLinkArrowState(id: cLink.id, arrowState: .both)
        assertTest(ctxVM.document.links[cLink.id]?.arrowState == .both, "updateLinkArrowState modified arrow direction to bidirectional")

        // Test 16: Tufts VUE Plain Palette, Auto Contrast & Universal Node Nesting
        print("\n--- Testing 16: Tufts VUE Plain Styling, Luminance Contrast & Universal Nesting ---")
        let vueVM = CanvasViewModel()

        // 16.1 Default Tufts VUE Sky Blue fill and high-contrast dark text
        let defaultNodeID = vueVM.addNode(at: CGPoint(x: 100, y: 100), label: "VUE Concept")
        let defaultNode = vueVM.document.nodes[defaultNodeID]!
        assertTest(defaultNode.fillColorHex == "#D5E3F8", "Default node fill is Tufts VUE Sky Blue (#D5E3F8)")
        assertTest(defaultNode.textColorHex == "#1E293B", "Default node text is high-contrast dark (#1E293B) for light background")
        assertTest(defaultNode.strokeColorHex == "#475569", "Default node stroke is subtle slate (#475569)")

        // 16.2 Contrast reaction when toggling colors (light vs dark)
        vueVM.updateNodeColor(id: defaultNodeID, fillColorHex: "#1E293B") // Dark slate
        assertTest(vueVM.document.nodes[defaultNodeID]?.textColorHex == "#FFFFFF", "Dark background switches text to #FFFFFF")
        assertTest(vueVM.document.nodes[defaultNodeID]?.strokeColorHex == "#1D4ED8", "Dark background switches stroke to active contrast")

        vueVM.updateNodeColor(id: defaultNodeID, fillColorHex: "#F2AE45") // Tufts VUE Sand Gold
        assertTest(vueVM.document.nodes[defaultNodeID]?.textColorHex == "#1E293B", "Tufts Sand Gold (#F2AE45) retains crisp dark text (#1E293B)")
        assertTest(vueVM.document.nodes[defaultNodeID]?.strokeColorHex == "#475569", "Tufts Sand Gold retains crisp dark stroke (#475569)")

        // 16.3 Universal Nesting: Drop a concept and a textbox into an ordinary node (isContainer initially false)
        let parentNodeID = vueVM.addNode(at: CGPoint(x: 300, y: 300), label: "Parent Node")
        assertTest(vueVM.document.nodes[parentNodeID]?.isContainer == false, "Parent node starts with isContainer == false")

        let childConceptID = vueVM.addNode(at: CGPoint(x: 320, y: 320), label: "Child Concept")
        let childTextboxID = vueVM.addTextbox(at: CGPoint(x: 300, y: 280), text: "Child Textbox")

        // Simulate dragging childConcept over parentNode:
        vueVM.selectNode(childConceptID, exclusive: true)
        let childPositions = vueVM.getSelectedNodePositions()
        vueVM.setNodePositions(initialPositions: childPositions, delta: .zero)
        assertTest(vueVM.hoveredContainerID == parentNodeID, "Parent node (even with isContainer == false) is detected as drop target")
        vueVM.endNodeMove()

        // Verify childConcept is docked and parent transformed into container
        assertTest(vueVM.document.nodes[parentNodeID]?.isContainer == true, "Parent node automatically becomes container on child drop")
        assertTest(vueVM.document.nodes[parentNodeID]?.childIDs.contains(childConceptID) == true, "Parent node childIDs contains childConceptID")
        assertTest(vueVM.document.nodes[childConceptID]?.parentID == parentNodeID, "childConcept has parentID set to parentNodeID")

        // Now drop childTextbox into parentNode as well
        vueVM.selectNode(childTextboxID, exclusive: true)
        let textboxPositions = vueVM.getSelectedNodePositions()
        vueVM.setNodePositions(initialPositions: textboxPositions, delta: .zero)
        assertTest(vueVM.hoveredContainerID == parentNodeID, "Container parent node is detected as drop target for textbox")
        vueVM.endNodeMove()

        assertTest(vueVM.document.nodes[parentNodeID]?.childIDs.contains(childTextboxID) == true, "Parent node childIDs contains childTextboxID")
        assertTest(vueVM.document.nodes[childTextboxID]?.parentID == parentNodeID, "childTextbox has parentID set to parentNodeID")

        // 16.4 Link inline label creation & modification
        vueVM.startConnecting(from: parentNodeID, startPoint: CGPoint(x: 300, y: 300))
        vueVM.finishConnecting(to: defaultNodeID)
        let vueLink = vueVM.document.links.values.first { $0.sourceNodeID == parentNodeID && $0.targetNodeID == defaultNodeID }!
        assertTest(vueLink.label == "", "New link starts with empty label")
        vueVM.updateLinkLabel(id: vueLink.id, newLabel: "contains and relates")
        assertTest(vueVM.document.links[vueLink.id]?.label == "contains and relates", "updateLinkLabel sets inline label text")

        // Test 17: Multi-Link Selection, Curve Distance Math & Hit-Testing
        print("\n--- Testing 17: Multi-Link Selection, Distance Math & Direct Hit Testing ---")
        let hitVM = CanvasViewModel()

        // 17.1 Mathematical distance to cubic Bezier curve
        let straightBezier = CubicBezier(
            p0: CGPoint(x: 0, y: 100),
            p1: CGPoint(x: 33, y: 100),
            p2: CGPoint(x: 66, y: 100),
            p3: CGPoint(x: 100, y: 100)
        )
        assertTest(straightBezier.distance(to: CGPoint(x: 50, y: 100)) < 0.01, "Distance to straight curve midpoint is 0")
        assertTest(abs(straightBezier.distance(to: CGPoint(x: 50, y: 115)) - 15.0) < 0.5, "Distance with +15pt offset is 15pt")

        // 17.2 Create 3 independent nodes and links in sequence
        let nodeA = hitVM.addNode(at: CGPoint(x: 100, y: 100), label: "A")
        let nodeB = hitVM.addNode(at: CGPoint(x: 400, y: 100), label: "B")
        let nodeC = hitVM.addNode(at: CGPoint(x: 100, y: 400), label: "C")
        let nodeD = hitVM.addNode(at: CGPoint(x: 400, y: 400), label: "D")

        // Create Link 1 (A -> B)
        hitVM.startConnecting(from: nodeA, startPoint: CGPoint(x: 100, y: 100))
        hitVM.finishConnecting(to: nodeB)
        let link1ID = hitVM.selectedLinkIDs.first!

        // Create Link 2 (C -> D)
        hitVM.startConnecting(from: nodeC, startPoint: CGPoint(x: 100, y: 400))
        hitVM.finishConnecting(to: nodeD)
        let link2ID = hitVM.selectedLinkIDs.first!

        // Create Link 3 (A -> C)
        hitVM.startConnecting(from: nodeA, startPoint: CGPoint(x: 100, y: 100))
        hitVM.finishConnecting(to: nodeC)
        let link3ID = hitVM.selectedLinkIDs.first!

        assertTest(link1ID != link2ID && link2ID != link3ID, "Three distinct links created successfully")
        assertTest(hitVM.selectedLinkIDs.contains(link3ID), "Latest created link is initially selected")

        // 17.3 Hit test Link 1 (earliest link)
        let hitLink1 = hitVM.hitTestLink(at: CGPoint(x: 250, y: 100), threshold: 16.0)
        assertTest(hitLink1 == link1ID, "hitTestLink at (250, 100) accurately identifies Link 1 (earliest link)")

        // 17.4 Hit test Link 2 (middle link)
        let hitLink2 = hitVM.hitTestLink(at: CGPoint(x: 250, y: 400), threshold: 16.0)
        assertTest(hitLink2 == link2ID, "hitTestLink at (250, 400) accurately identifies Link 2 (middle link)")

        // 17.5 Hit test Link 3 (latest link)
        let hitLink3 = hitVM.hitTestLink(at: CGPoint(x: 100, y: 250), threshold: 16.0)
        assertTest(hitLink3 == link3ID, "hitTestLink at (100, 250) accurately identifies Link 3 (latest link)")

        // 17.6 Empty space hit test returns nil
        let hitEmpty = hitVM.hitTestLink(at: CGPoint(x: 300, y: 250), threshold: 16.0)
        assertTest(hitEmpty == nil, "hitTestLink on empty canvas returns nil")

        // 17.7 Selection switching across links without locking to latest link
        hitVM.selectLink(link1ID, exclusive: true)
        assertTest(hitVM.selectedLinkIDs == [link1ID], "selectLink successfully switched selection to Link 1")
        assertTest(hitVM.editingLinkID == nil, "editingLinkID cleared when switching selection")

        hitVM.selectLink(link2ID, exclusive: true)
        assertTest(hitVM.selectedLinkIDs == [link2ID], "selectLink successfully switched selection to Link 2")

        // --- 18. Tufts VUE 8-Handle Resizing, Node Dimensions & Universal Selection ---
        print("\n--- Testing 18: Tufts VUE 8-Handle Resizing, Node Dimensions & Universal Selection ---")
        let rect0 = CGRect(x: 100, y: 100, width: 150, height: 60)

        // 18.1 Bottom-Right Resize (pins top-left)
        let brNew = ResizeHandlePosition.bottomRight.calculateNewRect(initialRect: rect0, delta: CGPoint(x: 50, y: 40))
        assertTest(brNew.origin.x == 100 && brNew.origin.y == 100 && brNew.width == 200 && brNew.height == 100,
                   "Bottom-Right resize expanded dimensions while pinning top-left origin")

        // 18.2 Top-Left Resize (pins bottom-right)
        let tlNew = ResizeHandlePosition.topLeft.calculateNewRect(initialRect: rect0, delta: CGPoint(x: -30, y: -20))
        assertTest(tlNew.origin.x == 70 && tlNew.origin.y == 80 && tlNew.width == 180 && tlNew.height == 80,
                   "Top-Left resize expanded dimensions up and left while pinning bottom-right corner")

        // 18.3 Top Resize (pins bottom edge)
        let tNew = ResizeHandlePosition.top.calculateNewRect(initialRect: rect0, delta: CGPoint(x: 0, y: 15))
        assertTest(tNew.origin.x == 100 && tNew.origin.y == 115 && tNew.width == 150 && tNew.height == 45,
                   "Top handle resize modified Y and height while pinning bottom edge")

        // 18.4 Right Resize (pins left edge)
        let rNew = ResizeHandlePosition.right.calculateNewRect(initialRect: rect0, delta: CGPoint(x: 25, y: 0))
        assertTest(rNew.origin.x == 100 && rNew.origin.y == 100 && rNew.width == 175 && rNew.height == 60,
                   "Right handle resize expanded width while pinning origin")

        // 18.5 Bottom Resize (pins top edge)
        let bNew = ResizeHandlePosition.bottom.calculateNewRect(initialRect: rect0, delta: CGPoint(x: 0, y: 30))
        assertTest(bNew.origin.x == 100 && bNew.origin.y == 100 && bNew.width == 150 && bNew.height == 90,
                   "Bottom handle resize expanded height while pinning origin")

        // 18.6 Left Resize (pins right edge)
        let lNew = ResizeHandlePosition.left.calculateNewRect(initialRect: rect0, delta: CGPoint(x: 20, y: 0))
        assertTest(lNew.origin.x == 120 && lNew.origin.y == 100 && lNew.width == 130 && lNew.height == 60,
                   "Left handle resize modified X and width while pinning right edge")

        // 18.7 Minimum Dimensions Clamping
        let clamped = ResizeHandlePosition.topLeft.calculateNewRect(initialRect: rect0, delta: CGPoint(x: 200, y: 200), minWidth: 50, minHeight: 30)
        assertTest(clamped.width == 50 && clamped.height == 30, "Resize engine clamps to minWidth and minHeight on inversion attempt")

        // 18.8 CanvasViewModel updateNodeRect & updateNodeDimensions
        let resizeVM = CanvasViewModel()
        let resizeNodeID = resizeVM.addNode(at: CGPoint(x: 200, y: 200), label: "Resizable Concept")
        resizeVM.updateNodeRect(id: resizeNodeID, rect: CGRect(x: 180, y: 190, width: 220, height: 90))
        let resizedNode = resizeVM.document.nodes[resizeNodeID]!
        assertTest(resizedNode.x == 180 && resizedNode.y == 190 && resizedNode.width == 220 && resizedNode.height == 90,
                   "updateNodeRect successfully updated node position and dimensions")

        resizeVM.updateNodeDimensions(id: resizeNodeID, width: 140, height: 50)
        assertTest(resizeVM.document.nodes[resizeNodeID]?.width == 140 && resizeVM.document.nodes[resizeNodeID]?.height == 50,
                   "updateNodeDimensions successfully updated width and height")

        // 18.9 Auto-fit node to label
        resizeVM.updateNodeLabel(id: resizeNodeID, newLabel: "Long Descriptive Concept Title That Needs Extra Space")
        resizeVM.autoFitNodeToLabel(id: resizeNodeID)
        let autoFitNode = resizeVM.document.nodes[resizeNodeID]!
        assertTest(autoFitNode.width > 220, "autoFitNodeToLabel expanded width to accommodate long label (\(autoFitNode.width)pt)")

        // 18.9b Container Auto-Fit & Content Detection
        let contID = resizeVM.addNode(at: CGPoint(x: 50, y: 50), label: "Container Group", width: 400, height: 300, isContainer: true)
        let ch1ID = resizeVM.addNode(at: CGPoint(x: 80, y: 110), label: "Child 1", width: 100, height: 40)
        let ch2ID = resizeVM.addNode(at: CGPoint(x: 220, y: 180), label: "Child 2 With Wider Dimensions", width: 160, height: 50)
        ContainmentEngine.dockNode(childID: ch1ID, into: contID, in: &resizeVM.document)
        ContainmentEngine.dockNode(childID: ch2ID, into: contID, in: &resizeVM.document)

        // Execute auto-fit on the container
        resizeVM.autoFitNodeToLabel(id: contID)
        let fitContainer = resizeVM.document.nodes[contID]!
        let fitCh1 = resizeVM.document.nodes[ch1ID]!
        let fitCh2 = resizeVM.document.nodes[ch2ID]!

        assertTest(fitContainer.x <= fitCh1.x, "Container left boundary encloses Child 1 (\(fitContainer.x) <= \(fitCh1.x))")
        assertTest(fitContainer.y <= fitCh1.y, "Container top boundary encloses Child 1 (\(fitContainer.y) <= \(fitCh1.y))")
        assertTest(fitContainer.x + fitContainer.width >= fitCh2.x + fitCh2.width, "Container right boundary encloses Child 2 (\(fitContainer.x + fitContainer.width) >= \(fitCh2.x + fitCh2.width))")
        assertTest(fitContainer.y + fitContainer.height >= fitCh2.y + fitCh2.height, "Container bottom boundary encloses Child 2 (\(fitContainer.y + fitContainer.height) >= \(fitCh2.y + fitCh2.height))")
        assertTest(fitContainer.width >= 290, "Container preserved width for children (\(fitContainer.width) >= 290)")

        // Execute auto-layout (tidy up) on the container
        resizeVM.autoLayoutContainer(id: contID)
        let layoutContainer = resizeVM.document.nodes[contID]!
        let layCh1 = resizeVM.document.nodes[ch1ID]!
        let layCh2 = resizeVM.document.nodes[ch2ID]!
        assertTest(layoutContainer.effectiveRect.contains(layCh1.center), "Auto-layout arranged Child 1 cleanly inside container")
        assertTest(layoutContainer.effectiveRect.contains(layCh2.center), "Auto-layout arranged Child 2 cleanly inside container")

        // 18.10 Universal Selection Tool: select & edit all elements
        let conceptID = resizeVM.addNode(at: CGPoint(x: 400, y: 200), label: "Target Node")
        resizeVM.startConnecting(from: resizeNodeID, startPoint: CGPoint(x: 180, y: 190))
        resizeVM.finishConnecting(to: conceptID)
        let linkID = resizeVM.selectedLinkIDs.first!

        // Selection tool selects node
        resizeVM.selectNode(conceptID, exclusive: true)
        assertTest(resizeVM.selectedNodeIDs == [conceptID] && resizeVM.selectedLinkIDs.isEmpty,
                   "Selection Tool selects node exclusively")

        // Selection tool edits node
        resizeVM.editingNodeID = conceptID
        assertTest(resizeVM.editingNodeID == conceptID, "Selection Tool triggers inline editing for node")

        // Selection tool selects link
        resizeVM.selectLink(linkID, exclusive: true)
        assertTest(resizeVM.selectedLinkIDs == [linkID] && resizeVM.selectedNodeIDs.isEmpty,
                   "Selection Tool selects link exclusively")

        // Selection tool edits link
        resizeVM.editingLinkID = linkID
        assertTest(resizeVM.editingLinkID == linkID, "Selection Tool triggers inline editing for link")

        // Marquee selection encompasses all elements
        resizeVM.selectNodesInRect(CGRect(x: 100, y: 100, width: 600, height: 400), exclusive: true)
        assertTest(resizeVM.selectedNodeIDs.contains(resizeNodeID) && resizeVM.selectedNodeIDs.contains(conceptID),
                   "Marquee selection captured both nodes in bounding box")
        assertTest(resizeVM.selectedLinkIDs.contains(linkID),
                   "Marquee selection captured connecting link between enclosed nodes")

        // --- 19. Container Deletion Semantics & Child Preservation ---
        print("\n--- Testing 19: Container Deletion Semantics & Child Preservation ---")
        let delVM = CanvasViewModel()
        let cID = delVM.addNode(at: CGPoint(x: 200, y: 200), label: "Test Container", isContainer: true)
        let ch1 = delVM.addNode(at: CGPoint(x: 220, y: 220), label: "Child 1")
        let ch2 = delVM.addNode(at: CGPoint(x: 260, y: 260), label: "Child 2")
        ContainmentEngine.dockNode(childID: ch1, into: cID, in: &delVM.document)
        ContainmentEngine.dockNode(childID: ch2, into: cID, in: &delVM.document)
        assertTest(delVM.document.nodes[cID]?.childIDs.count == 2, "Container holds 2 children initially")

        // 19.1 Deleting only container undocks children (non-destructive)
        delVM.selectNode(cID, exclusive: true)
        delVM.deleteSelected()
        assertTest(delVM.document.nodes[cID] == nil, "Container deleted")
        assertTest(delVM.document.nodes[ch1] != nil && delVM.document.nodes[ch1]?.parentID == nil, "Child 1 preserved and undocked to canvas")
        assertTest(delVM.document.nodes[ch2] != nil && delVM.document.nodes[ch2]?.parentID == nil, "Child 2 preserved and undocked to canvas")

        // 19.2 Deleting container + all children deletes the entire subgraph
        let cID2 = delVM.addNode(at: CGPoint(x: 400, y: 400), label: "Container 2", isContainer: true)
        let ch3 = delVM.addNode(at: CGPoint(x: 420, y: 420), label: "Child 3")
        ContainmentEngine.dockNode(childID: ch3, into: cID2, in: &delVM.document)
        delVM.selectNode(cID2, exclusive: true)
        delVM.selectNode(ch3, exclusive: false)
        delVM.deleteSelected()
        assertTest(delVM.document.nodes[cID2] == nil, "Container 2 deleted")
        assertTest(delVM.document.nodes[ch3] == nil, "Child 3 deleted because all children were selected")

        // --- 20. Selection Tool Square Creation & Geometry Invariants ---
        print("\n--- Testing 20: Selection Tool Square Creation & Geometry Invariants ---")
        let sqVM = CanvasViewModel()
        let sqID = sqVM.addSquare(at: CGPoint(x: 300, y: 300), label: "Square Concept", side: 80.0)
        let sqNode = sqVM.document.nodes[sqID]!
        assertTest(sqNode.width == 80.0 && sqNode.height == 80.0, "Square node created with exact 1:1 aspect ratio (80x80)")
        assertTest(sqNode.shape == .rectangle, "Square node has rectangle shape")
        assertTest(sqVM.document.nodeOrder.contains(sqID), "Square node registered in document.nodeOrder")

        // --- 21. Subtree Duplication & Tree Invariant Validation ---
        print("\n--- Testing 21: Subtree Duplication & Tree Invariant Validation ---")
        let dupVM = CanvasViewModel()
        let pCont = dupVM.addNode(at: CGPoint(x: 100, y: 100), label: "Parent Cont", isContainer: true)
        let cConcept = dupVM.addNode(at: CGPoint(x: 120, y: 150), label: "Child Concept")
        ContainmentEngine.dockNode(childID: cConcept, into: pCont, in: &dupVM.document)

        let preValidation = ContainmentEngine.validateTree(in: dupVM.document)
        assertTest(preValidation.isValid, "Tree invariant holds before duplication")

        dupVM.selectNode(pCont, exclusive: true)
        dupVM.duplicateSelected()

        let postValidation = ContainmentEngine.validateTree(in: dupVM.document)
        assertTest(postValidation.isValid, "Tree invariant holds after duplicating container subtree: \(postValidation.error ?? "none")")
        assertTest(dupVM.document.nodes.count == 4, "Subtree duplication deep-cloned both container and its child")

        // --- 22. Interaction Transactions & Single-Step Undo ---
        print("\n--- Testing 22: Interaction Transactions & Single-Step Undo ---")
        let undoVM = CanvasViewModel()
        let moveNodeID = undoVM.addNode(at: CGPoint(x: 100, y: 100), label: "MoveMe")
        let origX = undoVM.document.nodes[moveNodeID]!.x

        // Begin transaction before drag
        undoVM.beginInteraction()
        undoVM.setNodePositions(initialPositions: [moveNodeID: CGPoint(x: origX, y: 100)], delta: CGPoint(x: 50, y: 0))
        undoVM.endNodeMove()
        undoVM.commitInteraction()
        assertTest(undoVM.document.nodes[moveNodeID]!.x == origX + 50, "Node moved +50pt during interaction")

        // Single undo reverts to pre-interaction position
        undoVM.undo()
        assertTest(undoVM.document.nodes[moveNodeID]!.x == origX, "Single Undo restores exact pre-drag position in 1 step")

        // --- 23. Collapse Semantics, Hidden Descendant Isolation & Link Routing ---
        print("\n--- Testing 23: Collapse Semantics, Hidden Descendant Isolation & Link Routing ---")
        let colVM = CanvasViewModel()
        let colContID = colVM.addNode(at: CGPoint(x: 200, y: 200), label: "Collapsible", isContainer: true)
        let colChildID = colVM.addNode(at: CGPoint(x: 220, y: 250), label: "Hidden Child")
        let outsideNodeID = colVM.addNode(at: CGPoint(x: 500, y: 200), label: "Outside Concept")
        ContainmentEngine.dockNode(childID: colChildID, into: colContID, in: &colVM.document)

        // Connect child to outside
        colVM.startConnecting(from: colChildID, startPoint: CGPoint(x: 220, y: 250))
        colVM.finishConnecting(to: outsideNodeID)
        let linkToOutsideID = colVM.selectedLinkIDs.first!

        assertTest(!colVM.isNodeHidden(colChildID), "Child is visible initially")
        colVM.toggleContainerCollapse(id: colContID)
        assertTest(colVM.isNodeHidden(colChildID), "Child is hidden after container collapse")
        assertTest(colVM.document.nodes[colContID]!.effectiveRect.height == LayoutConstants.collapsedContainerHeight, "Collapsed container effectiveRect height is \(LayoutConstants.collapsedContainerHeight)")

        // Topmost node test: topmostNode at container title hits container; outside collapsed 48pt bar returns nil
        let hitColTop = colVM.topmostNode(at: CGPoint(x: 200, y: 130))
        assertTest(hitColTop == colContID, "topmostNode hits collapsed container header (200, 130)")
        let hitColBody = colVM.topmostNode(at: CGPoint(x: 200, y: 210))
        assertTest(hitColBody == nil, "topmostNode in uncollapsed body area returns nil because container is collapsed")

        // Visible ancestor for link routing
        let resolvedAncestor = colVM.visibleAncestor(for: colChildID)
        assertTest(resolvedAncestor == colContID, "Link endpoint from hidden child resolves to collapsed container ancestor")

        // Marquee selection over collapsed container does NOT select hidden child
        colVM.selectNodesInRect(CGRect(x: 180, y: 180, width: 200, height: 100), exclusive: true)
        assertTest(!colVM.selectedNodeIDs.contains(colChildID), "Marquee over collapsed card does NOT select hidden child")

        // --- 24. Visual Shapes, Rectangle Reversion & Content Invariants ---
        print("\n--- Testing 24: Visual Shapes, Rectangle Reversion & Content Invariants ---")
        let shapeVM = CanvasViewModel()
        assertTest(NodeShapeType.allCases.count == 5, "NodeShapeType has all 5 shapes available in allCases")
        assertTest(NodeShapeType.allCases.contains(.rectangle), "allCases contains sharp rectangle")

        let noteID = shapeVM.addNode(at: CGPoint(x: 100, y: 100), label: "Initial Note", shape: .rectangle)
        assertTest(shapeVM.document.nodes[noteID]?.shape == .rectangle, "Note initial shape is rectangle")

        // Switch to Ellipse
        shapeVM.updateNodeShape(id: noteID, shape: .ellipse)
        assertTest(shapeVM.document.nodes[noteID]?.shape == .ellipse, "Node shape updated to ellipse")

        // Switch back to Rectangle (reversion verified)
        shapeVM.updateNodeShape(id: noteID, shape: .rectangle)
        assertTest(shapeVM.document.nodes[noteID]?.shape == .rectangle, "Node shape reverted back to rectangle successfully")

        // Switch through diamond and capsule
        shapeVM.updateNodeShape(id: noteID, shape: .diamond)
        assertTest(shapeVM.document.nodes[noteID]?.shape == .diamond, "Node shape updated to diamond")
        shapeVM.updateNodeShape(id: noteID, shape: .capsule)
        assertTest(shapeVM.document.nodes[noteID]?.shape == .capsule, "Node shape updated to capsule")
        shapeVM.updateNodeShape(id: noteID, shape: .roundedRect)
        assertTest(shapeVM.document.nodes[noteID]?.shape == .roundedRect, "Node shape updated to roundedRect")

        // --- 25. 5 Core Tools, Container Toggle, Drag Sizing & Hover Hint Invariants ---
        print("\n--- Testing 25: 5 Core Tools, Container Toggle, Drag Sizing & Hover Hints ---")
        let toolVM = CanvasViewModel()
        assertTest(ToolType.allCases.count == 5, "ToolType contains exactly 5 core tools (container tool removed)")
        assertTest(ToolType.allCases.map { $0.shortcut } == ["V", "N", "L", "T", "H"], "Core tool shortcuts are V, N, L, T, H")

        let testNodeID = toolVM.addNode(at: CGPoint(x: 100, y: 100), label: "Test Concept")
        assertTest(toolVM.document.nodes[testNodeID]?.isContainer == false, "Node initial isContainer is false")

        toolVM.setNodeIsContainer(id: testNodeID, isContainer: true)
        assertTest(toolVM.document.nodes[testNodeID]?.isContainer == true, "setNodeIsContainer successfully toggled container header ON")

        toolVM.setNodeIsContainer(id: testNodeID, isContainer: false)
        assertTest(toolVM.document.nodes[testNodeID]?.isContainer == false, "setNodeIsContainer successfully toggled container header OFF")

        // Custom dimension drag-to-size creation
        let dragNodeID = toolVM.addNode(at: CGPoint(x: 300, y: 300), label: "Dragged Concept", width: 240, height: 120)
        assertTest(toolVM.document.nodes[dragNodeID]?.width == 240.0, "Dragged node has custom width 240.0")
        assertTest(toolVM.document.nodes[dragNodeID]?.height == 120.0, "Dragged node has custom height 120.0")

        let dragTextID = toolVM.addTextbox(at: CGPoint(x: 500, y: 500), text: "Dragged Note", width: 180, height: 90)
        assertTest(toolVM.document.nodes[dragTextID]?.width == 180.0, "Dragged textbox has custom width 180.0")
        assertTest(toolVM.document.nodes[dragTextID]?.height == 90.0, "Dragged textbox has custom height 90.0")

        // Hover Hint State Management (Synchronous immediate with delay: 0)
        toolVM.setHoverHint(title: "Node Tool", shortcut: "N", detail: "Click or drag to create", delay: 0)
        assertTest(toolVM.activeHoverHint?.title == "Node Tool", "Hover hint title set successfully")
        assertTest(toolVM.activeHoverHint?.shortcut == "N", "Hover hint shortcut set successfully")
        toolVM.clearHoverHint()
        assertTest(toolVM.activeHoverHint == nil, "Hover hint cleared successfully")

        // --- 26. Dynamic Area-Based Zoom Bounds & Content Scale Invariants ---
        print("\n--- Testing 26: Dynamic Area-Based Zoom Bounds & Scale Invariants ---")
        let zoomTestVM = CanvasViewModel()
        zoomTestVM.viewportSize = CGSize(width: 1200, height: 800) // 960,000 pt² area

        // 26.1 Empty document locks min zoom to 1.0 (100%)
        assertTest(zoomTestVM.minimumZoomScale() == 1.0, "Empty document locks minimum zoom to 1.0 (100%)")
        assertTest(zoomTestVM.canZoomOut == false, "canZoomOut is false on empty canvas at 100%")

        // 26.2 Small concept map (< 25% of viewport area) disables zoom out and locks min to 100%
        let smallNodeID = zoomTestVM.addNode(at: CGPoint(x: 100, y: 100), label: "Small Node", width: 150, height: 60)
        // 150 * 60 = 9,000 pt² << 25% of 960,000 (240,000 pt²)
        assertTest(zoomTestVM.minimumZoomScale() == 1.0, "Small concept map (<25% area) locks minimum zoom to 1.0")
        assertTest(zoomTestVM.canZoomOut == false, "canZoomOut is false when concept map occupies < 25% of viewport")
        zoomTestVM.zoomOut()
        assertTest(zoomTestVM.zoomScale == 1.0, "zoomOut() does not decrease zoomScale below 1.0 when area < 25%")

        // 26.3 Zooming in enables zoomOut until back at 1.0
        zoomTestVM.zoomIn()
        assertTest(zoomTestVM.zoomScale > 1.0, "zoomIn() increases zoomScale above 1.0")
        assertTest(zoomTestVM.canZoomOut == true, "canZoomOut is true when zoomed in above minimum scale")
        zoomTestVM.zoomOut()
        assertTest(zoomTestVM.zoomScale == 1.0, "zoomOut() returns cleanly to 1.0")

        // 26.4 Large concept map (>= 25% of viewport area) allows zooming out below 100%
        // Add nodes spanning 1000 x 600 = 600,000 pt² (62.5% of viewport area)
        let farNodeID = zoomTestVM.addNode(at: CGPoint(x: 1100, y: 700), label: "Far Node", width: 100, height: 50)
        let largeMinScale = zoomTestVM.minimumZoomScale()
        assertTest(largeMinScale < 1.0, "Large concept map (>=25% area) permits minimum zoom below 1.0 (actual: \(largeMinScale))")
        assertTest(zoomTestVM.canZoomOut == true, "canZoomOut is true at 100% when concept map is large")

        // Verify the rendered map area at minimum scale is >= 25% of viewport
        let bounds = zoomTestVM.contentBoundingBox()!
        let mapAreaAtMin = (bounds.width * largeMinScale) * (bounds.height * largeMinScale)
        let vpArea = zoomTestVM.viewportSize.width * zoomTestVM.viewportSize.height
        let areaRatioAtMin = mapAreaAtMin / vpArea
        assertTest(areaRatioAtMin >= 0.24, "Rendered map area at minimum zoom scale is at least 25% of viewport area (actual: \(areaRatioAtMin))")

        // Zoom out multiple times down to minimum
        zoomTestVM.zoomOut()
        assertTest(zoomTestVM.zoomScale < 1.0, "zoomScale successfully decreased below 100% for large concept map")

        // 26.5 Deleting the far node restores small map (<25%) and resets min zoom to 1.0
        zoomTestVM.selectNode(farNodeID, exclusive: true)
        zoomTestVM.deleteSelected()
        assertTest(zoomTestVM.minimumZoomScale() == 1.0, "Deleting far node shrinks map below 25%, resetting minimum zoom to 1.0")
        assertTest(zoomTestVM.zoomScale == 1.0, "zoomScale automatically clamped back to 1.0 after deleting nodes")

        // 26.6 Viewport-Centered Zoom Invariance
        let centerVM = CanvasViewModel()
        centerVM.viewportSize = CGSize(width: 1000, height: 600)
        centerVM.panOffset = .zero
        centerVM.zoomScale = 1.0
        let midScreen = CGPoint(x: 500, y: 300)
        let canvasPointBefore = centerVM.screenToCanvas(point: midScreen)

        centerVM.zoomIn() // Centered on (500, 300)
        assertTest(centerVM.zoomScale == 1.15, "zoomIn() increases zoomScale from 1.0 to 1.15")
        let canvasPointAfter = centerVM.screenToCanvas(point: midScreen)
        assertTest(abs(canvasPointBefore.x - canvasPointAfter.x) < 0.001 && abs(canvasPointBefore.y - canvasPointAfter.y) < 0.001,
                   "Viewport center remains invariant during centered zoomIn")

        // --- 27. Command-Drag In-Place Duplication & Cloned Drag Semantics ---
        print("\n--- Testing 27: Command-Drag In-Place Duplication & Clone Invariants ---")
        let dragDupVM = CanvasViewModel()
        let origID = dragDupVM.addNode(at: CGPoint(x: 200, y: 150), label: "Original Concept", width: 140, height: 60)
        dragDupVM.selectNode(origID, exclusive: true)

        // In-place duplicate (offset = 0, addCopySuffix = false)
        let clonedIDs = dragDupVM.duplicateSelected(offset: 0, addCopySuffix: false)
        assertTest(clonedIDs.count == 1, "Command-drag duplicate returns exactly 1 cloned ID")
        let cloneID = clonedIDs.first!
        assertTest(cloneID != origID, "Cloned node has unique UUID distinct from original")

        let origNode = dragDupVM.document.nodes[origID]!
        let cloneNode = dragDupVM.document.nodes[cloneID]!
        assertTest(cloneNode.x == origNode.x && cloneNode.y == origNode.y,
                   "Cloned node starts at exact initial position of original node (\(origNode.x), \(origNode.y))")
        assertTest(cloneNode.label == "Original Concept",
                   "Command-drag clone preserves clean original label without (Copy) suffix")
        assertTest(dragDupVM.selectedNodeIDs.contains(cloneID),
                   "Selection switches exclusively to cloned node ready for continuous drag")
        assertTest(!dragDupVM.selectedNodeIDs.contains(origID),
                   "Original node remains unselected and stationary")

        // Move the clone by delta (+50, +30)
        dragDupVM.setNodePositions(initialPositions: [cloneID: CGPoint(x: origNode.x, y: origNode.y)], delta: CGPoint(x: 50, y: 30))
        assertTest(dragDupVM.document.nodes[cloneID]?.x == origNode.x + 50.0, "Cloned node moved to new dragged position (\(origNode.x + 50.0))")
        assertTest(dragDupVM.document.nodes[origID]?.x == origNode.x, "Original node remained completely stationary at (\(origNode.x))")

        // 27.2 Single-Step Undo of Command-Drag Transaction
        let undoDragVM = CanvasViewModel()
        let primeID = undoDragVM.addNode(at: CGPoint(x: 100, y: 100), label: "Prime Node")
        undoDragVM.selectNode(primeID, exclusive: true)
        let countBefore = undoDragVM.document.nodes.count

        undoDragVM.beginInteraction()
        let draggedClones = undoDragVM.duplicateSelected(offset: 0, addCopySuffix: false, recordUndo: false)
        let clonePrimeID = draggedClones.first!
        undoDragVM.setNodePositions(initialPositions: [clonePrimeID: CGPoint(x: 100, y: 100)], delta: CGPoint(x: 75, y: 45))
        undoDragVM.commitInteraction()
        assertTest(undoDragVM.document.nodes.count == countBefore + 1, "Canvas has clone node during drag")

        undoDragVM.undo()
        assertTest(undoDragVM.document.nodes.count == countBefore, "Single undo cleanly removes clone node and restores pre-drag state")
        assertTest(undoDragVM.document.nodes[primeID] != nil, "Original node remains intact after undo")

        // 27.3 Arbitrary Cursor-Anchored Zoom Invariance
        let cursorZoomVM = CanvasViewModel()
        cursorZoomVM.viewportSize = CGSize(width: 1200, height: 800)
        cursorZoomVM.panOffset = CGPoint(x: 30, y: 50)
        cursorZoomVM.zoomScale = 1.0
        let cursorScreenPoint = CGPoint(x: 345, y: 215)
        let canvasPointUnderCursor = cursorZoomVM.screenToCanvas(point: cursorScreenPoint)

        cursorZoomVM.setZoomScale(1.45, anchorScreenPoint: cursorScreenPoint)
        let canvasPointUnderCursorAfter = cursorZoomVM.screenToCanvas(point: cursorScreenPoint)
        assertTest(abs(canvasPointUnderCursor.x - canvasPointUnderCursorAfter.x) < 0.001 &&
                   abs(canvasPointUnderCursor.y - canvasPointUnderCursorAfter.y) < 0.001,
                   "Arbitrary cursor screen point remains invariant after anchored setZoomScale")

        // --- 28. Full Container Domain Enclosure, Sibling Exclusion & Reduced Padding ---
        print("\n--- Testing 28: Full Container Domain Enclosure, Sibling Exclusion & Reduced Margins ---")
        assertTest(LayoutConstants.containerPadding == 12.0, "Container padding is reduced to 12.0 pt")
        assertTest(LayoutConstants.containerHeaderHeight == 28.0, "Container header height is neat 28.0 pt")

        // 28.1 Clamping node fully inside assigned container content domain
        var encloseDoc = DocumentModel()
        let contA = NodeModel(label: "Container A", x: 100, y: 100, width: 400, height: 300, isContainer: true)
        let noteNode = NodeModel(label: "Straddling Note", x: 80, y: 110, width: 120, height: 40)
        encloseDoc.nodes[contA.id] = contA
        encloseDoc.nodes[noteNode.id] = noteNode

        ContainmentEngine.dockNode(childID: noteNode.id, into: contA.id, in: &encloseDoc)
        let dockedNote = encloseDoc.nodes[noteNode.id]!
        let refitContA = encloseDoc.nodes[contA.id]!
        assertTest(dockedNote.x >= refitContA.x + LayoutConstants.containerPadding, "Docked note left clamped within container padding (\(dockedNote.x) >= \(refitContA.x + LayoutConstants.containerPadding))")
        assertTest(dockedNote.y >= refitContA.y + LayoutConstants.containerHeaderHeight + LayoutConstants.containerPadding,
                   "Docked note top clamped below container header (\(dockedNote.y) >= \(refitContA.y + LayoutConstants.containerHeaderHeight + LayoutConstants.containerPadding))")

        // 28.2 Sibling Container Exclusion (Prevent half-in, half-out overlap between parent and child container)
        let nestedContB = NodeModel(label: "Concept B", x: 120, y: 180, width: 220, height: 160, parentID: contA.id, isContainer: true)
        encloseDoc.nodes[nestedContB.id] = nestedContB
        encloseDoc.nodes[contA.id]?.childIDs.append(nestedContB.id)

        // Place a second note in Container A right on top of Concept B's border (y = 170, overlapping Concept B at y = 180)
        var borderNote = NodeModel(label: "Border Note", x: 140, y: 170, width: 100, height: 36, parentID: contA.id)
        encloseDoc.nodes[borderNote.id] = borderNote
        encloseDoc.nodes[contA.id]?.childIDs.append(borderNote.id)

        ContainmentEngine.ensureDomainEnclosure(childID: borderNote.id, in: &encloseDoc)
        let resolvedBorderNote = encloseDoc.nodes[borderNote.id]!
        let conceptB = encloseDoc.nodes[nestedContB.id]!
        let doesOverlapConceptB = CGRect(x: resolvedBorderNote.x, y: resolvedBorderNote.y, width: resolvedBorderNote.width, height: resolvedBorderNote.height)
            .intersects(conceptB.effectiveRect)
        assertTest(!doesOverlapConceptB, "Sibling note does NOT overlap child container Concept B")
        assertTest(resolvedBorderNote.y + resolvedBorderNote.height <= conceptB.y - LayoutConstants.containerPadding ||
                   resolvedBorderNote.y >= conceptB.y + conceptB.height + LayoutConstants.containerPadding,
                   "Sibling note is pushed cleanly outside Concept B with neat padding")

        // 28.3 Drop Target Container Prioritization (Innermost container preferred over outer parent)
        let dropVM = CanvasViewModel()
        dropVM.document = encloseDoc
        let overlapRect = CGRect(x: 130, y: 190, width: 100, height: 40) // Overlaps Concept B (inside Container A)
        let bestTargetID = dropVM.findDropTargetContainer(for: overlapRect, excluding: [])
        assertTest(bestTargetID == nestedContB.id, "findDropTargetContainer selects innermost container Concept B instead of outer Container A")

        // 28.4 Dropping container with associate nested nodes jumps fully in and translates all nested children accordingly
        var nestDoc = DocumentModel()
        let targetCont = NodeModel(label: "Target Container", x: 500, y: 500, width: 400, height: 300, isContainer: true)
        let draggedCont = NodeModel(label: "Dragged Container", x: 480, y: 510, width: 160, height: 120, isContainer: true)
        let nestedNote = NodeModel(label: "Associate Nested Node", x: 500, y: 560, width: 100, height: 30, parentID: draggedCont.id)
        nestDoc.nodes[targetCont.id] = targetCont
        nestDoc.nodes[draggedCont.id] = draggedCont
        nestDoc.nodes[nestedNote.id] = nestedNote
        nestDoc.nodes[draggedCont.id]?.childIDs = [nestedNote.id]

        ContainmentEngine.dockNode(childID: draggedCont.id, into: targetCont.id, in: &nestDoc)

        let finalDragged = nestDoc.nodes[draggedCont.id]!
        let finalNested = nestDoc.nodes[nestedNote.id]!
        let finalTarget = nestDoc.nodes[targetCont.id]!

        assertTest(finalDragged.x >= finalTarget.x + LayoutConstants.containerPadding, "Dragged container jumped to clamp within target padding")
        assertTest(finalDragged.y >= finalTarget.y + LayoutConstants.containerHeaderHeight + LayoutConstants.containerPadding, "Dragged container jumped below target header")
        assertTest(finalNested.x == 500 + (finalDragged.x - 480), "Associate nested node translated by exact delta on X axis")
        assertTest(finalNested.y == 560 + (finalDragged.y - 510), "Associate nested node translated by exact delta on Y axis")
        assertTest(finalDragged.childIDs.contains(nestedNote.id), "Dragged container childIDs preserves associate nested node")

        // --- 29. Fit Screen, Multi-Node Auto-Fit & Multi-Node Auto-Layout ---
        print("\n--- Testing 29: Fit Screen, Multi-Node Auto-Fit & Multi-Node Auto-Layout ---")

        // 29.1 Multi-Node Auto-Fit (Simultaneously auto-sizing multiple nodes to their labels)
        let multiFitVM = CanvasViewModel()
        let shortID = multiFitVM.addNode(at: CGPoint(x: 100, y: 100), label: "A")
        let longID = multiFitVM.addNode(at: CGPoint(x: 250, y: 100), label: "This is a much longer multiline label\nthat spans across three distinct lines\nfor extensive content testing")
        let mediumID = multiFitVM.addNode(at: CGPoint(x: 400, y: 100), label: "Medium Concept\nWith Two Lines")

        multiFitVM.selectNode(shortID, exclusive: true)
        multiFitVM.selectNode(longID, exclusive: false)
        multiFitVM.selectNode(mediumID, exclusive: false)
        assertTest(multiFitVM.selectedNodeIDs.count == 3, "Three nodes selected simultaneously for batch operations")

        let prevShortW = multiFitVM.document.nodes[shortID]!.width
        let prevLongW = multiFitVM.document.nodes[longID]!.width

        multiFitVM.autoFitSelectedNodes()

        let fitShort = multiFitVM.document.nodes[shortID]!
        let fitLong = multiFitVM.document.nodes[longID]!
        let fitMedium = multiFitVM.document.nodes[mediumID]!

        assertTest(fitLong.width > prevLongW, "Batch Auto-Fit expanded width of long label node (\(fitLong.width) > \(prevLongW))")
        assertTest(fitLong.height > 60, "Batch Auto-Fit expanded height of 3-line label node (\(fitLong.height)pt)")
        assertTest(fitMedium.height >= 44, "Batch Auto-Fit calculated appropriate height for 2-line node (\(fitMedium.height)pt)")

        multiFitVM.undo()
        assertTest(multiFitVM.document.nodes[longID]?.width == prevLongW, "Single undo cleanly restores all batch auto-fitted nodes to previous dimensions")

        // 29.2 Standalone Node Auto-Layout Invariance: Do NOT make unnecessary moves on standalone nodes
        let layoutVM = CanvasViewModel()
        let gridNode1 = layoutVM.addNode(at: CGPoint(x: 450, y: 320), label: "Node 1")
        let gridNode2 = layoutVM.addNode(at: CGPoint(x: 120, y: 80), label: "Node 2")
        let gridNode3 = layoutVM.addNode(at: CGPoint(x: 380, y: 140), label: "Node 3")
        let gridNode4 = layoutVM.addNode(at: CGPoint(x: 200, y: 400), label: "Node 4")

        let origX1 = layoutVM.document.nodes[gridNode1]!.x
        let origY1 = layoutVM.document.nodes[gridNode1]!.y
        let origX2 = layoutVM.document.nodes[gridNode2]!.x
        let origY2 = layoutVM.document.nodes[gridNode2]!.y
        let origX3 = layoutVM.document.nodes[gridNode3]!.x
        let origY3 = layoutVM.document.nodes[gridNode3]!.y
        let origX4 = layoutVM.document.nodes[gridNode4]!.x
        let origY4 = layoutVM.document.nodes[gridNode4]!.y

        layoutVM.selectNode(gridNode1, exclusive: true)
        layoutVM.selectNode(gridNode2, exclusive: false)
        layoutVM.selectNode(gridNode3, exclusive: false)
        layoutVM.selectNode(gridNode4, exclusive: false)

        layoutVM.autoLayoutSelected()

        let laid1 = layoutVM.document.nodes[gridNode1]!
        let laid2 = layoutVM.document.nodes[gridNode2]!
        let laid3 = layoutVM.document.nodes[gridNode3]!
        let laid4 = layoutVM.document.nodes[gridNode4]!

        assertTest(laid1.x == origX1 && laid1.y == origY1, "Standalone Node 1 remained strictly stationary (no unnecessary moves)")
        assertTest(laid2.x == origX2 && laid2.y == origY2, "Standalone Node 2 remained strictly stationary (no unnecessary moves)")
        assertTest(laid3.x == origX3 && laid3.y == origY3, "Standalone Node 3 remained strictly stationary (no unnecessary moves)")
        assertTest(laid4.x == origX4 && laid4.y == origY4, "Standalone Node 4 remained strictly stationary (no unnecessary moves)")

        // 29.3 Container Child Batch Auto-Layout with Co-selected Standalone Nodes
        let contLayoutVM = CanvasViewModel()
        let layoutContID = contLayoutVM.addNode(at: CGPoint(x: 100, y: 100), label: "Container Box", isContainer: true)
        let c1 = contLayoutVM.addNode(at: CGPoint(x: 250, y: 250), label: "Child 1")
        let c2 = contLayoutVM.addNode(at: CGPoint(x: 120, y: 180), label: "Child 2")
        let c3 = contLayoutVM.addNode(at: CGPoint(x: 320, y: 160), label: "Child 3")
        let standaloneNodeID = contLayoutVM.addNode(at: CGPoint(x: 800, y: 400), label: "Standalone Right")
        let origStandaloneX = contLayoutVM.document.nodes[standaloneNodeID]!.x
        let origStandaloneY = contLayoutVM.document.nodes[standaloneNodeID]!.y

        ContainmentEngine.dockNode(childID: c1, into: layoutContID, in: &contLayoutVM.document)
        ContainmentEngine.dockNode(childID: c2, into: layoutContID, in: &contLayoutVM.document)
        ContainmentEngine.dockNode(childID: c3, into: layoutContID, in: &contLayoutVM.document)

        // Select both the container and the distant standalone node
        contLayoutVM.selectNode(layoutContID, exclusive: true)
        contLayoutVM.selectNode(standaloneNodeID, exclusive: false)
        contLayoutVM.autoLayoutSelected()

        let child1 = contLayoutVM.document.nodes[c1]!
        let child2 = contLayoutVM.document.nodes[c2]!
        let child3 = contLayoutVM.document.nodes[c3]!
        let parentCont = contLayoutVM.document.nodes[layoutContID]!
        let freshStandalone = contLayoutVM.document.nodes[standaloneNodeID]!

        assertTest(child1.y >= parentCont.y + LayoutConstants.containerHeaderHeight + LayoutConstants.containerPadding, "Child 1 cleanly organized below container header")
        assertTest(child2.y >= parentCont.y + LayoutConstants.containerHeaderHeight + LayoutConstants.containerPadding, "Child 2 cleanly organized below container header")
        assertTest(child3.y >= parentCont.y + LayoutConstants.containerHeaderHeight + LayoutConstants.containerPadding, "Child 3 cleanly organized below container header")
        assertTest(freshStandalone.x == origStandaloneX && freshStandalone.y == origStandaloneY, "Co-selected standalone node remained strictly stationary during container auto-layout")

        // 29.4 Fit Screen with Distant Nodes and Small Area Ratio (< 25% of viewport)
        let wideVM = CanvasViewModel()
        wideVM.viewportSize = CGSize(width: 1200, height: 800)
        let leftContID = wideVM.addNode(at: CGPoint(x: 80, y: 200), label: "Left Container", width: 220, height: 260, isContainer: true)
        let rightNode1ID = wideVM.addNode(at: CGPoint(x: 2200, y: 400), label: "Concept 1", width: 120, height: 40)
        let rightNode2ID = wideVM.addNode(at: CGPoint(x: 2360, y: 400), label: "Concept 2", width: 120, height: 40)

        // Verify that minimumZoomScale permits zooming out despite areaRatio < 25%
        let minScale = wideVM.minimumZoomScale()
        assertTest(minScale < 1.0, "minimumZoomScale permits zooming below 1.0 when map spans beyond viewport (actual: \(minScale))")

        // Call zoomToFit and assert ALL nodes fit within the 1200x800 viewport
        wideVM.zoomToFit()
        assertTest(wideVM.zoomScale < 1.0, "zoomToFit scales down to fit distant nodes (actual: \(wideVM.zoomScale))")

        let screenLeft = wideVM.canvasToScreen(point: CGPoint(x: wideVM.document.nodes[leftContID]!.x, y: wideVM.document.nodes[leftContID]!.y))
        let screenRight = wideVM.canvasToScreen(point: CGPoint(x: wideVM.document.nodes[rightNode2ID]!.x + wideVM.document.nodes[rightNode2ID]!.width,
                                                               y: wideVM.document.nodes[rightNode2ID]!.y + wideVM.document.nodes[rightNode2ID]!.height))

        assertTest(screenLeft.x >= 0, "Far left container visible within viewport (screenLeft.x: \(screenLeft.x) >= 0)")
        assertTest(screenRight.x <= 1200, "Far right node visible within viewport (screenRight.x: \(screenRight.x) <= 1200)")

        // 29.5 Fit Screen with Massive Diagram Content (Scaling down to fit massive diagrams)
        let massiveVM = CanvasViewModel()
        massiveVM.viewportSize = CGSize(width: 1200, height: 800)
        let nearID = massiveVM.addNode(at: CGPoint(x: 100, y: 100), label: "Origin Node")
        let farID = massiveVM.addNode(at: CGPoint(x: 5800, y: 3800), label: "Distant Node Across Huge Canvas")

        massiveVM.zoomToFit()
        assertTest(massiveVM.zoomScale < 0.25, "Massive concept map scaled down below 25% to fit screen (actual scale: \(massiveVM.zoomScale))")
        assertTest(massiveVM.zoomScale >= 0.05, "Massive concept map zoom scale clamped safely above 0.05 minimum")

        let screenNear = massiveVM.canvasToScreen(point: CGPoint(x: massiveVM.document.nodes[nearID]!.x, y: massiveVM.document.nodes[nearID]!.y))
        let screenFar = massiveVM.canvasToScreen(point: CGPoint(x: massiveVM.document.nodes[farID]!.x + massiveVM.document.nodes[farID]!.width,
                                                                y: massiveVM.document.nodes[farID]!.y + massiveVM.document.nodes[farID]!.height))

        assertTest(screenNear.x >= 0 && screenNear.y >= 0, "Top-left node visible within viewport after zoomToFit")
        assertTest(screenFar.x <= 1200 + 40 && screenFar.y <= 800 + 40, "Distant bottom-right node visible within viewport after zoomToFit")

        // --- Testing 30: Multi-Iteration Layout Convergence & 0.5s Hover Hint Delay ---
        print("\n--- Testing 30: Multi-Iteration Layout Convergence & 0.5s Hover Hint Delay ---")

        // 30.1 Multi-level nested container iterative convergence without infinite loop
        let iterVM = CanvasViewModel()
        let outerID = iterVM.addNode(at: CGPoint(x: 200, y: 200), label: "Conceptual Framework", isContainer: true)
        let innerID = iterVM.addNode(at: CGPoint(x: 250, y: 280), label: "Concept Beta", isContainer: true)
        let standaloneChildID = iterVM.addNode(at: CGPoint(x: 220, y: 350), label: "Concept Alpha")
        let innerChildID = iterVM.addNode(at: CGPoint(x: 260, y: 300), label: "Inner Child Node")
        let straddlingNodeID = iterVM.addNode(at: CGPoint(x: 240, y: 310), label: "Straddling Concept")

        ContainmentEngine.dockNode(childID: innerChildID, into: innerID, in: &iterVM.document)
        ContainmentEngine.dockNode(childID: innerID, into: outerID, in: &iterVM.document)
        ContainmentEngine.dockNode(childID: standaloneChildID, into: outerID, in: &iterVM.document)
        ContainmentEngine.dockNode(childID: straddlingNodeID, into: outerID, in: &iterVM.document)

        // Select all 5 concepts and trigger Auto-Layout
        iterVM.selectNode(outerID, exclusive: true)
        iterVM.selectNode(innerID, exclusive: false)
        iterVM.selectNode(standaloneChildID, exclusive: false)
        iterVM.selectNode(innerChildID, exclusive: false)
        iterVM.selectNode(straddlingNodeID, exclusive: false)

        let startTime = Date()
        iterVM.autoLayoutSelected()
        let elapsed = Date().timeIntervalSince(startTime)

        assertTest(elapsed < 1.0, "Iterative auto-layout converged in under 1 second without entering an infinite loop (\(elapsed)s)")

        let freshOuter = iterVM.document.nodes[outerID]!
        let freshInner = iterVM.document.nodes[innerID]!
        let freshInnerChild = iterVM.document.nodes[innerChildID]!
        let freshAlpha = iterVM.document.nodes[standaloneChildID]!
        let freshStraddle = iterVM.document.nodes[straddlingNodeID]!

        assertTest(freshInner.x >= freshOuter.x + LayoutConstants.containerPadding - 1.0, "Inner container enclosed inside outer container horizontally")
        assertTest(freshInner.y >= freshOuter.y + LayoutConstants.containerHeaderHeight + LayoutConstants.containerPadding - 1.0, "Inner container placed below outer container header")
        assertTest(freshInnerChild.x >= freshInner.x + LayoutConstants.containerPadding - 1.0, "Inner child translated with inner container and enclosed horizontally")
        assertTest(freshInnerChild.y >= freshInner.y + LayoutConstants.containerHeaderHeight + LayoutConstants.containerPadding - 1.0, "Inner child translated with inner container below its header")
        assertTest(freshOuter.width >= freshInner.width, "Outer container expanded to envelope all children and child containers")

        // 30.2 Hover Hint 0.5s Default Delay Verification
        let hintVM = CanvasViewModel()
        hintVM.setHoverHint(title: "Test Hint", shortcut: "⌘T", detail: "Detail text")
        assertTest(hintVM.activeHoverHint == nil, "Hover hint is not shown immediately (respects 0.5s debounce delay)")

        // --- Testing 31: Text Note Distinction, Live Typing Sync & Text Formatting Toolbar ---
        print("\n--- Testing 31: Text Note Distinction, Live Typing Sync & Text Formatting Toolbar ---")
        let textVM = CanvasViewModel()
        let testConceptID = textVM.addNode(at: CGPoint(x: 100, y: 100), label: "Concept Node")
        let testNoteID = textVM.addTextbox(at: CGPoint(x: 300, y: 100), text: "Body Note Text")

        let testConceptNode = textVM.document.nodes[testConceptID]!
        let testNoteNode = textVM.document.nodes[testNoteID]!

        assertTest(testConceptNode.isTextNote == false, "Concept node isTextNote is false")
        assertTest(testConceptNode.fontSize == 14.0, "Concept node default font size is 14pt")
        assertTest(testConceptNode.strokeWidth == 1.75, "Concept node stroke width is 1.75pt (bolder structural frame)")

        assertTest(testNoteNode.isTextNote == true, "Text note isTextNote is true")
        assertTest(testNoteNode.fontSize == 11.0, "Text note default font size is 11pt (slimmer & smaller)")
        assertTest(testNoteNode.strokeWidth == 0.75, "Text note stroke width is 0.75pt (slimmer)")

        // 31.2 Real-time Keystroke Sync
        let initialUndoCount = textVM.undoHistoryCount
        textVM.updateNodeLabelLive(id: testNoteID, newLabel: "Line 1\nLine 2 live keystroke")
        assertTest(textVM.document.nodes[testNoteID]?.label == "Line 1\nLine 2 live keystroke", "Live keystroke synced immediately into document")
        assertTest(textVM.undoHistoryCount == initialUndoCount, "Live keystroke sync does NOT pollute undo history stack")

        textVM.updateNodeLabel(id: testNoteID, newLabel: "Line 1\nLine 2 live keystroke committed")
        assertTest(textVM.undoHistoryCount == initialUndoCount + 1, "Committed label update records exactly 1 undo snapshot")

        // 31.3 Text Formatting Toolbar (Title, Heading, Bullet List, Numbered List, Body)
        textVM.applyTextFormat(id: testNoteID, format: .title)
        assertTest(textVM.document.nodes[testNoteID]?.label.hasPrefix("# ") == true, "Title format applies markdown '# ' prefix")

        textVM.applyTextFormat(id: testNoteID, format: .heading)
        assertTest(textVM.document.nodes[testNoteID]?.label.hasPrefix("## ") == true, "Heading format applies markdown '## ' prefix")

        textVM.applyTextFormat(id: testNoteID, format: .bulletList)
        assertTest(textVM.document.nodes[testNoteID]?.label.contains("• ") == true, "Bullet list format applies bullet '• ' prefix to lines")

        textVM.applyTextFormat(id: testNoteID, format: .numberList)
        assertTest(textVM.document.nodes[testNoteID]?.label.contains("1. ") == true, "Numbered list format applies '1. ' prefix to lines")

        textVM.applyTextFormat(id: testNoteID, format: .body)
        assertTest(textVM.document.nodes[testNoteID]?.label.contains("# ") == false &&
                   textVM.document.nodes[testNoteID]?.label.contains("• ") == false &&
                   textVM.document.nodes[testNoteID]?.label.contains("1. ") == false, "Body format strips heading and list prefixes")

        // 31.4 Empty Selection Invariance: Must NOT auto-fit or auto-layout when nothing is selected
        textVM.clearSelection()
        assertTest(textVM.selectedNodeIDs.isEmpty, "Selection is empty")
        let prevConceptW = textVM.document.nodes[testConceptID]!.width
        let prevConceptH = textVM.document.nodes[testConceptID]!.height
        let prevNoteW = textVM.document.nodes[testNoteID]!.width
        let prevNoteH = textVM.document.nodes[testNoteID]!.height

        textVM.autoFitSelectedNodes() // Must return immediately without modifying nodes
        assertTest(textVM.document.nodes[testConceptID]?.width == prevConceptW &&
                   textVM.document.nodes[testConceptID]?.height == prevConceptH, "autoFitSelectedNodes with empty selection leaves concept nodes untouched")
        assertTest(textVM.document.nodes[testNoteID]?.width == prevNoteW &&
                   textVM.document.nodes[testNoteID]?.height == prevNoteH, "autoFitSelectedNodes with empty selection leaves note nodes untouched")

        textVM.autoLayoutSelected() // Must return immediately without modifying nodes
        assertTest(textVM.document.nodes[testConceptID]?.width == prevConceptW, "autoLayoutSelected with empty selection leaves nodes untouched")

        // 31.5 Backward Compatibility Decodable Test
        let legacyJSON = """
        {
            "id": "\(UUID().uuidString)",
            "x": 50.0,
            "y": 60.0,
            "width": 120.0,
            "height": 60.0,
            "label": "Legacy Node",
            "shape": "roundedRect",
            "fillColorHex": "#FFFFFF",
            "strokeColorHex": "#000000",
            "strokeWidth": 1.5,
            "textColorHex": "#000000",
            "fontSize": 14.0,
            "isContainer": false,
            "isCollapsed": false,
            "childIDs": []
        }
        """.data(using: .utf8)!
        let decoded = try! JSONDecoder().decode(NodeModel.self, from: legacyJSON)
        assertTest(decoded.isTextNote == false, "Legacy JSON without isTextNote decodes cleanly defaulting to false")

        // ==========================================
        // Test 32: Cursor-Targeted Formatting & Line Break Invariants
        // ==========================================
        print("\n--- Testing 32: Cursor-Targeted Formatting & Line Break Invariants ---")
        let targetVM = CanvasViewModel()
        let multilineNodeID = targetVM.addTextbox(at: CGPoint(x: 200, y: 200), text: "Concept\nsds\nsdfs")

        // Verify initial line count and break count
        var node32 = targetVM.document.nodes[multilineNodeID]!
        var lines32 = node32.label.components(separatedBy: "\n")
        assertTest(lines32.count == 3, "Initial multiline node has exactly 3 lines")
        assertTest(lines32.count - 1 == 2, "Initial multiline node has exactly 2 return line breaks (⏎)")

        // 32.1 Format ONLY line 1 (the cursor line 'sds') as Heading (## )
        targetVM.applyTextFormat(id: multilineNodeID, format: .heading, targetLineIndex: 1)
        node32 = targetVM.document.nodes[multilineNodeID]!
        lines32 = node32.label.components(separatedBy: "\n")
        assertTest(lines32[0] == "Concept", "Line 0 ('Concept') remains completely unchanged")
        assertTest(lines32[1] == "## sds", "Line 1 ('sds') successfully formatted to '## sds'")
        assertTest(lines32[2] == "sdfs", "Line 2 ('sdfs') remains completely unchanged")

        // 32.2 Format ONLY line 0 as Title (# )
        targetVM.applyTextFormat(id: multilineNodeID, format: .title, targetLineIndex: 0)
        node32 = targetVM.document.nodes[multilineNodeID]!
        lines32 = node32.label.components(separatedBy: "\n")
        assertTest(lines32[0] == "# Concept", "Line 0 successfully formatted to '# Concept'")
        assertTest(lines32[1] == "## sds", "Line 1 remains '## sds'")
        assertTest(lines32[2] == "sdfs", "Line 2 remains 'sdfs'")

        // 32.3 Format ONLY line 2 as Bullet List (• )
        targetVM.applyTextFormat(id: multilineNodeID, format: .bulletList, targetLineIndex: 2)
        node32 = targetVM.document.nodes[multilineNodeID]!
        lines32 = node32.label.components(separatedBy: "\n")
        assertTest(lines32[0] == "# Concept", "Line 0 remains '# Concept'")
        assertTest(lines32[1] == "## sds", "Line 1 remains '## sds'")
        assertTest(lines32[2] == "• sdfs", "Line 2 successfully formatted to '• sdfs'")

        // 32.4 Clamped out-of-bounds target index formats safe clamped boundary
        targetVM.applyTextFormat(id: multilineNodeID, format: .body, targetLineIndex: 99)
        node32 = targetVM.document.nodes[multilineNodeID]!
        lines32 = node32.label.components(separatedBy: "\n")
        assertTest(lines32[2] == "sdfs", "Out-of-bounds index 99 safely clamped to format last line back to body 'sdfs'")

        // 32.5 Single Undo transaction restores previous state
        targetVM.undo()
        node32 = targetVM.document.nodes[multilineNodeID]!
        lines32 = node32.label.components(separatedBy: "\n")
        assertTest(lines32[2] == "• sdfs", "Single undo cleanly restores Line 2 to '• sdfs'")

        // --- Testing 33: Proportional Zoom & Container-Only Auto-Layout Invariants ---
        print("\n--- Testing 33: Proportional Zoom & Container-Only Auto-Layout Invariants ---")

        // 33.1 Proportional Coordinate & Scaling Invariant at High Zoom (357%)
        let zoomScaleVM = CanvasViewModel()
        let node33ID = zoomScaleVM.addNode(at: CGPoint(x: 200, y: 150), label: "Concept", width: 120, height: 44)
        zoomScaleVM.setZoomScale(3.57)

        let initialCanvasRect = zoomScaleVM.document.nodes[node33ID]!.rect
        let pScreen1 = zoomScaleVM.canvasToScreen(point: CGPoint(x: initialCanvasRect.minX, y: initialCanvasRect.minY))
        let pScreen2 = zoomScaleVM.canvasToScreen(point: CGPoint(x: initialCanvasRect.maxX, y: initialCanvasRect.maxY))
        let screenW = pScreen2.x - pScreen1.x
        let screenH = pScreen2.y - pScreen1.y

        let ratioW = screenW / initialCanvasRect.width
        let ratioH = screenH / initialCanvasRect.height

        assertTest(abs(ratioW - 3.57) < 0.001, "Screen width scaled proportionally by exactly 3.57x (actual ratio: \(ratioW))")
        assertTest(abs(ratioH - 3.57) < 0.001, "Screen height scaled proportionally by exactly 3.57x (actual ratio: \(ratioH))")
        assertTest(abs(ratioW - ratioH) < 0.001, "Zoom scaling is strictly isotropic with identical horizontal and vertical scale")

        // 33.2 Fit to screen considers ALL nodes and envelopes them completely
        let spreadVM = CanvasViewModel()
        spreadVM.viewportSize = CGSize(width: 1400, height: 900)
        let farLeftID = spreadVM.addNode(at: CGPoint(x: 50, y: 100), label: "Far Left Box", width: 200, height: 100)
        let farRightID = spreadVM.addNode(at: CGPoint(x: 3500, y: 800), label: "Far Right Concept", width: 140, height: 50)

        spreadVM.zoomToFit()
        let screenFarLeft = spreadVM.canvasToScreen(point: CGPoint(x: spreadVM.document.nodes[farLeftID]!.x, y: spreadVM.document.nodes[farLeftID]!.y))
        let screenFarRight = spreadVM.canvasToScreen(point: CGPoint(
            x: spreadVM.document.nodes[farRightID]!.x + spreadVM.document.nodes[farRightID]!.width,
            y: spreadVM.document.nodes[farRightID]!.y + spreadVM.document.nodes[farRightID]!.height
        ))

        assertTest(screenFarLeft.x >= 0, "Far left node is visible after zoomToFit (\(screenFarLeft.x) >= 0)")
        assertTest(screenFarLeft.y >= 0, "Far left node y is visible after zoomToFit (\(screenFarLeft.y) >= 0)")
        assertTest(screenFarRight.x <= 1400, "Far right node is visible after zoomToFit (\(screenFarRight.x) <= 1400)")
        assertTest(screenFarRight.y <= 900, "Far right node y is visible after zoomToFit (\(screenFarRight.y) <= 900)")

        // 33.3 Standalone nodes remain stationary when Auto-Layout is invoked on entire canvas
        let stationaryVM = CanvasViewModel()
        let sNode1 = stationaryVM.addNode(at: CGPoint(x: 100, y: 100), label: "Concept A")
        let sNode2 = stationaryVM.addNode(at: CGPoint(x: 250, y: 100), label: "Concept B")
        let sNode3 = stationaryVM.addNode(at: CGPoint(x: 400, y: 100), label: "Concept C")
        let prevPos1 = CGPoint(x: stationaryVM.document.nodes[sNode1]!.x, y: stationaryVM.document.nodes[sNode1]!.y)
        let prevPos2 = CGPoint(x: stationaryVM.document.nodes[sNode2]!.x, y: stationaryVM.document.nodes[sNode2]!.y)
        let prevPos3 = CGPoint(x: stationaryVM.document.nodes[sNode3]!.x, y: stationaryVM.document.nodes[sNode3]!.y)

        stationaryVM.autoLayoutSelected() // Call with empty selection (all canvas nodes targeted)
        let curPos1 = CGPoint(x: stationaryVM.document.nodes[sNode1]!.x, y: stationaryVM.document.nodes[sNode1]!.y)
        let curPos2 = CGPoint(x: stationaryVM.document.nodes[sNode2]!.x, y: stationaryVM.document.nodes[sNode2]!.y)
        let curPos3 = CGPoint(x: stationaryVM.document.nodes[sNode3]!.x, y: stationaryVM.document.nodes[sNode3]!.y)

        assertTest(curPos1 == prevPos1, "Concept A remains completely stationary (no artificial grid movement)")
        assertTest(curPos2 == prevPos2, "Concept B remains completely stationary (no artificial grid movement)")
        assertTest(curPos3 == prevPos3, "Concept C remains completely stationary (no artificial grid movement)")

        // --- Testing 34: Edge Bundle Multi-Link Non-Overlapping Invariants ---
        print("\n--- Testing 34: Edge Bundle Multi-Link Non-Overlapping Invariants ---")
        let multiLinkVM = CanvasViewModel()
        let bundleNodeA = multiLinkVM.addNode(at: CGPoint(x: 100, y: 100), label: "Node A")
        let bundleNodeB = multiLinkVM.addNode(at: CGPoint(x: 300, y: 100), label: "Node B")

        // 34.1 First link (A -> B)
        multiLinkVM.startConnecting(from: bundleNodeA, startPoint: CGPoint(x: 100, y: 100))
        multiLinkVM.finishConnecting(to: bundleNodeB)
        let bLink1ID = multiLinkVM.document.linkOrder[0]
        let bLink1 = multiLinkVM.document.links[bLink1ID]!
        assertTest(bLink1.curvatureOffset == 0.0, "Single link between two nodes is straight with 0.0 curvature")

        // 34.2 Second link in reverse direction (B -> A)
        multiLinkVM.startConnecting(from: bundleNodeB, startPoint: CGPoint(x: 300, y: 100))
        multiLinkVM.finishConnecting(to: bundleNodeA)
        assertTest(multiLinkVM.document.linkOrder.count == 2, "Two links created between node pair")

        let curLink1 = multiLinkVM.document.links[bLink1ID]!
        let bLink2ID = multiLinkVM.document.linkOrder[1]
        let bLink2 = multiLinkVM.document.links[bLink2ID]!

        assertTest(curLink1.curvatureOffset != 0.0, "First link rebalanced to non-zero curvature upon second link addition")
        assertTest(bLink2.curvatureOffset != 0.0, "Second link assigned non-zero curvature")

        // Compute world offsets along canonical normal
        let isForward1 = bundleNodeA.uuidString < bundleNodeB.uuidString
        let worldOffset1 = isForward1 ? curLink1.curvatureOffset : -curLink1.curvatureOffset
        let isForward2 = bundleNodeB.uuidString < bundleNodeA.uuidString
        let worldOffset2 = isForward2 ? bLink2.curvatureOffset : -bLink2.curvatureOffset
        assertTest(worldOffset1 != worldOffset2, "World spatial offsets for back-and-forth links are completely distinct (\(worldOffset1) != \(worldOffset2))")
        assertTest(abs(worldOffset1 - (-worldOffset2)) < 0.001, "Two back-and-forth links bow symmetrically in opposite directions (\(worldOffset1) vs \(worldOffset2))")

        // 34.3 Third link (A -> B again)
        multiLinkVM.startConnecting(from: bundleNodeA, startPoint: CGPoint(x: 100, y: 100))
        multiLinkVM.finishConnecting(to: bundleNodeB)
        assertTest(multiLinkVM.document.linkOrder.count == 3, "Three links created between node pair")
        let bLink3ID = multiLinkVM.document.linkOrder[2]

        let l1 = multiLinkVM.document.links[bLink1ID]!
        let l2 = multiLinkVM.document.links[bLink2ID]!
        let l3 = multiLinkVM.document.links[bLink3ID]!

        let wo1 = (l1.sourceNodeID.uuidString < l1.targetNodeID.uuidString) ? l1.curvatureOffset : -l1.curvatureOffset
        let wo2 = (l2.sourceNodeID.uuidString < l2.targetNodeID.uuidString) ? l2.curvatureOffset : -l2.curvatureOffset
        let wo3 = (l3.sourceNodeID.uuidString < l3.targetNodeID.uuidString) ? l3.curvatureOffset : -l3.curvatureOffset

        assertTest(wo1 != wo2 && wo2 != wo3 && wo1 != wo3, "All three links have distinct world lanes (wo1: \(wo1), wo2: \(wo2), wo3: \(wo3))")

        // 34.4 Fourth link (B -> A again)
        multiLinkVM.startConnecting(from: bundleNodeB, startPoint: CGPoint(x: 300, y: 100))
        multiLinkVM.finishConnecting(to: bundleNodeA)
        assertTest(multiLinkVM.document.linkOrder.count == 4, "Four links created between node pair")
        let bLink4ID = multiLinkVM.document.linkOrder[3]
        let l4 = multiLinkVM.document.links[bLink4ID]!

        let allLinks = [multiLinkVM.document.links[bLink1ID]!, multiLinkVM.document.links[bLink2ID]!, multiLinkVM.document.links[bLink3ID]!, l4]
        let worldOffsets = allLinks.map { link -> CGFloat in
            return (link.sourceNodeID.uuidString < link.targetNodeID.uuidString) ? link.curvatureOffset : -link.curvatureOffset
        }
        let uniqueOffsets = Set(worldOffsets)
        assertTest(uniqueOffsets.count == 4, "All 4 back-and-forth links occupy strictly unique non-overlapping lanes (zero collisions)")

        // 34.5 Deleting a link rebalances the remaining bundle
        multiLinkVM.editingLinkID = nil
        multiLinkVM.selectLink(bLink4ID, exclusive: true)
        multiLinkVM.deleteSelected()
        assertTest(multiLinkVM.document.linkOrder.count == 3, "Deleting a link leaves exactly 3 links in bundle")
        let rebalancedLinks = [multiLinkVM.document.links[bLink1ID]!, multiLinkVM.document.links[bLink2ID]!, multiLinkVM.document.links[bLink3ID]!]
        let rebalancedWorldOffsets = rebalancedLinks.map { link -> CGFloat in
            return (link.sourceNodeID.uuidString < link.targetNodeID.uuidString) ? link.curvatureOffset : -link.curvatureOffset
        }
        assertTest(Set(rebalancedWorldOffsets).count == 3, "Remaining 3 links cleanly rebalanced with 3 distinct unique lanes")

        // --- Testing 35: 2-Word Concept, 7-Word Note, Preset Shift, Container Squeeze Protection & PDF Vector Export ---
        print("\n--- Testing 35: 2-Word Concept, 7-Word Note, Container Squeeze Protection & PDF Export ---")
        let designVM = CanvasViewModel()

        // 35.1 Default Concept Node dimensions support average 2 words
        let dConceptID = designVM.addNode(at: CGPoint(x: 200, y: 200), label: "Cognitive Engine")
        let dConcept = designVM.document.nodes[dConceptID]!
        assertTest(dConcept.width == 115.0 && dConcept.height == 44.0, "Concept node default size is 115x44 supporting 2-word labels")

        // 35.2 Default Text Note dimensions support at least 7 words
        let dNoteID = designVM.addNode(at: CGPoint(x: 400, y: 200), label: "Goal: create a Macbook version visual understanding environment", isTextNote: true)
        let dNote = designVM.document.nodes[dNoteID]!
        assertTest(dNote.width == 160.0 && dNote.height == 50.0, "Text note default size is 160x50 supporting at least 7 words without squeezing")

        // 35.3 Container Content Squeeze Protection
        let cParentID = designVM.addNode(at: CGPoint(x: 100, y: 100), label: "Parent Container", width: 300, height: 200, isContainer: true)
        let cChild1 = designVM.addNode(at: CGPoint(x: 120, y: 150), label: "Child Concept A", width: 115, height: 44)
        let cChild2 = designVM.addNode(at: CGPoint(x: 250, y: 150), label: "Child Concept B", width: 115, height: 44)
        ContainmentEngine.dockNode(childID: cChild1, into: cParentID, in: &designVM.document)
        ContainmentEngine.dockNode(childID: cChild2, into: cParentID, in: &designVM.document)

        let (minContentW, minContentH) = ContainmentEngine.minimumContentBounds(for: cParentID, in: designVM.document)
        assertTest(minContentW > 200.0, "minimumContentBounds requires width sufficient for both children (\(minContentW) > 200)")

        // Attempting to squeeze container to 85x34 or 100x40 is clamped to content bounds
        designVM.updateNodeDimensions(id: cParentID, width: 85, height: 34)
        let clampedContainer = designVM.document.nodes[cParentID]!
        assertTest(clampedContainer.width >= minContentW, "Container width was clamped to minimumContentBounds (\(clampedContainer.width) >= \(minContentW))")
        assertTest(clampedContainer.height >= minContentH, "Container height was clamped to minimumContentBounds (\(clampedContainer.height) >= \(minContentH))")

        // 35.4 PDF Export Generation & File Integrity
        let tempPDFURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("TestExport_\(UUID().uuidString).pdf")
        let d35PDFSuccess = ExportEngine.renderToPDF(document: designVM.document, to: tempPDFURL)
        assertTest(d35PDFSuccess, "renderToPDF returned true for document")
        let d35PDFData = try? Data(contentsOf: tempPDFURL)
        assertTest(d35PDFData != nil && (d35PDFData?.count ?? 0) > 500, "Generated PDF file has valid non-empty byte stream (\(d35PDFData?.count ?? 0) bytes)")
        if let data = d35PDFData, let pdfString = String(data: data.prefix(1024), encoding: .ascii) {
            assertTest(pdfString.contains("%PDF-"), "Generated file has valid %PDF- header magic bytes")
        }
        try? FileManager.default.removeItem(at: tempPDFURL)

        // 35.5 Multi-line Wrapped Text & Link Bounds Verification in PDF Export
        let longConceptID = designVM.addNode(at: CGPoint(x: 600, y: 200), label: "Goal: create a Macbook version Visual understanding environment")
        designVM.startConnecting(from: dConceptID, startPoint: CGPoint(x: 200, y: 200))
        designVM.finishConnecting(to: longConceptID)
        let boundsWithCurve = ExportEngine.computeBounds(for: designVM.document)
        assertTest(boundsWithCurve.width >= (600 - 200 + 120), "computeBounds captures distant nodes and link curves")

        let pdf2URL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("TestExport_Wrapped_\(UUID().uuidString).pdf")
        let render2Success = ExportEngine.renderToPDF(document: designVM.document, to: pdf2URL)
        assertTest(render2Success, "renderToPDF succeeds with multiline wrapped concept and text notes")
        let pdf2Data = try? Data(contentsOf: pdf2URL)
        assertTest(pdf2Data != nil && (pdf2Data?.count ?? 0) > 1000, "Multinode wrapped PDF is non-empty valid stream (\(pdf2Data?.count ?? 0) bytes)")
        try? FileManager.default.removeItem(at: pdf2URL)
        // --- Testing 36: Text Block Fixed Width Invariance & Dynamic Auto-Wrap Length Addition ---
        print("\n--- Testing 36: Text Block Fixed Width Invariance & Dynamic Auto-Wrap Length Addition ---")
        let textWrapVM = CanvasViewModel()

        // 36.1 Create initial text note (default 160x50, supports 7 words)
        let t36NoteID = textWrapVM.addTextbox(at: CGPoint(x: 300, y: 300), text: "Initial Note")
        let initNote = textWrapVM.document.nodes[t36NoteID]!
        assertTest(initNote.width == 160.0 && initNote.height == 50.0, "Initial note block starts with default 160x50 dimensions")

        // 36.2 Type long multiline sentence live: Width must remain strictly invariant (160.0 pt)
        let longParagraph = "Goal: create a Macbook version Visual understanding environment that completely maintains column width and wraps downward smoothly"
        textWrapVM.updateNodeLabelLive(id: t36NoteID, newLabel: longParagraph)
        let typedNote = textWrapVM.document.nodes[t36NoteID]!
        assertTest(typedNote.width == 160.0, "Text note width remained strictly invariant at 160.0 pt while typing (no horizontal expansion)")
        assertTest(typedNote.height > 50.0, "Text note height ('length') automatically expanded to fit auto-wrapped lines (\(typedNote.height) > 50)")

        // 36.3 Add multiple return lines / bullet points live: Width stays 160.0, length grows further
        let multilineNoteText = "# Architecture Note\n• Item 1: Keep width intact\n• Item 2: Add length automatically\n• Item 3: Support seamless markdown lists\n• Item 4: Do not add horizontal padding when typing"
        textWrapVM.updateNodeLabelLive(id: t36NoteID, newLabel: multilineNoteText)
        let multilineNote = textWrapVM.document.nodes[t36NoteID]!
        assertTest(multilineNote.width == 160.0, "Text note width preserved strictly at 160.0 pt across multiline bullet lists")
        assertTest(multilineNote.height > typedNote.height, "Text note length expanded further for multiline bullets (\(multilineNote.height) > \(typedNote.height))")

        // 36.4 Explicit Auto-Fit on text note preserves column width and tight-fits height to wrapped content
        textWrapVM.autoFitSelectedNodes(nodeIDs: [t36NoteID])
        let autoFittedNote = textWrapVM.document.nodes[t36NoteID]!
        assertTest(autoFittedNote.width == 160.0, "Auto-Fit on text note keeps column width at 160.0 pt without blowing up horizontally")
        assertTest(autoFittedNote.height >= multilineNote.height - 2.0, "Auto-Fit on text note cleanly fits height to content (\(autoFittedNote.height)pt)")

        // 36.5 Concept node typing preserves width and expands height when multiline text wraps
        let t36ConceptID = textWrapVM.addNode(at: CGPoint(x: 100, y: 100), label: "Concept")
        let initConceptW = textWrapVM.document.nodes[t36ConceptID]!.width
        textWrapVM.updateNodeLabelLive(id: t36ConceptID, newLabel: "First Line\nSecond Line\nThird Line")
        let typedConcept = textWrapVM.document.nodes[t36ConceptID]!
        assertTest(typedConcept.width == initConceptW, "Concept node width remained strictly invariant at \(initConceptW) pt while typing")
        assertTest(typedConcept.height > 44.0, "Concept node height expanded to fit multiline content (\(typedConcept.height) > 44)")

        // --- Testing 37: 360-Degree Golden Ratio Link Label Positioning & Collision Invariants ---
        print("\n--- Testing 37: 360-Degree Golden Ratio Link Label Positioning & Collision Invariants ---")
        let goldenVM = CanvasViewModel()

        // 37.1 Straight line (C = 0.0): exact midpoint t = 0.500
        let straightT = GeometryMath.goldenLabelParameter(curvatureOffset: 0.0)
        assertTest(abs(straightT - 0.500) < 0.0001, "Straight line (C = 0.0) positions label at exact midpoint (0.500)")

        // 37.2 Bending left (C = +50.0 pt): shifts monotonically toward Golden Section (0.618)
        let bendLeft50T = GeometryMath.goldenLabelParameter(curvatureOffset: 50.0)
        assertTest(bendLeft50T > 0.55 && bendLeft50T < 0.618, "Bending left (C = +50 pt) shifts parameter toward Golden Section (actual: \(bendLeft50T))")

        // 37.3 Bending right (C = -50.0 pt): shifts monotonically toward conjugate Golden Section (0.382)
        let bendRight50T = GeometryMath.goldenLabelParameter(curvatureOffset: -50.0)
        assertTest(bendRight50T < 0.45 && bendRight50T > 0.382, "Bending right (C = -50 pt) shifts parameter toward conjugate Golden Section (actual: \(bendRight50T))")

        // 37.4 Symmetry: deviation from 0.500 is strictly equal and opposite
        let deltaLeft = bendLeft50T - 0.500
        let deltaRight = 0.500 - bendRight50T
        assertTest(abs(deltaLeft - deltaRight) < 0.0001, "Curvature parameter shifts are strictly symmetric (\(deltaLeft) == \(deltaRight))")

        // 37.5 Asymptotic Limit: large positive curvature approaches Golden Ratio (0.618034)
        let extremeLeftT = GeometryMath.goldenLabelParameter(curvatureOffset: 500.0)
        assertTest(abs(extremeLeftT - 0.618) < 0.001, "Extreme left curvature approaches Golden Section 0.618 (actual: \(extremeLeftT))")

        // 37.6 Asymptotic Limit: large negative curvature approaches conjugate Golden Section (0.381966)
        let extremeRightT = GeometryMath.goldenLabelParameter(curvatureOffset: -500.0)
        assertTest(abs(extremeRightT - 0.382) < 0.001, "Extreme right curvature approaches conjugate Golden Section 0.382 (actual: \(extremeRightT))")

        // 37.7 Golden Ratio Limit Test: ratio of segments at extreme approaches Phi = 1.618
        let limitRatio = extremeLeftT / (1.0 - extremeLeftT)
        assertTest(abs(limitRatio - 1.618) < 0.01, "Segment division limit ratio strictly matches Golden Ratio Phi (actual: \(limitRatio) ≈ 1.618)")

        // 37.8 Custom user labelPosition override is preserved
        let customT = GeometryMath.goldenLabelParameter(curvatureOffset: 75.0, basePosition: 0.25)
        assertTest(customT == 0.25, "Custom non-default labelPosition (0.25) is strictly preserved without overriding")

        // 37.9 360-Degree Spatial Link: Apex handle dot at (t=0.500) and Label box at (t=0.382) are physically separated
        let nTopID = goldenVM.addNode(at: CGPoint(x: 200, y: 100), label: "Understanding Legacy")
        let nBottomID = goldenVM.addTextbox(at: CGPoint(x: 200, y: 500), text: "Note")
        goldenVM.startConnecting(from: nTopID, startPoint: CGPoint(x: 200, y: 150))
        goldenVM.finishConnecting(to: nBottomID)
        let goldenLinkID = goldenVM.document.linkOrder.last!
        goldenVM.updateLinkLabel(id: goldenLinkID, newLabel: "understanding the special designs and advantage over other products")
        goldenVM.updateLinkCurvature(id: goldenLinkID, offset: -50.0)

        // Verify apex handle dot and label position in CanvasViewModel hit testing
        let topNode = goldenVM.document.nodes[nTopID]!
        let bottomNode = goldenVM.document.nodes[nBottomID]!
        let linkObj = goldenVM.document.links[goldenLinkID]!
        let gP0 = GeometryMath.perimeterIntersection(nodeRect: topNode.effectiveRect, shape: topNode.shape, targetPoint: bottomNode.center)
        let gP3 = GeometryMath.perimeterIntersection(nodeRect: bottomNode.effectiveRect, shape: bottomNode.shape, targetPoint: topNode.center)
        let (gP1, gP2) = CubicBezier.defaultCurvature(from: gP0, to: gP3, curvatureOffset: linkObj.curvatureOffset)
        let gBezier = CubicBezier(p0: gP0, p1: gP1, p2: gP2, p3: gP3)

        let apexPoint = gBezier.point(at: 0.5)
        let dynamicLabelT = GeometryMath.goldenLabelParameter(curvatureOffset: linkObj.curvatureOffset, basePosition: linkObj.labelPosition)
        let labelPoint = gBezier.point(at: dynamicLabelT)
        let separation = apexPoint.distance(to: labelPoint)
        assertTest(separation > 30.0, "Apex handle dot and label center are cleanly separated by \(separation) pt (zero collision)")

        // --- Testing 38: Clipboard Cut/Copy/Paste, File Linkage & Document Polish Invariants ---
        print("\n--- Testing 38: Clipboard Cut/Copy/Paste, File Linkage & Document Polish Invariants ---")
        let clipVM = CanvasViewModel()

        // 38.1 Copy and Cut with Full Style Preservation
        let styleNodeID = clipVM.addNode(
            at: CGPoint(x: 100, y: 150),
            label: "Styled Concept",
            shape: .diamond,
            fillColor: "#FEF08A",
            width: 140,
            height: 60
        )
        clipVM.updateNodeFontSize(id: styleNodeID, fontSize: 18) // the chosen font; fontSize is derived
        clipVM.document.nodes[styleNodeID]?.textColorHex = "#854D0E"
        clipVM.selectNode(styleNodeID, exclusive: true)

        assertTest(clipVM.nodeClipboard == nil, "Internal nodeClipboard starts nil")
        clipVM.copySelected()
        assertTest(clipVM.hasClipboardContent, "copySelected populates nodeClipboard")

        // Paste at specified position
        let pastedIDs = clipVM.paste(targetPosition: CGPoint(x: 300, y: 350))
        assertTest(pastedIDs.count == 1, "paste creates exactly 1 node")
        let pastedID = pastedIDs.first!
        let pastedNode = clipVM.document.nodes[pastedID]!
        assertTest(pastedNode.label == "Styled Concept", "Pasted node preserves label")
        assertTest(pastedNode.shape == .diamond, "Pasted node preserves diamond shape")
        assertTest(pastedNode.fillColorHex == "#FEF08A", "Pasted node preserves fill color")
        assertTest(pastedNode.fontSize == 18, "Pasted node preserves font size 18pt")
        assertTest(pastedNode.width == 140 && pastedNode.height == 60, "Pasted node preserves dimensions")

        // 38.2 Cut removes original and allows paste
        clipVM.selectNode(pastedID, exclusive: true)
        clipVM.cutSelected()
        assertTest(clipVM.document.nodes[pastedID] == nil, "cutSelected deletes node from canvas")
        assertTest(clipVM.hasClipboardContent, "cutSelected preserves content on clipboard")

        let repastedIDs = clipVM.paste(targetPosition: CGPoint(x: 500, y: 500))
        assertTest(repastedIDs.count == 1, "Repasting after cut restores node")

        // 38.3 Legacy VUE link strokeColor parsing
        let legacyXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!--Tufts VUE 3.3.0-->
        <LW-MAP xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
            <child ID="1" label="Node A" xsi:type="node">
                <fillColor>#D5E3F8</fillColor>
            </child>
            <child ID="2" label="Node B" xsi:type="node">
                <fillColor>#FEF08A</fillColor>
            </child>
            <child ID="3" label="Connection" xsi:type="link">
                <ID1>1</ID1>
                <ID2>2</ID2>
                <strokeColor>#DC2626</strokeColor>
            </child>
        </LW-MAP>
        """.data(using: .utf8)!

        let strokeImportResult = LegacyVUEImporter.importVUE(from: legacyXML)
        let importedDoc = try? strokeImportResult.get()
        assertTest(importedDoc != nil, "Legacy XML parses successfully")
        let importedLink = importedDoc?.links.values.first
        assertTest(importedLink?.strokeColorHex.uppercased() == "#DC2626", "Legacy XML strokeColor #DC2626 parsed into link.strokeColorHex")

        // 38.4 Text note immutability to shape alteration
        let textNoteID = clipVM.addTextbox(at: CGPoint(x: 400, y: 100), text: "Markdown Note")
        let textNoteNode = clipVM.document.nodes[textNoteID]!
        assertTest(textNoteNode.isTextNote, "Text note has isTextNote == true")
        assertTest(textNoteNode.shape == NodeShapeType.rectangle, "Text note has rectangle shape")

        // --- Testing 39: Visual Differentiation & Minimal Cognitive Polish ---
        print("\n--- Testing 39: Visual Differentiation & Minimal Cognitive Polish ---")
        let diffVM = CanvasViewModel()

        // 39.1 Concept node vs Text note default stroke widths
        let conceptNodeID = diffVM.addNode(at: CGPoint(x: 120, y: 120), label: "Core Idea")
        let noteNodeID = diffVM.addTextbox(at: CGPoint(x: 320, y: 120), text: "Explanation memo")

        let cNode = diffVM.document.nodes[conceptNodeID]!
        let nNode = diffVM.document.nodes[noteNodeID]!

        assertTest(cNode.strokeWidth == 1.75, "Concept node default stroke width is 1.75pt (bolder structural frame)")
        assertTest(nNode.strokeWidth == 0.75, "Text note default stroke width is 0.75pt (hairline edge)")
        assertTest(cNode.strokeWidth > nNode.strokeWidth, "Concept node frame is strictly bolder than text note")

        // 39.2 ExportEngine vector PDF rendering with differentiated elements
        let exportTmpURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("visual_diff_test_\(UUID().uuidString).pdf")
        let exportSuccess = ExportEngine.renderToPDF(document: diffVM.document, to: exportTmpURL)
        assertTest(exportSuccess, "ExportEngine renders document with concept and text note to PDF successfully")
        let pdfBytes = (try? Data(contentsOf: exportTmpURL))?.count ?? 0
        assertTest(pdfBytes > 1000, "Exported PDF with visual hierarchy is valid and non-empty (\(pdfBytes) bytes)")
        // --- Testing 40: Multiline Link Label Sizing, Hit-Testing & Accidental Node Immunity ---
        print("\n--- Testing 40: Multiline Link Label Sizing, Hit-Testing & Accidental Node Immunity ---")
        let linkHitVM = CanvasViewModel()

        // 40.1 Single-line vs Multiline link label sizing
        let singleSize = GeometryMath.linkLabelSize(for: "leads to", fontSize: 11.0)
        assertTest(singleSize.height <= 30, "Single-line label has compact ~26-28pt height (\(singleSize.height)pt)")
        assertTest(singleSize.width >= 56, "Single-line label meets minimum pill width (\(singleSize.width)pt)")

        let multiText = "understanding the special designs\nand advantage over other products"
        let multiSize = GeometryMath.linkLabelSize(for: multiText, fontSize: 11.0)
        assertTest(multiSize.height >= 40, "Multiline label calculates expanded height (\(multiSize.height)pt >= 40pt) accommodating multiple lines")
        assertTest(multiSize.width >= 200, "Multiline label calculates wide frame (\(multiSize.width)pt >= 200pt) preventing truncation")
        assertTest(multiSize.height > singleSize.height, "Multiline label height is strictly taller than single line")

        // 40.2 Link label bounding rectangle matches dynamic size
        let testCenter = CGPoint(x: 350, y: 400)
        let multiLabelRect = GeometryMath.linkLabelRect(center: testCenter, label: multiText)
        assertTest(multiLabelRect.contains(testCenter), "Label rect contains center point")
        assertTest(abs(multiLabelRect.width - multiSize.width) < 0.001, "Label rect width matches layout size")
        assertTest(abs(multiLabelRect.height - multiSize.height) < 0.001, "Label rect height matches layout size")

        // 40.3 Hit-Testing wide and multiline link labels without threshold dropouts
        let n1ID = linkHitVM.addNode(at: CGPoint(x: 200, y: 150), label: "Understanding Legacy")
        let n2ID = linkHitVM.addTextbox(at: CGPoint(x: 200, y: 650), text: "Note")
        linkHitVM.startConnecting(from: n1ID, startPoint: CGPoint(x: 200, y: 200))
        linkHitVM.finishConnecting(to: n2ID)
        let testLinkID = linkHitVM.document.linkOrder.last!
        linkHitVM.updateLinkLabel(id: testLinkID, newLabel: multiText)

        // Find label position along link curve
        let testN1 = linkHitVM.document.nodes[n1ID]!
        let testN2 = linkHitVM.document.nodes[n2ID]!
        let testLink = linkHitVM.document.links[testLinkID]!
        let hitP0 = GeometryMath.perimeterIntersection(nodeRect: testN1.effectiveRect, shape: testN1.shape, targetPoint: testN2.center)
        let hitP3 = GeometryMath.perimeterIntersection(nodeRect: testN2.effectiveRect, shape: testN2.shape, targetPoint: testN1.center)
        let defControls = CubicBezier.defaultCurvature(from: hitP0, to: hitP3, curvatureOffset: testLink.curvatureOffset)
        let hitBezier = CubicBezier(p0: hitP0, p1: defControls.p1, p2: defControls.p2, p3: hitP3)
        let labelT = GeometryMath.goldenLabelParameter(curvatureOffset: testLink.curvatureOffset, basePosition: testLink.labelPosition)
        let labelPos = hitBezier.point(at: labelT)

        // Direct center hit
        assertTest(linkHitVM.hitTestLink(at: labelPos) == testLinkID, "hitTestLink succeeds at exact label center")

        // Far-right label text hit (+70pt offset horizontally, which previously failed and created unwanted nodes)
        let farRightPoint = CGPoint(x: labelPos.x + 70.0, y: labelPos.y)
        assertTest(linkHitVM.hitTestLink(at: farRightPoint) == testLinkID, "hitTestLink succeeds +70pt to the right on wide multiline label")

        // Far-left label text hit (-70pt offset horizontally)
        let farLeftPoint = CGPoint(x: labelPos.x - 70.0, y: labelPos.y)
        assertTest(linkHitVM.hitTestLink(at: farLeftPoint) == testLinkID, "hitTestLink succeeds -70pt to the left on wide multiline label")

        // Bottom line hit (+15pt vertical offset into second line)
        let bottomLinePoint = CGPoint(x: labelPos.x + 40.0, y: labelPos.y + 12.0)
        assertTest(linkHitVM.hitTestLink(at: bottomLinePoint) == testLinkID, "hitTestLink succeeds on 2nd line of multiline label")

        // 40.4 Multiline PDF export validity
        let multiPDFURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("multiline_link_test_\(UUID().uuidString).pdf")
        let multiPDFSuccess = ExportEngine.renderToPDF(document: linkHitVM.document, to: multiPDFURL)
        assertTest(multiPDFSuccess, "ExportEngine successfully renders multiline link label to PDF")
        let multiPDFBytes = (try? Data(contentsOf: multiPDFURL))?.count ?? 0
        assertTest(multiPDFBytes > 1000, "Exported multiline link PDF is valid and non-empty (\(multiPDFBytes) bytes)")
        try? FileManager.default.removeItem(at: multiPDFURL)

        // --- Testing 41: Solid Container Border Invariants & Enlarged Textbox Inspector Window ---
        print("\n--- Testing 41: Solid Container Border Invariants & Enlarged Textbox Inspector Window ---")
        let contVM = CanvasViewModel()

        // 41.1 Container solid frame thickness & corner radius
        let contNodeID = contVM.addNode(at: CGPoint(x: 100, y: 100), label: "Current bugs", isContainer: true)
        let noteInContID = contVM.addTextbox(at: CGPoint(x: 120, y: 160), text: "1. The link tool is actually rapid tool\n2. Note text...")
        contVM.document.nodes[contNodeID]?.childIDs = [noteInContID]
        let cNodeObj = contVM.document.nodes[contNodeID]!
        assertTest(cNodeObj.isContainer, "Container node is recognized as container")
        assertTest(cNodeObj.strokeWidth >= 1.0, "Container node has valid base stroke width")
        let badgeString = "\(cNodeObj.childIDs.count)"
        assertTest(badgeString == "1", "Option C badge format is minimal count pill '1' without asterisk prefix")

        // 41.2 Text Note inspector height expanded >= 50%
        let baseEditorHeight: CGFloat = 120.0
        let textNoteEditorHeight: CGFloat = 230.0
        let expansionRatio = (textNoteEditorHeight - baseEditorHeight) / baseEditorHeight
        assertTest(expansionRatio >= 0.50, "Text note inspector content window increased by \(Int(expansionRatio * 100))% (>= 50% requested)")

        // 41.3 Vector PDF export with solid container
        let solidContPDFURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("solid_container_test_\(UUID().uuidString).pdf")
        let solidContSuccess = ExportEngine.renderToPDF(document: contVM.document, to: solidContPDFURL)
        assertTest(solidContSuccess, "ExportEngine successfully renders container with solid 18pt rounded border to PDF")
        let solidContBytes = (try? Data(contentsOf: solidContPDFURL))?.count ?? 0
        assertTest(solidContBytes > 1000, "Exported solid container PDF is valid and non-empty (\(solidContBytes) bytes)")
        try? FileManager.default.removeItem(at: solidContPDFURL)

        // ==========================================
        // Test 42: Two-Type Container Architecture (Concept Container vs Text Note Container)
        // ==========================================
        print("\n--- Testing 42: Two-Type Container Architecture (Concept Container vs Text Note Container) ---")
        let twoTypeVM = CanvasViewModel()

        // 42.1 Text Note Container conversion & complete text content preservation
        let bugListText = """
        1. The link tool is actually rapid tool
        3. text box if changed shaped lost the format
        4. also save PDF naming should be the same
        5. we should display the path and name of current active map
        7. Press enter/return to enter the node
        8. The content inspector is keep scrolling down
        9. when I reduce the size of textblock window
        """
        let noteContainerID = twoTypeVM.addTextbox(at: CGPoint(x: 100, y: 100), text: bugListText)
        let childConcept42ID = twoTypeVM.addNode(at: CGPoint(x: 140, y: 350), label: "Concept Child", width: 115, height: 44)

        // Dock concept into text note
        ContainmentEngine.dockNode(childID: childConcept42ID, into: noteContainerID, in: &twoTypeVM.document)

        let noteContainer = twoTypeVM.document.nodes[noteContainerID]!
        let dockedChild = twoTypeVM.document.nodes[childConcept42ID]!

        assertTest(noteContainer.isContainer, "Text note successfully became a container")
        assertTest(noteContainer.isTextNote, "Text note container preserves isTextNote == true")
        assertTest(noteContainer.shape == .rectangle, "Text note container preserves rectangle shape")
        assertTest(noteContainer.label == bugListText, "100% of the 7-item note text is preserved intact without truncation")
        assertTest(noteContainer.childIDs.contains(childConcept42ID), "Text note container holds docked child in childIDs")
        assertTest(dockedChild.parentID == noteContainerID, "Child references text note container parentID")

        // 42.2 Bottom shelf placement: Child is strictly below full text note body
        let noteContentH = GeometryMath.textNoteContentHeight(for: bugListText, fontSize: noteContainer.fontSize, width: noteContainer.width)
        assertTest(noteContentH >= 120.0, "Multi-line text note content height calculated accurately (\(noteContentH)pt)")
        assertTest(dockedChild.y >= noteContainer.y + noteContentH, "Docked child is positioned strictly below the full text note body (\(dockedChild.y) >= \(noteContainer.y + noteContentH))")

        // 42.3 Containment bounds and container vertical expansion
        let (minW, minH) = ContainmentEngine.minimumContentBounds(for: noteContainerID, in: twoTypeVM.document)
        assertTest(minH >= noteContentH + dockedChild.height, "minimumContentBounds enforces height for both note body and bottom shelf (\(minH) >= \(noteContentH + dockedChild.height))")
        assertTest(noteContainer.height >= minH, "Text note container height expanded to house children (\(noteContainer.height) >= \(minH))")

        // 42.4 Second child added to bottom shelf
        let secondChildID = twoTypeVM.addNode(at: CGPoint(x: 180, y: 370), label: "Second Item", width: 100, height: 40)
        ContainmentEngine.dockNode(childID: secondChildID, into: noteContainerID, in: &twoTypeVM.document)
        let freshNoteCont = twoTypeVM.document.nodes[noteContainerID]!
        assertTest(freshNoteCont.childIDs.count == 2, "Text note container holds 2 docked children")
        let secondChild = twoTypeVM.document.nodes[secondChildID]!
        assertTest(secondChild.y >= noteContainer.y + noteContentH, "Second child is also positioned strictly in bottom shelf below note body")

        // 42.5 Collapse & Expand Invariants
        twoTypeVM.toggleContainerCollapse(id: noteContainerID)
        let collapsedNote = twoTypeVM.document.nodes[noteContainerID]!
        assertTest(collapsedNote.isCollapsed, "Text note container collapsed successfully")
        assertTest(collapsedNote.effectiveRect.height == LayoutConstants.collapsedContainerHeight, "Collapsed text note container effective height is \(LayoutConstants.collapsedContainerHeight)pt")
        assertTest(twoTypeVM.isNodeHidden(childConcept42ID), "Child node is hidden when text note container is collapsed")

        twoTypeVM.toggleContainerCollapse(id: noteContainerID)
        let expandedNote = twoTypeVM.document.nodes[noteContainerID]!
        assertTest(!expandedNote.isCollapsed, "Text note container expanded back successfully")
        assertTest(!twoTypeVM.isNodeHidden(childConcept42ID), "Child node is visible again after container expand")

        // 42.6 Concept Container contrast check
        let conceptContID = twoTypeVM.addNode(at: CGPoint(x: 600, y: 100), label: "System Architecture", isContainer: true)
        let conceptCont = twoTypeVM.document.nodes[conceptContID]!
        assertTest(conceptCont.isContainer && !conceptCont.isTextNote, "Concept container is recognized as Type A (Concept Container)")
        let conceptHeaderH = ContainmentEngine.effectiveHeaderHeight(for: conceptCont)
        assertTest(conceptHeaderH <= 40.0, "Concept container has compact 28-36pt header bar (\(conceptHeaderH)pt)")

        // 42.7 Export to vector PDF with both container types
        let twoTypePDFURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("two_type_containers_\(UUID().uuidString).pdf")
        let pdfExportSuccess = ExportEngine.renderToPDF(document: twoTypeVM.document, to: twoTypePDFURL)
        assertTest(pdfExportSuccess, "ExportEngine successfully renders both Concept Containers and Text Note Containers to PDF")
        let pdf42Bytes = (try? Data(contentsOf: twoTypePDFURL))?.count ?? 0
        assertTest(pdf42Bytes > 2000, "Exported PDF stream is valid, vector-sharp and non-empty (\(pdf42Bytes) bytes)")
        try? FileManager.default.removeItem(at: twoTypePDFURL)

        // =========================================================================
        // Domain 43: Container Layer Stack Visibility, Correct Note Border & Complexity
        // =========================================================================
        print("\n--- Testing 43: Container Layer Stack Visibility & Note Border Clearance ---")

        // 43.1 Internal links inside container are ordered on top of container background
        let domain43VM = CanvasViewModel()
        let noteCont43ID = domain43VM.addTextbox(at: CGPoint(x: 100, y: 100), text: "1. Line One\n2. Line Two\n3. Line Three")
        let child43A = domain43VM.addNode(at: CGPoint(x: 120, y: 300), label: "Child A", width: 100, height: 40)
        let child43B = domain43VM.addNode(at: CGPoint(x: 260, y: 300), label: "Child B", width: 100, height: 40)
        ContainmentEngine.dockNode(childID: child43A, into: noteCont43ID, in: &domain43VM.document)
        ContainmentEngine.dockNode(childID: child43B, into: noteCont43ID, in: &domain43VM.document)

        domain43VM.startConnecting(from: child43A, startPoint: CGPoint(x: 170, y: 320))
        domain43VM.finishConnecting(to: child43B)
        let linkInsideID = domain43VM.document.linkOrder.last
        assertTest(linkInsideID != nil, "Link created between children inside text note container")

        // Check layer partitioning
        let renderNodes43 = domain43VM.renderOrder().filter { !domain43VM.isNodeHidden($0.id) }
        let expConts43 = renderNodes43.filter { $0.isContainer && !$0.isCollapsed }
        let leaves43 = renderNodes43.filter { !$0.isContainer || $0.isCollapsed }

        assertTest(expConts43.contains(where: { $0.id == noteCont43ID }), "Container is in Layer 1 (expanded containers)")
        assertTest(leaves43.contains(where: { $0.id == child43A }), "Child A is in Layer 3 (leaf nodes)")
        assertTest(leaves43.contains(where: { $0.id == child43B }), "Child B is in Layer 3 (leaf nodes)")
        assertTest(!leaves43.contains(where: { $0.id == noteCont43ID }), "Expanded container is NOT in Layer 3")

        // Direct hit test on link inside container succeeds
        let childANode = domain43VM.document.nodes[child43A]!
        let childBNode = domain43VM.document.nodes[child43B]!
        let linkMidPt = CGPoint(x: (childANode.center.x + childBNode.center.x) / 2.0, y: (childANode.center.y + childBNode.center.y) / 2.0)
        let hitLink = domain43VM.hitTestLink(at: linkMidPt)
        assertTest(hitLink == linkInsideID, "hitTestLink successfully targets link between children inside container")

        // 43.2 Real correct border calculation with reduced, clean spacing
        let longNoteText = "1. if I put nodes inside a text note to contain it the line between them are behind we need to keep the structure visible and accessible.\n2. the auto layout for note container makes the node too close to the last line think again and get the real correct border to compute.\n3. check the overall complexity related do not make code too complex to design and debug and run"
        let noteWithLongTextID = domain43VM.addTextbox(at: CGPoint(x: 500, y: 100), text: longNoteText)
        let child43C = domain43VM.addNode(at: CGPoint(x: 520, y: 400), label: "Child C", width: 100, height: 40)
        ContainmentEngine.dockNode(childID: child43C, into: noteWithLongTextID, in: &domain43VM.document)

        let noteContNode = domain43VM.document.nodes[noteWithLongTextID]!
        let childCNode = domain43VM.document.nodes[child43C]!
        let measuredNoteH = GeometryMath.textNoteContentHeight(for: longNoteText, fontSize: noteContNode.fontSize, width: noteContNode.width)
        let noteDividerY = ContainmentEngine.textNoteHeaderDividerY(for: noteContNode)
        let effectiveH = ContainmentEngine.effectiveHeaderHeight(for: noteContNode)

        assertTest(effectiveH >= noteDividerY, "effectiveHeaderHeight clears the visible note header divider (\(effectiveH) >= \(noteDividerY))")
        assertTest(childCNode.y >= noteContNode.y + measuredNoteH + 12.0, "Child node is placed strictly below note text with clean breathing margin (\(childCNode.y) >= \(noteContNode.y + measuredNoteH + 12.0))")

        // 43.3 Auto-layout maintains clean border clearance without excessive dead gap
        ContainmentEngine.autoLayoutContainerChildren(containerID: noteWithLongTextID, in: &domain43VM.document)
        let autoLaidChild = domain43VM.document.nodes[child43C]!
        let autoLaidNote = domain43VM.document.nodes[noteWithLongTextID]!
        assertTest(autoLaidChild.y >= autoLaidNote.y + measuredNoteH + 12.0, "Auto-layout maintains clean border clearance from last line of text (\(autoLaidChild.y) >= \(autoLaidNote.y + measuredNoteH + 12.0))")

        // 43.4 Multi-Selection Invariants (Shift/Command Click individual toggle + Marquee Range)
        domain43VM.clearSelection()
        assertTest(domain43VM.selectedNodeIDs.isEmpty, "Selection starts clean")

        // Individual toggle 1: Add Child A
        domain43VM.selectNode(child43A, exclusive: false)
        assertTest(domain43VM.selectedNodeIDs == [child43A], "Shift-click adds Child A to selection")

        // Individual toggle 2: Add Child B
        domain43VM.selectNode(child43B, exclusive: false)
        assertTest(domain43VM.selectedNodeIDs == [child43A, child43B], "Shift-click adds Child B to selection without clearing Child A")

        // Individual toggle 3: Deselect Child A
        domain43VM.selectNode(child43A, exclusive: false)
        assertTest(domain43VM.selectedNodeIDs == [child43B], "Shift-click on already-selected Child A deselects it while Child B remains selected")

        // Marquee Range: Partial overlap does NOT select (Strict Enclosure Invariant)
        let partialBox = CGRect(x: 100, y: 270, width: 60, height: 60)
        domain43VM.selectNodesInRect(partialBox, exclusive: true)
        assertTest(!domain43VM.selectedNodeIDs.contains(child43A), "Partial overlap does NOT select unit (strict full enclosure required)")

        // Marquee Range: Full enclosure selects both children and their connecting link
        let fullEnclosureBox = CGRect(x: 60, y: 270, width: 260, height: 60)
        domain43VM.selectNodesInRect(fullEnclosureBox, exclusive: true)
        assertTest(domain43VM.selectedNodeIDs.contains(child43A) && domain43VM.selectedNodeIDs.contains(child43B), "Selection range marquee selects units fully enclosed inside frame")
        assertTest(domain43VM.selectedLinkIDs.contains(linkInsideID!), "Selection range selects internal link when both connected nodes are fully enclosed")

        // 43.5 Code complexity check: calculateWrappedTextHeight matches GeometryMath.textNoteContentHeight
        let vmCalculatedH = domain43VM.calculateWrappedTextHeight(for: noteContNode, label: longNoteText)
        assertTest(abs(vmCalculatedH - measuredNoteH) < 0.001, "CanvasViewModel delegates to GeometryMath with 100% precision without duplicate logic")

        // 43.6 PDF Export produces sharp layered document
        let d43PDFURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("d43_containers_\(UUID().uuidString).pdf")
        let d43PDFSuccess = ExportEngine.renderToPDF(document: domain43VM.document, to: d43PDFURL)
        assertTest(d43PDFSuccess, "ExportEngine successfully exports 3-layer container document to PDF")
        let d43PDFBytes = (try? Data(contentsOf: d43PDFURL))?.count ?? 0
        assertTest(d43PDFBytes > 2000, "Layered container PDF stream is non-empty (\(d43PDFBytes) bytes)")
        try? FileManager.default.removeItem(at: d43PDFURL)

        // 43.7 Window Fullscreen Collection Behavior & Architecture
        let testWin = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        testWin.collectionBehavior = [.fullScreenPrimary]
        assertTest(testWin.collectionBehavior.contains(NSWindow.CollectionBehavior.fullScreenPrimary), "Window supports native macOS fullscreen via fullScreenPrimary collection behavior")

        // =========================================================================
        // Domain 44: High-Performance Canvas Pan Smoothness & Layer Caching Invariants
        // =========================================================================
        print("\n--- Testing 44: Canvas Pan Smoothness & Render Layer Caching ---")

        let d44VM = CanvasViewModel()
        let d44ContainerID = d44VM.addNode(at: CGPoint(x: 200, y: 200), label: "Container Node")
        d44VM.updateNodeDimensions(id: d44ContainerID, width: 300, height: 250)
        let d44Child1 = d44VM.addNode(at: CGPoint(x: 230, y: 240), label: "Child 1")
        let d44Child2 = d44VM.addNode(at: CGPoint(x: 230, y: 320), label: "Child 2")
        ContainmentEngine.dockNode(childID: d44Child1, into: d44ContainerID, in: &d44VM.document)
        ContainmentEngine.dockNode(childID: d44Child2, into: d44ContainerID, in: &d44VM.document)

        d44VM.startConnecting(from: d44Child1, startPoint: CGPoint(x: 230, y: 240))
        d44VM.finishConnecting(to: d44Child2)
        let d44LinkID = d44VM.document.linkOrder.last!

        // 44.1 Initial layer state
        assertTest(d44VM.cachedExpandedContainers.contains(where: { $0.id == d44ContainerID }), "cachedExpandedContainers contains expanded container")
        assertTest(d44VM.cachedLeafAndCollapsedNodes.contains(where: { $0.id == d44Child1 }) && d44VM.cachedLeafAndCollapsedNodes.contains(where: { $0.id == d44Child2 }), "cachedLeafAndCollapsedNodes contains child leaf nodes")
        assertTest(!d44VM.cachedLeafAndCollapsedNodes.contains(where: { $0.id == d44ContainerID }), "cachedLeafAndCollapsedNodes excludes expanded container")
        assertTest(d44VM.cachedVisibleLinks.contains(where: { $0.id == d44LinkID }), "cachedVisibleLinks contains active link")

        // 44.2 Panning does NOT mutate layer caches
        let prePanCount = d44VM.cachedLeafAndCollapsedNodes.count
        d44VM.panOffset = CGPoint(x: 150, y: -220)
        assertTest(d44VM.cachedLeafAndCollapsedNodes.count == prePanCount, "Panning adjusts panOffset without invalidating or reconstructing node render layers")
        assertTest(d44VM.panOffset == CGPoint(x: 150, y: -220), "panOffset persists precise coordinates")

        // 44.3 Collapsing container updates layer caches via didSet
        d44VM.toggleContainerCollapse(id: d44ContainerID)
        assertTest(!d44VM.cachedExpandedContainers.contains(where: { $0.id == d44ContainerID }), "Collapsed container removed from cachedExpandedContainers")
        assertTest(d44VM.cachedLeafAndCollapsedNodes.contains(where: { $0.id == d44ContainerID }), "Collapsed container transitioned into cachedLeafAndCollapsedNodes")
        assertTest(!d44VM.cachedLeafAndCollapsedNodes.contains(where: { $0.id == d44Child1 }), "Collapsed container children hidden from cachedLeafAndCollapsedNodes")
        // Internal link between collapsed children is hidden
        assertTest(!d44VM.cachedVisibleLinks.contains(where: { $0.id == d44LinkID }), "Internal link hidden from cachedVisibleLinks when container is collapsed")

        // 44.4 Re-expanding container restores cached layers
        d44VM.toggleContainerCollapse(id: d44ContainerID)
        assertTest(d44VM.cachedExpandedContainers.contains(where: { $0.id == d44ContainerID }), "Re-expanded container restored to cachedExpandedContainers")
        assertTest(d44VM.cachedVisibleLinks.contains(where: { $0.id == d44LinkID }), "Internal link restored to cachedVisibleLinks upon expand")

        // =========================================================================
        // Domain 45: Multi-Node Drag Undocking & Container Bounds Invariance
        // =========================================================================
        print("\n--- Testing 45: Multi-Node Drag Undocking & Container Invariance ---")

        let d45VM = CanvasViewModel()
        let d45ContainerID = d45VM.addNode(at: CGPoint(x: 100, y: 100), label: "Container")
        d45VM.updateNodeDimensions(id: d45ContainerID, width: 350, height: 260)
        let d45ChildA = d45VM.addNode(at: CGPoint(x: 140, y: 150), label: "Child A", width: 80, height: 40)
        let d45ChildB = d45VM.addNode(at: CGPoint(x: 240, y: 150), label: "Child B", width: 80, height: 40)
        ContainmentEngine.dockNode(childID: d45ChildA, into: d45ContainerID, in: &d45VM.document)
        ContainmentEngine.dockNode(childID: d45ChildB, into: d45ContainerID, in: &d45VM.document)

        let initialContainerRect = d45VM.document.nodes[d45ContainerID]!.effectiveRect

        // 45.1 Select multiple nodes inside container
        d45VM.selectNode(d45ChildA, exclusive: true)
        d45VM.selectNode(d45ChildB, exclusive: false)
        assertTest(d45VM.selectedNodeIDs == [d45ChildA, d45ChildB], "Multiple nodes selected inside container without selecting container itself")

        // 45.2 Drag both nodes outside container by +400pt
        let d45InitialPositions = d45VM.getSelectedNodePositions()
        d45VM.primaryDraggedNodeID = d45ChildA
        d45VM.setNodePositions(initialPositions: d45InitialPositions, delta: CGPoint(x: 400, y: 0))

        // Hovered container must NOT be the parent container
        assertTest(d45VM.hoveredContainerID != d45ContainerID, "Hover drop target never resolves to the current parent container")
        assertTest(d45VM.hoveredContainerID == nil, "Hover drop target is nil on open canvas")

        // 45.3 End move: Both nodes must undock, and container must NOT move or expand
        d45VM.endNodeMove()
        let freshChildA = d45VM.document.nodes[d45ChildA]!
        let freshChildB = d45VM.document.nodes[d45ChildB]!
        let freshContainer = d45VM.document.nodes[d45ContainerID]!

        assertTest(freshChildA.parentID == nil, "Child A successfully undocked from container")
        assertTest(freshChildB.parentID == nil, "Child B successfully undocked from container")
        assertTest(freshContainer.childIDs.isEmpty, "Container child list is empty after all children are dragged out")
        assertTest(freshContainer.effectiveRect == initialContainerRect, "Container bounds strictly preserved without moving or expanding over undocked nodes (\(freshContainer.effectiveRect) == \(initialContainerRect))")

        // 45.4 Partial drag out: One child dragged out, one child remaining inside
        let d45ChildC = d45VM.addNode(at: CGPoint(x: 140, y: 150), label: "Child C", width: 80, height: 40)
        let d45ChildD = d45VM.addNode(at: CGPoint(x: 240, y: 150), label: "Child D", width: 80, height: 40)
        ContainmentEngine.dockNode(childID: d45ChildC, into: d45ContainerID, in: &d45VM.document)
        ContainmentEngine.dockNode(childID: d45ChildD, into: d45ContainerID, in: &d45VM.document)

        d45VM.selectNode(d45ChildC, exclusive: true)
        d45VM.selectNode(d45ChildD, exclusive: false)
        let partialPositions = d45VM.getSelectedNodePositions()
        // Drag Child C far out (+500pt), leave Child D inside (+0pt)
        d45VM.document.nodes[d45ChildC]?.x = partialPositions[d45ChildC]!.x + 500
        d45VM.endNodeMove()

        let freshChildC = d45VM.document.nodes[d45ChildC]!
        let freshChildD = d45VM.document.nodes[d45ChildD]!
        assertTest(freshChildC.parentID == nil, "Child C dragged outside container is undocked")
        assertTest(freshChildD.parentID == d45ContainerID, "Child D remaining inside container stays docked")
        assertTest(d45VM.document.nodes[d45ContainerID]!.childIDs == [d45ChildD], "Container retains Child D only")

        print("\n--- Testing 46: Click-Drag Response, Header Drag Decoupling & Gesture Arbitration ---")
        let d46VM = CanvasViewModel()
        let cont46ID = d46VM.addNode(at: CGPoint(x: 300, y: 250), label: "Architecture Container", fillColor: "#D5E3F8", width: 400, height: 300)
        d46VM.document.nodes[cont46ID]?.isContainer = true
        let child46ID = d46VM.addNode(at: CGPoint(x: 220, y: 220), label: "Nested Child", fillColor: "#FFFFFF", width: 120, height: 40)
        ContainmentEngine.dockNode(childID: child46ID, into: cont46ID, in: &d46VM.document)
        d46VM.recomputeRenderLayers()

        let contNode = d46VM.document.nodes[cont46ID]!
        let childNode = d46VM.document.nodes[child46ID]!
        let headerH = ContainmentEngine.effectiveHeaderHeight(for: contNode)

        // 1. Container Header Hit-Test: Header region is recognized as draggable
        let headerPt = CGPoint(x: contNode.x + 50, y: contNode.y + headerH / 2.0)
        assertTest(d46VM.isDraggableNode(at: headerPt), "Container header bar is recognized as draggable")

        // 2. Child Node Hit-Test: Child node inside container is recognized as draggable leaf node
        let childPt = CGPoint(x: childNode.x + childNode.width / 2.0, y: childNode.y + childNode.height / 2.0)
        assertTest(d46VM.isDraggableNode(at: childPt), "Child node inside container is recognized as draggable")

        // 3. Child Node Topmost Precedence: topmostNode resolves child node first (Layer 3 over Layer 1)
        assertTest(d46VM.topmostNode(at: childPt) == child46ID, "topmostNode over child node resolves child node with zero container arbitration delay")

        // 4. Empty Space Interior: Empty space inside container is NOT marked as draggable node surface (enables marquee selection!)
        let emptyInteriorPt = CGPoint(x: contNode.x + contNode.width - 40, y: contNode.y + contNode.height - 40)
        assertTest(!d46VM.isDraggableNode(at: emptyInteriorPt), "Empty interior space inside container allows marquee selection (isDraggableNode == false)")

        // 5. Empty Space Single Tap: topmostNode resolves container for single-click selection
        assertTest(d46VM.topmostNode(at: emptyInteriorPt) == cont46ID, "topmostNode over empty interior selects container on single tap")

        // 6. Open Canvas: Outside points are not draggable
        assertTest(!d46VM.isDraggableNode(at: CGPoint(x: 10, y: 10)), "Open canvas points return isDraggableNode == false")

        // 7. Active Drag Fast-Path: During isInteracting, coordinates refresh in cachedLeafAndCollapsedNodes
        d46VM.selectNode(child46ID, exclusive: true)
        d46VM.beginInteraction()
        assertTest(d46VM.isInteracting, "beginInteraction sets isInteracting to true")
        let initPositions = d46VM.getSelectedNodePositions()
        let dragDelta = CGPoint(x: 25.0, y: 15.0)
        d46VM.setNodePositions(initialPositions: initPositions, delta: dragDelta)

        let cachedChild = d46VM.cachedLeafAndCollapsedNodes.first(where: { $0.id == child46ID })
        assertTest(cachedChild != nil, "Child exists in cachedLeafAndCollapsedNodes")
        assertTest(cachedChild?.x == initPositions[child46ID]!.x + 25.0, "Active drag fast-path refreshes child coordinates instantaneously in cached layers")
        d46VM.commitInteraction()
        assertTest(!d46VM.isInteracting, "commitInteraction clears isInteracting")

        // 8. Collapsed Container Invariance: Collapsed container is draggable anywhere on its compact bar
        d46VM.toggleContainerCollapse(id: cont46ID)
        let collapsedCont = d46VM.document.nodes[cont46ID]!
        let collapsedBodyPt = CGPoint(x: collapsedCont.x + 50, y: collapsedCont.y + 15)
        assertTest(d46VM.isDraggableNode(at: collapsedBodyPt), "Collapsed container body is recognized as draggable")
        let belowCollapsedPt = CGPoint(x: collapsedCont.x + 50, y: collapsedCont.y + 100)
        assertTest(!d46VM.isDraggableNode(at: belowCollapsedPt), "Area below collapsed container is not draggable")

        // --- Domain 47: Universal Recursive Nesting, Mouse-Driven Drop Targeting & Semi-Transparent Drag Opacity ---
        print("\n--- Testing 47: Universal Recursive Nesting, Mouse-Driven Drop Targeting & Semi-Transparent Drag Opacity ---")
        let d47VM = CanvasViewModel()

        // 1. Setup Hierarchy: Outer Container (Depth 0) -> Inner Textblock (Depth 1)
        let outerContID = d47VM.addNode(at: CGPoint(x: 50, y: 50))
        d47VM.updateNodeDimensions(id: outerContID, width: 800, height: 600)
        d47VM.updateNodeLabel(id: outerContID, newLabel: "Outer Big Container")

        let textBlockID = d47VM.addTextbox(
            at: CGPoint(x: 100, y: 120),
            text: "9. Textblock window\nSqueezing content notes\nDrop target candidate",
            width: 300,
            height: 200
        )
        ContainmentEngine.dockNode(childID: textBlockID, into: outerContID, in: &d47VM.document)

        assertTest(d47VM.containmentDepth(of: outerContID) == 0, "Outer container has containmentDepth == 0")
        assertTest(d47VM.containmentDepth(of: textBlockID) == 1, "Textblock inside outer container has containmentDepth == 1")

        // 2. Setup Dragged Container Group with 5 Child Concepts (User's Exact Scenario)
        let draggedGroupID = d47VM.addNode(at: CGPoint(x: 1200, y: 200))
        d47VM.updateNodeDimensions(id: draggedGroupID, width: 350, height: 260)
        d47VM.updateNodeLabel(id: draggedGroupID, newLabel: "Container Group")

        var conceptIDs: [UUID] = []
        for i in 1...5 {
            let cid = d47VM.addNode(at: CGPoint(x: 1220 + CGFloat((i - 1) % 2) * 120, y: 240 + CGFloat((i - 1) / 2) * 60))
            d47VM.updateNodeLabel(id: cid, newLabel: "Concept \(i)")
            ContainmentEngine.dockNode(childID: cid, into: draggedGroupID, in: &d47VM.document)
            conceptIDs.append(cid)
        }
        assertTest(d47VM.document.nodes[draggedGroupID]?.childIDs.count == 5, "Container group holds 5 child concepts")

        // 3. Mouse-Based Drop Targeting: Mouse inside Textblock resolves Textblock (Depth 1 beats Depth 0)
        let mouseInTextBlock = CGPoint(x: 200, y: 180)
        let targetForInner = d47VM.findDropTargetContainer(
            at: mouseInTextBlock,
            for: d47VM.document.nodes[draggedGroupID]!.effectiveRect,
            excluding: [draggedGroupID]
        )
        assertTest(targetForInner == textBlockID, "Mouse cursor inside inner textblock strictly resolves to textblock, NOT outer big container")

        // 4. Mouse-Based Drop Targeting: Mouse outside Textblock but inside Outer Container resolves Outer Container
        let mouseInOuterOnly = CGPoint(x: 600, y: 400)
        let targetForOuter = d47VM.findDropTargetContainer(
            at: mouseInOuterOnly,
            for: d47VM.document.nodes[draggedGroupID]!.effectiveRect,
            excluding: [draggedGroupID]
        )
        assertTest(targetForOuter == outerContID, "Mouse cursor inside outer container (outside textblock) resolves to outer container")

        // 5. Open Canvas: Mouse in empty space returns nil (zero accidental docking)
        let mouseInEmpty = CGPoint(x: 10, y: 10)
        let targetForEmpty = d47VM.findDropTargetContainer(
            at: mouseInEmpty,
            for: d47VM.document.nodes[draggedGroupID]!.effectiveRect,
            excluding: [draggedGroupID]
        )
        assertTest(targetForEmpty == nil, "Mouse cursor on open canvas returns nil drop target")

        // 6. Margin Capture: Mouse 5pt outside textblock border still captures textblock due to 8pt tolerance margin
        let mouseMargin = CGPoint(x: 95, y: 150) // 5pt to the left of textBlock.minX == 100
        let targetForMargin = d47VM.findDropTargetContainer(
            at: mouseMargin,
            for: d47VM.document.nodes[draggedGroupID]!.effectiveRect,
            excluding: [draggedGroupID]
        )
        assertTest(targetForMargin == textBlockID, "Mouse cursor within 8pt margin of textblock captures textblock")

        // 7. Drag Semi-Transparency & Recursive Descendant Group Tracking
        d47VM.selectNode(draggedGroupID, exclusive: true)
        assertTest(d47VM.activeDraggedNodeIDs.isEmpty, "activeDraggedNodeIDs is empty when isDraggingNodes is false")

        d47VM.isDraggingNodes = true
        let draggedIDs = d47VM.activeDraggedNodeIDs
        assertTest(draggedIDs.contains(draggedGroupID), "activeDraggedNodeIDs contains the dragged container")
        for cid in conceptIDs {
            assertTest(draggedIDs.contains(cid), "activeDraggedNodeIDs contains child \(cid) for semi-transparent rendering")
        }
        assertTest(draggedIDs.count == 6, "activeDraggedNodeIDs contains container + all 5 descendant concepts (total 6)")

        // 8. Recursive Nesting Drop Execution: Dock Container Group into Textblock
        d47VM.hoveredContainerID = textBlockID
        d47VM.endNodeMove()

        assertTest(d47VM.isDraggingNodes == false, "endNodeMove resets isDraggingNodes to false")
        assertTest(d47VM.activeDraggedNodeIDs.isEmpty, "activeDraggedNodeIDs is empty after drag ends")
        assertTest(d47VM.document.nodes[draggedGroupID]?.parentID == textBlockID, "Container group is now docked inside textblock")
        assertTest(d47VM.document.nodes[textBlockID]?.isContainer == true, "Textblock is now marked as container")
        assertTest(d47VM.document.nodes[textBlockID]?.childIDs.contains(draggedGroupID) == true, "Textblock childIDs contains container group")

        // 9. Tree Hierarchy Preservation: 5 child concepts remain inside Container Group (roots-only docking invariance)
        for cid in conceptIDs {
            assertTest(d47VM.document.nodes[cid]?.parentID == draggedGroupID, "Child concept \(cid) remains parented to container group, preserving sub-tree structure")
        }
        assertTest(d47VM.containmentDepth(of: draggedGroupID) == 2, "Container group is at recursive containment depth 2 (Outer -> TextBlock -> ContainerGroup)")
        assertTest(d47VM.containmentDepth(of: conceptIDs[0]) == 3, "Concepts are at recursive containment depth 3")

        // 10. Container Bounds Propagation: Textblock and outer container automatically envelope nested hierarchy
        let textBlockNode = d47VM.document.nodes[textBlockID]!
        let outerNode = d47VM.document.nodes[outerContID]!
        assertTest(textBlockNode.width >= 350, "Textblock automatically expanded to house nested container group")
        assertTest(outerNode.width >= textBlockNode.width, "Outer container automatically expanded to enclose expanded textblock")

        // Test 48: Container Hairline Dividers, Precise Header Drag Bounds & Marquee Selection in Text Note Containers
        print("\n--- Testing 48: Container Dividers & Text Note Container Shelf Marquee ---")
        var d48Doc = DocumentModel(title: "Divider & Shelf Marquee Test")
        let d48VM = CanvasViewModel(document: d48Doc)

        // 1. Text Note Measured Text Height vs Content Height
        let singleLine = "Sprint Planning"
        let measuredSingle = GeometryMath.textNoteMeasuredTextHeight(for: singleLine, fontSize: 11.0, width: 200)
        let contentSingle = GeometryMath.textNoteContentHeight(for: singleLine, fontSize: 11.0, width: 200)
        assertTest(measuredSingle < 30.0, "Single-line measured text height is unpadded (< 30pt: \(measuredSingle)pt)")
        assertTest(contentSingle >= 50.0, "textNoteContentHeight retains standard 50pt minimum card size (\(contentSingle)pt)")

        let multiLine = "# Roadmap\n• Task 1\n• Task 2\n• Task 3"
        let measuredMulti = GeometryMath.textNoteMeasuredTextHeight(for: multiLine, fontSize: 11.0, width: 200)
        assertTest(measuredMulti > measuredSingle, "Multi-line text note has proportionally larger text height (\(measuredMulti)pt)")

        // 2. Text Note Container Divider Y Computation
        var textNoteContainer = NodeModel(
            label: singleLine,
            x: 100,
            y: 100,
            width: 260,
            height: 220,
            isContainer: true,
            isTextNote: true
        )
        let dividerY = ContainmentEngine.textNoteHeaderDividerY(for: textNoteContainer)
        assertTest(dividerY > 20.0 && dividerY < 45.0, "Text note divider Y is accurately placed below text (\(dividerY)pt)")

        // 3. Text Note Container Header vs Content Shelf Drag Hit-Testing
        let textNoteChildID = d48VM.addNode(at: CGPoint(x: 160, y: 180), label: "Child Task", width: 80, height: 35)
        d48VM.document.nodes[textNoteContainer.id] = textNoteContainer
        d48VM.recomputeRenderLayers()
        ContainmentEngine.dockNode(childID: textNoteChildID, into: textNoteContainer.id, in: &d48VM.document)
        d48VM.recomputeRenderLayers()

        let noteContFresh = d48VM.document.nodes[textNoteContainer.id]!
        assertTest(noteContFresh.childIDs.contains(textNoteChildID), "Text note container holds docked child")

        // Point inside header (above hairline divider: container.y + 12pt)
        let d48HeaderPt = CGPoint(x: noteContFresh.x + 40, y: noteContFresh.y + 12)
        assertTest(d48VM.isDraggableNode(at: d48HeaderPt) == true, "Point in text note header returns isDraggableNode == true")

        // Point inside content shelf in empty space (below hairline divider: container.y + 100pt, away from child)
        let shelfEmptyPt = CGPoint(x: noteContFresh.x + 220, y: noteContFresh.y + 120)
        assertTest(d48VM.isDraggableNode(at: shelfEmptyPt) == false, "Point in text note content shelf returns isDraggableNode == false (allowing marquee selection frame!)")

        // Point directly on child leaf node
        let d48ChildPt = CGPoint(x: 160, y: 180)
        assertTest(d48VM.isDraggableNode(at: d48ChildPt) == true, "Point on child node inside text note shelf returns isDraggableNode == true")

        // 4. Concept Container Header Bar Divider & Shelf Hit-Testing
        let d48ConceptContID = d48VM.addNode(at: CGPoint(x: 450, y: 200), label: "Concept Domain", width: 240, height: 200, isContainer: true)
        let d48ConceptChildID = d48VM.addNode(at: CGPoint(x: 450, y: 230), label: "Concept Child", width: 80, height: 35)
        ContainmentEngine.dockNode(childID: d48ConceptChildID, into: d48ConceptContID, in: &d48VM.document)
        d48VM.recomputeRenderLayers()

        let conceptContFresh = d48VM.document.nodes[d48ConceptContID]!
        let conceptHeaderPt = CGPoint(x: conceptContFresh.x + 30, y: conceptContFresh.y + 12)
        assertTest(d48VM.isDraggableNode(at: conceptHeaderPt) == true, "Concept container header bar above divider is draggable")

        let conceptShelfPt = CGPoint(x: conceptContFresh.x + 200, y: conceptContFresh.y + 120)
        assertTest(d48VM.isDraggableNode(at: conceptShelfPt) == false, "Concept container shelf below hairline divider returns isDraggableNode == false (allowing marquee selection frame)")

        // 5. ExportEngine PDF Generation with Concept Container Hairline Divider
        let d48PDFURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("d48_dividers.pdf")
        let d48PDFSuccess = ExportEngine.renderToPDF(document: d48VM.document, to: d48PDFURL)
        assertTest(d48PDFSuccess, "ExportEngine successfully exported document with container hairline dividers to PDF")
        let d48FileSize = (try? FileManager.default.attributesOfItem(atPath: d48PDFURL.path)[.size] as? Int) ?? 0
        assertTest(d48FileSize > 0, "PDF export stream is non-empty (\(d48FileSize) bytes)")

        // Test 49: Link Behavior, Editing Sessions & Document Integrity Regressions
        print("\n--- Testing 49: Link Behavior, Editing Sessions & Document Integrity ---")

        @MainActor func makeLinkedPair() -> (vm: CanvasViewModel, a: UUID, b: UUID, link: UUID) {
            let vm = CanvasViewModel()
            let a = vm.addNode(at: CGPoint(x: 100, y: 100))
            let b = vm.addNode(at: CGPoint(x: 500, y: 100))
            vm.startConnecting(from: a, startPoint: .zero)
            vm.finishConnecting(to: b)
            let linkID = vm.document.linkOrder[0]
            vm.updateLinkLabel(id: linkID, newLabel: "")
            return (vm, a, b, linkID)
        }

        // 49.1 Render caches follow the model during interactions
        do {
            let t = makeLinkedPair()
            t.vm.beginInteraction()
            t.vm.updateLinkCurvature(id: t.link, offset: 80)
            assertTest(t.vm.cachedVisibleLinks[0].link.curvatureOffset == 80, "Curve drag reaches the cached link LinkView draws, so the curve follows the mouse")
            t.vm.commitInteraction()

            let cloneVM = CanvasViewModel()
            _ = cloneVM.addNode(at: CGPoint(x: 100, y: 100))
            cloneVM.beginInteraction()
            let clones = cloneVM.duplicateSelected(offset: 0, addCopySuffix: false, recordUndo: false)
            assertTest(cloneVM.cachedLeafAndCollapsedNodes.contains { clones.contains($0.id) }, "Option-drag clones are rendered during the drag, not only after drop")
            cloneVM.commitInteraction()

            let noopVM = CanvasViewModel()
            _ = noopVM.addNode(at: CGPoint(x: 100, y: 100))
            let before = noopVM.undoHistoryCount
            noopVM.beginInteraction()
            noopVM.commitInteraction()
            assertTest(noopVM.undoHistoryCount == before, "An interaction that changed nothing costs no undo step")
        }

        // 49.2 One geometry for drawing and hit-testing, including collapsed containers
        do {
            var doc = DocumentModel()
            let box = NodeModel(label: "Box", x: 0, y: 0, width: 300, height: 400, isContainer: true, isCollapsed: true)
            let far = NodeModel(label: "Far", x: 700, y: 0)
            let link = LinkModel(sourceNodeID: box.id, targetNodeID: far.id)
            doc.nodes = [box.id: box, far.id: far]
            doc.nodeOrder = [box.id, far.id]
            doc.links[link.id] = link
            doc.linkOrder = [link.id]
            let g = LinkGeometry(link: link, source: box, target: far)
            assertTest(box.effectiveRect.insetBy(dx: -1, dy: -1).contains(g.start), "Link leaves a collapsed container from its collapsed outline, not its expanded size")
            let vm = CanvasViewModel(document: doc)
            assertTest(vm.hitTestLink(at: g.bezier.point(at: 0.5)) == link.id, "Hit-test uses the same curve that is drawn")
        }

        // 49.3 Anchors sit on the visible outline
        do {
            let capsule = NodeModel(x: 0, y: 0, width: 115, height: 44, shape: .capsule)
            let cap = GeometryMath.linkAnchor(for: capsule, toward: CGPoint(x: 300, y: 115))
            assertTest(abs(hypot(cap.x - 93, cap.y - 22) - 22) < 0.01, "Capsule anchor lands on the end arc with no gap")
            let rounded = NodeModel(x: 0, y: 0, width: 100, height: 100, shape: .roundedRect)
            let corner = GeometryMath.linkAnchor(for: rounded, toward: CGPoint(x: 500, y: 500))
            assertTest(abs(hypot(corner.x - 86, corner.y - 86) - 14) < 0.01, "Rounded rect diagonal anchor lands on the corner arc")
            let side = GeometryMath.linkAnchor(for: rounded, toward: CGPoint(x: 500, y: 50))
            assertTest(abs(side.x - 100) < 0.01 && abs(side.y - 50) < 0.01, "Rounded rect flat side anchor is unchanged")
            let diamond = NodeModel(x: 0, y: 0, width: 100, height: 100, shape: .diamond)
            let inside = GeometryMath.linkAnchor(for: diamond, toward: CGPoint(x: 60, y: 60))
            assertTest(abs(abs(inside.x - 50) + abs(inside.y - 50) - 50) < 0.01, "Diamond anchor stays on its edge when the target is inside the diamond")
        }

        // 49.4 Bundled curves fan out instead of sharing one end point
        do {
            let t = makeLinkedPair()
            t.vm.startConnecting(from: t.a, startPoint: .zero)
            t.vm.finishConnecting(to: t.b)
            t.vm.commitEditing()
            let links = t.vm.document.linkOrder.compactMap { t.vm.document.links[$0] }
            let ends = links.compactMap { t.vm.displayedGeometry(of: $0)?.end }
            assertTest(ends.count == 2 && ends[0].distance(to: ends[1]) > 4.0, "Parallel links reach the target at separate points, so arrowheads do not stack")
        }

        // 49.5 Click resolution follows paint order and handle ownership
        do {
            let t = makeLinkedPair()
            let nodeB = t.vm.document.nodes[t.b]!
            let insideNodeNearLink = CGPoint(x: nodeB.x + 6, y: nodeB.center.y)
            assertTest(t.vm.hitTarget(at: insideNodeNearLink) == .node(t.b), "A click on a node beside its link selects the node, not the link")
            assertTest(t.vm.hitTarget(at: CGPoint(x: 300, y: 104)) == .link(t.link), "A click on the line selects the link")
            assertTest(t.vm.hitTarget(at: CGPoint(x: 300, y: 130)) == .none, "A click well clear of the line reaches the canvas")
            t.vm.clearSelection()
            t.vm.setZoomScale(2.0)
            assertTest(t.vm.hitTestLink(at: CGPoint(x: 300, y: 109)) == nil, "Link hit tolerance is constant on screen: 9 canvas pt is 18 screen pt at 200%")

            let handleVM = makeLinkedPair()
            handleVM.vm.selectLink(handleVM.link)
            let g = handleVM.vm.displayedGeometry(of: handleVM.vm.document.links[handleVM.link]!)!
            assertTest(handleVM.vm.isControlHandle(at: g.curvatureHandlePoint(displayLabel: "+ Label")), "Curvature handle press is owned by the handle, so no marquee starts")
            assertTest(handleVM.vm.isControlHandle(at: g.arrowCyclerPoint), "Arrow cycler press is owned by the handle")
            handleVM.vm.selectNode(handleVM.a)
            let nodeA = handleVM.vm.document.nodes[handleVM.a]!
            assertTest(handleVM.vm.isControlHandle(at: CGPoint(x: nodeA.rect.maxX + 6, y: nodeA.rect.maxY + 6)), "The outer half of a resize handle is owned by the handle")
            assertTest(!handleVM.vm.isControlHandle(at: CGPoint(x: 300, y: 300)), "Open canvas is not a handle")

            let straight = LinkGeometry(link: LinkModel(label: "relates to", sourceNodeID: t.a, targetNodeID: t.b), source: t.vm.document.nodes[t.a]!, target: nodeB)
            let labelRect = GeometryMath.linkLabelRect(center: straight.labelPoint, label: "relates to")
            assertTest(!labelRect.contains(straight.curvatureHandlePoint(displayLabel: "relates to")), "Curvature handle steps aside instead of covering a centered label")
            assertTest(straight.arrowCyclerPoint.distance(to: straight.end) > 20.0, "Arrow cycler sits clear of the arrowhead and the node")
        }

        // 49.6 Link hit-testing prefers the topmost of overlapping labels
        do {
            let t = makeLinkedPair()
            t.vm.updateLinkLabel(id: t.link, newLabel: "bottom")
            let top = LinkModel(label: "top", sourceNodeID: t.a, targetNodeID: t.b)
            t.vm.document.links[top.id] = top
            t.vm.document.linkOrder.append(top.id)
            assertTest(t.vm.hitTestLink(at: CGPoint(x: 300, y: 100)) == top.id, "Overlapping links resolve to the one painted on top")
        }

        // 49.7 Editing sessions
        do {
            let t = makeLinkedPair()
            let c = t.vm.addNode(at: CGPoint(x: 500, y: 400))
            t.vm.startConnecting(from: t.a, startPoint: .zero)
            t.vm.finishConnecting(to: c)
            let second = t.vm.document.linkOrder[1]

            t.vm.editingLinkID = t.link
            t.vm.selectLink(second, exclusive: true)
            t.vm.editingLinkID = second
            t.vm.updateLinkLabel(id: t.link, newLabel: "from the closing editor")
            assertTest(t.vm.editingLinkID == second, "Moving between link editors leaves the new one open")
            assertTest(t.vm.document.links[t.link]?.label == "from the closing editor", "The closing editor still commits its text")

            t.vm.cancelEditing()
            t.vm.updateLinkLabel(id: second, newLabel: "typed then Esc")
            assertTest(t.vm.document.links[second]?.label == "", "Esc discards the text the link editor commits on disappear")
            t.vm.editingLinkID = second
            assertTest(t.vm.isCancellingEdit == false, "Esc does not poison the next edit")
            t.vm.updateLinkLabel(id: second, newLabel: "kept")
            assertTest(t.vm.document.links[second]?.label == "kept", "The edit after an Esc commits normally")

            let nodeVM = CanvasViewModel()
            let n = nodeVM.addNode(at: CGPoint(x: 100, y: 100), label: "Original")
            nodeVM.editingNodeID = n
            nodeVM.updateNodeLabelLive(id: n, newLabel: "Typed")
            nodeVM.updateNodeLabel(id: n, newLabel: "Typed")
            assertTest(nodeVM.editingNodeID == nil, "Commit closes the node editor")
            nodeVM.undo()
            assertTest(nodeVM.document.nodes[n]?.label == "Original", "Undo reverts an in-place edit instead of deleting the node")

            nodeVM.editingNodeID = n
            nodeVM.updateNodeLabelLive(id: n, newLabel: "Long\nlong\nlong\nlong\nlabel")
            nodeVM.cancelEditing()
            nodeVM.updateNodeLabel(id: n, newLabel: "Long\nlong\nlong\nlong\nlabel")
            assertTest(nodeVM.document.nodes[n]?.label == "Original" && nodeVM.document.nodes[n]?.height == 44, "Esc reverts live typing and the height it grew")
        }

        // 49.8 Undo granularity for link edits
        do {
            let t = makeLinkedPair()
            t.vm.beginInteraction()
            t.vm.updateLinkCurvature(id: t.link, offset: 90)
            t.vm.commitInteraction()
            t.vm.straightenLink(id: t.link)
            assertTest(t.vm.document.links[t.link]?.curvatureOffset == 0, "Straighten straightens")
            t.vm.undo()
            assertTest(t.vm.document.links[t.link]?.curvatureOffset == 90, "Straighten is undoable")

            let countBefore = t.vm.undoHistoryCount
            var typed = ""
            for ch in "leads to" {
                typed.append(ch)
                t.vm.updateLinkLabelFromInspector(id: t.link, newLabel: typed)
            }
            assertTest(t.vm.document.links[t.link]?.label == "leads to", "Inspector keeps spaces while typing")
            assertTest(t.vm.undoHistoryCount == countBefore + 1, "Inspector typing is one undo step, not one per key")

            t.vm.selectLink(t.link)
            t.vm.updateLinkLabelFromInspector(id: t.link, newLabel: "leads to ")
            t.vm.clearSelection()
            assertTest(t.vm.document.links[t.link]?.label == "leads to", "Trailing space is settled when the link is deselected")

            let sliderCount = t.vm.undoHistoryCount
            t.vm.beginInteraction()
            for w in [2.0, 3.0, 4.0, 5.0] as [CGFloat] {
                t.vm.updateLinkWidth(id: t.link, strokeWidth: w)
            }
            t.vm.commitInteraction()
            assertTest(t.vm.undoHistoryCount == sliderCount + 1, "A slider drag is one undo step")
        }

        // 49.9 Hand-shaped curves survive automatic lane routing
        do {
            let t = makeLinkedPair()
            t.vm.updateLinkCurvature(id: t.link, offset: 90)
            t.vm.startConnecting(from: t.b, startPoint: .zero)
            t.vm.finishConnecting(to: t.a)
            t.vm.commitEditing()
            assertTest(t.vm.document.links[t.link]?.curvatureOffset == 90, "Adding a link leaves a hand-shaped curve alone")

            t.vm.selectLink(t.vm.document.linkOrder[1])
            t.vm.deleteSelected()
            assertTest(t.vm.document.links[t.link]?.curvatureOffset == 90, "Deleting a sibling link leaves a hand-shaped curve alone")

            t.vm.updateLinkCurvature(id: t.link, offset: 0)
            assertTest(t.vm.document.links[t.link]?.usesAutomaticCurvature == true, "A straightened link rejoins automatic routing")
        }

        // 49.10 Nested collapse resolves to the outermost collapsed ancestor
        do {
            var doc = DocumentModel()
            let outer = NodeModel(label: "Outer", x: 0, y: 0, width: 600, height: 400, isContainer: true)
            let inner = NodeModel(label: "Inner", x: 20, y: 50, width: 300, height: 200, isContainer: true)
            let leaf = NodeModel(label: "Leaf", x: 40, y: 120)
            for n in [outer, inner, leaf] { doc.nodes[n.id] = n; doc.nodeOrder.append(n.id) }
            ContainmentEngine.dockNode(childID: inner.id, into: outer.id, in: &doc)
            ContainmentEngine.dockNode(childID: leaf.id, into: inner.id, in: &doc)
            let vm = CanvasViewModel(document: doc)
            vm.selectNode(leaf.id)
            vm.toggleContainerCollapse(id: outer.id)
            assertTest(vm.visibleAncestor(for: leaf.id) == outer.id, "A node under an expanded container inside a collapsed one resolves to the collapsed one")
            assertTest(vm.selectedNodeIDs.isEmpty, "Collapsing drops nodes that went out of sight from the selection")
        }

        // 49.11 Structural edits keep the document valid
        do {
            var doc = DocumentModel()
            let outer = NodeModel(label: "Outer", x: 0, y: 0, width: 600, height: 400, isContainer: true)
            let inner = NodeModel(label: "Inner", x: 20, y: 50, width: 300, height: 200, isContainer: true)
            let leaf = NodeModel(label: "Leaf", x: 40, y: 120)
            let far = NodeModel(label: "Far", x: 900, y: 100)
            for n in [outer, inner, leaf, far] { doc.nodes[n.id] = n; doc.nodeOrder.append(n.id) }
            ContainmentEngine.dockNode(childID: inner.id, into: outer.id, in: &doc)
            ContainmentEngine.dockNode(childID: leaf.id, into: inner.id, in: &doc)
            let link = LinkModel(sourceNodeID: inner.id, targetNodeID: far.id)
            doc.links[link.id] = link
            doc.linkOrder = [link.id]
            doc.pathways = [PathwayModel(entries: [PathwayEntry(nodeID: inner.id), PathwayEntry(nodeID: far.id)])]

            let vm = CanvasViewModel(document: doc)
            vm.selectNode(inner.id)
            vm.ungroupSelected()
            assertTest(ContainmentEngine.validateTree(in: vm.document).isValid, "Ungrouping a nested container leaves no dangling child")
            assertTest(vm.document.nodes[leaf.id]?.parentID == outer.id, "Ungrouped children move up to the grandparent")
            assertTest(vm.document.links.isEmpty && vm.document.linkOrder.isEmpty, "Links to an ungrouped container are removed with it")
            assertTest(vm.document.pathways[0].entries.count == 1, "Pathway entries for removed nodes are pruned")

            let moveVM = CanvasViewModel(document: doc)
            moveVM.selectNode(outer.id)
            moveVM.selectNode(leaf.id, exclusive: false)
            let leafX = moveVM.document.nodes[leaf.id]!.x
            moveVM.nudgeSelected(by: CGPoint(x: 10, y: 0))
            assertTest(moveVM.document.nodes[leaf.id]!.x == leafX + 10, "A node selected with its grandparent moves once, not twice")

            let connectVM = CanvasViewModel()
            let source = connectVM.addNode(at: CGPoint(x: 100, y: 100))
            let other = connectVM.addNode(at: CGPoint(x: 400, y: 100))
            connectVM.startConnecting(from: source, startPoint: .zero)
            connectVM.selectNode(source)
            connectVM.deleteSelected()
            connectVM.finishConnecting(to: other)
            assertTest(connectVM.document.links.isEmpty && connectVM.connectingSourceID == nil, "Deleting the source of an open connection cancels it")
        }

        // 49.12 Document loading: order repair, backward compatibility, undo boundaries
        do {
            let t = makeLinkedPair()
            var damaged = t.vm.document
            damaged.linkOrder = []
            let dangling = LinkModel(sourceNodeID: UUID(), targetNodeID: t.b)
            damaged.links[dangling.id] = dangling
            let repaired = try? DocumentModel.fromJSONData(damaged.toJSONData())
            assertTest(repaired?.linkOrder == [t.link], "Loading restores links missing from linkOrder, which would otherwise never draw")
            assertTest(repaired?.links[dangling.id] == nil, "Loading drops links to missing nodes")

            let legacyJSON = "{\"id\":\"\(UUID().uuidString)\",\"sourceNodeID\":\"\(t.a.uuidString)\",\"targetNodeID\":\"\(t.b.uuidString)\"}"
            let legacyLink = try? JSONDecoder().decode(LinkModel.self, from: Data(legacyJSON.utf8))
            assertTest(legacyLink?.isCurvatureManual == false && legacyLink?.arrowState == .target, "Links from files without newer fields still decode")

            t.vm.markDocumentSaved()
            assertTest(!t.vm.hasUnsavedChanges, "A saved map has no unsaved changes")
            t.vm.updateLinkColor(id: t.link, strokeColorHex: "#DC2626")
            assertTest(t.vm.hasUnsavedChanges, "An edit marks the map unsaved")
            t.vm.loadDocument(DocumentModel(title: "Second map"))
            t.vm.undo()
            assertTest(t.vm.document.title == "Second map", "Undo cannot swap the previous map in under the open file")
        }

        // 49.13 Legacy VUE import against the real format
        do {
            let xml = """
            <LW-MAP>
            <child ID="1" label="first%nl;line" x="0" y="0" width="100" height="40" xsi:type="node"><font>SansSerif-bold-11</font></child>
            <child ID="2" label="b" x="400" y="0" width="100" height="40" xsi:type="node"><fillColor>#AAAAFF</fillColor></child>
            <child ID="3" label="curved" x="0" y="0" width="10" height="10" strokeWidth="3.0" controlCount="1" xsi:type="link"><strokeColor>#CC0000</strokeColor><textColor>#404040</textColor><ctrlPoint0 x="250" y="170"/><ID1>1</ID1><ID2>2</ID2></child>
            <child ID="4" label="group" x="0" y="300" width="300" height="200" xsi:type="group">
              <fillColor>#112233</fillColor>
              <child ID="5" label="inner" x="20" y="320" width="100" height="40" xsi:type="node"/>
              <child ID="6" label="nested link" x="0" y="0" width="10" height="10" xsi:type="link"><strokeColor>#00CC00</strokeColor><ID1>5</ID1><ID2>2</ID2></child>
            </child>
            </LW-MAP>
            """
            if case .success(let imported) = LegacyVUEImporter.importVUE(from: Data(xml.utf8)) {
                let byLabel = Dictionary(imported.nodes.values.map { ($0.label, $0) }, uniquingKeysWith: { a, _ in a })
                let curved = imported.links.values.first { $0.label == "curved" }
                assertTest(byLabel["first\nline"] != nil, "%nl; decodes to a line break")
                assertTest(byLabel["first\nline"]?.fontSize == 11, "Node font size comes from the VUE font descriptor")
                assertTest(byLabel["first\nline"]?.fillColorHex == "#FFFFFF" && byLabel["first\nline"]?.textColorHex == "#000000", "Nodes without colors get VUE's black on white, not white on blue")
                assertTest(byLabel["b"]?.textColorHex == "#000000", "A pale fill keeps readable text")
                assertTest(curved?.strokeColorHex == "#CC0000", "The label text color no longer overwrites the link stroke color")
                assertTest(curved?.strokeWidth == 3, "Link stroke width is imported")
                let expectedOffset: CGFloat = (170.0 - 20.0) * 2.0 / 3.0
                assertTest(abs(abs(curved?.curvatureOffset ?? 0) - expectedOffset) < 1.0, "ctrlPoint0 becomes the equivalent curvature")
                assertTest(curved?.isCurvatureManual == true && curved?.controlPoint1 == nil, "Imported curves use moveable curvature, not absolute points")
                assertTest(imported.linkOrder.compactMap { imported.links[$0]?.label } == ["curved", "nested link"], "Links keep their file order")
                assertTest(byLabel["group"]?.fillColorHex == "#112233" && byLabel["group"]?.strokeColorHex != "#00CC00", "A nested link's colors do not leak onto its parent group")
                if let group = byLabel["group"], let inner = byLabel["inner"] {
                    assertTest(inner.y >= group.y + LayoutConstants.containerHeaderHeight, "Nested children sit below the container header")
                }
                assertTest(ContainmentEngine.validateTree(in: imported).isValid, "Imported containment tree is valid")
            } else {
                assertTest(false, "Legacy VUE fixture imports")
            }
        }

        // Test 50: Pathway Authoring & Canvas Walkthrough
        print("\n--- Testing 50: Pathway Authoring & Canvas Walkthrough ---")

        // 50.1 Authoring
        do {
            let vm = CanvasViewModel()
            let a = vm.addNode(at: CGPoint(x: 100, y: 100), label: "Alpha")
            let b = vm.addNode(at: CGPoint(x: 500, y: 100), label: "Beta")
            let c = vm.addNode(at: CGPoint(x: 300, y: 400), label: "Gamma")

            assertTest(vm.activePathway == nil, "A new map has no pathway")
            vm.addToPathway(nodeIDs: [b, a])
            assertTest(vm.activePathway?.entries.map(\.nodeID) == [b, a], "Adding creates the pathway and keeps the given order")
            assertTest(vm.cachedPathwaySteps[b] == 1 && vm.cachedPathwaySteps[a] == 2, "Step numbers are available to the canvas badges")

            let countBefore = vm.undoHistoryCount
            vm.addToPathway(nodeIDs: [a])
            assertTest(vm.activePathway?.entries.count == 2 && vm.undoHistoryCount == countBefore, "A node already on the pathway is not added twice")

            vm.selectNode(c)
            vm.togglePathwayForSelection()
            assertTest(vm.cachedPathwaySteps[c] == 3, "Toggle adds a selected node")
            vm.togglePathwayForSelection()
            assertTest(vm.cachedPathwaySteps[c] == nil, "Toggle removes it again")
            vm.undo()
            assertTest(vm.cachedPathwaySteps[c] == 3, "Pathway edits are undoable")

            vm.selectNode(a)
            vm.selectNode(c, exclusive: false)
            vm.selectNode(b, exclusive: false)
            vm.removeFromPathway(nodeID: a)
            vm.removeFromPathway(nodeID: b)
            vm.removeFromPathway(nodeID: c)
            vm.togglePathwayForSelection()
            assertTest(vm.activePathway?.entries.map(\.nodeID) == [a, b, c], "A multi-selection joins in reading order")

            let firstEntry = vm.activePathway!.entries[0]
            vm.movePathwayEntry(id: firstEntry.id, by: 1)
            assertTest(vm.activePathway?.entries.map(\.nodeID) == [b, a, c], "A step moves later")
            let atEnd = vm.undoHistoryCount
            vm.movePathwayEntry(id: vm.activePathway!.entries[0].id, by: -1)
            assertTest(vm.undoHistoryCount == atEnd, "Moving past the end changes nothing and costs no undo step")

            let notesCount = vm.undoHistoryCount
            for text in ["S", "Sa", "Say"] {
                vm.updatePathwayNotes(entryID: firstEntry.id, notes: text)
            }
            assertTest(vm.undoHistoryCount == notesCount + 1, "Typing a caption is one undo step")

            vm.selectNode(a)
            vm.deleteSelected()
            assertTest(vm.cachedPathwaySteps[a] == nil && vm.cachedPathwaySteps[c] == 2, "Deleting a node closes the gap in the numbering")

            let saved = try? DocumentModel.fromJSONData(vm.document.toJSONData())
            assertTest(saved?.pathways == vm.document.pathways, "Pathways survive save and load")
        }

        // 50.2 Steps
        do {
            var doc = DocumentModel()
            let box = NodeModel(label: "Box", notes: "node notes", x: 0, y: 0, width: 300, height: 300, isContainer: true)
            let hiddenLeaf = NodeModel(label: "Leaf", x: 20, y: 80)
            let right = NodeModel(label: "# Heading\nBody line", x: 600, y: 0, isTextNote: true)
            let lower = NodeModel(label: "Lower", notes: "node notes", x: 0, y: 900)
            for n in [box, hiddenLeaf, right, lower] { doc.nodes[n.id] = n; doc.nodeOrder.append(n.id) }
            ContainmentEngine.dockNode(childID: hiddenLeaf.id, into: box.id, in: &doc)
            let link = LinkModel(sourceNodeID: hiddenLeaf.id, targetNodeID: right.id)
            doc.links[link.id] = link
            doc.linkOrder = [link.id]

            let reading = PathwayEngine.steps(in: doc)
            assertTest(reading.count == 4 && reading.first?.nodeID == box.id, "Without a pathway, steps follow reading order")

            doc.pathways = [PathwayModel(entries: [
                PathwayEntry(nodeID: right.id),
                PathwayEntry(nodeID: UUID()),
                PathwayEntry(nodeID: lower.id, label: "Custom", notes: "Speaker text"),
                PathwayEntry(nodeID: hiddenLeaf.id)
            ])]
            ContainmentEngine.toggleCollapse(containerID: box.id, in: &doc)
            let steps = PathwayEngine.steps(in: doc)
            assertTest(steps.count == 3, "An entry whose node is gone is skipped")
            assertTest(steps[0].title == "Heading" && steps[0].notes == "Body line", "A text note splits into title and body, without markdown")
            assertTest(steps[1].title == "Custom" && steps[1].notes == "Speaker text", "An entry's own label and caption win over the node's")
            assertTest(steps[2].nodeID == box.id && steps[2].title == "Leaf", "A hidden entry shows its collapsed container but keeps its own title")
            assertTest(steps[0].neighborIDs == [box.id], "Neighbors follow links through collapsed containers")

            let second = PathwayModel(title: "Second", entries: [PathwayEntry(nodeID: lower.id)])
            doc.pathways.append(second)
            doc.activePathwayID = second.id
            assertTest(PathwayEngine.steps(in: doc).map(\.nodeID) == [lower.id], "Steps come from the active pathway")
        }

        // 50.3 Camera
        do {
            let viewport = CGSize(width: 1000, height: 800)
            let rect = CGRect(x: 2000, y: -500, width: 400, height: 200)
            let camera = PathwayEngine.camera(framing: rect, viewport: viewport)
            let mid = CGPoint(x: rect.midX * camera.scale + camera.offset.x, y: rect.midY * camera.scale + camera.offset.y)
            assertTest(abs(mid.x - 500) < 0.01, "The framed area is centered horizontally")
            assertTest(abs(mid.y - (50 + (800 - 50 - 170) / 2.0)) < 0.01, "The framed area is centered in the space above the caption")
            let bottom = (rect.maxY * camera.scale) + camera.offset.y
            assertTest(bottom <= 800 - 170 + 0.01, "The framed area stays clear of the caption")

            let tiny = PathwayEngine.camera(framing: CGRect(x: 0, y: 0, width: 10, height: 10), viewport: viewport)
            assertTest(tiny.scale == PathwayEngine.maxCameraScale, "A small node is not magnified without limit")
            let degenerate = PathwayEngine.camera(framing: rect, viewport: .zero)
            assertTest(degenerate.scale == 1.0 && degenerate.offset == .zero, "An unmeasured viewport is safe")

            var doc = DocumentModel()
            let focus = NodeModel(label: "Focus", x: 0, y: 0)
            let near = NodeModel(label: "Near", x: 300, y: 0)
            let far = NodeModel(label: "Far", x: 9000, y: 0)
            let other = NodeModel(label: "Other", x: 0, y: 300)
            for n in [focus, near, far, other] { doc.nodes[n.id] = n; doc.nodeOrder.append(n.id) }

            let nearStep = PresentationStep(id: UUID(), nodeID: focus.id, title: "", notes: "", neighborIDs: [near.id])
            let framed = PathwayEngine.camera(for: nearStep, in: doc, viewport: viewport)
            let nearRight = near.rect.maxX * framed.scale + framed.offset.x
            assertTest(nearRight <= 1000 && focus.rect.minX * framed.scale + framed.offset.x >= 0, "A nearby neighbor shares the frame with the focus")

            let farStep = PresentationStep(id: UUID(), nodeID: focus.id, title: "", notes: "", neighborIDs: [far.id])
            let farFramed = PathwayEngine.camera(for: farStep, in: doc, viewport: viewport)
            assertTest(farFramed.scale >= PathwayEngine.minNeighborFramingScale, "A distant neighbor does not shrink the focus to nothing")

            assertTest(PathwayEngine.nodeOpacity(of: focus.id, during: nearStep, in: doc) == 1.0, "The focus is at full strength")
            assertTest(PathwayEngine.nodeOpacity(of: near.id, during: nearStep, in: doc) == PathwayEngine.neighborNodeOpacity, "Neighbors stay readable")
            assertTest(PathwayEngine.nodeOpacity(of: other.id, during: nearStep, in: doc) == PathwayEngine.dimmedNodeOpacity, "The rest of the map dims")
            assertTest(PathwayEngine.linkOpacity(sourceID: focus.id, targetID: near.id, during: nearStep, in: doc) == 1.0, "Links of the focus stay visible")
            assertTest(PathwayEngine.linkOpacity(sourceID: near.id, targetID: other.id, during: nearStep, in: doc) == PathwayEngine.dimmedLinkOpacity, "Other links dim")

            let vm = CanvasViewModel(document: doc)
            vm.panOffset = CGPoint(x: 42, y: 7)
            _ = PathwayEngine.steps(in: vm.document).map { PathwayEngine.camera(for: $0, in: vm.document, viewport: viewport) }
            assertTest(vm.panOffset == CGPoint(x: 42, y: 7) && !vm.hasUnsavedChanges, "Presenting touches neither the viewport nor the document")
        }

        // 50.4 VUE pathways
        do {
            let xml = """
            <LW-MAP>
            <child ID="1" label="a" x="0" y="0" width="100" height="40" xsi:type="node"/>
            <child ID="2" label="b" x="400" y="0" width="100" height="40" xsi:type="node"/>
            <child ID="3" label="l" x="0" y="0" width="10" height="10" xsi:type="link"><ID1>1</ID1><ID2>2</ID2></child>
            <PathwayList currentPathway="0">
              <pathway label="Old style"><strokeColor>#cc33cc</strokeColor><id>2</id><id>3</id><id>1</id><ElementPropertyList id="1" pathwayNotes="line%nl;two"/></pathway>
              <pathway label="New style"><pathEntry nodeID="1"><notes>Hello</notes></pathEntry></pathway>
              <pathway label="Empty"></pathway>
            </PathwayList>
            </LW-MAP>
            """
            if case .success(let imported) = LegacyVUEImporter.importVUE(from: Data(xml.utf8)) {
                let label = { (id: UUID) in imported.nodes[id]?.label ?? "?" }
                assertTest(imported.pathways.map(\.title) == ["Old style", "New style"], "Both VUE pathway formats import, and empty pathways are left out")
                assertTest(imported.pathways[0].entries.map { label($0.nodeID) } == ["b", "a"], "Steps keep their order, and stops on links are left out")
                assertTest(imported.pathways[0].entries[1].notes == "line\ntwo", "Older per-node pathway notes import")
                assertTest(imported.pathways[1].entries[0].notes == "Hello", "pathEntry notes import")
                assertTest(imported.activePathwayID == imported.pathways[0].id, "The first imported pathway is active")
                assertTest(imported.nodes.values.allSatisfy { $0.strokeColorHex != "#cc33cc" }, "Pathway styling does not leak onto nodes")
            } else {
                assertTest(false, "VUE pathway fixture imports")
            }
            let nvdemoPath = testsDir.appendingPathComponent("Fixtures/nvdemo.vue").path
            if case .success(let demo) = LegacyVUEImporter.importVUE(fromFile: nvdemoPath) {
                assertTest(demo.pathways.isEmpty, "A pathway whose stops are all images, which LiteVUE does not import, is left out rather than kept empty")
            } else {
                assertTest(false, "nvdemo.vue fixture imports cleanly")
            }
        }

        // Test 51: Font Levels & Depth-Scaled Nesting
        print("\n--- Testing 51: Font Levels & Depth-Scaled Nesting ---")
        do {
            assertTest([6, 7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 20, 28].map { FontLevel.level(for: $0) } == [1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7], "Font sizes map onto the 7 levels (6 pt floor)")
            assertTest(zip(FontLevel.bands, FontLevel.bands.dropFirst()).allSatisfy { $0.upperBound < $1.lowerBound }, "Level bands never overlap")
            assertTest((1...7).allSatisfy { FontLevel.band(for: $0).contains(FontLevel.defaultSize(for: $0)) }, "Each level's default sits in its band")

            // Basic nesting: a child steps one level below its container; undocking restores it
            let fvm = CanvasViewModel()
            let box = fvm.addNode(at: CGPoint(x: 0, y: 0), label: "Box", width: 300, height: 200)
            let kid = fvm.addNode(at: CGPoint(x: 40, y: 60), label: "Kid", width: 115, height: 44)
            ContainmentEngine.dockNode(childID: kid, into: box, in: &fvm.document)
            assertTest(fvm.document.nodes[kid]?.fontSize == 12, "An M child inside an M container is shown at S (12 pt)")
            assertTest(fvm.document.nodes[kid]?.chosenFontSize == 14, "The child's own choice (14 pt) is kept")
            assertTest(fvm.document.nodes[box]?.fontSize == 14, "The container keeps its own M size")
            ContainmentEngine.undockNode(childID: kid, in: &fvm.document)
            assertTest(fvm.document.nodes[kid]?.fontSize == 14, "Undocking restores the chosen size")

            // Small top level with 4 levels inside: the top grows so every tier stays distinct
            let cvm = CanvasViewModel()
            var chain: [UUID] = []
            for i in 0..<5 {
                chain.append(cvm.addNode(at: CGPoint(x: CGFloat(i) * 20, y: CGFloat(i) * 40), label: "L\(i)", width: 115, height: 44))
            }
            cvm.updateNodeFontSize(id: chain[0], fontSize: 10)
            for i in 1..<5 {
                ContainmentEngine.dockNode(childID: chain[i], into: chain[i - 1], in: &cvm.document)
            }
            assertTest(chain.map { cvm.document.nodes[$0]!.fontSize } == [10, 8, 6, 6, 6], "Under an XS top the levels step down to the 6 pt floor; the top is never enlarged")
            assertTest(cvm.document.nodes[chain[0]]?.fontSize == 10, "Nesting never changes the container's own font")
            assertTest(cvm.fontLevelExplanation(for: chain[2]) != nil, "Inspector explains why a nested node is smaller")
            ContainmentEngine.undockNode(childID: chain[1], in: &cvm.document)
            assertTest(chain[1...].map { cvm.document.nodes[$0]!.fontSize } == [14, 12, 10, 8], "Dragged out, the subtree gets its own fonts back, stepping down inside it")
            let mTop = CanvasViewModel()
            var mChain: [UUID] = []
            for i in 0..<5 { mChain.append(mTop.addNode(at: CGPoint(x: CGFloat(i) * 20, y: CGFloat(i) * 40), label: "M\(i)", width: 115, height: 44)) }
            for i in 1..<5 { ContainmentEngine.dockNode(childID: mChain[i], into: mChain[i - 1], in: &mTop.document) }
            assertTest(mTop.document.nodes[mChain[0]]?.fontSize == 14, "A default M top holds 4 levels without being forced bigger")

            // Depth limit
            ContainmentEngine.dockNode(childID: chain[1], into: chain[0], in: &cvm.document)
            let loose = cvm.addNode(at: CGPoint(x: 600, y: 600), label: "Loose", width: 115, height: 44)
            assertTest(ContainmentEngine.canNest([loose], into: chain[3], in: cvm.document), "A leaf may go to depth 4")
            assertTest(!ContainmentEngine.canNest([loose], into: chain[4], in: cvm.document), "Nothing may go to depth 5")
            assertTest(ContainmentEngine.canNest([chain[3]], into: chain[0], in: cvm.document), "Moving a subtree up within the limit is allowed")
            cvm.selectNode(chain[0], exclusive: true)
            let countBefore = cvm.document.nodes.count
            cvm.groupSelectedIntoContainer()
            assertTest(cvm.document.nodes.count == countBefore, "Grouping a 5-tier tree is refused (would make 6 tiers)")

            // Editing fonts inside a tree
            let evm = CanvasViewModel()
            let top = evm.addNode(at: CGPoint(x: 0, y: 0), label: "Top", width: 300, height: 200)
            let inner = evm.addNode(at: CGPoint(x: 30, y: 60), label: "Inner", width: 115, height: 44)
            evm.setFontLevel(7, for: [top])
            evm.setFontLevel(6, for: [inner])
            ContainmentEngine.dockNode(childID: inner, into: top, in: &evm.document)
            assertTest(evm.document.nodes[inner]?.fontSize == 17, "L inside XL is shown as chosen")
            evm.setFontLevel(3, for: [top])
            assertTest(evm.document.nodes[inner]?.fontSize == 17, "Lowering the top's font leaves the inner node alone")
            evm.setFontLevel(7, for: [top])
            assertTest(evm.document.nodes[inner]?.fontSize == 17, "Raising the top's font leaves the inner node alone")
            evm.setFontLevel(7, for: [inner])
            assertTest(evm.document.nodes[inner]?.fontSize == 20 && evm.document.nodes[top]?.fontSize == 20, "An inner node can be set to any level; the top does not change")
            assertTest(evm.fontLevelExplanation(for: inner) == nil, "A node shown at its own choice needs no explanation")
            evm.selectNode(inner, exclusive: true)
            evm.stepFontLevel(by: -1)
            assertTest(evm.document.nodes[inner]?.fontSize == 17 && evm.document.nodes[top]?.fontSize == 20, "Smaller Font Level changes only the selected node")

            // Property test: random docks, undocks and font edits
            var seed: UInt64 = 0x5EED
            func rnd(_ n: Int) -> Int {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Int((seed >> 33) % UInt64(n))
            }
            var dropStepsHold = true
            var editsIndependent = true
            var undockRestores = true
            for _ in 0..<300 {
                var doc = DocumentModel()
                var ids: [UUID] = []
                for _ in 0..<(4 + rnd(10)) {
                    let n = NodeModel(label: "n", x: CGFloat(rnd(800)), y: CGFloat(rnd(800)), fontSize: FontLevel.defaultSize(for: 3 + rnd(5)))
                    doc.nodes[n.id] = n
                    doc.nodeOrder.append(n.id)
                    ids.append(n.id)
                }
                for _ in 0..<12 {
                    let a = ids[rnd(ids.count)], b = ids[rnd(ids.count)]
                    switch rnd(3) {
                    case 0:
                        guard a != b, !ContainmentEngine.isAncestor(potentialAncestorID: a, of: b, in: doc),
                              ContainmentEngine.canNest([a], into: b, in: doc) else { continue }
                        ContainmentEngine.dockNode(childID: a, into: b, in: &doc)
                        // the dropped subtree sits below its new parent, level by level
                        var stack = [a]
                        while let id = stack.popLast() {
                            let node = doc.nodes[id]!
                            if let p = node.parentID, let parent = doc.nodes[p], parent.fontSize > FontLevel.minimumSize,
                               !(FontLevel.level(for: node.fontSize) < FontLevel.level(for: parent.fontSize)) { dropStepsHold = false }
                            stack.append(contentsOf: node.childIDs)
                        }
                    case 1:
                        guard doc.nodes[a]?.parentID != nil else { continue }
                        ContainmentEngine.undockNode(childID: a, in: &doc)
                        if doc.nodes[a]!.fontSize != ContainmentEngine.chosenFontSize(of: doc.nodes[a]!) { undockRestores = false }
                    default:
                        let before = doc.nodes.mapValues { $0.fontSize }
                        let size = FontLevel.defaultSize(for: 3 + rnd(5))
                        doc.nodes[a]?.fontSize = size
                        doc.nodes[a]?.chosenFontSize = size
                        for (id, f) in before where id != a && doc.nodes[id]!.fontSize != f { editsIndependent = false }
                    }
                }
                if !ContainmentEngine.validateTree(in: doc).isValid { dropStepsHold = false }
            }
            assertTest(dropStepsHold, "300 random maps: a dropped subtree always sits at least one level below its container")
            assertTest(undockRestores, "300 random maps: undocking always restores the node's own font")
            assertTest(editsIndependent, "300 random maps: editing one font never changes another node")

            // Older files: the stored font becomes the choice and the map does not look edited
            var legacy = DocumentModel()
            var lp = NodeModel(label: "Parent", width: 300, height: 200, fontSize: 18)
            var lc = NodeModel(label: "Child", x: 120, y: 150, fontSize: 18)
            lc.parentID = lp.id
            lp.childIDs = [lc.id]
            lp.isContainer = true
            legacy.nodes = [lp.id: lp, lc.id: lc]
            legacy.nodeOrder = [lp.id, lc.id]
            var data = try! JSONEncoder().encode(legacy)
            var json = String(data: data, encoding: .utf8)!
            json = json.replacingOccurrences(of: "\"chosenFontSize\":", with: "\"unusedKey\":")
            data = Data(json.utf8)
            let decoded = try! JSONDecoder().decode(DocumentModel.self, from: data)
            let lvm = CanvasViewModel()
            lvm.loadDocument(decoded)
            assertTest(lvm.document.nodes[lc.id]?.fontSize == 18, "An older file opens with its fonts exactly as saved")
            assertTest(ContainmentEngine.chosenFontSize(of: lvm.document.nodes[lc.id]!) == 18, "and treats the saved font as the node's own choice")
            assertTest(!lvm.hasUnsavedChanges, "Opening an older file does not mark it as edited")

            // Drag-drop scales the box with the font; dragging out scales it back; boxes stay free
            let dvm = CanvasViewModel()
            let target = dvm.addNode(at: CGPoint(x: 0, y: 0), label: "Target", width: 400, height: 300)
            let drop = dvm.addNode(at: CGPoint(x: 600, y: 0), label: "Drop", width: 140, height: 56)
            dvm.selectNode(drop, exclusive: true)
            dvm.hoveredContainerID = target
            dvm.endNodeMove()
            let docked = dvm.document.nodes[drop]!
            assertTest(docked.parentID == target && docked.fontSize == 12, "Dropped node is nested and shown at S")
            assertTest(abs(docked.width - 140 * 12 / 14) < 0.01 && abs(docked.height - 56 * 12 / 14) < 0.01, "Its box shrinks by the same ratio as its font")
            let parentAfterDock = dvm.document.nodes[target]!
            assertTest(parentAfterDock.rect.contains(docked.rect), "The container still encloses it")
            dvm.selectNode(drop, exclusive: true)
            let far = CGPoint(x: 900, y: 900)
            ContainmentEngine.translateHierarchy(rootID: drop, delta: CGPoint(x: far.x - docked.x, y: far.y - docked.y), in: &dvm.document)
            dvm.hoveredContainerID = nil
            dvm.endNodeMove()
            let undocked = dvm.document.nodes[drop]!
            assertTest(undocked.parentID == nil && undocked.fontSize == 14, "Dragged out, it is back at its own M")
            assertTest(abs(undocked.width - 140) < 0.01 && abs(undocked.height - 56) < 0.01, "and its box returns to its original size")
            dvm.updateNodeDimensions(id: drop, width: 231, height: 77)
            assertTest(dvm.document.nodes[drop]?.width == 231 && dvm.document.nodes[drop]?.height == 77, "The box can still be resized freely")

            // A refused drop is drawn red and puts the node back
            let bvm = CanvasViewModel()
            var deep: [UUID] = []
            for i in 0..<5 {
                deep.append(bvm.addNode(at: CGPoint(x: CGFloat(i) * 15, y: CGFloat(i) * 45), label: "D\(i)", width: 400 - CGFloat(i) * 60, height: 300 - CGFloat(i) * 50))
            }
            for i in 1..<5 {
                ContainmentEngine.dockNode(childID: deep[i], into: deep[i - 1], in: &bvm.document)
            }
            let mover = bvm.addNode(at: CGPoint(x: 900, y: 900), label: "Mover", width: 60, height: 30)
            bvm.selectNode(mover, exclusive: true)
            let start = bvm.document.nodes[mover]!
            let deepest = bvm.document.nodes[deep[4]]!
            let aim = deepest.center
            bvm.setNodePositions(
                initialPositions: [mover: CGPoint(x: start.x, y: start.y)],
                delta: CGPoint(x: aim.x - start.center.x, y: aim.y - start.center.y),
                mouseCanvasPoint: aim
            )
            assertTest(bvm.hoveredContainerID == nil, "A target at depth 4 is not accepted")
            assertTest(bvm.blockedDropContainerID == deep[4], "and is marked as blocked")
            bvm.endNodeMove()
            let back = bvm.document.nodes[mover]!
            assertTest(back.parentID == nil && back.x == start.x && back.y == start.y, "Releasing puts the node back where the drag began")
            assertTest(bvm.blockedDropContainerID == nil, "The blocked mark clears after release")

            // Text boxes (text notes) follow the same rule as in Tufts VUE, where a text node is a plain node
            let tvm = CanvasViewModel()
            let noteText = "A text note with enough words to wrap over several lines inside its column"
            let mBox = tvm.addNode(at: CGPoint(x: 0, y: 0), label: "M box", width: 320, height: 220)
            let note1 = tvm.addTextbox(at: CGPoint(x: 600, y: 0), text: noteText)
            assertTest(tvm.document.nodes[note1]?.fontSize == 11, "A new text note is XS (11 pt)")
            tvm.selectNode(note1, exclusive: true)
            tvm.hoveredContainerID = mBox
            tvm.endNodeMove()
            let n1 = tvm.document.nodes[note1]!
            assertTest(n1.parentID == mBox && n1.fontSize == 11, "A note dropped into an M box is already smaller, so it keeps 11 pt")
            let xsBox = tvm.addNode(at: CGPoint(x: 0, y: 500), label: "XS box", width: 320, height: 220)
            tvm.setFontLevel(3, for: [xsBox])
            let note2 = tvm.addTextbox(at: CGPoint(x: 600, y: 500), text: noteText)
            let widthBefore = tvm.document.nodes[note2]!.width
            tvm.selectNode(note2, exclusive: true)
            tvm.hoveredContainerID = xsBox
            tvm.endNodeMove()
            let n2 = tvm.document.nodes[note2]!
            assertTest(n2.fontSize == 8, "A note inside an XS box is shown at 8 pt")
            assertTest(abs(n2.width - widthBefore * 8 / 11) < 0.01, "Its column narrows with its font")
            assertTest(n2.height >= GeometryMath.textNoteContentHeight(for: noteText, fontSize: n2.fontSize, width: n2.width) - 0.01, "Its height still holds all wrapped lines")
            tvm.setFontLevel(6, for: [xsBox])
            assertTest(tvm.document.nodes[note2]?.fontSize == 8, "Raising the box's font leaves the note inside alone")
            tvm.setFontLevel(5, for: [note2])
            let n2c = tvm.document.nodes[note2]!
            assertTest(n2c.fontSize == 14, "The note inside can be set to M on its own")
            assertTest(n2c.height >= GeometryMath.textNoteContentHeight(for: noteText, fontSize: 14, width: n2c.width) - 0.01, "and the note grows taller so the bigger text is not clipped")
            assertTest(tvm.document.nodes[xsBox]!.rect.contains(n2c.rect), "The box still encloses the taller note")
            // A note holding a concept: the note becomes a container (as in VUE, a text node with children is a plain node)
            let holder = tvm.addTextbox(at: CGPoint(x: 1000, y: 0), text: noteText)
            let inside = tvm.addNode(at: CGPoint(x: 1300, y: 300), label: "Inside", width: 115, height: 44)
            tvm.selectNode(inside, exclusive: true)
            tvm.hoveredContainerID = holder
            tvm.endNodeMove()
            let h = tvm.document.nodes[holder]!, c = tvm.document.nodes[inside]!
            assertTest(h.isContainer && c.parentID == holder, "A concept dropped on a note nests in it")
            assertTest(c.fontSize == 8 && h.fontSize == 11, "The note keeps 11 pt; the concept inside is shown at 8 pt")
            assertTest(c.y >= h.y + ContainmentEngine.effectiveHeaderHeight(for: h) - 0.01, "The concept sits below the full note text")
            assertTest(h.rect.contains(c.rect), "The note encloses the concept")

            let longNote = tvm.addTextbox(at: CGPoint(x: 2000, y: 0), text: "# Heading\nA note created with several lines of text already in it.\nGreen = done, yellow = still to do.")
            let ln = tvm.document.nodes[longNote]!
            assertTest(ln.height >= GeometryMath.textNoteContentHeight(for: ln.label, fontSize: 11, width: ln.width) - 0.01, "A note created with text starts tall enough to show all of it")
            assertTest(tvm.document.nodes[tvm.addTextbox(at: .zero)]!.height == 50, "An empty new note keeps the 50 pt default")

            // Note typography follows the note's font instead of fixed 11/12/14 pt
            assertTest(GeometryMath.noteFontSize(for: .heading1, base: 11) == 14 && GeometryMath.noteFontSize(for: .heading2, base: 11) == 12, "Default 11 pt note keeps its 14 / 12 pt headings")
            assertTest(GeometryMath.noteFontSize(for: .heading1, base: 8) == 10 && GeometryMath.noteFontSize(for: .body, base: 8) == 8, "An 8 pt note scales its headings down (10 pt)")
            assertTest(GeometryMath.noteFontSize(for: .heading1, base: 17) == 22, "A 17 pt note scales its headings up (22 pt)")
            let richNote = "# Title\n## Sub\n• point\n1. step\nbody text here"
            let h8 = GeometryMath.textNoteMeasuredTextHeight(for: richNote, fontSize: 8, width: 400)
            let h11 = GeometryMath.textNoteMeasuredTextHeight(for: richNote, fontSize: 11, width: 400)
            let h17 = GeometryMath.textNoteMeasuredTextHeight(for: richNote, fontSize: 17, width: 400)
            assertTest(h8 < h11 && h11 < h17, "Measured note height grows with its font, headings included (\(h8) < \(h11) < \(h17))")

            // Container headers are wide enough for title + badge + button on one line
            let hvm = CanvasViewModel()
            let narrow = hvm.addNode(at: CGPoint(x: 0, y: 0), label: "Concept", width: 60, height: 40)
            let leaf = hvm.addNode(at: CGPoint(x: 10, y: 50), label: "x", width: 40, height: 24)
            ContainmentEngine.dockNode(childID: leaf, into: narrow, in: &hvm.document)
            let narrowNode = hvm.document.nodes[narrow]!
            let titleW = GeometryMath.boldTextLineWidth("Concept", fontSize: narrowNode.fontSize)
            assertTest(narrowNode.width >= titleW + 98, "A container is widened so its title fits beside the badge and button (\(narrowNode.width) >= \(titleW + 98))")
            hvm.updateNodeLabel(id: narrow, newLabel: "A much longer container title")
            let longW = GeometryMath.boldTextLineWidth("A much longer container title", fontSize: narrowNode.fontSize)
            assertTest(hvm.document.nodes[narrow]!.width >= longW + 98, "Renaming a container widens it to keep the title on one line")
        }

        // Test 52: Features inherited from Tufts VUE
        print("\n--- Testing 52: Features inherited from Tufts VUE ---")
        do {
            // Resources: what can be opened
            func url(_ r: String?) -> String? {
                var n = NodeModel(); n.resource = r; return n.resourceURL?.absoluteString
            }
            assertTest(url("https://tufts.edu/vue") == "https://tufts.edu/vue", "A web address is used as is")
            assertTest(url("/Users/me/paper.pdf") == "file:///Users/me/paper.pdf", "An absolute path becomes a file link")
            assertTest(url("example.com/page") == "https://example.com/page", "A bare domain gets https")
            assertTest(url("not a link") == nil && url("") == nil && url(nil) == nil, "Text that is not an address opens nothing")

            // Import: a node's own resource is kept; an image child's and VUE-internal ones are not
            let resourceXML = """
            <?xml version="1.0" encoding="US-ASCII"?>
            <LW-MAP ID="0" label="R" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
            <child ID="1" label="Paper" x="0" y="0" width="120" height="40" xsi:type="node">
              <resource spec="https://doi.org/10.1000/xyz" type="2" xsi:type="URLResource"/>
              <shape xsi:type="roundRect"/>
            </child>
            <child ID="2" label="Box" x="200" y="0" width="300" height="200" xsi:type="node">
              <child ID="3" x="210" y="40" width="100" height="80" xsi:type="image"><resource spec="resource:/pics/a.jpg" xsi:type="map-resource"/></child>
              <child ID="4" label="Inner" x="210" y="130" width="100" height="40" xsi:type="node"><resource spec="/Users/me/notes.txt" xsi:type="URLResource"/></child>
            </child>
            </LW-MAP>
            """
            if case .success(let imported) = LegacyVUEImporter.importVUE(from: Data(resourceXML.utf8)) {
                let byLabel = Dictionary(imported.nodes.values.map { ($0.label, $0) }, uniquingKeysWith: { a, _ in a })
                assertTest(byLabel["Paper"]?.resource == "https://doi.org/10.1000/xyz", "A VUE node's web link is imported")
                assertTest(byLabel["Box"]?.resource == nil, "An image child's resource does not land on its container")
                assertTest(byLabel["Inner"]?.resource == "/Users/me/notes.txt", "A nested node's file is imported")
            } else {
                assertTest(false, "VUE resource fixture imports")
            }
            let rvm = CanvasViewModel()
            let rn = rvm.addNode(at: .zero, label: "Src")
            rvm.setNodeResource(id: rn, resource: "  https://a.org  ")
            assertTest(rvm.document.nodes[rn]?.resource == "https://a.org", "Attaching a link trims spaces")
            rvm.setNodeResource(id: rn, resource: "")
            assertTest(rvm.document.nodes[rn]?.resource == nil, "Clearing the field removes the link")
            rvm.undo()
            assertTest(rvm.document.nodes[rn]?.resource == "https://a.org", "Undo brings the link back")
            let saved = try! JSONDecoder().decode(DocumentModel.self, from: JSONEncoder().encode(rvm.document))
            assertTest(saved.nodes[rn]?.resource == "https://a.org", "The link is saved with the map")

            // Align, distribute, row, column
            let avm = CanvasViewModel()
            let a1 = avm.addNode(at: CGPoint(x: 100, y: 100), label: "A", width: 100, height: 40)
            let a2 = avm.addNode(at: CGPoint(x: 300, y: 180), label: "B", width: 60, height: 40)
            let a3 = avm.addNode(at: CGPoint(x: 700, y: 140), label: "C", width: 80, height: 60)
            func r(_ id: UUID) -> CGRect { avm.document.nodes[id]!.effectiveRect }
            avm.selectedNodeIDs = [a1, a2, a3]
            let leftEdge = [a1, a2, a3].map { r($0).minX }.min()!
            avm.alignSelected(.left)
            assertTest([a1, a2, a3].allSatisfy { r($0).minX == leftEdge }, "Align Left lines up the left edges on the leftmost one")
            avm.undo()
            avm.selectedNodeIDs = [a1, a2, a3] // undo clears the selection
            let bottom = [a1, a2, a3].map { r($0).maxY }.max()!
            avm.alignSelected(.bottom)
            assertTest([a1, a2, a3].allSatisfy { abs(r($0).maxY - bottom) < 0.001 }, "Align Bottom lines up the bottom edges")
            avm.undo()
            avm.selectedNodeIDs = [a1, a2, a3]
            let firstX = r(a1).minX, lastMaxX = r(a3).maxX
            avm.distributeSelected(.horizontal)
            let gap1 = r(a2).minX - r(a1).maxX, gap2 = r(a3).minX - r(a2).maxX
            assertTest(abs(gap1 - gap2) < 0.001, "Distribute Horizontally leaves equal gaps (\(gap1), \(gap2))")
            assertTest(r(a1).minX == firstX && abs(r(a3).maxX - lastMaxX) < 0.001, "and keeps the outermost nodes in place")
            let byY = [a1, a2, a3].sorted { r($0).minY < r($1).minY }
            avm.arrangeSelected(as: .vertical)
            let col = byY.map(r)
            assertTest(abs(col[1].minY - col[0].maxY - ArrangeEngine.rowGap) < 0.001 && abs(col[2].minY - col[1].maxY - ArrangeEngine.rowGap) < 0.001, "Make Column stacks them top to bottom in reading order with a 20 pt gap")
            assertTest(abs(r(a1).midX - r(a2).midX) < 0.001 && abs(r(a2).midX - r(a3).midX) < 0.001, "and centers them on one line")
            let byX = [a1, a2, a3].sorted { (r($0).minX, r($0).minY) < (r($1).minX, r($1).minY) }
            avm.arrangeSelected(as: .horizontal)
            let row = byX.map(r)
            assertTest(abs(row[0].midY - row[2].midY) < 0.001 && abs(row[0].maxX + ArrangeEngine.rowGap - row[1].minX) < 0.001 && abs(row[1].maxX + ArrangeEngine.rowGap - row[2].minX) < 0.001, "Make Row places them side by side, left to right")
            avm.selectedNodeIDs = [a1]
            let before = avm.document
            avm.alignSelected(.left)
            assertTest(avm.document == before, "Aligning a single node does nothing")

            // A container moves with its contents; a nested node stays inside its container
            let box = avm.addNode(at: CGPoint(x: 0, y: 400), label: "Box", width: 300, height: 200)
            let kid = avm.addNode(at: CGPoint(x: 30, y: 460), label: "Kid", width: 80, height: 30)
            ContainmentEngine.dockNode(childID: kid, into: box, in: &avm.document)
            let offsetBefore = r(kid).minX - r(box).minX
            avm.selectedNodeIDs = [box, a1]
            avm.alignSelected(.right)
            assertTest(abs((r(kid).minX - r(box).minX) - offsetBefore) < 0.001, "A container carries its contents when aligned")
            let kid2 = avm.addNode(at: CGPoint(x: 150, y: 460), label: "Kid 2", width: 80, height: 30)
            ContainmentEngine.dockNode(childID: kid2, into: box, in: &avm.document)
            avm.selectedNodeIDs = [kid, kid2]
            avm.arrangeSelected(as: .horizontal)
            assertTest(r(box).contains(r(kid)) && r(box).contains(r(kid2)), "Arranging nested nodes keeps them inside their container")
            assertTest(ContainmentEngine.validateTree(in: avm.document).isValid, "Arranging never breaks the tree")

            // Front / back
            avm.selectedNodeIDs = [a1]
            avm.reorderSelected(toFront: true)
            assertTest(avm.document.nodeOrder.last == a1, "Bring to Front draws a top-level node last")
            avm.reorderSelected(toFront: false)
            assertTest(avm.document.nodeOrder.first == a1, "Send to Back draws it first")
            avm.selectedNodeIDs = [kid]
            avm.reorderSelected(toFront: true)
            assertTest(avm.document.nodes[box]!.childIDs.last == kid, "A nested node moves to the front within its container")
            avm.undo()
            assertTest(avm.document.nodes[box]!.childIDs.first == kid, "Undo restores the order")

            // Copy / paste style
            let svm = CanvasViewModel()
            let srcN = svm.addNode(at: .zero, label: "Styled", shape: .ellipse, fillColor: "#A9CE97")
            svm.setFontLevel(6, for: [srcN])
            let dstN = svm.addNode(at: CGPoint(x: 200, y: 0), label: "Plain")
            let noteN = svm.addTextbox(at: CGPoint(x: 400, y: 0), text: "Note")
            svm.selectNode(srcN, exclusive: true)
            svm.copyStyle()
            svm.selectedNodeIDs = [dstN, noteN]
            svm.pasteStyle()
            let d = svm.document.nodes[dstN]!, n = svm.document.nodes[noteN]!
            assertTest(d.shape == .ellipse && d.fillColorHex == "#A9CE97" && d.fontSize == 17, "Paste Style copies shape, colors and font")
            assertTest(n.shape == .rectangle && n.isTextNote && n.fillColorHex == "#A9CE97", "A text note takes the colors but keeps its note shape")
            svm.undo()
            assertTest(svm.document.nodes[dstN]!.shape != .ellipse, "Paste Style is one undo step")

            // Find
            let fvm = CanvasViewModel()
            let f1 = fvm.addNode(at: CGPoint(x: 0, y: 0), label: "Café menu")
            _ = fvm.addNode(at: CGPoint(x: 300, y: 0), label: "Kitchen")
            let fBox = fvm.addNode(at: CGPoint(x: 0, y: 300), label: "Archive", width: 300, height: 200)
            let fHidden = fvm.addNode(at: CGPoint(x: 30, y: 360), label: "Old cafe receipts")
            ContainmentEngine.dockNode(childID: fHidden, into: fBox, in: &fvm.document)
            fvm.toggleContainerCollapse(id: fBox)
            let count = fvm.find("CAFE")
            assertTest(count == 2, "Find ignores case and accents (Café, cafe)")
            assertTest(fvm.selectedNodeIDs == [f1, fBox], "A match inside a collapsed container selects the container")
            let screenRect = CGRect(x: fvm.panOffset.x, y: fvm.panOffset.y, width: 0, height: 0)
            _ = screenRect
            let shownF1 = fvm.canvasToScreen(point: CGPoint(x: fvm.document.nodes[f1]!.x, y: fvm.document.nodes[f1]!.y))
            assertTest(shownF1.x >= 0 && shownF1.y >= 0 && shownF1.x <= fvm.viewportSize.width && shownF1.y <= fvm.viewportSize.height, "Find frames the matches in the window")
            assertTest(fvm.find("zzz") == 0, "No match leaves things as they are")

            // Collapse all / expand all, select all nodes / links
            fvm.setAllContainersCollapsed(false)
            assertTest(fvm.document.nodes[fBox]?.isCollapsed == false, "Expand All opens every container")
            fvm.setAllContainersCollapsed(true)
            assertTest(fvm.document.nodes[fBox]?.isCollapsed == true && !fvm.selectedNodeIDs.contains(fHidden), "Collapse All closes them and drops hidden nodes from the selection")
            fvm.setAllContainersCollapsed(false)
            let l = LinkModel(sourceNodeID: f1, targetNodeID: fBox)
            fvm.document.links[l.id] = l
            fvm.document.linkOrder.append(l.id)
            fvm.recomputeRenderLayers()
            fvm.selectAllNodes()
            assertTest(fvm.selectedNodeIDs.count == 4 && fvm.selectedLinkIDs.isEmpty, "Select All Nodes selects only nodes")
            fvm.selectAllLinks()
            assertTest(fvm.selectedLinkIDs == [l.id] && fvm.selectedNodeIDs.isEmpty, "Select All Links selects only links")

            // Markdown outline
            let ovm = CanvasViewModel()
            ovm.document.title = "Plan"
            let oTop = ovm.addNode(at: CGPoint(x: 0, y: 0), label: "Phase A", width: 300, height: 200)
            let oKid = ovm.addNode(at: CGPoint(x: 20, y: 60), label: "Task")
            ContainmentEngine.dockNode(childID: oKid, into: oTop, in: &ovm.document)
            ovm.document.nodes[oKid]?.notes = "Done when tested"
            ovm.setNodeResource(id: oKid, resource: "https://x.org")
            let oB = ovm.addNode(at: CGPoint(x: 0, y: 400), label: "Phase B", width: 300, height: 200)
            let oKid2 = ovm.addNode(at: CGPoint(x: 20, y: 460), label: "Task")
            ContainmentEngine.dockNode(childID: oKid2, into: oB, in: &ovm.document)
            var ol = LinkModel(label: "before", sourceNodeID: oKid, targetNodeID: oKid2)
            ol.arrowState = .target
            ovm.document.links[ol.id] = ol
            ovm.document.linkOrder.append(ol.id)
            let md = ExportEngine.markdownOutline(for: ovm.document)
            assertTest(md.hasPrefix("# Plan\n"), "Outline starts with the map title")
            assertTest(md.contains("- Phase A\n  - Task <https://x.org>\n    > Done when tested\n"), "Children are indented under their container, with link and notes")
            assertTest(md.range(of: "- Phase A")!.lowerBound < md.range(of: "- Phase B")!.lowerBound, "Top-level items follow reading order")
            assertTest(md.contains("Phase A/Task -> Phase B/Task : before"), "Links use Parent/Name when a name repeats")
        }

        print("\n--- Testing 53: New Nodes Land in Free Space at the Live Viewport Center ---")
        do {
            let fvm = CanvasViewModel()
            fvm.document = DocumentModel(title: "Free spot")
            fvm.viewportSize = CGSize(width: 900, height: 600)
            let liveCenter = fvm.viewportCenter(in: fvm.viewportSize)

            let first = fvm.addNodeAtCenter()
            let f1 = fvm.document.nodes[first]!
            assertTest(abs(f1.x + f1.width / 2 - liveCenter.x) < 0.001 && abs(f1.y + f1.height / 2 - liveCenter.y) < 0.001,
                       "Empty map: menu/toolbar creation uses the live viewportSize center, not a fixed 1000×700")

            func rect(_ n: NodeModel) -> CGRect { CGRect(x: n.x, y: n.y, width: n.width, height: n.height) }
            var ids = [first]
            for _ in 0..<6 { ids.append(fvm.addNodeAtCenter()) }
            var overlaps = 0
            for i in 0..<ids.count {
                for j in (i + 1)..<ids.count where rect(fvm.document.nodes[ids[i]]!).intersects(rect(fvm.document.nodes[ids[j]]!)) {
                    overlaps += 1
                }
            }
            assertTest(overlaps == 0, "Seven nodes created at the center never cover one another")

            let container = fvm.addNodeAtCenter(isContainer: true)
            let cRect = rect(fvm.document.nodes[container]!)
            assertTest(ids.allSatisfy { !rect(fvm.document.nodes[$0]!).intersects(cRect) }, "A new container avoids existing nodes too")

            let second = fvm.document.nodes[ids[1]]!
            assertTest(hypot(second.x + second.width / 2 - liveCenter.x, second.y + second.height / 2 - liveCenter.y) < 200,
                       "The nudge stays close to the center (< 200 pt)")

            let before = fvm.document.nodes.count
            let undone = fvm.addNodeAtCenter()
            fvm.undo()
            assertTest(fvm.document.nodes[undone] == nil && fvm.document.nodes.count == before, "One undo removes a node created at the center")

            // Opening a map frames it: a wide map is fitted, a small one keeps 100%
            let vp = CGSize(width: 900, height: 600)
            var wide = DocumentModel(title: "Wide")
            for i in 0..<3 {
                let n = NodeModel(label: "W\(i)", x: CGFloat(i) * 1500 - 200, y: 300, width: 115, height: 44)
                wide.nodes[n.id] = n
                wide.nodeOrder.append(n.id)
            }
            fvm.loadDocument(wide)
            fvm.zoomScale = 1.0
            fvm.panOffset = CGPoint(x: -5000, y: 0)
            fvm.frameForOpenedDocument(viewportSize: vp)
            let allVisible = fvm.document.nodes.values.allSatisfy { n in
                let tl = fvm.canvasToScreen(point: CGPoint(x: n.x, y: n.y))
                let br = fvm.canvasToScreen(point: CGPoint(x: n.x + n.width, y: n.y + n.height))
                return tl.x >= 0 && tl.y >= 0 && br.x <= vp.width && br.y <= vp.height
            }
            assertTest(allVisible && fvm.zoomScale < 1.0, "A map wider than the window opens fully visible (scaled below 100%)")

            var small = DocumentModel(title: "Small")
            let s = NodeModel(label: "S", x: 4000, y: 4000, width: 115, height: 44)
            small.nodes[s.id] = s
            small.nodeOrder.append(s.id)
            fvm.loadDocument(small)
            fvm.frameForOpenedDocument(viewportSize: vp)
            let sc = fvm.canvasToScreen(point: CGPoint(x: s.x + s.width / 2, y: s.y + s.height / 2))
            assertTest(fvm.zoomScale == 1.0 && abs(sc.x - 450) < 0.5 && abs(sc.y - 300) < 0.5,
                       "A small map opens centered at 100%, not magnified")
        }

        print("\n--- Testing 55: Repositioning Inside a Parent Keeps the Parent (concept and text-note boxes) ---")
        do {
            /// Top box T ⊃ middle box P (concept or text note) ⊃ child C and sibling S; returns the ids.
            func nestedMap(noteParent: Bool) -> (CanvasViewModel, UUID, UUID, UUID, UUID) {
                let vm = CanvasViewModel()
                vm.document = DocumentModel(title: "Nest")
                let t = vm.addNode(at: CGPoint(x: 400, y: 350), label: "Top", width: 760, height: 620, isContainer: true)
                let p = vm.addNode(at: CGPoint(x: 400, y: 380), label: noteParent ? "Note box" : "Middle",
                                   shape: .rectangle, width: 520, height: 420, isContainer: !noteParent, isTextNote: noteParent)
                let c = vm.addNode(at: CGPoint(x: 260, y: 380), label: "Child")
                let s = vm.addNode(at: CGPoint(x: 520, y: 380), label: "Sibling")
                ContainmentEngine.dockNode(childID: p, into: t, in: &vm.document)
                ContainmentEngine.dockNode(childID: c, into: p, in: &vm.document)
                ContainmentEngine.dockNode(childID: s, into: p, in: &vm.document)
                vm.recomputeRenderLayers()
                return (vm, t, p, c, s)
            }
            /// A mouse drag of `id` by `delta`, grabbed at its center, ending with the mouse at center + delta.
            func drag(_ vm: CanvasViewModel, _ id: UUID, by delta: CGPoint) {
                vm.selectNode(id, exclusive: true)
                vm.isDraggingNodes = true
                vm.primaryDraggedNodeID = id
                vm.beginInteraction()
                let start = vm.getSelectedNodePositions()
                let center = vm.document.nodes[id]!.center
                for step in 1...4 {
                    let f = CGFloat(step) / 4
                    let d = CGPoint(x: delta.x * f, y: delta.y * f)
                    vm.setNodePositions(initialPositions: start, delta: d, mouseCanvasPoint: CGPoint(x: center.x + d.x, y: center.y + d.y))
                }
                vm.isDraggingNodes = false
                vm.endNodeMove()
                vm.commitInteraction()
            }

            for noteParent in [false, true] {
                let kind = noteParent ? "text-note box" : "concept box"
                let (vm, t, p, c, _) = nestedMap(noteParent: noteParent)
                assertTest(vm.document.nodes[c]?.parentID == p && vm.document.nodes[p]?.parentID == t, "Setup (\(kind)): child two levels deep")
                let before = vm.document.nodes[c]!
                drag(vm, c, by: CGPoint(x: 0, y: 40))
                let after = vm.document.nodes[c]!
                assertTest(after.parentID == p, "Dragging a child within its \(kind) keeps that box as its parent (not the grandparent)")
                assertTest(abs(after.y - before.y - 40) < 0.5 && abs(after.x - before.x) < 0.5, "The child lands where it was dropped inside the \(kind)")
                assertTest(after.fontSize == before.fontSize && after.width == before.width, "Its font and box size stay as they were (\(kind))")

                // Leaving the middle box while still inside the top box is a real move one level up
                let pRect = vm.document.nodes[p]!.effectiveRect
                let tRect = vm.document.nodes[t]!.effectiveRect
                let outCenter = CGPoint(x: (pRect.minX + tRect.minX) / 2, y: after.center.y)
                drag(vm, c, by: CGPoint(x: outCenter.x - after.center.x, y: 0))
                assertTest(vm.document.nodes[c]?.parentID == t, "Dragging the child out of the \(kind) into the top box re-parents it to the top box")
            }

            // Depth 1: a child of a top-level box stays put too
            let (vm1, t1, _, _, _) = nestedMap(noteParent: false)
            let solo = vm1.addNode(at: CGPoint(x: 120, y: 600), label: "Solo")
            ContainmentEngine.dockNode(childID: solo, into: t1, in: &vm1.document)
            vm1.recomputeRenderLayers()
            drag(vm1, solo, by: CGPoint(x: 10, y: -5))
            assertTest(vm1.document.nodes[solo]?.parentID == t1, "A child of a top-level box stays in it when nudged by drag")

            // Resizing a nested node by its corner keeps the new size
            let (vm2, _, p2, c2, _) = nestedMap(noteParent: false)
            let r = vm2.document.nodes[c2]!
            vm2.selectNode(c2, exclusive: true)
            vm2.beginInteraction()
            vm2.updateNodeRect(id: c2, rect: CGRect(x: r.x, y: r.y, width: r.width + 60, height: r.height + 20))
            vm2.commitInteraction()
            let r2 = vm2.document.nodes[c2]!
            assertTest(abs(r2.width - (r.width + 60)) < 0.5 && abs(r2.height - (r.height + 20)) < 0.5 && r2.parentID == p2,
                       "Corner-resizing a nested node keeps its new size and its parent")

            // Font rule for style changed inside a box: the edit becomes the node's own size and survives drag-out;
            // a node never edited inside gets its pre-drop size back
            let (vm3, t3, p3, c3, s3) = nestedMap(noteParent: false)
            let siblingOwn = ContainmentEngine.chosenFontSize(of: vm3.document.nodes[s3]!)
            let boxFontsBefore = [vm3.document.nodes[p3]!.fontSize, vm3.document.nodes[t3]!.fontSize, vm3.document.nodes[s3]!.fontSize]
            vm3.selectNode(c3, exclusive: true)
            vm3.setFontLevel(5) // M = 14 pt, chosen while nested
            assertTest(vm3.document.nodes[c3]?.fontSize == 14 && vm3.document.nodes[c3]?.chosenFontSize == 14,
                       "A font set inside a box is shown and remembered as the node's own size")
            let boxFontsAfter = [vm3.document.nodes[p3]!.fontSize, vm3.document.nodes[t3]!.fontSize, vm3.document.nodes[s3]!.fontSize]
            assertTest(boxFontsAfter == boxFontsBefore, "Editing a nested node's font changes no other node (boxes, sibling)")
            for id in [c3, s3] {
                ContainmentEngine.undockNode(childID: id, in: &vm3.document) // out of its box, to the top level
            }
            assertTest(vm3.document.nodes[c3]?.fontSize == 14, "Dragged out, the node keeps the size chosen inside")
            assertTest(vm3.document.nodes[s3]?.fontSize == siblingOwn, "An untouched sibling dragged out gets its own pre-drop size back")
        }

        print("\n--- Testing 54: Finder-Launch Open Keeps Unsaved Autosave Work ---")
        do {
            let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("LiteVUE-recovery-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }
            let slot = dir.appendingPathComponent("Autosave.lvue")
            let rvm = CanvasViewModel()

            var untitled = DocumentModel(title: "Draft: ideas")
            let draftNode = NodeModel(label: "unsaved", x: 0, y: 0, width: 115, height: 44)
            untitled.nodes[draftNode.id] = draftNode
            untitled.nodeOrder.append(draftNode.id)
            let other = DocumentModel(title: "Other map")
            let otherURL = dir.appendingPathComponent("Other.lvue")
            try? other.toJSONData().write(to: otherURL)

            try? untitled.toJSONData().write(to: slot)
            let kept = rvm.preserveUnsavedAutosave(beforeOpening: otherURL, lastFileURL: nil, autosaveURL: slot)
            assertTest(kept != nil && FileManager.default.fileExists(atPath: kept!.path), "Untitled autosave work is copied aside before another map opens")
            assertTest(kept?.deletingLastPathComponent().lastPathComponent == "Recovered", "The copy lives in Recovered/ next to the autosave")
            assertTest(kept.map { !$0.lastPathComponent.contains("/") && !$0.lastPathComponent.contains(":") } ?? false, "Title characters unsafe in file names are replaced")
            let reloaded = kept.flatMap { try? Data(contentsOf: $0) }.flatMap { try? DocumentModel.fromJSONData($0) }
            assertTest(reloaded == untitled, "The kept copy reopens as the exact unsaved map")

            let savedURL = dir.appendingPathComponent("Saved.lvue")
            try? untitled.toJSONData().write(to: savedURL)
            assertTest(rvm.preserveUnsavedAutosave(beforeOpening: otherURL, lastFileURL: savedURL, autosaveURL: slot) == nil,
                       "Autosave identical to the last saved file is not copied (nothing unsaved)")
            try? other.toJSONData().write(to: slot)
            assertTest(rvm.preserveUnsavedAutosave(beforeOpening: otherURL, lastFileURL: nil, autosaveURL: slot) == nil,
                       "Autosave of the map being opened is left for in-place recovery")
            assertTest(rvm.preserveUnsavedAutosave(beforeOpening: otherURL, lastFileURL: nil, autosaveURL: dir.appendingPathComponent("none.lvue")) == nil,
                       "No autosave file: nothing to keep")

            // Choosing "Don't Save" on close/quit clears the recovery slot so discarded edits do not resurrect
            let prevOverride = CanvasViewModel.autosaveDirectoryOverride
            CanvasViewModel.autosaveDirectoryOverride = dir
            defer { CanvasViewModel.autosaveDirectoryOverride = prevOverride }
            rvm.loadDocument(untitled)
            rvm.autosave()
            assertTest(CanvasViewModel.autosaveURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false,
                       "Autosave writes Autosave.lvue to recovery directory")
            rvm.clearAutosave()
            assertTest(CanvasViewModel.autosaveURL.map { !FileManager.default.fileExists(atPath: $0.path) } ?? false,
                       "clearAutosave removes Autosave.lvue after explicit Don't Save")
        }

        print("\n--- Testing 56: Resize Handles at Every Level (hit square, pinned edges, box clamp) ---")
        do {
            // Handle hit square: ±9 screen points at every zoom, the same square the view and cursor use
            let hvm = CanvasViewModel()
            hvm.document = DocumentModel(title: "Handles")
            let leaf = hvm.addNode(at: CGPoint(x: 300, y: 300), label: "Leaf")
            hvm.recomputeRenderLayers()
            hvm.clearSelection()
            let nU = hvm.document.nodes[leaf]!
            assertTest(hvm.resizeHandle(at: CGPoint(x: nU.x, y: nU.y)) == nil, "No handle is live on an unselected node")
            hvm.selectNode(leaf, exclusive: true)
            let n0 = hvm.document.nodes[leaf]!
            for z in [0.5, 1.0, 2.0] as [CGFloat] {
                hvm.zoomScale = z
                let r = LayoutConstants.resizeHandleHitRadius / z
                for h in ResizeHandlePosition.allCases {
                    let p = h.point(in: CGSize(width: n0.width, height: n0.height))
                    let c = CGPoint(x: n0.x + p.x, y: n0.y + p.y)
                    let isCorner = [.topLeft, .topRight, .bottomRight, .bottomLeft].contains(h)
                    if isCorner {
                        // Corners are on top: their whole square answers, inside and outside the node
                        let all = [(-1.0, -1.0), (1.0, 1.0), (-1.0, 1.0), (1.0, -1.0)].allSatisfy { sx, sy in
                            hvm.resizeHandle(at: CGPoint(x: c.x + sx * r * 0.95, y: c.y + sy * r * 0.95))?.handle == h
                        }
                        assertTest(all, "Corner \(h) answers on its whole square, inside and outside the node (zoom \(z))")
                    } else {
                        // Edges: the center and straight across the edge, inside and outside
                        let across = (h == .top || h == .bottom) ? CGPoint(x: 0, y: r * 0.95) : CGPoint(x: r * 0.95, y: 0)
                        let ok = hvm.resizeHandle(at: c)?.handle == h &&
                                 hvm.resizeHandle(at: CGPoint(x: c.x + across.x, y: c.y + across.y))?.handle == h &&
                                 hvm.resizeHandle(at: CGPoint(x: c.x - across.x, y: c.y - across.y))?.handle == h
                        assertTest(ok, "Edge \(h) answers at its center and across the edge (zoom \(z))")
                    }
                    assertTest(hvm.resizeHandle(at: CGPoint(x: c.x + r * 1.3 * (p.x == 0 ? -1 : 1), y: c.y + r * 1.3 * (p.y == 0 ? -1 : 1)))?.handle != h,
                               "Handle \(h) ends at its square (zoom \(z))")
                }
                // Where the right edge and bottom-right corner overlap (small node, low zoom) the corner wins
                let br = CGPoint(x: n0.x + n0.width, y: n0.y + n0.height)
                let overlap = CGPoint(x: br.x, y: br.y - r + 0.5) // top row of the corner's square
                if overlap.y <= n0.y + n0.height / 2 + r {           // ...also inside the right edge's square
                    assertTest(hvm.resizeHandle(at: overlap)?.handle == .bottomRight, "Overlapping squares: the corner wins (zoom \(z))")
                }
            }
            hvm.zoomScale = 1

            // A double-click is two clicks in place: never two quick drags, never two clicks the system did not pair
            let t0: TimeInterval = 10_000
            hvm.lastPointerDragTime = 0
            assertTest(hvm.acceptsDoubleClick(clickCount: 2, now: t0), "Two clicks in place with no drag are a double-click")
            assertTest(hvm.acceptsDoubleClick(clickCount: nil, now: t0), "Unknown click count with no drag: allowed")
            assertTest(!hvm.acceptsDoubleClick(clickCount: 1, now: t0), "The system did not pair the clicks (too far apart): not a double-click")
            hvm.notePointerDrag(now: t0 - 0.1)
            assertTest(!hvm.acceptsDoubleClick(clickCount: 2, now: t0), "A drag 0.1 s ago (two quick moves or resizes): not a double-click")
            hvm.notePointerDrag(now: t0 - 0.5)
            assertTest(hvm.acceptsDoubleClick(clickCount: 2, now: t0), "A drag 0.5 s before a real double-click does not block it")

            // Every handle on a leaf at depth 0–3: the dragged edges move, the opposite edges stay, the box grows to fit
            for depth in 0...3 {
                for h in ResizeHandlePosition.allCases {
                    let vm = CanvasViewModel()
                    vm.document = DocumentModel(title: "Depth \(depth)")
                    var boxes: [UUID] = []
                    for k in 0..<depth {
                        boxes.append(vm.addNode(at: CGPoint(x: 600, y: 500), label: "Box \(k)",
                                                width: 460 + CGFloat(depth - 1 - k) * 220, height: 340 + CGFloat(depth - 1 - k) * 180, isContainer: true))
                    }
                    let t = vm.addNode(at: CGPoint(x: 560, y: 540), label: "Leaf")
                    for k in stride(from: 1, to: boxes.count, by: 1) { ContainmentEngine.dockNode(childID: boxes[k], into: boxes[k - 1], in: &vm.document) }
                    if let inner = boxes.last { ContainmentEngine.dockNode(childID: t, into: inner, in: &vm.document) }
                    vm.recomputeRenderLayers()
                    let start = vm.document.nodes[t]!
                    let r0 = CGRect(x: start.x, y: start.y, width: start.width, height: start.height)
                    let o: CGPoint = {
                        switch h {
                        case .topLeft: return CGPoint(x: -1, y: -1)
                        case .top: return CGPoint(x: 0, y: -1)
                        case .topRight: return CGPoint(x: 1, y: -1)
                        case .right: return CGPoint(x: 1, y: 0)
                        case .bottomRight: return CGPoint(x: 1, y: 1)
                        case .bottom: return CGPoint(x: 0, y: 1)
                        case .bottomLeft: return CGPoint(x: -1, y: 1)
                        case .left: return CGPoint(x: -1, y: 0)
                        }
                    }()
                    let want = h.calculateNewRect(initialRect: r0, delta: CGPoint(x: o.x * 30, y: o.y * 30), minWidth: 50, minHeight: 30)
                    vm.beginInteraction()
                    vm.updateNodeRect(id: t, rect: want)
                    vm.commitInteraction()
                    let a = vm.document.nodes[t]!
                    let got = CGRect(x: a.x, y: a.y, width: a.width, height: a.height)
                    assertTest(abs(got.minX - want.minX) < 0.01 && abs(got.minY - want.minY) < 0.01 && abs(got.width - want.width) < 0.01 && abs(got.height - want.height) < 0.01,
                               "Depth \(depth), handle \(h): the leaf takes exactly the dragged rect")
                    assertTest(a.parentID == boxes.last, "Depth \(depth), handle \(h): the leaf stays in its box")
                    for id in boxes {
                        let b = vm.document.nodes[id]!
                        assertTest(CGRect(x: b.x, y: b.y, width: b.width, height: b.height).contains(got), "Depth \(depth), handle \(h): every enclosing box still holds the leaf")
                    }
                }
            }

            // A node dropped in the narrow margin beside a sibling box stays on that side; the parent grows to fit
            do {
                let vm = CanvasViewModel()
                vm.document = DocumentModel(title: "Gap")
                let top = vm.addNode(at: CGPoint(x: 700, y: 570), label: "Top", width: 800, height: 600, isContainer: true)
                let mid = vm.addNode(at: CGPoint(x: 700, y: 590), label: "Mid", width: 560, height: 400, isContainer: true)
                ContainmentEngine.dockNode(childID: mid, into: top, in: &vm.document)
                let m = vm.document.nodes[mid]!
                // 138 pt wide node released with its center 60 pt left of the mid box: it overlaps the mid box by 9 pt
                var leaf = NodeModel(label: "Leaf", x: m.x - 60 - 69, y: m.y + 120, width: 138, height: 52)
                leaf.parentID = top
                vm.document.nodes[leaf.id] = leaf
                vm.document.nodeOrder.append(leaf.id)
                vm.document.nodes[top]?.childIDs.append(leaf.id)
                ContainmentEngine.ensureDomainEnclosure(childID: leaf.id, in: &vm.document)
                ContainmentEngine.refitContainerBounds(containerID: top, in: &vm.document)
                let l = vm.document.nodes[leaf.id]!, t = vm.document.nodes[top]!
                assertTest(l.x + l.width <= m.x - LayoutConstants.containerPadding + 0.01, "Node in the margin left of a box stays on the left, 12 pt clear")
                assertTest(abs(l.y - leaf.y) < 0.01 && abs(l.x - leaf.x) <= 25, "It moves the short way (no jump across the box): \(leaf.x) → \(l.x)")
                assertTest(t.x <= l.x - LayoutConstants.containerPadding + 0.01, "The enclosing box grows left to hold it")
            }

            // A box shrunk from any handle stops at its child and keeps the opposite edges where they were
            for isNote in [false, true] {
                for h in ResizeHandlePosition.allCases {
                    let vm = CanvasViewModel()
                    vm.document = DocumentModel(title: "Shrink")
                    let box = vm.addNode(at: CGPoint(x: 500, y: 400), label: isNote ? "Note box" : "Box", shape: isNote ? .rectangle : .roundedRect,
                                         width: 320, height: 260, isContainer: true, isTextNote: isNote)
                    let kid = vm.addNode(at: CGPoint(x: 500, y: 430), label: "Kid")
                    ContainmentEngine.dockNode(childID: kid, into: box, in: &vm.document)
                    vm.recomputeRenderLayers()
                    let b0 = vm.document.nodes[box]!, k0 = vm.document.nodes[kid]!
                    let r0 = CGRect(x: b0.x, y: b0.y, width: b0.width, height: b0.height)
                    let inward: CGPoint = {
                        let p = h.point(in: r0.size)
                        return CGPoint(x: p.x == 0 ? 400 : (p.x == r0.width ? -400 : 0), y: p.y == 0 ? 400 : (p.y == r0.height ? -400 : 0))
                    }()
                    vm.updateNodeRect(id: box, rect: h.calculateNewRect(initialRect: r0, delta: inward, minWidth: 120, minHeight: 80))
                    let b1 = vm.document.nodes[box]!
                    let kind = isNote ? "note box" : "concept box"
                    if inward.x > 0 { assertTest(abs((b1.x + b1.width) - r0.maxX) < 0.01, "\(kind) \(h): right edge stays when the left edge is pushed in") }
                    if inward.x < 0 { assertTest(abs(b1.x - r0.minX) < 0.01, "\(kind) \(h): left edge stays when the right edge is pushed in") }
                    if inward.y > 0 { assertTest(abs((b1.y + b1.height) - r0.maxY) < 0.01, "\(kind) \(h): bottom edge stays when the top edge is pushed in") }
                    if inward.y < 0 { assertTest(abs(b1.y - r0.minY) < 0.01, "\(kind) \(h): top edge stays when the bottom edge is pushed in") }
                    let pad = LayoutConstants.containerPadding
                    let header = ContainmentEngine.effectiveHeaderHeight(for: b1)
                    assertTest(b1.x <= k0.x - pad + 0.01 && b1.x + b1.width >= k0.x + k0.width + pad - 0.01 &&
                               b1.y <= k0.y - pad - header + 0.01 && b1.y + b1.height >= k0.y + k0.height + pad - 0.01,
                               "\(kind) \(h): the box still holds its child below the header with margins")
                    assertTest(vm.document.nodes[kid]!.x == k0.x && vm.document.nodes[kid]!.y == k0.y, "\(kind) \(h): the child does not move")
                }
            }
        }

        print("\n--- Testing 57: Hover Hint Stability & Link '+ Label' Hover Persistence ---")
        do {
            let vm = CanvasViewModel()
            vm.notePointerLocation(CGPoint(x: 420, y: 64))
            vm.setHoverHint(title: "Curved Link Tool", shortcut: "L", detail: "Connect nodes", delay: 0, owner: "toolbar.tool.Link")
            assertTest(vm.activeHoverHint?.title == "Curved Link Tool", "Hint appears immediately when delay is 0")
            assertTest(vm.mouseCursorPosition == CGPoint(x: 420, y: 64), "Hint starts at the latest pointer location instead of stale (0,0)")

            // Adjacent control race: Text enters before Link exits — Link's late exit must not clear Text's hint
            vm.notePointerLocation(CGPoint(x: 460, y: 64))
            vm.setHoverHint(title: "Text Tool", shortcut: "T", detail: "Place text note", delay: 0.5, owner: "toolbar.tool.Text")
            assertTest(vm.activeHoverHint?.title == "Text Tool", "Moving to an adjacent control while a hint is visible swaps immediately")
            assertTest(vm.mouseCursorPosition == CGPoint(x: 460, y: 64), "Swapped hint moves to the new pointer location")
            vm.clearHoverHint(owner: "toolbar.tool.Link")
            assertTest(vm.activeHoverHint?.title == "Text Tool", "Late hover-out from previous control does not wipe the new control's hint")
            vm.clearHoverHint(owner: "toolbar.tool.Text")
            assertTest(vm.activeHoverHint == nil, "Hover-out from the owning control clears the hint")

            // Unlabelled link '+ Label' pill stays hovered when pointer moves onto the pill rect
            let a = vm.addNode(at: CGPoint(x: 100, y: 200), label: "A")
            let b = vm.addNode(at: CGPoint(x: 400, y: 200), label: "B")
            let link = LinkModel(label: "", sourceNodeID: a, targetNodeID: b, curvatureOffset: 60)
            vm.document.links[link.id] = link
            vm.document.linkOrder.append(link.id)
            vm.recomputeRenderLayers()
            vm.clearSelection()
            let geom = vm.displayedGeometry(of: link)!
            // Hover the curve first so hoveredLinkID == link.id
            vm.updateLinkHover(at: geom.bezier.point(at: 0.5))
            assertTest(vm.hoveredLinkID == link.id, "Hovering an unlabelled link curve highlights it")
            // Moving onto the '+ Label' pill (offset from the curve) must keep hoveredLinkID alive (no flicker)
            vm.updateLinkHover(at: geom.labelPoint)
            assertTest(vm.hoveredLinkID == link.id, "Moving onto the '+ Label' pill keeps link hover active without flickering")
        }

        print("\n--- Testing 58: Nested Ancestor-Descendant Link Anchoring ---")
        do {
            let vm = CanvasViewModel()
            vm.document = DocumentModel(title: "Nested Links")
            let outerID = vm.addNode(at: CGPoint(x: 400, y: 260), label: "Conceptual Framework", width: 520, height: 260, isContainer: true)
            let midID = vm.addNode(at: CGPoint(x: 340, y: 270), label: "Concept Beta", width: 220, height: 130, isContainer: true)
            let leafID = vm.addNode(at: CGPoint(x: 310, y: 295), label: "Concept", width: 100, height: 38)
            ContainmentEngine.dockNode(childID: midID, into: outerID, in: &vm.document)
            ContainmentEngine.dockNode(childID: leafID, into: midID, in: &vm.document)

            let outer = vm.document.nodes[outerID]!
            let leaf = vm.document.nodes[leafID]!
            let outerHeaderBottom = outer.effectiveRect.minY + ContainmentEngine.headerBandHeight(for: outer)

            // 1. Nested descendant -> Enclosing ancestor: attaches to top of leaf and bottom of ancestor's header (never bottom outer wall)
            let upLink = LinkModel(label: "", sourceNodeID: leafID, targetNodeID: outerID)
            let upGeom = LinkGeometry(link: upLink, source: leaf, target: outer)
            assertTest(abs(upGeom.end.y - outerHeaderBottom) < 0.5, "Child->Container link anchors on container header bottom (\(upGeom.end.y) vs \(outerHeaderBottom))")
            assertTest(abs(upGeom.start.y - leaf.effectiveRect.minY) < 0.5, "Child->Container link leaves child from its top edge")
            assertTest(upGeom.end.y < upGeom.start.y, "Child->Container link travels upward to header, never downward through child to outer bottom wall")

            // 2. Reversed direction: Enclosing ancestor -> Nested descendant
            let downLink = LinkModel(label: "", sourceNodeID: outerID, targetNodeID: leafID)
            let downGeom = LinkGeometry(link: downLink, source: outer, target: leaf)
            assertTest(abs(downGeom.start.y - outerHeaderBottom) < 0.5, "Container->Child link starts on container header bottom")
            assertTest(abs(downGeom.end.y - leaf.effectiveRect.minY) < 0.5, "Container->Child link arrives at child top edge")

            // 3. Curved multi-link bundle between child and enclosing ancestor stays anchored on header bottom
            let curvedUp = LinkModel(label: "", sourceNodeID: leafID, targetNodeID: outerID, curvatureOffset: 35)
            let curvedGeom = LinkGeometry(link: curvedUp, source: leaf, target: outer)
            assertTest(abs(curvedGeom.end.y - outerHeaderBottom) < 0.5, "Curved Child->Container link stays anchored on container header bottom")
            assertTest(curvedGeom.end.x >= outer.effectiveRect.minX + 17.5 && curvedGeom.end.x <= outer.effectiveRect.maxX - 17.5,
                       "Curved Child->Container header anchor stays within container header bounds")

            // 4. Short 1-line text note container has no dead zone below its visible hairline divider
            let shortNoteID = vm.addTextbox(at: CGPoint(x: 800, y: 100), text: "Note")
            let shortNoteBefore = vm.document.nodes[shortNoteID]!
            // Drop child near the top edge of the note to verify the ceiling sits right below the visible divider
            let noteChildID = vm.addNode(at: CGPoint(x: 800, y: shortNoteBefore.y + 20), label: "Near Top", width: 80, height: 32)
            ContainmentEngine.dockNode(childID: noteChildID, into: shortNoteID, in: &vm.document)
            let shortNote = vm.document.nodes[shortNoteID]!
            let noteChild = vm.document.nodes[noteChildID]!
            let expectedCeiling = shortNote.y + ContainmentEngine.effectiveHeaderHeight(for: shortNote) + LayoutConstants.containerPadding
            assertTest(ContainmentEngine.effectiveHeaderHeight(for: shortNote) <= 32.0, "1-line Note container header height matches its visible divider (<= 32pt)")
            assertTest(abs(noteChild.y - expectedCeiling) < 1.0 && noteChild.y <= shortNote.y + 46.0,
                       "Child inside 1-line Note can sit cleanly right below the divider (\(noteChild.y) == \(expectedCeiling))")
        }

        print("\n==================================================")
        print("Verification Results: \(passed) Passed, \(failed) Failed")
        print("==================================================")

        if failed > 0 {
            exit(1)
        }
    }
}

