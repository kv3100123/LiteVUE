import SwiftUI

/// Walks through the map on the real canvas: the camera moves from step to step, each concept
/// stays in view with its links and neighbors, and the rest of the map dims. It keeps a camera of
/// its own and never edits, so exiting returns to the same document and viewport.
public struct PresentationView: View {
    @ObservedObject public var viewModel: CanvasViewModel
    public let onExit: () -> Void

    @State private var currentStepIndex: Int = 0
    @State private var isShowingOverview: Bool = false
    @FocusState private var isViewFocused: Bool

    private var steps: [PresentationStep] {
        PathwayEngine.steps(in: viewModel.document)
    }

    /// False when walking the automatic reading order because no pathway has been authored.
    private var isAuthoredPathway: Bool {
        viewModel.activePathway?.entries.isEmpty == false
    }

    public init(viewModel: CanvasViewModel, onExit: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onExit = onExit
    }

    public var body: some View {
        GeometryReader { geo in
            let allSteps = steps
            let step = allSteps.isEmpty ? nil : allSteps[min(currentStepIndex, allSteps.count - 1)]
            let focusedStep = isShowingOverview ? nil : step
            let camera = focusedStep.map { PathwayEngine.camera(for: $0, in: viewModel.document, viewport: geo.size) }
                ?? PathwayEngine.overviewCamera(in: viewModel.document, viewport: geo.size)

            ZStack(alignment: .topLeading) {
                Color(NSColor.windowBackgroundColor)
                    .frame(width: geo.size.width, height: geo.size.height)

                PresentationMapLayer(viewModel: viewModel, focusedStep: focusedStep, scale: camera.scale, offset: camera.offset)
                    .allowsHitTesting(false)
                    .animation(.easeInOut(duration: 0.7), value: camera)
                    .animation(.easeInOut(duration: 0.45), value: focusedStep?.id)

                VStack(spacing: 12) {
                    Spacer()
                    if let focusedStep {
                        caption(for: focusedStep)
                    }
                    controls(stepCount: allSteps.count)
                }
                .padding(.bottom, 20)
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
        }
        .ignoresSafeArea()
        .onKeyPress(.space) { advance() }
        .onKeyPress(.rightArrow) { advance() }
        .onKeyPress(.downArrow) { advance() }
        .onKeyPress(.leftArrow) { retreat() }
        .onKeyPress(.upArrow) { retreat() }
        .onKeyPress("o") {
            isShowingOverview.toggle()
            return .handled
        }
        .onKeyPress(.escape) {
            onExit()
            return .handled
        }
        .focusable()
        .focused($isViewFocused)
        .focusEffectDisabled()
        .onAppear {
            isViewFocused = true
        }
    }

    // MARK: - Map

    /// Same layers, in the same order, as the editing canvas.
    // MARK: - Caption & Controls

    private func caption(for step: PresentationStep) -> some View {
        VStack(spacing: 6) {
            Text(step.title)
                .font(.system(size: 24, weight: .bold))
                .lineLimit(2)
            if !step.notes.isEmpty {
                Text(step.notes)
                    .font(.system(size: 16))
                    .foregroundColor(Color.secondary)
                    .lineLimit(4)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .frame(maxWidth: 720)
        .background(RoundedRectangle(cornerRadius: 14).fill(Material.regularMaterial))
        .transition(.opacity)
        .id(step.id)
    }

    private func controls(stepCount: Int) -> some View {
        HStack(spacing: 14) {
            Button { _ = retreat() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .disabled(currentStepIndex == 0 && !isShowingOverview)

            Text(stepCount == 0 ? "No concepts" : "\(min(currentStepIndex + 1, stepCount)) / \(stepCount)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .monospacedDigit()

            Button { _ = advance() } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .disabled(currentStepIndex >= stepCount - 1 && !isShowingOverview)

            Divider().frame(height: 18)

            if !isAuthoredPathway {
                Text("Reading order")
                    .font(.system(size: 11))
                    .foregroundColor(Color.secondary)
            }

            Button { isShowingOverview.toggle() } label: {
                Label("Overview (O)", systemImage: isShowingOverview ? "scope" : "map")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.plain)

            Button(action: onExit) {
                Text("Exit (Esc)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color.white)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Capsule().fill(Color.red.opacity(0.85)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(Capsule().fill(Material.regularMaterial))
    }

    // MARK: - Navigation

    /// From the overview, moving either way returns to the current step before going further.
    private func advance() -> KeyPress.Result {
        if isShowingOverview {
            isShowingOverview = false
        } else if currentStepIndex < steps.count - 1 {
            currentStepIndex += 1
        }
        return .handled
    }

    private func retreat() -> KeyPress.Result {
        if isShowingOverview {
            isShowingOverview = false
        } else if currentStepIndex > 0 {
            currentStepIndex -= 1
        }
        return .handled
    }
}

/// The map drawn at the camera's zoom. It is `Animatable`, so during a camera move SwiftUI redraws it
/// at every in-between zoom: text and lines are rendered at screen resolution all the way, instead of
/// a 100% picture being stretched (blurry) or fonts jumping to their final size.
private struct PresentationMapLayer: View, Animatable {
    @ObservedObject var viewModel: CanvasViewModel
    let focusedStep: PresentationStep?
    var scale: CGFloat
    var offset: CGPoint

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(scale, AnimatablePair(offset.x, offset.y)) }
        set {
            scale = newValue.first
            offset = CGPoint(x: newValue.second.first, y: newValue.second.second)
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(viewModel.cachedExpandedContainers) { node in
                nodeView(node)
            }
            ForEach(viewModel.cachedVisibleLinks) { item in
                LinkView(
                    link: item.link,
                    ends: item.ends,
                    sourceNode: viewModel.document.nodes[item.sourceID],
                    targetNode: viewModel.document.nodes[item.targetID],
                    isSelected: false,
                    zoomScale: scale
                )
                .opacity(focusedStep.map {
                    PathwayEngine.linkOpacity(sourceID: item.sourceID, targetID: item.targetID, during: $0, in: viewModel.document)
                } ?? 1.0)
            }
            ForEach(viewModel.cachedLeafAndCollapsedNodes) { node in
                nodeView(node)
            }
            ForEach(viewModel.cachedVisibleLinks.filter { !$0.hidden.isEmpty }) { item in
                if let source = viewModel.document.nodes[item.sourceID], let target = viewModel.document.nodes[item.targetID] {
                    HiddenLineView(line: item, source: source, target: target, isSelected: false, zoom: scale)
                        .opacity(focusedStep.map {
                            PathwayEngine.linkOpacity(sourceID: item.sourceID, targetID: item.targetID, during: $0, in: viewModel.document)
                        } ?? 1.0)
                }
            }
        }
        .offset(x: offset.x, y: offset.y)
    }

    private func nodeView(_ node: NodeModel) -> some View {
        NodeView(
            node: node,
            isSelected: false,
            isConnectionCandidate: focusedStep?.nodeID == node.id, // its halo marks the current step
            zoomScale: scale,
            onSelect: { _ in },
            onMove: { _, _ in },
            onStartConnecting: { _ in },
            onLabelChange: { _ in }
        )
        .opacity(focusedStep.map { PathwayEngine.nodeOpacity(of: node.id, during: $0, in: viewModel.document) } ?? 1.0)
        .offset(x: node.x * scale, y: node.y * scale)
    }
}
